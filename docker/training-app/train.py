import os
import time
import random
import logging

import numpy as np
from sklearn.datasets import load_iris
from sklearn.model_selection import train_test_split
from sklearn.ensemble import RandomForestClassifier
from sklearn.metrics import accuracy_score, classification_report
import mlflow
import mlflow.sklearn

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
log = logging.getLogger(__name__)

MLFLOW_TRACKING_URI = os.getenv(
    "MLFLOW_TRACKING_URI",
    "http://mlflow-tracking.ml-platform.svc.cluster.local:5000"
)
EXPERIMENT_NAME = os.getenv("MLFLOW_EXPERIMENT_NAME", "iris-classifier")
N_ESTIMATORS = int(os.getenv("N_ESTIMATORS", "100"))
MAX_DEPTH = int(os.getenv("MAX_DEPTH", "5"))
RANDOM_STATE = int(os.getenv("RANDOM_STATE", "42"))


def load_data():
    iris = load_iris()
    X_train, X_test, y_train, y_test = train_test_split(
        iris.data, iris.target,
        test_size=0.2, random_state=RANDOM_STATE, stratify=iris.target,
    )
    return X_train, X_test, y_train, y_test, iris.feature_names, iris.target_names


def simulate_epochs(n=5):
    for epoch in range(1, n + 1):
        loss = 1.0 / epoch + random.uniform(0, 0.05)
        log.info(f"epoch={epoch} loss={loss:.4f}")
        mlflow.log_metric("train_loss", loss, step=epoch)
        time.sleep(1)


def main():
    mlflow.set_tracking_uri(MLFLOW_TRACKING_URI)
    mlflow.set_experiment(EXPERIMENT_NAME)

    log.info(f"MLflow tracking URI: {MLFLOW_TRACKING_URI}")

    X_train, X_test, y_train, y_test, feature_names, target_names = load_data()

    with mlflow.start_run() as run:
        log.info(f"Run ID: {run.info.run_id}")

        mlflow.log_params({
            "n_estimators": N_ESTIMATORS,
            "max_depth": MAX_DEPTH,
            "random_state": RANDOM_STATE,
            "train_size": len(X_train),
            "test_size": len(X_test),
        })
        mlflow.set_tags({
            "model_type": "RandomForestClassifier",
            "dataset": "iris",
            "k8s_pod": os.getenv("HOSTNAME", "local"),
            "k8s_namespace": os.getenv("K8S_NAMESPACE", "local"),
        })

        simulate_epochs(n=5)

        model = RandomForestClassifier(
            n_estimators=N_ESTIMATORS,
            max_depth=MAX_DEPTH,
            random_state=RANDOM_STATE,
            n_jobs=-1,
        )
        model.fit(X_train, y_train)

        preds = model.predict(X_test)
        accuracy = accuracy_score(y_test, preds)
        report = classification_report(y_test, preds, target_names=target_names, output_dict=True)

        log.info(f"Test accuracy: {accuracy:.4f}")
        mlflow.log_metric("test_accuracy", accuracy)

        for cls_name, metrics in report.items():
            if isinstance(metrics, dict):
                for metric_name, value in metrics.items():
                    mlflow.log_metric(f"{cls_name}_{metric_name}", value)

        for fname, imp in zip(feature_names, model.feature_importances_):
            mlflow.log_metric(f"feature_importance_{fname.replace(' ', '_')}", imp)

        mlflow.sklearn.log_model(
            model,
            artifact_path="model",
            registered_model_name="iris-classifier",
            input_example=X_train[:3],
        )
        log.info("Model registered in MLflow Model Registry")

        # Quality gate — fail the K8s Job if accuracy is below threshold
        if accuracy < 0.85:
            raise ValueError(f"Accuracy {accuracy:.4f} below minimum threshold 0.85")

        log.info("Training complete")


if __name__ == "__main__":
    main()
