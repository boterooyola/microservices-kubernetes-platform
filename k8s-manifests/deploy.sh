#!/bin/bash
# Deploys the whole platform to the current kubectl context.
# Secrets are read from the .env file in the repository root (or from the
# environment), so no credentials live in the manifests.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"

if [ -f "$ROOT_DIR/.env" ]; then
  set -a
  # shellcheck disable=SC1091
  source "$ROOT_DIR/.env"
  set +a
fi

: "${JWT_SECRET:?JWT_SECRET is not set. Copy .env.example to .env and fill it in.}"
: "${REDIS_PASSWORD:?REDIS_PASSWORD is not set. Copy .env.example to .env and fill it in.}"

echo "1. Creating ConfigMap..."
kubectl apply -f "$SCRIPT_DIR/configmaps/configmap.yaml"

echo "2. Creating Secret from environment..."
kubectl create secret generic app-secrets \
  --from-literal=jwt-secret="$JWT_SECRET" \
  --from-literal=redis-password="$REDIS_PASSWORD" \
  --dry-run=client -o yaml | kubectl apply -f -

echo "3. Creating Services..."
kubectl apply -f "$SCRIPT_DIR/services/services.yaml"

echo "4. Creating Deployments..."
kubectl apply -f "$SCRIPT_DIR/deployments/"

echo "5. Waiting for rollouts..."
for deployment in redis users-api auth-api todos-api log-processor frontend; do
  kubectl rollout status "deployment/$deployment" --timeout=300s
done

echo "6. Creating HPAs..."
kubectl apply -f "$SCRIPT_DIR/hpa/hpa.yaml"

echo
kubectl get pods -o wide
echo
kubectl get hpa

echo
echo "Deployment complete."
echo "  Frontend: http://<node-ip>:30080 (NodePort)"
echo "  Watch autoscaling: kubectl get hpa -w"
