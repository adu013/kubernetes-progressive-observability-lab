# Stage 1: Build wheel/dependencies
FROM python:3.15-slim AS builder

WORKDIR /build
COPY requirements.txt .

RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

# Stage 2: Minimal non-root runtime
FROM python:3.15-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/install/bin:$PATH" \
    PYTHONPATH="/install/lib/python3.15/site-packages:/app/src" \
    PROMETHEUS_MULTIPROC_DIR="/tmp/prometheus_multiproc"

RUN groupadd --gid 1000 appgroup && \
    useradd --uid 1000 --gid appgroup --shell /bin/false --create-home appuser && \
    mkdir -p /tmp/prometheus_multiproc && \
    chown -R 1000:1000 /tmp/prometheus_multiproc

WORKDIR /app
COPY --from=builder /install /install
COPY src ./src
COPY entrypoint.sh ./entrypoint.sh
RUN chmod +x /app/entrypoint.sh

USER 1000:1000
EXPOSE 5000

CMD ["/app/entrypoint.sh"]
