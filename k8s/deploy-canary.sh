#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."

echo "1. Deploying VictoriaMetrics..."
helm upgrade --install vmsingle vm/victoria-metrics-single \
  -f k8s/victoria-metrics/guide-vmsingle-values.yaml
kubectl rollout status statefulset/vmsingle-victoria-metrics-single-server --timeout=120s

echo "2. Deploying PostgreSQL..."
kubectl apply -k k8s/postgres
kubectl rollout status statefulset/postgres --timeout=60s

echo "3. Deploying VictoriaLogs..."
kubectl apply -k k8s/victoria-logs
kubectl rollout status deployment/victoria-logs --timeout=60s

echo "4. Deploying log collector..."
kubectl apply -k k8s/log-collector
kubectl rollout status daemonset/vlagent --timeout=60s

echo "5. Deploying Grafana..."
kubectl apply -f k8s/grafana/pvc.yaml
kubectl apply -k k8s/grafana
kubectl rollout status deployment/grafana --timeout=60s

echo "6. Deploying alerting..."
kubectl apply -k k8s/alerting
kubectl rollout status deployment/alertmanager --timeout=60s
kubectl rollout status deployment/vmalert --timeout=60s

echo "7. Deploying backend configuration..."
kubectl apply -f k8s/backend/configmap.yaml
kubectl apply -f k8s/backend/secret.yaml

echo "8. Running database migrations..."
kubectl delete job migrate --ignore-not-found
kubectl apply -k k8s/migrate
kubectl wait --for=condition=complete job/migrate --timeout=60s

echo "9. Deploying backend..."
kubectl apply -k k8s/strategies/blue-green
kubectl rollout status deployment/backend-blue --timeout=60s
kubectl rollout status deployment/backend-green --timeout=60s

echo "10. Deploying frontend..."
kubectl apply -k k8s/frontend
kubectl rollout status deployment/frontend --timeout=60s

echo "11. Deploying prober..."
kubectl apply -k k8s/prober
kubectl rollout status deployment/prober --timeout=60s

echo "12. Deploying Envoy Gateway..."
helm upgrade --install eg oci://docker.io/envoyproxy/gateway-helm \
  --version v1.10.0 \
  -n envoy-gateway-system \
  --create-namespace
kubectl rollout status deployment/envoy-gateway \
  -n envoy-gateway-system --timeout=120s

echo "13. Deploying WordBook Gateway..."
kubectl apply -k k8s/gateway
kubectl wait --for=condition=Programmed \
  gateway/wordbook-gateway \
  -n default --timeout=120s

echo "14. Deploying Canary HTTPRoute..."
kubectl apply -f k8s/strategies/canary/http-route-90-10.yaml

echo "Successful deployment!"
