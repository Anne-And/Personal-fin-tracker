from datetime import date
from decimal import Decimal
from typing import Optional
from pydantic import BaseModel


class AccountCreate(BaseModel):
    user_id: int
    account_type: str
    name: str
    currency: str = "INR"
    opening_balance: Decimal = Decimal("0")


class AccountOut(AccountCreate):
    account_id: int

    class Config:
        from_attributes = True


class TransactionCreate(BaseModel):
    account_id: int
    category_id: Optional[int] = None
    amount: Decimal
    currency: str = "INR"
    txn_type: str  # income | expense | transfer
    txn_date: date
    description: Optional[str] = None
    # for transfer: destination account (creates the offsetting ledger leg)
    to_account_id: Optional[int] = None


class TransactionOut(BaseModel):
    txn_id: int
    account_id: int
    category_id: Optional[int]
    amount: Decimal
    currency: str
    txn_type: str
    txn_date: date
    description: Optional[str]

    class Config:
        from_attributes = True
