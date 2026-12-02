#!/usr/bin/env bash
set -euo pipefail

CLUSTER_NAME="obs-lab-cluster"
IMAGE_NAME="flask-app:v1"
MONITORING_NS="monitoring"

# Colored output helpers (shellcheck-safe)
step() {
  printf "\n\033[1;34m==> %s\033[0m\n" "$1"
}

info() {
  printf "\033[0;36m  [INFO] %s\033[0m\n" "$1"
}

success() {
  printf "\033[1;32m  [OK]   %s\033[0m\n" "$1"
}

step "Checking prerequisites"
for cmd in docker kind kubectl helm; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    printf "\033[1;31m[ERROR] '%s' is not installed or not in PATH.\033[0m\n" "$cmd" >&2
    exit 1
  fi
done
success "All required CLI tools found"

step "Initializing kind cluster: ${CLUSTER_NAME}"
if kind get clusters | grep -qx "${CLUSTER_NAME}"; then
  info "Cluster '${CLUSTER_NAME}' already exists; skipping creation"
else
  kind create cluster --config kind-config.yaml
  success "Cluster '${CLUSTER_NAME}' created"
fi

step "Installing NGINX Ingress COntroller for kind"
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml
kubectl wait --namespace ingress-nginx \
  --for=condition=ready pod \
  --selector=app.kubernetes.io/component=controller \
  --timeout=180s
success "NGINX Ingress Controller is ready"

step "Building Docker image: ${IMAGE_NAME}"
docker build -t "${IMAGE_NAME}" ./app
success "Build ${IMAGE_NAME}"

step "Loading image into kind cluster"
kind load docker-image "${IMAGE_NAME}" --name "${CLUSTER_NAME}"
success "Loaded ${IMAGE_NAME} into ${CLUSTER_NAME}"

step "Deploying PostgreSQL StatefulSet and Headless Service"
kubectl apply -f k8s/postgres.yaml
kubectl rollout status sts/postgres-sts --timeout=120s
success "PostgreSQL (postgres-sts) is ready"

step "Deploying Flask API Deployment and NodePort Service"
kubectl apply -f k8s/flask.yaml
kubectl rollout restart deployment/flask-deployment
kubectl rollout status deployment/flask-deployment --timeout=120s
success "Flask API (flask-deployment) is ready"

step "Installing RAM-tuned kube-prometheus-stack via helm"
helm repo add --force-update prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null
helm repo update >/dev/null
helm upgrade --install kube-prometheus-stack prometheus-community/kube-prometheus-stack \
  --namespace "${MONITORING_NS}" \
  --create-namespace \
  -f monitoring/values.yaml \
  --wait \
  --timeout 5m
success "kube-prometheus-stack is ready in namespace '${MONITORING_NS}'"

step "Applying ServiceMonitor and Grafana dashboard ConfigMap"
kubectl apply -f monitoring/servicemonitor.yaml
kubectl apply -f monitoring/grafana-dashboard.yaml
kubectl apply -f monitoring/prometheus-rules.yaml
success "ServiceMonitor and Grafana dashboard provisioned"

step "Applying Ingress routing rules"
kubectl apply -f k8s/ingress.yaml
kubectl apply -f monitoring/ingress.yaml
success "Ingress routes active (/ -> Flask, grafana, /prometheus -> Prometheus)"

step "Cluster status"
kubectl get statefulset,deployment,pods,svc,pvc
kubectl get pods -n "${MONITORING_NS}"

printf "\n\033[1;32mLab is live!\033[0m\n"
info "Flask API:     http://localhost               (and http://localhost:8080)"
info "Prometheus:    http://localhost/grafana       (user:admin / password:admin)"
info "Grafana:       http://localhost/prometheus"
