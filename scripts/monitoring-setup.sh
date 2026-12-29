#!/usr/bin/env bash
# kube-prometheus-stack + our ServiceMonitor/Rules + Grafana dashboard ConfigMaps.
set -euo pipefail
cd "$(dirname "$0")/.."
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null
helm repo update >/dev/null
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
  -n monitoring --create-namespace -f observability/prometheus/values.yaml
kubectl rollout status -n monitoring deploy/monitoring-grafana --timeout=300s
kubectl rollout status -n monitoring statefulset/prometheus-monitoring-kube-prometheus-prometheus --timeout=300s

kubectl apply -f observability/prometheus/service-monitor-app.yaml
kubectl apply -f observability/prometheus/alert-rules.yaml

kubectl -n monitoring create configmap lab-grafana-dashboards \
  --from-file=observability/grafana/dashboards --dry-run=client -o yaml | \
  kubectl label --local -f - grafana_dashboard=1 --dry-run=client -o yaml | kubectl apply -f -

ECHO='  Grafana:   kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80 (admin/admin)
  Prom:      kubectl -n monitoring port-forward svc/monitoring-kube-prometheus-prometheus 9090:9090
  Alertmgr:  kubectl -n monitoring port-forward svc/monitoring-kube-prometheus-alertmanager 9093:9093'
echo "$ECHO"
