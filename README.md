# Personal Finance Tracker

Double-entry personal finance tracker with recurring transactions, shared
group expenses, budgets, and a category-level spend forecast.

## Structure

```
sql/schema.sql       -- Postgres schema: tables, trigger (ledger balance),
                         view (monthly_category_summary), stored procedure
                         (recurring txn posting)
backend/app/          -- FastAPI + SQLAlchemy backend
ml/forecast.py         -- linear regression forecast + MAPE evaluation
```

## Backend setup

```bash
cd backend
python -m venv venv && source venv/bin/activate
pip install -r requirements.txt
createdb finance_tracker
psql finance_tracker < ../sql/schema.sql
uvicorn app.main:app --reload
```

API docs: http://localhost:8000/docs

## Endpoints (scaffolded)

- `POST /accounts/` — create account
- `GET /accounts/{id}` — fetch account
- `POST /transactions/` — create transaction; auto-posts matching
  `ledger_entries` rows (income/expense/transfer all handled)
- `GET /transactions/?account_id=...` — list transactions for an account

## Not yet built (next steps)

- Recurring transaction scheduler (call `process_recurring_transactions()`
  from a cron/Celery job)
- Shared group expense splitting (Strategy pattern: equal/percentage/exact)
- Budget threshold alerts (Observer pattern)
- Auth (JWT), multi-currency conversion at read time
- Frontend (React + Recharts dashboard)
