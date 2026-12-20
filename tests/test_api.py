from fastapi.testclient import TestClient
from app.main import app

def test_health():
    with TestClient(app) as client:
        response = client.get("/health")
        assert response.status_code == 200
        assert response.json()["status"] == "healthy"
        assert response.json()["model_loaded"] is True

def test_predict():
    payload = {
        "amount": 500.0,
        "transaction_hour": 3,
        "merchant_risk_score": 85.0,
        "distance_from_home": 120.5,
        "num_transactions_24h": 12,
        "is_international": 1
    }
    with TestClient(app) as client:
        response = client.post("/predict", json=payload)
        assert response.status_code == 200
        data = response.json()
        assert data["label"] in ["Fraudulent", "Legitimate"]
        assert 0.0 <= data["fraud_probability"] <= 1.0

def test_metrics():
    with TestClient(app) as client:
        response = client.get("/metrics")
        assert response.status_code == 200
        assert "fraud_api_requests_total" in response.text
