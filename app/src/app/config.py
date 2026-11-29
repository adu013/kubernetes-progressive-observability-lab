import os


class Config:
    APP_ENV: str = os.getenv("APP_ENV", "development")
    APP_VERSION: str = os.getenv("APP_VERSION", "0.1.0")
    SQLALCHEMY_DATABASE_URI: str = os.getenv(
        "DATABASE_URL",
        "postgresql+pstcopg://postgres:postgres@postgres-service:5432/proberdb",
    )
    SQLALCHEMY_TRACK_MODIFICATIONS: bool = False
