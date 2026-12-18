# Fixly Monitoring and Logging

Implemented by Abdul Wahab Khan.

## Overview

This monitoring stack provides Kubernetes infrastructure metrics,
backend HTTP metrics, centralized application logs, dashboards,
and automated failure detection.

## Technology Stack

| Component | Helm Chart Version | Purpose |
|---|---|---|
| Prometheus | 31.3.1 | Metrics collection |
| Grafana | 14.1.0 | Metrics and log visualization |
| Loki | 21.6.5 | Centralized log storage |
| Grafana Alloy | 1.17.0 | Kubernetes log collection |
| Alertmanager | Prometheus dependency | Alert management |

## Prerequisites

- Git
- Docker
- Kubernetes or Minikube
- kubectl
- Helm
- PowerShell
- Fixly application deployed with backend metrics instrumentation

The implementation was tested on Windows 11 using Minikube
with the Docker driver.

## Architecture

Prometheus collects Kubernetes metrics and backend HTTP metrics.

Grafana Alloy discovers Fixly application pods and forwards
their container logs to Loki.

Grafana uses Prometheus and Loki as provisioned data sources.

Prometheus evaluates alert rules and forwards firing alerts
to Alertmanager.

## Deployment

Run the following commands from the repository root.

First deploy the Fixly application using the existing Kubernetes
deployment script if it is not already running:

```powershell
.\k8s\deploy.ps1
```

Install or upgrade the monitoring stack:

```powershell
.\monitoring\deploy.ps1
```

Verify the monitoring stack:

```powershell
.\monitoring\verify.ps1
```

The scripts default to the minikube Kubernetes context.
A different context may be provided using the -Context parameter
after confirming its compatibility.

## Accessing Monitoring Services

Run each port-forward command in a separate terminal.

### Prometheus

```powershell
kubectl -n monitoring port-forward svc/prometheus-server 9090:80
```

URL: http://localhost:9090

### Grafana

```powershell
kubectl -n monitoring port-forward svc/grafana 3000:80
```

URL: http://localhost:3000

Username: admin

The password is generated through a Kubernetes Secret.
Do not commit Grafana credentials to the repository.

### Alertmanager

```powershell
kubectl -n monitoring port-forward svc/prometheus-alertmanager 9093:9093
```

URL: http://localhost:9093

## Grafana Dashboards

- Fixly Application Monitoring
- Fixly Backend HTTP Monitoring

The dashboards visualize deployment replicas, running pods,
container restarts, CPU consumption, memory consumption,
HTTP request counts, error rates and P95 response latency.

## Backend Metrics

The backend exposes Prometheus metrics through a separate
internal HTTP endpoint on port 9464.

Application metrics include:

- fixly_http_requests_total
- fixly_http_request_duration_seconds

Health-check requests are excluded from HTTP request metrics.

## Centralized Logging

Grafana Alloy collects backend, frontend and PostgreSQL
container logs from the fixly namespace.

Example LogQL queries:

```logql
{namespace="fixly"}
{namespace="fixly",app="backend"}
{namespace="fixly",app="frontend"}
{namespace="fixly",app="db"}
```

## Alerting Rules

| Alert | Condition | Severity |
|---|---|---|
| FixlyBackendMetricsDown | No healthy backend metrics target for 1 minute | Critical |
| FixlyDeploymentUnavailable | Available replicas below desired replicas for 2 minutes | Critical |
| FixlyHighHTTPErrorRate | HTTP 5xx rate above 5 percent for 2 minutes | Warning |

## Testing

The implementation includes:

- Six backend metrics unit tests.
- Ten alert state assertions using Promtool.
- Automated service health verification.
- Controlled monitoring endpoint failure and recovery testing.

To run alert rule tests using the deployed Prometheus container:

```powershell
Get-Content -Raw monitoring/prometheus/alert-rules.test.yaml |
  kubectl -n monitoring exec -i deployment/prometheus-server -c prometheus-server -- env TMPDIR=/data promtool test rules /dev/stdin
```

## Storage and Resource Management

The stack uses lightweight resource settings configured for
local development.

Persistent storage is configured for Prometheus, Grafana,
Loki and Alertmanager.

Prometheus and Loki use short retention periods suitable
for the local development environment.

## Security and Limitations

- Monitoring services use internal Kubernetes services.
- Grafana credentials are managed using Kubernetes Secrets.
- Alloy log discovery is restricted to the Fixly namespace.
- Basic sensitive-log filtering is configured but is not
  a replacement for comprehensive redaction.
- Alertmanager uses a local receiver. External notifications
  are not configured.
- Loki uses a local single-tenant configuration.
- Production authentication, network policies, TLS, retention
  and resource requirements need further review.

## Troubleshooting

Check monitoring pods:

```powershell
kubectl -n monitoring get pods
```

Check Helm releases:

```powershell
helm list -n monitoring
```

Check backend metrics service:

```powershell
kubectl -n fixly get svc backend-metrics
```

Run the automated verification script after troubleshooting.
Allow time for Prometheus scrapes and Alloy log ingestion
when deploying the stack for the first time.
