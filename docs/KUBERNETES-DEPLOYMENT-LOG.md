# Kubernetes recovery and submission evidence

Recovery date: 2026-12-18, Asia/Karachi (UTC+05:00). Commands target the
existing `minikube` context. Results describe this local profile only.

## Initial state and safe recovery

- Existing Docker-backed Minikube profile: stopped; container exit code 137,
  `OOMKilled=false`. This does not establish the cause of shutdown.
- Ran `minikube start -p minikube` against the existing profile. No cluster,
  namespace, PVC or data was deleted; no prune or manual application redeploy was run.
- Existing Docker container memory limit was 4,089,446,400 bytes (about 3.81 GiB),
  rather than the reported 2 GB. No memory setting was changed.
- Host filesystem was 96% used, with approximately 11 GB available. Minikube
  warned about disk usage. Increase available host storage after submission;
  do not prune database/monitoring data.
- Node became `Ready`; containerd and kubelet reported `active`. Node conditions
  reported MemoryPressure=False, DiskPressure=False, PIDPressure=False.
- Backend initially reported `EAI_AGAIN db`; Nginx initially failed to resolve
  `backend`. Both recovered as cluster DNS initialized. No individual pods were
  manually restarted. An old terminating migration pod disappeared naturally.
- Local kubectl is 1.35.11 and server is 1.37.0; Minikube warns about version
  skew. Prefer `minikube kubectl -- ...` for subsequent investigations.

## Verified application and database

At 23:46–23:48 PKT:

| Check | Observed result |
|---|---|
| Node | `minikube Ready`, containerd 2.3.4 |
| Backend | 1/1 Ready |
| Frontend | Both replicas 1/1 Ready |
| PostgreSQL | 1/1 Ready |
| Original PostgreSQL claim | `fixly/postgres-data` Bound, 2 GiB |
| Original PV | `pvc-ff061134-8f16-4f5e-b519-be95b2b76d33` |
| Database read-only SQL | `SELECT 1` returned 1; 51 completed migrations |
| Frontend `/health` | HTTP 200, `{"status":"ok"}` |
| Frontend `/version` | HTTP 200, `{"version":"v1.0.0"}` |
| Browser | Actual Fixly landing page rendered; screenshot saved |

`bash k8s/verify.sh` passed the existing non-destructive smoke suite: non-root
services, bcrypt/sharp native binaries, PostgreSQL/Prisma connectivity, 8 category
seeds, 51 migrations, SPA/assets, API authorization, health/version, Socket.IO
polling and WebSocket. This is not a complete authenticated user acceptance test.

Access from this host: **http://192.168.49.2:31255/**.

A dedicated forward was started at **http://localhost:18080/**:

```bash
kubectl --context minikube -n fixly port-forward svc/frontend 18080:8080
curl --fail http://localhost:18080/health
```

Keep the forward running (restart it if the operator session ends). Port 8080
already belongs to the separate Compose stack; do not use that as Kubernetes
evidence. Windows/WSL localhost forwarding depends on the host setup; the browser
screenshot verifies the node URL from this execution host.

## Essential monitoring recovery

There was no `monitoring` namespace, release or monitoring PVC in this profile
at the start. Monitoring files in Git were not proof of a live deployment.
Only Prometheus and Grafana were installed, using the repository-pinned charts
and existing values. Optional exporters and Alertmanager were omitted to limit
resource use. New Prometheus and Grafana 1 GiB PVCs became Bound.

Reproduction commands (Helm must be installed and repositories available):

```bash
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo add grafana-community https://grafana-community.github.io/helm-charts
helm upgrade --install prometheus prometheus-community/prometheus \
  --version 31.3.1 --kube-context minikube -n monitoring --create-namespace \
  -f monitoring/prometheus/values.yaml \
  --set kube-state-metrics.enabled=false \
  --set prometheus-node-exporter.enabled=false --wait --timeout 150s
helm upgrade --install grafana grafana-community/grafana \
  --version 14.1.0 --kube-context minikube -n monitoring \
  -f monitoring/grafana/values.yaml --wait --timeout 150s
```

Do not run the full monitoring deployment script as an urgent recovery step: it
also installs the optional stack. No existing monitoring values were edited.
Grafana's existing values provision a Loki data source, but Loki is absent; a
configured data source is not proof of successful ingestion. Dashboard provisioning
and application metrics require separate verification.

The backend image running immediately after recovery returned `ECONNREFUSED` on
localhost port 9464. Backend HTTP metrics were unavailable in that image. No image
rebuild or Flux change was attempted to fix optional metrics during recovery.
Alloy and Loki are absent, so Alloy-to-Loki ingestion could not be verified.

## CI/CD and remaining submission checks

- GitHub reports successful main run
  [50296234877](https://github.com/Mustafa-bangash/Fixly-DevOps-Project/actions/runs/50296234877).
  This supersedes the README's old claim that hosted execution was unverified.
- Flux OCI source was Ready and held signed chart artifact 0.4.1; HelmRelease
  was reconciling an upgrade. Migration `fixly-migrate-r2` was Failed after its
  deadline, and r3 was waiting for an image pull at the initial evidence capture.
  At 23:50, r3 completed and Flux began replacing app replicas. The backend's
  Recreate strategy caused a measured HTTP 502 interval while its replacement
  image downloaded. Full automatic rollout success is not
  established by the successful CI run. Flux configuration was left unchanged.
- Confirm final HelmRelease readiness and a second reviewed main release deploying
  automatically; verify deployed backend metrics, dashboards and log ingestion.
- Demonstrate authenticated customer/provider journeys and any teacher-specific
  rubric items. A teacher rubric was not present in the supplied request.
- Zero-downtime backend deployment remains a documented limitation.

## Evidence

- [Frontend browser screenshot](evidence/kubernetes-recovery/frontend.png)
- [Health endpoint browser screenshot](evidence/kubernetes-recovery/health.png)
- [Timestamped command evidence](evidence/kubernetes-recovery/verification.txt)

No secrets, application records, or Grafana passwords are included in evidence.
## Monitoring wait outcome

Both initial Helm commands exceeded their 150-second readiness wait while images
were downloading. Resources and PVCs were retained; no uninstall or repeated pod
restarts were attempted. A Helm wait timeout alone does not establish whether the
pods later become healthy. Final checks follow in the submission update.
