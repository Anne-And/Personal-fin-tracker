from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session
from .. import models, schemas
from ..database import get_db

router = APIRouter(prefix="/transactions", tags=["transactions"])


@router.post("/", response_model=schemas.TransactionOut)
def create_transaction(payload: schemas.TransactionCreate, db: Session = Depends(get_db)):
    if payload.txn_type == "transfer" and not payload.to_account_id:
        raise HTTPException(status_code=400, detail="transfer requires to_account_id")

    txn = models.Transaction(
        account_id=payload.account_id,
        category_id=payload.category_id,
        amount=payload.amount,
        currency=payload.currency,
        txn_type=payload.txn_type,
        txn_date=payload.txn_date,
        description=payload.description,
    )
    db.add(txn)
    db.flush()  # get txn.txn_id before commit

    # Double-entry posting logic
    if payload.txn_type == "expense":
        db.add(models.LedgerEntry(txn_id=txn.txn_id, account_id=payload.account_id,
                                   debit_credit="D", amount=payload.amount))
        db.add(models.LedgerEntry(txn_id=txn.txn_id, account_id=payload.account_id,
                                   debit_credit="C", amount=payload.amount))
    elif payload.txn_type == "income":
        db.add(models.LedgerEntry(txn_id=txn.txn_id, account_id=payload.account_id,
                                   debit_credit="C", amount=payload.amount))
        db.add(models.LedgerEntry(txn_id=txn.txn_id, account_id=payload.account_id,
                                   debit_credit="D", amount=payload.amount))
    elif payload.txn_type == "transfer":
        db.add(models.LedgerEntry(txn_id=txn.txn_id, account_id=payload.account_id,
                                   debit_credit="D", amount=payload.amount))
        db.add(models.LedgerEntry(txn_id=txn.txn_id, account_id=payload.to_account_id,
                                   debit_credit="C", amount=payload.amount))

    db.commit()
    db.refresh(txn)
    return txn


@router.get("/", response_model=list[schemas.TransactionOut])
def list_transactions(account_id: int, db: Session = Depends(get_db)):
    return db.query(models.Transaction).filter(models.Transaction.account_id == account_id).all()
