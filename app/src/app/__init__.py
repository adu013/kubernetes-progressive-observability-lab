from flask import Flask
from sqlalchemy.exc import OperationalError

from app.config import Config
from app.models import db
from app.routes import bp

def create_app(config_object: type[Config] = Config) -> Flask:
    app = Flask(__name__)
    app.config.from_object(config_object)

    db.init_app(app)
    app.register_blueprint(bp)

    # Auto-create tables on startup if DB is reachable
    # (replaced by jobs/hooks later)
    with app.app_context():
        try:
            db.create_all()
        except OperationalError:
            pass

    return app
