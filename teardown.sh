#!/usr/bin/env bash
set -euo pipefail

CLUSTER_NAME="obs-lab-cluster"
IMAGE_NAME="flask-app:v1"

step() {
  printf "\n\033[1;34m==> %s\033[0m\n" "$1"
}

info() {
  printf "\033[0;36m  [INFO] %s\033[0m\n" "$1"
}

success() {
  printf "\033[1;32m  [OK]   %s\033[0m\n" "$1"
}

step "Deleting kind cluster: ${CLUSTER_NAME}"
if kind get clusters | grep -qx "${CLUSTER_NAME}"; then
  kind delete cluster --name "${CLUSTER_NAME}"
  success "Deleted cluster '${CLUSTER_NAME}'"
else
  info "Cluster '${CLUSTER_NAME}' does not exist; skipping"
fi

step "Removing local lab image: ${IMAGE_NAME}"
if docker image inspect "${IMAGE_NAME}" >/dev/null 2>&1; then
  docker rmi "${IMAGE_NAME}"
  success "Removed local iamge ${IMAGE_NAME}"
else
  info "Local image ${IMAGE_NAME} not found; skipping"
fi

success "Teardown complete"
