import os
import time
import joblib
import numpy as np
from fastapi import FastAPI, HTTPException
from fastapi.responses import Response
from pydantic import BaseModel, Field
from prometheus_client import Counter, Histogram, generate_latest, CONTENT_TYPE_LATEST

app = FastAPI(
    title="Real-Time Fraud Detection API",
    description="MLOps Fraud Detection Service using Random Forest, FastAPI, and Prometheus",
    version="1.0.0"
)

# Load trained model
MODEL_PATH = os.getenv("MODEL_PATH", "model/fraud_model.pkl")
model = None

@app.on_event("startup")
def load_model():
    global model
    if os.path.exists(MODEL_PATH):
        model = joblib.load(MODEL_PATH)
    else:
        raise RuntimeError(f"Model file not found at {MODEL_PATH}")

# Prometheus Metrics
REQUEST_COUNT = Counter(
    "fraud_api_requests_total",
    "Total number of API requests",
    ["endpoint", "method"]
)
PREDICTION_COUNT = Counter(
    "fraud_predictions_total",
    "Total number of fraud predictions by result",
    ["result"]
)
PREDICTION_LATENCY = Histogram(
    "fraud_prediction_latency_seconds",
    "Time spent processing a prediction request"
)

class Transaction(BaseModel):
    amount: float = Field(..., ge=0, example=250.75)
    transaction_hour: int = Field(..., ge=0, le=23, example=14)
    merchant_risk_score: float = Field(..., ge=0, le=100, example=35.5)
    distance_from_home: float = Field(..., ge=0, example=12.4)
    num_transactions_24h: int = Field(..., ge=0, example=3)
    is_international: int = Field(..., ge=0, le=1, example=0)

@app.get("/")
def root():
    REQUEST_COUNT.labels(endpoint="/", method="GET").inc()
    return {"message": "Real-Time Fraud Detection API is running"}

@app.get("/health")
def health():
    REQUEST_COUNT.labels(endpoint="/health", method="GET").inc()
    return {"status": "healthy", "model_loaded": model is not None}

@app.get("/metrics")
def metrics():
    return Response(content=generate_latest(), media_type=CONTENT_TYPE_LATEST)

@app.post("/predict")
def predict(txn: Transaction):
    if model is None:
        raise HTTPException(status_code=503, detail="Model not loaded")

    start_time = time.time()
    REQUEST_COUNT.labels(endpoint="/predict", method="POST").inc()

    features = np.array([[
        txn.amount,
        txn.transaction_hour,
        txn.merchant_risk_score,
        txn.distance_from_home,
        txn.num_transactions_24h,
        txn.is_international
    ]])

    prediction = int(model.predict(features)[0])
    probability = float(model.predict_proba(features)[0][1])
    label = "Fraudulent" if prediction == 1 else "Legitimate"

    PREDICTION_COUNT.labels(result=label).inc()
    PREDICTION_LATENCY.observe(time.time() - start_time)

    return {
        "prediction": prediction,
        "label": label,
        "fraud_probability": round(probability, 4)
    }
