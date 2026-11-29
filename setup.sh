#!/usr/bin/env bash
set -euo pipefail

CLUSTER_NAME="obs-lab-cluster"
IMAGE_NAME="flask-app:v1"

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

step "Checking prerequisities"
for cmd in docker kind kubectl; do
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

step "Deploying Flask API DEployment and NodePort Service"
kubectl apply -f k8s/flask.yaml
kubectl rollout status deployment/flask-deployment --timeout=120s
success "Flask API (flask-deployment) is ready"

step "Cluster status"
kubectl get statefulset,deployment,pods,svc,pvc
success "Lab is live at http://localhost:8080"
