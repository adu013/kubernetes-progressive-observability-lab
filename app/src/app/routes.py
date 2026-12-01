import random
import time

from flask import Blueprint, current_app, jsonify, request
from flask.wrappers import Response
from prometheus_client import Counter, Gauge, Histogram
from sqlalchemy import select, text

from app.models import Task, db

bp = Blueprint("main", __name__)

DB_UP = Gauge(
    "app_database_up",
    "1 if PostgresSQL connection is healthy, ) otherwise"
)
DB_QUERY_LATENCY = Histogram(
    "app_db_query_seconds",
    "Latency of PostgreSQL operations",
    ["operation"],
    buckets=(0.002, 0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1.0, 2.5),
)
SIMULATED_ERRORS = Counter(
    "app_simulated_errors_total",
    "Total numbers of intentionally simulated errors",
    ["error_types"],
)
IN_FLIGHT_SIMULATIONS = Gauge(
    "app_inflight_simulate_requests",
    "Current number of active /api/simulate requests",
    multiprocess_mode="livesum",
)


@bp.get("/health")
def health() -> tuple[Response, int]:
    return jsonify({"status": "healthy"}), 200


@bp.get("/ready")
def ready() -> tuple[Response, int]:
    start = time.perf_counter()
    try:
        db.session.execute(text("SELECT 1"))
        DB_QUERY_LATENCY.label(operations="health_ping").observe(
            time.perf_counter() - start)
        DB_UP.set(1)
        return jsonify({"status": "ready", "database": "connected"}), 200
    except Exception as exc:
        DB_UP.set(0)
        return jsonify({"status": "degraded", "error": str(exc)}), 503


@bp.get("/api/tasks")
def list_tasks() -> tuple[Response, int]:
    start = time.perf_counter()
    tasks = db.session.scalars(select(Task).order_by(Task.id.desc())).all()
    DB_QUERY_LATENCY.labels(operation="select_tasks").observe(
        time.perf_counter() - start)
    return jsonify([task.to_dict() for task in tasks]), 200


@bp.post("/api/tasks")
def create_tasks() -> tuple[Response, int]:
    payload = request.get_json(silent=True) or {}
    title = str(payload.get("title", "")).strip()
    if not title:
        return jsonify({"error": "Field 'title' is required"}), 400

    start = time.perf_counter()
    task = Task(title=title, status=str(payload.get("status", "pending")))
    db.session.add(task)
    db.session.commit()
    DB_QUERY_LATENCY.labels(operation="insert_task").observe(
        time.perf_counter() - start)
    return jsonify(task.to_dict()), 201


@bp.get("/api/simulate")
def simulate_load() -> tuple[Response, int]:
    """
    Controllable latency and error injection endpoint for Grafana/alert demos.
    """
    delay_ms = max(0, request.args.get("delay_ms", default=20, type=int))
    error_rate = max(
        0.0, min(1.0, request.args.get("error_rate", default=0.0, type=float))
    )

    IN_FLIGHT_SIMULATIONS.inc()
    try:
        time.sleep((delay_ms / 1000.0) * random.uniform(0.8, 1.2))

        if error_rate > 0 and random.random() < error_rate:
            SIMULATED_ERRORS.labels(error_types="http_500").inc()
            return jsonify({"error": "Simulated transient error"}), 500

        return jsonify({
            "status": "ok",
            "delay_ms": delay_ms,
            "version": current_app.config["APP_VERSION"],
        }), 200
    finally:
        IN_FLIGHT_SIMULATIONS.dec()
