-- Personal Finance Tracker — core schema (PostgreSQL)

CREATE TABLE users (
    user_id       SERIAL PRIMARY KEY,
    name          VARCHAR(100) NOT NULL,
    email         VARCHAR(150) UNIQUE NOT NULL,
    base_currency CHAR(3) NOT NULL DEFAULT 'INR'
);

CREATE TABLE currencies (
    code CHAR(3) PRIMARY KEY,
    name VARCHAR(50) NOT NULL
);

CREATE TABLE exchange_rates (
    from_currency  CHAR(3) REFERENCES currencies(code),
    to_currency    CHAR(3) REFERENCES currencies(code),
    rate           NUMERIC(12,6) NOT NULL,
    effective_date DATE NOT NULL,
    PRIMARY KEY (from_currency, to_currency, effective_date)
);

CREATE TABLE categories (
    category_id        SERIAL PRIMARY KEY,
    name                VARCHAR(50) NOT NULL,
    parent_category_id INTEGER REFERENCES categories(category_id)
);

CREATE TABLE accounts (
    account_id      SERIAL PRIMARY KEY,
    user_id         INTEGER NOT NULL REFERENCES users(user_id),
    account_type    VARCHAR(20) NOT NULL CHECK (account_type IN ('savings','credit_card','wallet','cash')),
    name            VARCHAR(100) NOT NULL,
    currency        CHAR(3) NOT NULL REFERENCES currencies(code),
    opening_balance NUMERIC(14,2) NOT NULL DEFAULT 0
);

CREATE TABLE transactions (
    txn_id      SERIAL PRIMARY KEY,
    account_id  INTEGER NOT NULL REFERENCES accounts(account_id),
    category_id INTEGER REFERENCES categories(category_id),
    amount      NUMERIC(14,2) NOT NULL,
    currency    CHAR(3) NOT NULL REFERENCES currencies(code),
    txn_type    VARCHAR(10) NOT NULL CHECK (txn_type IN ('income','expense','transfer')),
    txn_date    DATE NOT NULL DEFAULT CURRENT_DATE,
    description TEXT
);

CREATE TABLE ledger_entries (
    entry_id     SERIAL PRIMARY KEY,
    txn_id       INTEGER NOT NULL REFERENCES transactions(txn_id),
    account_id   INTEGER NOT NULL REFERENCES accounts(account_id),
    debit_credit CHAR(1) NOT NULL CHECK (debit_credit IN ('D','C')),
    amount       NUMERIC(14,2) NOT NULL CHECK (amount > 0)
);

CREATE TABLE recurring_rules (
    rule_id        SERIAL PRIMARY KEY,
    account_id     INTEGER NOT NULL REFERENCES accounts(account_id),
    category_id    INTEGER REFERENCES categories(category_id),
    amount         NUMERIC(14,2) NOT NULL,
    frequency      VARCHAR(20) NOT NULL CHECK (frequency IN ('daily','weekly','monthly','yearly')),
    next_run_date  DATE NOT NULL,
    end_date       DATE
);

CREATE TABLE groups (
    group_id SERIAL PRIMARY KEY,
    name     VARCHAR(100) NOT NULL
);

CREATE TABLE group_members (
    group_id INTEGER REFERENCES groups(group_id),
    user_id  INTEGER REFERENCES users(user_id),
    PRIMARY KEY (group_id, user_id)
);

CREATE TABLE group_expenses (
    expense_id     SERIAL PRIMARY KEY,
    group_id       INTEGER NOT NULL REFERENCES groups(group_id),
    paid_by_user_id INTEGER NOT NULL REFERENCES users(user_id),
    txn_id         INTEGER REFERENCES transactions(txn_id),
    total_amount   NUMERIC(14,2) NOT NULL
);

CREATE TABLE expense_splits (
    split_id     SERIAL PRIMARY KEY,
    expense_id   INTEGER NOT NULL REFERENCES group_expenses(expense_id),
    user_id      INTEGER NOT NULL REFERENCES users(user_id),
    share_amount NUMERIC(14,2) NOT NULL,
    settled      BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE TABLE budgets (
    budget_id    SERIAL PRIMARY KEY,
    user_id      INTEGER NOT NULL REFERENCES users(user_id),
    category_id  INTEGER NOT NULL REFERENCES categories(category_id),
    month        DATE NOT NULL,
    limit_amount NUMERIC(14,2) NOT NULL
);

CREATE TABLE audit_log (
    log_id      SERIAL PRIMARY KEY,
    table_name  VARCHAR(50) NOT NULL,
    record_id   INTEGER NOT NULL,
    action      VARCHAR(10) NOT NULL,
    changed_by  INTEGER,
    changed_at  TIMESTAMP NOT NULL DEFAULT now(),
    old_value   JSONB,
    new_value   JSONB
);

CREATE INDEX idx_txn_account_date ON transactions(account_id, txn_date);

-- ============================================================
-- Trigger: enforce double-entry balance per transaction
-- ============================================================
CREATE OR REPLACE FUNCTION validate_ledger_balance() RETURNS TRIGGER AS $$
DECLARE
    total_debit  NUMERIC(14,2);
    total_credit NUMERIC(14,2);
BEGIN
    SELECT COALESCE(SUM(CASE WHEN debit_credit = 'D' THEN amount ELSE 0 END), 0),
           COALESCE(SUM(CASE WHEN debit_credit = 'C' THEN amount ELSE 0 END), 0)
    INTO total_debit, total_credit
    FROM ledger_entries
    WHERE txn_id = NEW.txn_id;

    IF total_debit != total_credit THEN
        RAISE EXCEPTION 'Ledger entries do not balance for txn_id %', NEW.txn_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_ledger_balance
AFTER INSERT ON ledger_entries
FOR EACH ROW
EXECUTE FUNCTION validate_ledger_balance();

-- ============================================================
-- View: monthly category summary (feeds reports + ML training data)
-- ============================================================
CREATE VIEW monthly_category_summary AS
SELECT a.user_id,
       t.category_id,
       date_trunc('month', t.txn_date)::date AS month,
       SUM(t.amount) AS total_spent
FROM transactions t
JOIN accounts a ON a.account_id = t.account_id
WHERE t.txn_type = 'expense'
GROUP BY a.user_id, t.category_id, date_trunc('month', t.txn_date);

-- ============================================================
-- Recursive CTE example: roll up sub-category spend into parents
-- ============================================================
-- WITH RECURSIVE category_tree AS (
--     SELECT category_id, name, parent_category_id, category_id AS root_id
--     FROM categories WHERE parent_category_id IS NULL
--     UNION ALL
--     SELECT c.category_id, c.name, c.parent_category_id, ct.root_id
--     FROM categories c JOIN category_tree ct ON c.parent_category_id = ct.category_id
-- )
-- SELECT root_id, SUM(mcs.total_spent) FROM category_tree ct
-- JOIN monthly_category_summary mcs ON mcs.category_id = ct.category_id
-- GROUP BY root_id;

-- ============================================================
-- Stored procedure: process due recurring transactions
-- ============================================================
CREATE OR REPLACE PROCEDURE process_recurring_transactions()
LANGUAGE plpgsql AS $$
DECLARE
    r RECORD;
    new_txn_id INTEGER;
    interval_step INTERVAL;
BEGIN
    FOR r IN SELECT * FROM recurring_rules
             WHERE next_run_date <= CURRENT_DATE
               AND (end_date IS NULL OR end_date >= CURRENT_DATE)
    LOOP
        INSERT INTO transactions (account_id, category_id, amount, currency, txn_type, txn_date, description)
        SELECT r.account_id, r.category_id, r.amount, a.currency, 'expense', r.next_run_date, 'Auto-posted recurring txn'
        FROM accounts a WHERE a.account_id = r.account_id
        RETURNING txn_id INTO new_txn_id;

        INSERT INTO ledger_entries (txn_id, account_id, debit_credit, amount)
        VALUES (new_txn_id, r.account_id, 'D', r.amount);
        INSERT INTO ledger_entries (txn_id, account_id, debit_credit, amount)
        VALUES (new_txn_id, r.account_id, 'C', r.amount);

        interval_step := CASE r.frequency
            WHEN 'daily' THEN INTERVAL '1 day'
            WHEN 'weekly' THEN INTERVAL '1 week'
            WHEN 'monthly' THEN INTERVAL '1 month'
            WHEN 'yearly' THEN INTERVAL '1 year'
        END;

        UPDATE recurring_rules
        SET next_run_date = next_run_date + interval_step
        WHERE rule_id = r.rule_id;
    END LOOP;
END;
$$;

-- Seed reference data
INSERT INTO currencies (code, name) VALUES ('INR','Indian Rupee'), ('USD','US Dollar');
INSERT INTO categories (name) VALUES ('Food'), ('Transport'), ('Rent'), ('Subscriptions');
