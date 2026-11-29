# Stage 1: Build wheel/dependencies
FROM python:3.15-slim AS builder

WORKDIR /build
COPY requirements.txt .
COPY src ./src

RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

# Stage 2: Minimal non-root runtime
FROM python:3.15-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/install/bin:$PATH" \
    PYTHONPATH="/install/lib/python3.15/site-packages"

RUN groupadd --gid 1000 appgroup && \
    useradd --uid 1000 --gid appgroup --shell /bin/false --create-home appuser

WORKDIR /app
COPY --from=builder /install /install
COPY src ./src

USER 1000:1000
EXPOSE 5000

CMD ["gunicorn", "--chdir", "/app/src", "--bind", "0.0.0.0:5000", "--workers", "2", "--threads", "2", "app:create_app()"]
