# Kubernetes Progressive Observability Lab

A progressive, production-inspired Kubernetes observability lab built on a multi-node `kind` cluster. This repository evolves a containerized Flask + PostgreSQL application through CI schema enforcement, multiprocess Prometheus instrumentation, RAM-tuned `kube-prometheus-stack` deployment, Grafana dashboards-as-code, live-tested `PrometheusRule` alerts, and Layer 7 NGINX Ingress routing.

## Final Architecture (`05-chore/ingress-and-runbook`)

```text
Host Machine (http://localhost)
       │
       ▼  (HostPort 80 -> ContainerPort 80 via kind extraPortMappings)
NGINX Ingress Controller (ingress-nginx)
       ├── Path: /            ──► flask-service (ClusterIP/NodePort :5000)
       │                                │
       │                                ▼
       │                          flask-deployment (2 replicas, non-root)
       │                                │
       │                                ▼
       │                          postgres-service (Headless) ──► postgres-sts (StatefulSet, 512Mi PVC)
       │
       ├── Path: /grafana     ──► kube-prometheus-stack-grafana (:80, ConfigMap dashboard sidecar)
       │
       └── Path: /prometheus  ──► kube-prometheus-stack-prometheus (:9090)
                                        ▲
                                        │ scrapes /metrics (15s) & evaluates PrometheusRules
                                  ServiceMonitor (flask-api-monitor) & PrometheusRule (flask-api-alerts)
```

## Progressive Branch Roadmap

1. **`00-feat/ci-validation`** — GitHub Actions CI linting (`yamllint`, `kubeconform -strict`, `shellcheck`)
2. **`01-feat/kube-basics`** — Instrumented Flask + PostgreSQL app (`/metrics` + scrape annotations), non-root multi-stage Dockerfile, `postgres-sts` StatefulSet, `flask-deployment`, and `setup.sh` / `teardown.sh`
3. **`02-feat/kube-prometheus-stack`** — RAM-tuned `kube-prometheus-stack` deployment via Helm and `ServiceMonitor` auto-scraping `/metrics`
4. **`03-feat/grafana-dashboards-as-code`** — Provisioned ConfigMap Grafana dashboards (`grafana_dashboard: "1"`) for HTTP RED signals and PostgreSQL query latency
5. **`04-feat/prometheus-alert-rules`** — Custom `PrometheusRule` alerts (`FlaskHighErrorRate`, `FlaskHighLatencyP95`, `PostgresDatabaseDown`) verified live via `/api/simulate`
6. **`05-chore/ingress-and-runbook`** — Layer 7 NGINX Ingress routing (`/`, `/grafana`, `/prometheus`), automated bootstrap integration, and SRE incident runbook

## Project Structure

```text
.
├── .github/
│   └── workflows/
│       └── lint.yaml             # CI checks for YAML, Kubernetes/CRD schemas, and Bash scripts
├── app/
│   ├── src/
│   │   └── app/
│   │       ├── __init__.py       # Flask application factory & multiprocess Prometheus setup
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
│   ├── ingress.yaml              # NGINX Ingress routing / to flask-service
│   └── postgres.yaml             # Headless Service, postgres-sts StatefulSet, and PVC template
├── monitoring/
│   ├── grafana-dashboard.yaml    # Provisioned Grafana dashboard ConfigMap (RED & DB latency)
│   ├── ingress.yaml              # NGINX Ingress routing /grafana and /prometheus
│   ├── prometheus-rules.yaml     # PrometheusRule alerts (5xx error rate, P95 latency, DB down)
│   ├── servicemonitor.yaml       # Prometheus Operator ServiceMonitor scraping /metrics
│   └── values.yaml               # RAM-tuned Helm values for kube-prometheus-stack
├── kind-config.yaml              # 2-node kind cluster config (control-plane + worker, ports 80 & 8080)
├── setup.sh                      # One-command cluster, app, Ingress, and monitoring bootstrap script
├── teardown.sh                   # One-command cluster and local image cleanup script
├── LICENSE                       # MIT License
└── README.md
```

## Prerequisites

Ensure the following CLI tools are installed locally:
* `docker`
* `kind`
* `kubectl`
* `helm`


## Quick Start: Automated Bootstrap
```bash
chmod +x setup.sh teardown.sh
./setup.sh
```

To tear down the entire cluster and remove the local Docker image:
```bash
./teardown.sh
```

## Quick Start: Manual Step-by-Step
1. **Create the 2-node `kind` cluster:**
   ```bash
   kind create cluster --config kind-config.yaml
   ```
2. **Install the NGINX Ingress Controller for `kind`:**
   ```bash
   kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml
   kubectl wait --namespace ingress-nginx \
     --for=condition=ready pod \
     --selector=app.kubernetes.io/component=controller \
     --timeout=180s
   ```
3. **Build and load the Docker image:**
   ```bash
   docker build -t flask-app:v1 ./app
   kind load docker-image flask-app:v1 --name obs-lab-cluster
   ```
4. **Deploy PostgreSQL and Flask:**
   ```bash
   kubectl apply -f k8s/postgres.yaml
   kubectl apply -f k8s/flask.yaml
   kubectl rollout status statefulset/postgres-sts
   kubectl rollout status deployment/flask-deployment
   ```
5. **Install the RAM-tuned `kube-prometheus-stack` via Helm:**
   ```bash
   helm repo add --force-update prometheus-community https://prometheus-community.github.io/helm-charts
   helm repo update
   helm upgrade --install kube-prometheus-stack prometheus-community/kube-prometheus-stack \
     --namespace monitoring \
     --create-namespace \
     -f monitoring/values.yaml \
     --wait
   ```
6. **Apply Monitoring CRDs, Grafana Dashboard, and Ingress Routes:**
   ```bash
   kubectl apply -f monitoring/servicemonitor.yaml
   kubectl apply -f monitoring/grafana-dashboard.yaml
   kubectl apply -f monitoring/prometheus-rules.yaml
   kubectl apply -f k8s/ingress.yaml
   kubectl apply -f monitoring/ingress.yaml
   ```

## Verification & Service Endpoints

* **Flask API Health & Readiness:**
  ```bash
  curl -s http://localhost/health
  curl -s http://localhost/ready
  ```
* **PostgreSQL Persistence CRUD:**
  ```bash
  curl -s -X POST http://localhost/api/tasks \
    -H "Content-Type: application/json" \
    -d '{"title": "Verify StatefulSet persistence"}'
  curl -s http://localhost/api/tasks
  ```
* **Prometheus Metrics Exposition:**
  ```bash
  curl -s http://localhost/metrics | grep -E "^(app_|flask_http_request)"
  ```
* **Grafana UI:** `http://localhost/grafana` (Username: `admin` / Password: `admin`)
  * Open **Dashboards -> `Flask API & PostgreSQL Observability`** (auto-provisioned via `grafana_dashboard: "1"` ConfigMap).
* **Prometheus UI:** `http://localhost/prometheus`
  * Open **Status -> Targets** to verify `serviceMonitor/monitoring/flask-api-monitor/0` is **`UP`**.

## Provisioned Grafana Panels & PromQL Queries

| Panel | PromQL Expression | Purpose |
| :--- | :--- | :--- |
| **PostgreSQL Connectivity** | `max(app_database_up)` | Displays `CONNECTED` (`1`) or `DOWN` (`0`) across Flask pods |
| **Active Simulated Requests** | `sum(app_inflight_simulate_requests)` | Tracks concurrent load inside `/api/simulate` |
| **HTTP 5xx Error Rate (%)** | `100 * (sum(rate(flask_http_request_total{status=~"5.."}[1m])) / sum(rate(flask_http_request_total[1m]))) or vector(0)` | Percentage of total HTTP traffic failing with server errors |
| **HTTP Request Rate (RPS)** | `sum by (endpoint, status) (rate(flask_http_request_total[1m]))` | Incoming traffic rate split by route and HTTP status code |
| **HTTP P95 Latency** | `histogram_quantile(0.95, sum by (le, endpoint) (rate(flask_http_request_duration_seconds_bucket[1m])))` | 95th-percentile API response time per endpoint |
| **PostgreSQL Query P95 Latency** | `histogram_quantile(0.95, sum by (le, operation) (rate(app_db_query_seconds_bucket[1m])))` | 95th-percentile SQL latency across `health_ping`, `select_tasks`, and `insert_task` |

## Alerting Rules & Chaos Verification (`PrometheusRule`)

Custom SRE alerts are defined in `monitoring/prometheus-rules.yaml`:
* **`FlaskHighErrorRate` (`critical`):** Fires when HTTP 5xx error ratio exceeds `10%` for `30s`.
* **`FlaskHighLatencyP95` (`warning`):** Fires when HTTP P95 response latency exceeds `500ms` for `30s`.
* **`PostgresDatabaseDown` (`critical`):** Fires when `max(app_database_up) == 0` for `30s`.

**Trigger Live Alert Firing (`INACTIVE` -> `PENDING` -> `FIRING`):**
```bash
for i in $(seq 1 45); do
  curl -s "http://localhost/api/simulate?delay_ms=800&error_rate=0.8" > /dev/null
  sleep 1
done
```
Open **`http://localhost/prometheus/alerts`** to watch the alerts transition to **`FIRING`** and automatically recover once traffic returns to normal.

## SRE Incident & Troubleshooting Runbook

### 1. Alert Response Playbooks

| Alert | Severity | Triage & Diagnosis Commands | Mitigation / Recovery |
| :--- | :--- | :--- | :--- |
| **`FlaskHighErrorRate`** | `critical` | `kubectl logs -l app=flask-api --tail=50`<br>`curl -s http://localhost/metrics \| grep flask_http_request_total` | Stop synthetic error traffic (`/api/simulate`) or roll back recent bad deployment (`kubectl rollout undo deployment/flask-deployment`). |
| **`FlaskHighLatencyP95`** | `warning` | `kubectl top pods`<br>`curl -s http://localhost/metrics \| grep app_db_query_seconds` | Check if latency is in SQL (`app_db_query_seconds`) or application workers; scale `flask-deployment` replicas if CPU-bound. |
| **`PostgresDatabaseDown`** | `critical` | `kubectl get sts,pods,pvc -l app=postgres`<br>`kubectl logs postgres-sts-0` | Verify `postgres-sts` has `1/1` Ready replicas and PVC is `Bound`; hit `http://localhost/ready` once recovered to reset `app_database_up` to `1`. |

### 2. Common Observability Debugging Commands
* **Check Prometheus Operator CRDs:**
  ```bash
  kubectl get servicemonitor,prometheusrule -n monitoring
  ```
* **Verify Ingress Routing:**
  ```bash
  kubectl get ingress -A
  ```
* **Inspect Gunicorn Multiprocess Shards:**
  ```bash
  kubectl exec -it deploy/flask-deployment -- ls -la /tmp/prometheus_multiproc
  ```
