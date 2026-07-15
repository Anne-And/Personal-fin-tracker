from fastapi import FastAPI
from .database import engine, Base
from .routers import accounts, transactions

app = FastAPI(title="Personal Finance Tracker")

app.include_router(accounts.router)
app.include_router(transactions.router)


@app.on_event("startup")
def startup():
    # For quick local dev only — production migrations should use the sql/schema.sql
    # file (it has the trigger/procedure/view logic that ORM create_all can't express).
    Base.metadata.create_all(bind=engine)


@app.get("/health")
def health():
    return {"status": "ok"}
