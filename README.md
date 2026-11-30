# Kubernetes Progressive Observability Lab

A hands-on Kubernetes DevOps lab deploying an instrumented **Python + Flask** and **PostgreSQL** stack on a lightweight multi-node **kind** cluster—evolving progressively across raw manifests, **Kustomize** overlays, **Helm** charts, and **Prometheus + Grafana** observability.

## Progressive Branch Roadmap

1. **`00-feat/ci-validation`** — GitHub Actions CI linting (`yamllint`, `kubeconform -strict k8s/`, `shellcheck`)
2. **`01-feat/kube-basics`** — Instrumented Flask + PostgreSQL app (`/metrics` + scrape annotations), non-root multi-stage Dockerfile, `postgres-sts` StatefulSet, `flask-deployment`, and `setup.sh` / `teardown.sh`
3. **`02-feat/kustomize-overlays`** — Declarative `kustomize/base` and `overlays/{dev,prod}` with `configMapGenerator` rollout hashes, namespace isolation, and resource patches
4. **`03-feat/helm-chart-packaging`** — Parameterized `helm/flask-app` chart with `values-dev.yaml`, `values-prod.yaml`, `_helpers.tpl`, and conditional `ServiceMonitor` / Ingress templates
5. **`04-feat/kube-prometheus-stack`** — RAM-tuned `kube-prometheus-stack` deployment via Helm and `ServiceMonitor` auto-scraping `/metrics`
6. **`05-feat/grafana-dashboards-alerts`** — Provisioned ConfigMap Grafana dashboards (HTTP RED signals + PostgreSQL latency) and custom `PrometheusRule` alerts tested via `/api/simulate`
7. **`06-feat/ingress-gateway`** — Layer 7 NGINX Ingress routing `/` to Flask API and `/grafana` to Grafana
8. **`07-chore/multi-mode-automation`** — Multi-mode `setup.sh --mode [raw|kustomize|helm]` and complete troubleshooting runbook

## Current Architecture (`01-feat/kube-basics`)

```text
Host Machine (http://localhost:8080)
       │
       ▼  (HostPort 8080 -> NodePort 30080 via kind extraPortMappings)
flask-service (NodePort: 5000 -> 30080)
       │
       ▼
flask-deployment (2 replicas, non-root UID 1000)
       │
       ▼
postgres-service (Headless, clusterIP: None)
       │
       ▼
postgres-sts (StatefulSet, postgres:16-alpine, shared_buffers=64MB)
       │
       ▼
postgres-data-postgres-sts-0 (PersistentVolumeClaim, 512Mi)
```

## Project Structure
```text
.
├── .github/
│   └── workflows/
│       └── lint.yaml        # CI checks for YAML, Kubernetes schemas, and Bash scripts
├── app/
│   ├── src/
│   │   └── app/
│   │       ├── __init__.py  # Flask application factory
│   │       ├── config.py    # Environment configuration
│   │       ├── models.py    # SQLAlchemy 2.0 Task model
│   │       └── routes.py    # Health, readiness, tasks CRUD, and load simulator routes
│   ├── tests/
│   │   └── test_app.py      # Pytest unit tests
│   ├── Dockerfile           # Multi-stage, non-root Python 3.12-slim build
│   └── requirements.txt     # Pinned runtime dependencies
├── k8s/
│   ├── flask.yaml           # Flask Deployment (2 replicas) and NodePort Service
│   └── postgres.yaml        # Headless Service, postgres-sts StatefulSet, and PVC template
├── kind-config.yaml         # 2-node kind cluster config (control-plane + worker)
├── setup.sh                 # One-command cluster bootstrap and deployment script
├── teardown.sh              # One-command cluster and local image cleanup script
├── LICENSE                  # MIT License
└── README.md
```

## Quick Start: Automated Bootstrap
```bash
chmod +x setup.sh teardown.sh
```

```bash
./setup.sh
```

## Quick Start: Manual Step-by-Step
1. **Create the 2-node `kind` cluster:**
   ```bash
   kind create cluster --config kind-config.yaml
   ```
2. **Build and load the Docker image:**
   ```bash
   docker build -t flask-app:v1 ./app
   kind load docker-image flask-app:v1 --name obs-lab-cluster
   ```
3. **Deploy PostgreSQL and Flask:**
   ```bash
   kubectl apply -f k8s/postgres.yaml
   kubectl apply -f k8s/flask.yaml
   kubectl rollout status statefulset/postgres-sts
   kubectl rollout status deployment/flask-deployment
   ```

---

## Verification & API Endpoints

* **Liveness & Database Readiness:**
  ```bash
  curl -s http://localhost:8080/health
  curl -s http://localhost:8080/ready
  ```
* **Task Persistence (`postgres-sts`):**
  ```bash
  curl -s -X POST http://localhost:8080/api/tasks \
    -H "Content-Type: application/json" \
    -d '{"title": "Verify postgres-sts persistence"}'
  curl -s http://localhost:8080/api/tasks
  ```
* **Controllable Latency & Error Simulator:**
  ```bash
  curl -s "http://localhost:8080/api/simulate?delay_ms=100&error_rate=0.2"
  ```

---

## Cleanup

```bash
./teardown.sh
```
