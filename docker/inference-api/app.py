from fastapi import FastAPI
from pydantic import BaseModel
import numpy as np
import socket
import os

app = FastAPI(title="ML Inference API", version="1.0.0")

class PredictionRequest(BaseModel):
    features: list[float]

@app.get("/health")
def health():
    return {
        "status": "healthy",
        "hostname": socket.gethostname(),
        "gpu_enabled": os.getenv("GPU_ENABLED", "false")
    }

@app.post("/predict")
def predict(req: PredictionRequest):
    arr = np.array(req.features, dtype=float)
    score = float(arr.mean()) if arr.size else 0.0
    return {"prediction": score, "model": "demo-mean-model"}
