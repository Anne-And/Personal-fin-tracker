from sqlalchemy import (
    Column, Integer, String, Numeric, Date, ForeignKey, CheckConstraint, Boolean, Text
)
from sqlalchemy.orm import relationship
from .database import Base


class User(Base):
    __tablename__ = "users"
    user_id = Column(Integer, primary_key=True)
    name = Column(String(100), nullable=False)
    email = Column(String(150), unique=True, nullable=False)
    base_currency = Column(String(3), default="INR")

    accounts = relationship("Account", back_populates="user")


class Category(Base):
    __tablename__ = "categories"
    category_id = Column(Integer, primary_key=True)
    name = Column(String(50), nullable=False)
    parent_category_id = Column(Integer, ForeignKey("categories.category_id"), nullable=True)


class Account(Base):
    __tablename__ = "accounts"
    account_id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.user_id"), nullable=False)
    account_type = Column(String(20), nullable=False)
    name = Column(String(100), nullable=False)
    currency = Column(String(3), nullable=False)
    opening_balance = Column(Numeric(14, 2), default=0)

    __table_args__ = (
        CheckConstraint("account_type IN ('savings','credit_card','wallet','cash')"),
    )

    user = relationship("User", back_populates="accounts")
    transactions = relationship("Transaction", back_populates="account")


class Transaction(Base):
    __tablename__ = "transactions"
    txn_id = Column(Integer, primary_key=True)
    account_id = Column(Integer, ForeignKey("accounts.account_id"), nullable=False)
    category_id = Column(Integer, ForeignKey("categories.category_id"), nullable=True)
    amount = Column(Numeric(14, 2), nullable=False)
    currency = Column(String(3), nullable=False)
    txn_type = Column(String(10), nullable=False)
    txn_date = Column(Date, nullable=False)
    description = Column(Text, nullable=True)

    __table_args__ = (
        CheckConstraint("txn_type IN ('income','expense','transfer')"),
    )

    account = relationship("Account", back_populates="transactions")
    ledger_entries = relationship("LedgerEntry", back_populates="transaction")


class LedgerEntry(Base):
    __tablename__ = "ledger_entries"
    entry_id = Column(Integer, primary_key=True)
    txn_id = Column(Integer, ForeignKey("transactions.txn_id"), nullable=False)
    account_id = Column(Integer, ForeignKey("accounts.account_id"), nullable=False)
    debit_credit = Column(String(1), nullable=False)
    amount = Column(Numeric(14, 2), nullable=False)

    __table_args__ = (
        CheckConstraint("debit_credit IN ('D','C')"),
        CheckConstraint("amount > 0"),
    )

    transaction = relationship("Transaction", back_populates="ledger_entries")


class RecurringRule(Base):
    __tablename__ = "recurring_rules"
    rule_id = Column(Integer, primary_key=True)
    account_id = Column(Integer, ForeignKey("accounts.account_id"), nullable=False)
    category_id = Column(Integer, ForeignKey("categories.category_id"), nullable=True)
    amount = Column(Numeric(14, 2), nullable=False)
    frequency = Column(String(20), nullable=False)
    next_run_date = Column(Date, nullable=False)
    end_date = Column(Date, nullable=True)


class Budget(Base):
    __tablename__ = "budgets"
    budget_id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.user_id"), nullable=False)
    category_id = Column(Integer, ForeignKey("categories.category_id"), nullable=False)
    month = Column(Date, nullable=False)
    limit_amount = Column(Numeric(14, 2), nullable=False)
