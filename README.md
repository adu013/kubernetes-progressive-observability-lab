# Kubernetes Progressive Observability Lab

A hands-on Kubernetes DevOps lab deploying an instrumented **Python + Flask** and **PostgreSQL** stack on a lightweight multi-node **kind** cluster—evolving progressively across raw manifests, **Kustomize** overlays, **Helm** charts, and **Prometheus + Grafana** observability.

## Progressive Branch Roadmap

## Progressive Branch Roadmap

1. **`00-feat/ci-validation`** — GitHub Actions CI linting (`yamllint`, `kubeconform -strict k8s/`, `shellcheck`)
2. **`01-feat/kube-basics`** — Instrumented Flask + PostgreSQL app (`/metrics` + scrape annotations), non-root multi-stage Dockerfile, `postgres-sts` StatefulSet, `flask-deployment`, and `setup.sh` / `teardown.sh`
3. **`02-feat/kube-prometheus-stack`** — RAM-tuned `kube-prometheus-stack` deployment via Helm and `ServiceMonitor` auto-scraping `/metrics`
4. **`03-feat/grafana-dashboards-as-code`** — Provisioned ConfigMap Grafana dashboards (`grafana_dashboard: "1"`) for HTTP RED signals and PostgreSQL query latency
5. **`04-feat/prometheus-alert-rules`** — Custom `PrometheusRule` alerts (`HighSimulatedErrorRate`, `SlowPostgresQueries`, `DatabaseDown`) verified live via `/api/simulate`
6. **`05-chore/ingress-and-runbook`** — Layer 7 NGINX Ingress routing (`/` and `/grafana`), automated `setup.sh` addon integration, and complete observability runbook

## Current Architecture (`04-feat/prometheus-alert-rules`)

```text
Host Machine (http://localhost:8080)
       │
       ▼  (HostPort 8080 -> NodePort 30080 via kind extraPortMappings)
flask-service (NodePort: 5000 -> 30080, port name: http)
       │                                      ▲
       ▼                                      │ scrapes /metrics (15s)
flask-deployment (2 replicas, non-root)    ServiceMonitor (flask-api-monitor)
       │                                      │
       ▼                                      ▼
postgres-service (Headless)         kube-prometheus-stack (namespace: monitoring)
       │                            ├── Prometheus (retention: 2d, PrometheusRule alerts)
       ▼                            ├── Grafana (admin/admin, ConfigMap dashboard sidecar)
postgres-sts (StatefulSet)          └── Alertmanager + kube-state-metrics
       │
       ▼
postgres-data-postgres-sts-0 (PVC, 512Mi)
```

## Project Structure

```text
.
├── .github/
│   └── workflows/
│       └── lint.yaml             # CI checks for YAML, Kubernetes/CRD schemas, and Bash scripts
├── app/
│   ├── src/
│   │   └── app/
│   │       ├── __init__.py       # Flask application factory & Prometheus metrics setup
│   │       ├── config.py         # Environment configuration
│   │       ├── models.py         # SQLAlchemy 2.0 Task model
│   │       └── routes.py         # Health, readiness, tasks CRUD, and load simulator routes
│   ├── tests/
│   │   └── test_app.py           # Pytest unit tests
│   ├── Dockerfile                # Multi-stage, non-root Python 3.12-slim build
│   ├── entrypoint.sh             # Gunicorn multiprocess Prometheus cleanup & startup wrapper
│   └── requirements.txt          # Pinned runtime dependencies
├── k8s/
│   ├── flask.yaml                # Flask Deployment (2 replicas) and NodePort Service
│   └── postgres.yaml             # Headless Service, postgres-sts StatefulSet, and PVC template
├── monitoring/
│   ├── grafana-dashboard.yaml    # Provisioned Grafana dashboard ConfigMap (RED & DB latency)
│   ├── prometheus-rules.yaml     # PrometheusRule alerts (5xx error rate, P95 latency, DB down)
│   ├── servicemonitor.yaml       # Prometheus Operator ServiceMonitor scraping /metrics
│   └── values.yaml               # RAM-tuned Helm values for kube-prometheus-stack
├── kind-config.yaml              # 2-node kind cluster config (control-plane + worker)
├── setup.sh                      # One-command cluster, app, and monitoring bootstrap script
├── teardown.sh                   # One-command cluster and local image cleanup script
├── LICENSE                       # MIT License
└── README.md
```

## Quick Start: Automated Bootstrap
```bash
chmod +x setup.sh teardown.sh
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
4. **Install the RAM-tuned `kube-prometheus-stack` via Helm:**
   ```bash
   helm repo add --force-update prometheus-community https://prometheus-community.github.io/helm-charts
   helm repo update
   helm upgrade --install kube-prometheus-stack prometheus-community/kube-prometheus-stack \
     --namespace monitoring \
     --create-namespace \
     -f monitoring/values.yaml \
     --wait
   ```
5. **Apply the `ServiceMonitor` and Grafana Dashboard `ConfigMap`:**
   ```bash
   kubectl apply -f monitoring/servicemonitor.yaml
   kubectl apply -f monitoring/grafana-dashboard.yaml
   kubectl apply -f monitoring/prometheus-rules.yaml
   ```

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

## Cleanup

```bash
./teardown.sh
```

## Observability Stack (Prometheus & Grafana)

1. **Access Prometheus UI (`http://localhost:9090`):**
   ```bash
   kubectl port-forward -n monitoring svc/kube-prometheus-stack-prometheus 9090:9090
   ```
   * Open **Status -> Targets** and verify `serviceMonitor/monitoring/flask-api-monitor/0` is **`UP`**.
2. **Access Grafana UI (`http://localhost:3000`):**
   ```bash
   kubectl port-forward -n monitoring svc/kube-prometheus-stack-grafana 3000:80
   ```
   * Login with **`admin`** / **`admin`**, open **Dashboards**, and select **`Flask API & PostgreSQL Observability`** (auto-provisioned via `grafana_dashboard: "1"` ConfigMap).
   * **Provisioned Golden-Signal Panels:**
     * **PostgreSQL Connectivity:** `max(app_database_up)` (`1` = `CONNECTED`, `0` = `DOWN`)
     * **Active Simulated Requests:** `sum(app_inflight_simulate_requests)`
     * **HTTP 5xx Error Rate (%):** `100 * (sum(rate(flask_http_request_total{status=~"5.."}[1m])) / sum(rate(flask_http_request_total[1m]))) or vector(0)`
     * **HTTP Request Rate (RPS):** `sum by (endpoint, status) (rate(flask_http_request_total[1m]))`
     * **HTTP P95 Latency:** `histogram_quantile(0.95, sum by (le, endpoint) (rate(flask_http_request_duration_seconds_bucket[1m])))`
     * **PostgreSQL Query P95 Latency:** `histogram_quantile(0.95, sum by (le, operation) (rate(app_db_query_seconds_bucket[1m])))`

## Alerting Rules & Chaos Verification (`PrometheusRule`)

Custom SRE alerts are provisioned declaratively via `monitoring/prometheus-rules.yaml` (`release: kube-prometheus-stack`):
* **`FlaskHighErrorRate` (`critical`):** Fires when HTTP 5xx error ratio exceeds `10%` for `30s`.
* **`FlaskHighLatencyP95` (`warning`):** Fires when HTTP P95 response latency exceeds `500ms` for `30s`.
* **`PostgresDatabaseDown` (`critical`):** Fires when `max(app_database_up) == 0` for `30s`.

**Trigger Live Alert Firing (`INACTIVE` -> `PENDING` -> `FIRING`):**
```bash
for i in \$(seq 1 45); do
  curl -s "http://localhost:8080/api/simulate?delay_ms=800&error_rate=0.8" > /dev/null
  sleep 1
done
