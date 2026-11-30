#!/usr/bin/env bash
set -euo pipefail

if [ -n "${PROMETHEUS_MULTIPROC_DIR:-}" ]; then
  rm -rf "${PROMETHEUS_MULTIPROC_DIR:?}"/*
  mkdir -p "${PROMETHEUS_MULTIPROC_DIR}"
fi

exec gunicorn \
  --chdir /app/src \
  --bind 0.0.0.0:5000 \
  --workers 2 \
  --threads 2 \
  "app:create_app()"
