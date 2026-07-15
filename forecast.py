"""
Pulls monthly_category_summary from Postgres and fits a simple linear
regression per category to forecast next month's spend. Prints MAPE
against held-out months so the accuracy number is real, not guessed.
"""
import os
import pandas as pd
from sqlalchemy import create_engine
from sklearn.linear_model import LinearRegression
from sklearn.metrics import mean_absolute_percentage_error

DATABASE_URL = os.getenv(
    "DATABASE_URL", "postgresql://postgres:postgres@localhost:5432/finance_tracker"
)


def load_summary():
    engine = create_engine(DATABASE_URL)
    return pd.read_sql("SELECT * FROM monthly_category_summary ORDER BY month", engine)


def forecast_category(df: pd.DataFrame, category_id: int):
    cat_df = df[df.category_id == category_id].sort_values("month").reset_index(drop=True)
    if len(cat_df) < 4:
        return None  # not enough history to fit + evaluate

    cat_df["t"] = range(len(cat_df))
    train, test = cat_df.iloc[:-1], cat_df.iloc[-1:]

    model = LinearRegression()
    model.fit(train[["t"]], train["total_spent"])

    pred = model.predict(test[["t"]])
    actual = test["total_spent"].values
    mape = mean_absolute_percentage_error(actual, pred) * 100

    next_month_pred = model.predict([[len(cat_df)]])[0]
    return {"category_id": category_id, "next_month_prediction": round(next_month_pred, 2),
            "holdout_mape_pct": round(mape, 2)}


if __name__ == "__main__":
    df = load_summary()
    for cat_id in df.category_id.unique():
        result = forecast_category(df, cat_id)
        if result:
            print(result)
