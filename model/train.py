import os
import joblib
import numpy as np
import pandas as pd
import mlflow
import mlflow.sklearn
from sklearn.datasets import make_classification
from sklearn.ensemble import RandomForestClassifier
from sklearn.model_selection import train_test_split
from sklearn.metrics import accuracy_score, precision_score, recall_score, f1_score

# Ensure model directory exists
os.makedirs("model", exist_ok=True)

def generate_synthetic_fraud_data(n_samples=5000):
    """Generates a realistic imbalanced financial transaction dataset."""
    X, y = make_classification(
        n_samples=n_samples,
        n_features=6,
        n_informative=4,
        n_redundant=1,
        weights=[0.95, 0.05],  # 5% fraud rate
        random_state=42
    )
    columns = [
        "amount",
        "transaction_hour",
        "merchant_risk_score",
        "distance_from_home",
        "num_transactions_24h",
        "is_international"
    ]
    df = pd.DataFrame(X, columns=columns)
    # Scale to realistic transaction ranges
    df["amount"] = np.abs(df["amount"] * 150 + 50).round(2)
    df["transaction_hour"] = (np.abs(df["transaction_hour"] * 5) % 24).astype(int)
    df["merchant_risk_score"] = np.clip(np.abs(df["merchant_risk_score"] * 25), 0, 100).round(2)
    df["distance_from_home"] = np.abs(df["distance_from_home"] * 20).round(2)
    df["num_transactions_24h"] = np.clip(np.abs(df["num_transactions_24h"] * 3).astype(int), 1, 50)
    df["is_international"] = (df["is_international"] > 0.5).astype(int)
    return df, y

def train():
    # Set MLflow experiment
    mlflow.set_experiment("fraud-detection-rf")

    df, y = generate_synthetic_fraud_data()
    X_train, X_test, y_train, y_test = train_test_split(
        df, y, test_size=0.2, random_state=42, stratify=y
    )

    n_estimators = 100
    max_depth = 10

    with mlflow.start_run(run_name="random_forest_v1"):
        model = RandomForestClassifier(
            n_estimators=n_estimators,
            max_depth=max_depth,
            class_weight="balanced",
            random_state=42
        )
        model.fit(X_train, y_train)

        preds = model.predict(X_test)
        acc = accuracy_score(y_test, preds)
        prec = precision_score(y_test, preds, zero_division=0)
        rec = recall_score(y_test, preds, zero_division=0)
        f1 = f1_score(y_test, preds, zero_division=0)

        # Log parameters & metrics to MLflow
        mlflow.log_param("n_estimators", n_estimators)
        mlflow.log_param("max_depth", max_depth)
        mlflow.log_param("class_weight", "balanced")
        mlflow.log_metric("accuracy", acc)
        mlflow.log_metric("precision", prec)
        mlflow.log_metric("recall", rec)
        mlflow.log_metric("f1_score", f1)

        # Log model to MLflow and register a new version in the Model Registry
        mlflow.sklearn.log_model(
            model,
            name="model",
            skops_trusted_types=["sklearn.tree._tree.Tree"],
            registered_model_name="fraud-detection-rf",
        )

        # Save local copy for FastAPI serving
        model_path = "model/fraud_model.pkl"
        joblib.dump(model, model_path)

        print(f"Training complete!")
        print(f"Accuracy: {acc:.4f} | Precision: {prec:.4f} | Recall: {rec:.4f} | F1: {f1:.4f}")
        print(f"Model saved to {model_path}")

if __name__ == "__main__":
    train()
