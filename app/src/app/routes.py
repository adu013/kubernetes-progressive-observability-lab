import random
import time

from flask import Blueprint, current_app, jsonify, request
from flask.wrappers import Response
from sqlalchemy import select, text

from app.models import Task, db

bp = Blueprint("main", __name__)


@bp.get("/health")
def health() -> tuple[Response, int]:
    return jsonify({"status": "healthy"}), 200


@bp.get("/ready")
def ready() -> tuple[Response, int]:
    try:
        db.session.execute(text("SELECT 1"))
        return jsonify({"status": "ready", "database": "connected"}), 200
    except Exception as exc:
        return jsonify({"status": "degraded", "error": str(exc)}), 503


@bp.get("/api/tasks")
def list_tasks() -> tuple[Response, int]:
    tasks = db.session.scalars(select(Task).order_by(Task.id.desc())).all()
    return jsonify([task.to_dict() for task in tasks]), 200


@bp.post("/api/tasks")
def create_tasks() -> tuple[Response, int]:
    payload = request.get_json(silent=True) or {}
    title = str(payload.get("title", "")).strip()
    if not title:
        return jsonify({"error": "Field 'title' is required"}), 400

    task = Task(title=title, status=str(payload.get("status", "pending")))
    db.session.add(task)
    db.session.commit()
    return jsonify(task.to_dict()), 201


@bp.get("/api/simulate")
def simulate_load() -> tuple[Response, int]:
    """
    Controllable latency and error injection endpoint
    for future Grafana/alert demos.
    """
    delay_ms = max(0, request.args.get("delay_ms", default=20, type=int))
    error_rate = max(
        0.0, min(1.0, request.args.get("error_rate", default=0.0, type=float))
    )

    time.sleep((delay_ms / 1000.0) * random.uniform(0.8, 1.2))

    if error_rate > 0 and random.random() < error_rate:
        return jsonify({"error": "Simulated transient error"}), 500

    return jsonify({
        "status": "ok",
        "delay_ms": delay_ms,
        "version": current_app.config("APP_VERSION"),
    }), 200
