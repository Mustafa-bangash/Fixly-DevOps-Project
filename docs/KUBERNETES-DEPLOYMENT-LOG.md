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
  established by the successful CI run. See the temporary recovery intervention below.
- Confirm final HelmRelease readiness and a second reviewed main release deploying
  automatically; verify deployed backend metrics, dashboards and log ingestion.
- Demonstrate authenticated customer/provider journeys and any teacher-specific
  rubric items. A teacher rubric was not present in the supplied request.
- Zero-downtime backend deployment remains a documented limitation.

## Evidence

- [Frontend browser screenshot](evidence/kubernetes-recovery/frontend.png)
- [Health endpoint browser screenshot](evidence/kubernetes-recovery/health.png)
- [Prometheus live `up` query screenshot](evidence/kubernetes-recovery/prometheus.png)
- [Timestamped command evidence](evidence/kubernetes-recovery/verification.txt)

No secrets, application records, or Grafana passwords are included in evidence.
## Monitoring wait outcome

Both initial Helm commands exceeded their 150-second readiness wait while images
were downloading. Resources and PVCs were retained; no uninstall or repeated pod
restarts were attempted. A Helm wait timeout alone does not establish whether the
pods later become healthy. Final checks follow in the submission update.

At 23:53 PKT Prometheus became 2/2 Ready. Its `/-/ready` endpoint returned
`Prometheus Server is Ready.` and `/api/v1/query?query=up` returned success with
seven healthy targets: API server, node, cAdvisor, CoreDNS, both Flux controllers,
and Prometheus itself. Browser evidence was captured and visually reviewed.
The local port-forward exposes **http://localhost:9090/** while its process runs.

## Failed automatic upgrade and temporary application fallback

At 23:55 PKT the Flux HelmRelease reported `Ready=False`: upgrade to chart
`0.6.1+d45cb27539e7` timed out waiting for backend/frontend deployments. The
replacement backend was still downloading and application requests had failed.
To prioritize a demonstrable app, the operator temporarily suspended this
HelmRelease and restored only the backend image to the cached, previously verified
digest. This is an intentional runtime deviation from GitOps, not a successful
deployment of the new release. No database rollback, migration reversal, PVC
change or source manifest edit was performed.

The never-ready replacement backend remained Terminating during its image pull,
blocking the Recreate deployment. After waiting, only that stateless pod
`backend-f97c45574-d9wkd` was force-deleted once to permit the cached backend to
start. PostgreSQL and monitoring pods/PVCs were not deleted. This was a targeted
exception, not a loop of individual pod restarts.

```bash
kubectl --context minikube -n fixly-gitops patch helmrelease fixly \
  --type merge -p '{"spec":{"suspend":true}}'
kubectl --context minikube -n fixly set image deployment/backend \
  backend=ghcr.io/mustafa-bangash/fixly-devops-project-backend@sha256:60f2311ad5d430ed3e52e14a04a0f4b8a3f39a25411a63a0c15b5f5d923b6712
```

After submission, inspect the failed release and image pull, verify compatibility,
and deliberately reconcile the intended release before resuming normal updates.
Do not simply unsuspend during the demonstration. Resumption uses
`kubectl --context minikube -n fixly-gitops patch helmrelease fixly --type merge -p '{"spec":{"suspend":false}}'`
after those checks. Final fallback verification is recorded below.

## Review and handoff

Recovery evidence is on branch `docs/minikube-recovery-submission` in
[PR #5](https://github.com/Mustafa-bangash/Fixly-DevOps-Project/pull/5).
The documentation diff and screenshots were reviewed locally. Main branch
protection requires one independent approving review, which remains required
before merge. The PR is deliberately left open for that review.

## Final verification at 23:56–23:57 PKT

- Backend 1/1, frontend 2/2 and PostgreSQL 1/1 Ready; node Ready.
- `/health` returned HTTP 200 with `{"status":"ok"}` after the fallback.
- `bash k8s/verify.sh` passed again against the final state: 8 categories,
  51 migrations, database/native modules, SPA/assets, authorization and Socket.IO.
  Frontend uses the newly downloaded release image; backend uses the cached digest
  documented above. This combination passed the smoke suite.
- Original PostgreSQL PVC remains Bound to the same PV. Both new monitoring
  PVCs are Bound. No PVC was deleted or replaced.
- Prometheus is 2/2 Ready and its live query API works. Grafana remains
  PodInitializing while downloading its image; its UI and data source connectivity
  are **not verified**. No Grafana success screenshot is claimed.
- Alloy/Loki are absent; ingestion is unverified. Backend metrics remain
  unavailable with the fallback image. Optional exporters/dashboards/alerting were
  not restored or demonstrated.
- Flux HelmRelease is suspended after its failed upgrade. Automatic CD is paused.
  Host storage is 97% used (about 7.7 GB free).
- PR checks `validate` and `pr-images` passed for the initial evidence commit;
  subsequent updates trigger another run. Independent approval remains required.

Final artifacts: [browser screenshot](evidence/kubernetes-recovery/frontend-final.png),
[final command evidence](evidence/kubernetes-recovery/final-verification.txt),
[smoke output](evidence/kubernetes-recovery/final-smoke.txt),
[Prometheus/PVC evidence](evidence/kubernetes-recovery/monitoring-verification.txt).
