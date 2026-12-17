# Fixly DevOps team interview guide

Use PowerShell from the root of Fixly-DevOps-Project. Demonstrate with synthetic
data. Never show environment files, tokens or Secret contents.

## 1. GitHub repository and teamwork

We created a separate DevOps repository so the team could package the MVP
without changing the original FYP repository. The shared baseline is `main`.
The marketplace client lives in `src/Frontend/Fixly-Client`, Express in
`src/Backend`, and phase notes in `docs/PHASE-2-READINESS.md`.

Check `git remote -v`, `git branch -a`, `git status -sb` and
`git log --oneline -5`. The initial project commit is `4e6e564`.
Use a feature branch per task and share the changes and test results in a PR.

- **Why separate repositories?** We can change deployment files without
  altering the FYP team's source repository.
- **How do we keep passwords out?** The root `.gitignore` excludes local env
  files. Check with `git check-ignore .env .env.k8s`. Templates contain no keys.

## 2. Protected main and pull requests

GitHub reports `main` as protected. Team members can review a feature branch
before a merge reaches everyone. The rules live in GitHub repository settings.
Check Settings → Rules or Branches for the current restrictions.

Docker work went through [PR #1](https://github.com/Mustafa-bangash/Fixly-DevOps-Project/pull/1).
Its review history includes approval. `git log --merges --oneline` shows
merge `e017192`. Kubernetes work uses `feature/kubernetes-orchestration`.
Use `git diff main` for tracked changes and `git status --short` for new files.

- **What should a reviewer see?** The change, why it is needed, verification
  results, risks and any setup steps.
- **Does an approval prove a required review count?** No. Check the active
  branch rules for the required count.

## 3. Docker containerization

The team packaged Express, Prisma migrations and the React build using
`docker/backend.Dockerfile` and `docker/frontend.Dockerfile`. This keeps
dependencies consistent. `docker-compose.yml` starts PostgreSQL 18, waits for
health, runs `docker/migrate.mjs`, then starts Express and unprivileged Nginx.
`docker/nginx.conf` serves the SPA and proxies API and Socket.IO traffic.

For Compose only, run `node docker/configure.mjs` once if no root `.env`
exists. Run `docker compose up -d --build --wait`, `docker compose ps -a`
and `node docker/verify-stack.mjs`. The Docker checks found 51 migrations,
eight categories, working assets and protected API routes. Free port 8080
before switching between Compose and a Minikube forward.

- **Why separate migration and runtime images?** Migrations need Prisma tools.
  The server runs with pruned dependencies and a non-root user.
- **Why PostgreSQL 18?** A catalog migration requires 18+ and UTF-8.
  The initial 17 trial stopped at that check.

## 4. Local Kubernetes environment

We use free local Minikube on Windows 11 with Docker Desktop. The Docker
driver runs the node. Its containerd image store is separate from host Docker.
Two CPUs and 3072 MB keep the demonstration small.

```powershell
minikube start --driver=docker --cpus=2 --memory=3072
minikube status
kubectl --context minikube get nodes,sc
minikube image ls | Select-String 'fixly|postgres'
```

We saw one Ready Kubernetes v1.37.0 node on Minikube v1.39.0 and the default
standard storage class. `k8s/deploy.ps1` loads images with `minikube image load`.

- **Why can a local Docker image be missing in a pod?** The node needs its
  own copy of the tag. Compare Docker images with the Minikube image list.
- **Does this survive node loss?** No. All pods and local storage use one node.

## 5. Kubernetes orchestration

Kubernetes keeps the requested pod counts running. In namespace `fixly`,
`k8s/base/` defines configuration, Services and PostgreSQL storage.
`k8s/migration.yaml` runs the Docker migration and category seed once per
deployment. `k8s/apps/` defines two Nginx pods and one Express pod.
Only Nginx has a NodePort. It forwards requests to `backend:5000`.
Prisma connects to `db:5432` as the non-superuser `fixly_app`.

Run the [README commands](../README.md#task-23-kubernetes-orchestration).
`k8s/verify.ps1` checks rollouts and the claim, then tests through a temporary
frontend Service forward. We saw 51 migrations, eight categories, a 401 for
anonymous access, secure logout cookies and successful Socket.IO handshakes.

- **Why one backend?** Every process starts workers. Socket rooms are local.
  Recreate avoids old and new versions running together during upgrades.
  There is a short interruption. Scaling needs coordinated workers, a shared
  socket adapter and sticky sessions for polling.
- **Why two frontends?** Nginx serves static files. A rolling update can
  prepare a new pod while the existing replicas handle traffic.
- **Is deployment zero-downtime?** This requirement is pending. The single
  API pod stops during updates, so requests and sockets can be interrupted.
- **What remains untested?** Authenticated customer and provider journeys,
  including OTP, booking, uploads and private chat.
- **How do probes differ?** Startup allows initialization. Readiness decides
  who receives traffic. Liveness restarts a stuck container. The API checks
  SQL during readiness so a database outage alone does not restart Express.
- **What survives pod replacement?** The PostgreSQL claim keeps data. The
  migration Job adds missing categories without creating test users.
- **Where are credentials?** `k8s/configure.mjs` reads ignored `.env.k8s`
  and creates Secrets. ConfigMaps carry public settings and startup files.

## 6. Task 2.4 — CI/CD with GitHub Actions

The initial deployment design in this section is historical. Section 7 records
the current security fixes and GitOps recommendation for our personal public repo.

CI means automatically checking a proposed code change. CD means delivering a
validated build to the running system. Fixly uses GitHub Actions: a YAML workflow
containing jobs, and steps inside each job. `needs` makes deployment wait for
validation and publication. A failed lint, test or vulnerability scan stops it.

A `pull_request` event runs CI before merge. A `push` to `main` runs CI and then
publication/deployment; merging a PR creates that push. We do not use
`pull_request_target`, which would expose a more privileged execution context.
A runner is the machine executing a job. GitHub-hosted Ubuntu runners handle
untrusted PR builds; a dedicated self-hosted Linux runner can reach local
Minikube. It must remain offline until restricted workflow access is reviewed.
An `if` condition or label alone is not a host security boundary.

GHCR is GitHub Container Registry, where Docker images are stored. We publish
backend, migration and frontend images. `latest` is a convenient moving label;
the short commit tag connects a build to Git history. Both tags can be replaced,
so the actual deployment uses `@sha256:...` digests identifying exact contents.
A multi-stage Dockerfile builds with tools, then copies needed files into a
smaller runtime image. Migration tools stay in a separate one-shot image.

Trivy examines OS and application packages for known vulnerabilities. Our gate
fails on HIGH or CRITICAL findings, including unfixed ones. A green scan does not
prove an image has no vulnerabilities: databases and detection coverage change.
`GITHUB_TOKEN` is a short-lived job credential; only main publication gets package
write permission. GitHub Secrets hold sensitive workflow values when necessary.
Masking is not permission control, and base64 Kubernetes Secret data is not
encryption. This pipeline leaves DB/JWT/integration secrets in the local cluster.

Automated deployment applies the existing Kubernetes resources, waits for the
database, runs pending Prisma migrations, replaces the backend and rolls the UI,
then verifies readiness, release images, API health/version, DB and Socket.IO.
The database PVC and credentials survive releases. A failed migration prevents
app replacement and needs investigation; rollback does not undo schema changes.

- **Why CI before CD?** It prevents known failing changes from reaching users.
- **Why do PRs not publish?** Publication needs write permissions and should only
  distribute reviewed main builds.
- **Why not run all jobs locally?** PR code could steal host credentials or alter
  the cluster. Disposable hosted runners separate CI from the deployment host.
- **How is the deployed version checked?** HTTP `/version` checks package version;
  deployment annotations and pod image digests identify the exact commit/build.
- **What happens when a scan fails?** Publishing and deployment stop. Investigate
  and remediate the dependency/base image; do not silently bypass the gate.
- **Are deployments zero downtime?** No. The backend uses one replica/Recreate;
  sockets and background workers need coordination before replicas can overlap.
- **What would enable zero downtime?** Shared Socket.IO adapter and polling session
  routing, worker leadership or durable claims, graceful shutdown/draining,
  backward-compatible schema changes, then continuous traffic and restart tests.
- **Did GitHub Actions already run?** Local checks are separate evidence. Confirm
  actual run URLs and job results after publishing and configuring the repository.
- **Is this free?** The intended path uses public repository hosted Actions,
  public GHCR and local Minikube. Runner access restrictions must be available
  without upgrading; otherwise secure automatic deployment stays blocked.

Use the Task 2.4 section in README for the exact setup sequence and the readiness
report for observed local results. Earlier Git, Docker and Kubernetes stages above
are retained.

## 7. Task 2.4 follow-up — container security and deployment choice

This section supersedes section 6's proposed self-hosted deployment architecture.
The repository is public, personally owned and uses free resources. Runner groups
are an organization/enterprise feature, so the proposed main-workflow restriction
cannot be configured here. The active workflow now uses GitHub-hosted runners
only and ends with `release-ready`. It does not deploy to Minikube. No runner was
registered. The recommended replacement is the uninstalled
[Flux GitOps proposal](GITOPS-PROPOSAL.md).

The remaining blocking findings came from Debian packages in the Node Bookworm
base, shared by backend and migration images. They were not npm application
findings. Updating npm dependencies would not fix those OS packages. The backend
Dockerfile now uses a digest-pinned Node 24 Alpine 3.23 base and installs fresh
musl dependencies in every stage, with OpenSSL/CA certificates and package updates.
It keeps the migration toolchain separate and final containers non-root. It does
not copy Debian native modules into Alpine. Application dependencies and lockfiles
stay unchanged; native modules and migrations must be tested after this OS change.
See the readiness report for actual scan/test results rather than assuming an
image is safe just because it is smaller.

- **What is a CVE?** An identifier for a publicly recorded vulnerability. The
  scanner links it to an affected package/version and its vendor's advisory data.
- **Can a tiny Node app have many CVEs?** Yes. Its image also contains OS libraries
  and tools inherited from the base image, even if application dependencies pass.
- **How do we find the cause?** Read the package name, installed/fixed versions,
  OS/library target, vendor status and image stage. Compare the inventory before
  and after rebuilding; do not immediately run `npm audit fix --force`.
- **What if the scanner says no fixed version?** The selected distribution may
  defer or decline the fix. Test a supported base image with a different package
  set, or wait for upstream remediation. Do not invent a fixed version or hide it.
- **Why did we change Debian to Alpine?** To replace the affected Debian package
  set with a minimal supported runtime. Alpine uses musl rather than glibc, so
  Prisma, bcrypt, sharp and database migrations need compatibility verification.
- **Is removing an unused package a suppression?** No. Actually removing vulnerable
  code from the shipped image reduces exposure. Excluding its finding from Trivy
  without removing or fixing the package would be a scan exception.
- **Why remove npm from final images?** We invoke Node and Prisma directly. npm
  is not needed there and brings its own dependencies. The build stage retains it.
- **What is a digest pin?** A content address for the chosen image. It prevents a
  tag changing the build unexpectedly; it still needs deliberate security updates.
- **Does zero HIGH/CRITICAL mean completely secure?** No. It means the configured
  scanner/database found no matching vulnerabilities at that time. It says nothing
  about every application bug, every lower-severity finding or future CVEs.
- **Why not use a personal self-hosted runner with `if: main`?** A malicious PR
  can change the workflow and request the host. Labels and conditions are not
  access controls, and the required runner-group boundary is unavailable here.
- **What is pull-based GitOps?** A controller inside the cluster periodically
  retrieves an approved desired release and reconciles it. GitHub CI does not
  need the cluster's kubeconfig or a machine that can execute arbitrary PR jobs.
- **What must the GitOps release contain?** One coherent release with all three
  image digests, source SHA, ordered migration and post-deployment tests. Signed
  source verification must restrict the trusted repository/main workflow.
- **Does GitOps automatically make migrations safe?** No. Hook ordering, serialized
  operations, compatible schema changes, backup and failure recovery still need
  implementation and testing. Our proposal is not an executed deployment system.

- **Can a scanner finding overstate exposure?** Yes. Source-package attribution
  can identify code that a distribution did not ship in that binary. Check vendor
  advisories and reachability; document the evidence. We kept the gate unchanged
  and replaced the affected package set rather than suppressing the finding.

Observed follow-up results: the remaining backend/migration HIGH/CRITICAL counts
fell from 10 each to zero; frontend stayed at zero. All 22 backend tests passed
both on the host and inside Node 24 Alpine. Lint, Prisma validation and frontend
build checks passed. Docker and Minikube migrations/full smoke checks, including
bcrypt/sharp, passed with credentials and persistent storage preserved. GitHub
Actions/GHCR execution and the proposed GitOps automation remain unverified.

## 8. Task 2.4 — implemented Flux GitOps (2026-12-17)

This supersedes earlier proposal-only statements. The [runbook](GITOPS-PROPOSAL.md)
contains exact setup/recovery commands; [readiness](PHASE-2-READINESS.md) records
local evidence and resource limits. Flux is installed and local fixtures pass;
actual hosted Actions/GHCR/OIDC/unattended main releases remain unverified.

- **What is pull-based CD?** Flux inside Minikube polls GHCR and applies a verified
  release. GitHub does not need network access or credentials for Kubernetes.
- **Where is desired state?** Reviewed source lives in Git; CI packages app desired
  state into an immutable signed OCI Helm chart. Locally administered Flux policy
  selects verified releases. This design does not write image updates into Git.
- **What makes a release deployable?** All tests/builds and unchanged Trivy scans
  succeed, all three images publish, and the complete digest-pinned chart is signed
  by this repository's exact main workflow using GitHub OIDC.
- **Why image digests?** A digest identifies exact content. A mutable latest tag
  could point to different bytes later. The signed chart binds three digests and
  the full source commit into one release.
- **What if someone uploads an unsigned chart?** Source verification fails, and
  the installed app remains. A newer unsigned chart may block selection until a
  newer signed release is published; verification is never disabled to recover.
- **Why not store a signing key?** GitHub OIDC enables short-lived keyless signing;
  Flux checks issuer and exact repository/workflow/main identity.
- **How do migrations run first?** Helm waits for a release-specific
  pre-install/pre-upgrade migration Job before changing workloads. A failed Job
  stalls the release. Old code can run during migration, so schema compatibility
  is still necessary.
- **What if health tests fail?** Flux marks the release unhealthy. The updated app
  may already be running. We do not automatically undo schema changes or uninstall;
  an operator diagnoses the failure and promotes a corrected release.
- **Does Helm own the database?** No. DB, PVC, credentials and app config remain
  outside chart ownership. The release account cannot modify DB/PVC/Secrets/RBAC.
- **Does Flux require cluster-admin?** Our bootstrap admin installs CRDs once;
  running controllers use a namespace Role and Helm impersonates one restricted
  release account. We removed upstream cluster-wide controller bindings.
- **What is drift?** A manual change to a chart-managed object differs from desired
  state. Flux detected and repaired ConfigMap drift in our local integration test.
- **How is recovery tested?** A disposable signed local fixture tested failed
  migration blocking updates, failed health tests, and a corrected successful
  release. This does not prove a real GitHub keyless release deployed.
- **What remains manual?** Normal PR review/merge and initial GitHub/package setup;
  releases then reconcile automatically. Schema-failure diagnosis, compatibility
  decisions and emergency recovery stay deliberate operator work.
- **Is deployment zero downtime?** No: backend remains single replica/Recreate.
  Shared socket state, correct polling affinity, safe worker overlap, graceful
  shutdown and tested multi-replica rollout are prerequisites. Some workers already
  have DB claims/locks; inspect them rather than assuming all are unsafe.
- **Is there room for monitoring?** Flux measured about 54MB RAM, but Minikube's
  actual Docker cap is only 3.81GiB and host disk is 97% full. Resolve disk and
  memory planning before installing a bounded Prometheus/Grafana/Loki stack.

## 9. GitOps tool installer failure (2026-12-17)

The hosted `Validate GitOps release chart` step failed before chart validation.
`tools.sh` used ripgrep (`rg`) to select the Flux checksum, and later the Cosign
checksum, from upstream manifests. That runner did not have `rg`. The pipeline
then sent no checksum lines to `sha256sum`, causing a second, misleading error.
`set -o pipefail` correctly stopped the job, but did not explain the empty input.

The installer now uses standard `awk` to select the exact artifact filename,
requires a nonempty manifest and exactly one correctly formatted SHA256 entry,
and then verifies the downloaded bytes with `sha256sum --check`. Helm receives
the same input validation and retains verification of its whole checksum file.
Missing/empty inputs produce an explicit checksum validation error. Pinned tool
versions, verify-before-extract/install ordering, chart checks, signing policy
and security gates remain in place. The offline installer regression suite runs
in the existing chart-validation CI step before downloads.

- **Why did it work locally but fail in CI?** Local tools can hide undeclared
  dependencies. The failing runner lacked `rg`; scripts should use available
  standard utilities or explicitly install required dependencies.
- **Why use `awk` here?** Only exact filename selection is needed. Comparing the
  filename field avoids an extra ripgrep dependency and regex wildcard matching
  of dots in artifact names.
- **Does `pipefail` validate input?** No. It propagates a failing pipeline command's
  exit status. Explicit checks are still needed for useful missing-input errors.
- **Is a checksum entry enough?** No. Its format must be valid, and the downloaded
  bytes must match. Missing, duplicate, malformed or mismatched checksums fail.
- **How do we test without downloads?** Create temporary real archives and checksum
  manifests, mock only curl, and run the complete installer using a PATH without
  `rg`. Verify success and failures for each tool before it can be installed.
- **Does passing locally prove GitHub Actions is fixed?** No. Local regression and
  chart validation provide evidence; a new hosted run must confirm the CI result.
