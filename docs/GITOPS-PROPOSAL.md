# Task 2.4 — implemented pull-based Flux deployment

2026-12-17: replaces the earlier design-only proposal. Implemented on
`feature/cicd-pipeline`; no commit, push or merge performed. Flux is installed in
existing Minikube. **Actual GitHub Actions → GHCR → automatic app deployment is
not verified**: this work is unpushed and the production chart package is not yet
anonymously accessible (source currently reports GHCR DENIED). Existing app stays
healthy. Local fixtures are evidence for the controller behavior, not a main release.

## Architecture and promotion boundary

```text
protected main → hosted validation → build 3 images → unchanged Trivy gate
 → publish GHCR images → package all 3 immutable digests + full source SHA
 → push versioned OCI Helm chart → keyless sign exact chart digest using OIDC
                                        ↓ outbound pull every minute
Minikube: source-controller verifies signature → helm-controller
 → pre-install/pre-upgrade Prisma Job → wait → app rollout → Helm health test
```

Only `source-controller` and `helm-controller` from Flux **2.8.3** are installed,
with immutable controller image digests. No Git writer, image automation controller,
webhook, incoming cluster API, runner, kubeconfig in Actions, PAT, signing key or
registry password is used. Public GHCR pulls are anonymous. Actions uses its
short-lived `GITHUB_TOKEN` and OIDC. Helm 3.19.4 and Cosign 2.6.1 tools are pinned;
`tools.sh` verifies downloaded binaries against upstream HTTPS checksums.

CI retains all existing lint/tests/build checks and Trivy **HIGH,CRITICAL,
exit-code 1, ignore-unfixed false**, including migration tools. Pull requests cannot
publish. `images` requires successful validation; `release` requires successful
validation **and all image scans/publication**. Each job has only required token
permissions; only trusted main's release job has `id-token: write`.

The chart version is `0.RUN_NUMBER.RUN_ATTEMPT`, selected within `>=0.1.1 <1.0.0`.
It binds backend/frontend/migration digests to one full source SHA. `prepare.py`
rejects missing images, mutable tags, wrong image repositories and short SHAs,
then validates Helm schema and the rendered app-only resource set. No independent
`latest` deployment watchers exist. Existing human-friendly image tags are not
used by Flux. Do not reset workflow run numbering or publish manually into the
release version range.

Publishing an unsigned chart does **not** promote it. Flux requires Cosign's
GitHub issuer and the anchored, exact certificate identity:

```text
issuer: https://token.actions.githubusercontent.com
subject: https://github.com/Mustafa-bangash/Fixly-DevOps-Project/.github/workflows/cicd.yml@refs/heads/main
```

Another repository, branch or workflow, an unsigned upload, or substituted content
cannot satisfy this policy. Trust config is applied locally, outside the chart.
Images are transitively authorized by their digests in the verified chart; they
are not individually Cosign-signed. Protect the workflow and signing job through
reviewed main: an authorized malicious main workflow remains inside this trust
boundary. There is no independent admission policy on manual administrator actions.
If a newer chart is uploaded but signing fails, source reconciliation can stop at
that unsigned version; the last installed app remains. Fix CI and publish a newer
complete signed release rather than removing verification.

## Ownership, RBAC and migration ordering

`install.sh` exports pinned Flux manifests, replaces upstream controller
cluster-wide bindings with a Role in `fixly-gitops`, and permits helm-controller
to impersonate only `fixly-release`. Both controllers watch only that namespace;
Helm denies cross-namespace source references. Cluster CRDs require an admin
once; controllers do not retain cluster-admin. Controller access to Helm storage
Secrets is limited to `fixly-gitops`, which must contain no application credentials.

The impersonated release account can manage only application resource types in
`fixly`, with named update/delete permissions for existing deployments, services
and configmaps. It cannot read/write app Secrets, PVCs, DB Deployment, RBAC,
namespaces or Flux policy. Creation cannot be resource-name constrained in ordinary
Kubernetes RBAC. Trusted chart workloads can still mount app credentials and use
the database; namespace RBAC is not a sandbox for hostile reviewed application
code. The health account can read only the two app Deployments. App/migration
pods have token automount disabled; the health Job needs a projected token.

Bootstrap explicitly adopts only backend/frontend Deployments and Services and
nginx ConfigMap into release `fixly`, stored in `fixly-gitops`. DB Deployment,
database Service, 2Gi PVC, app ConfigMap and all credentials stay outside Helm.
`disableTakeOwnership: true` prevents implicit adoption of other existing objects.
The script checks prerequisites and never recreates Secrets or the database.

Release-specific `fixly-migrate-rREVISION` hooks run **before** app changes. Helm
waits for successful completion. Prisma deploy uses its advisory lock and existing
idempotent seed. Jobs have zero retries and a 240-second deadline. Helm serializes
release operations. Old backend can still serve during migration: use backward
compatible expand/contract migrations, never destructive reset commands. A failed
migration leaves app manifests unchanged, but SQL already committed is not undone.

Helm then waits for readiness/rollout and runs `fixly-test-rREVISION`: exact desired
images/SHA and ready replicas, non-root/native bcrypt/sharp, PostgreSQL access,
seed/migration records, health/version through backend and proxy, SPA/assets,
authorization/cookie flags, Socket.IO polling and rejected unauthenticated
WebSocket. These do not substitute for authenticated end-user journey testing.
Test failure makes the release unhealthy; it may already be serving the new app.
No automatic schema rollback, uninstall or retry is enabled. Successful hooks are
deleted; failed hooks remain for diagnosis. After inspection, operators remove
specific terminal failed Jobs; never delete active Jobs. This deliberate manual
retention avoids losing failure evidence but requires periodic cleanup.

## Operator commands

Prerequisites: existing Minikube with working Fixly database/credentials/config,
Docker, Node, Python with PyYAML, curl, tar, ripgrep and sha256sum. If bootstrapping
an empty app environment, use the existing controlled deployment tooling first.
Run from this DevOps repository only; do not touch the original FYP checkout.

```bash
bash k8s/gitops/tools.sh
export PATH=/tmp/fixly-tools:$PATH
HELM=/tmp/fixly-tools/helm python3 k8s/gitops/prepare.py --check
bash k8s/gitops/install.sh
minikube kubectl -- -n fixly-gitops get deployments,ocirepositories,helmreleases
flux reconcile source oci fixly-release -n fixly-gitops --context=minikube
flux reconcile helmrelease fixly -n fixly-gitops --context=minikube
flux get helmreleases -n fixly-gitops --context=minikube
# Disposable registry binds the Minikube bridge IP, not public interfaces.
python3 k8s/gitops/test-local.py
# Only if a failed fixture run needs cleanup:
python3 k8s/gitops/test-local.py --cleanup
bash k8s/verify.sh
```

The last command is the existing operator smoke check, including its legacy
`migrate` Job check. For Flux release status use HelmRelease Ready/tests and hook
logs; the legacy completed Job is not evidence of a new Flux migration.
`deploy.sh` now refuses to compete with a non-suspended Flux HelmRelease.

## Recovery

```bash
flux suspend helmrelease fixly -n fixly-gitops --context=minikube
minikube kubectl -- -n fixly get jobs,pods
minikube kubectl -- -n fixly logs job/fixly-migrate-rREVISION
minikube kubectl -- -n fixly-gitops describe helmrelease fixly
```

Keep error output private if application tooling includes sensitive connection
errors. Back up PostgreSQL to a private local file before reviewed schema changes.
The following uses existing pod credentials without printing or copying them:

```bash
umask 077
fixly_backup_dir=$(mktemp -d /tmp/fixly-db-backup-XXXXXXXX)
minikube kubectl -- -n fixly exec deployment/db -- sh -c 'PGPASSWORD="$POSTGRES_PASSWORD" exec pg_dump -h 127.0.0.1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" --format=custom' > "$fixly_backup_dir/fixly.dump"
minikube kubectl -- -n fixly exec -i deployment/db -- pg_restore --list < "$fixly_backup_dir/fixly.dump" > "$fixly_backup_dir/archive-index.txt"
```

A private dump/archive listing was successfully created locally during this task;
no restoration was performed. `/tmp` is temporary: retain private backups outside
this Git checkout on suitable durable storage before important schema work. Never
upload dumps/logs to this repo. Rehearse restoration to an isolated database before
trusting a production restore; archive readability alone is not a restore test.
Do not restore or roll back schema automatically. Inspect `_prisma_migrations` and
resolve failed Prisma migrations only after understanding whether SQL committed.
Prefer a corrected reviewed release with a higher chart version.

For an app-only known compatible rollback, suspend HelmRelease, patch the
OCIRepository `spec.ref` to `{digest: sha256:KNOWN_VERIFIED_CHART_DIGEST}` (remove
`semver` in the same patch), keeping verification unchanged, reconcile the source,
then resume/reconcile HelmRelease. Hooks run again; schema compatibility remains
an operator decision. Restore the semver range after recovery. Do not use
`helm uninstall`, delete namespace/PVC, or run `prisma migrate reset` as recovery.
If the same corrected artifact must be retried after manual migration repair,
`flux reconcile helmrelease fixly --reset -n fixly-gitops --context=minikube` resets
failure counters; inspect/delete only a terminal failed hook of that revision
first to avoid a name collision. Never reset blindly in a loop.

Drift correction restores managed chart objects. It does not undo database writes.
Pause Flux before emergency script use and reconcile desired release state before
resuming, or Flux will restore its selected chart.

## Exact manual GitHub configuration (not performed)

1. In this **DevOps repository** retain all existing main protection/rulesets,
   required checks/reviews, force-push/deletion restrictions and bypass restrictions.
   Merge this work through the normal PR process after user review; no automation
   writes directly to main. Ensure PR checks `validate` and `pr-images` are required
   alongside existing required checks. Do not require main-only `images`/`release`
   on PRs. Keep existing review requirements; no bot bypass is needed.
2. Settings → Actions → General: allow the SHA-pinned checkout/setup-node/Trivy
   actions and hosted `ubuntu-22.04` runners. Retain restrictive default token
   permissions; workflow job blocks request packages write and release OIDC.
   Organization policies, if any, must allow those explicit permissions. No
   environment approval is needed for automatic CD. Add **no repository secrets**.
3. After a successful reviewed main run creates packages, open the owner's Packages
   pages → each package → Package settings → Change visibility → **Public** for
   `fixly-devops-project-backend`, `fixly-devops-project-migration`,
   `fixly-devops-project-frontend`, and `fixly-devops-project-charts/fixly-app`.
   Confirm each is linked to `Mustafa-bangash/Fixly-DevOps-Project`; under Manage
   Actions access grant this repository Write if not inherited. Package pages may
   URL-encode the chart's slash. No PAT or imagePullSecret is required.
4. Wait for the first main workflow to finish all jobs including signing. Verify
   the chart digest using `cosign verify --certificate-oidc-issuer
   https://token.actions.githubusercontent.com --certificate-identity
   https://github.com/Mustafa-bangash/Fixly-DevOps-Project/.github/workflows/cicd.yml@refs/heads/main
   ghcr.io/mustafa-bangash/fixly-devops-project-charts/fixly-app@sha256:DIGEST`.
   Confirm anonymous image pulls work too. Keep Minikube running with internet.
5. Reconcile using commands above, or wait for interval. Record source Ready and
   SourceVerified, HelmRelease Ready/test success, desired/running image digests,
   migration completion before rollout, HTTP access at
   `http://192.168.49.2:31255`, and unchanged Secrets/PVC. Make a second normal
   reviewed main release to prove automatic upgrade **without operator reconcile**.
   Run an unsuccessful PR/test/scan case and verify no signed release appeared.
   Until these are observed, do not mark GitHub/GHCR/automatic CD verified.

Standard hosted Actions for public repos, public GHCR and Flux require no paid
service; remain within account policies. No monitoring was installed.

References: [OCI signature verification](https://fluxcd.io/flux/components/source/ocirepositories/),
[Helm hooks/tests/remediation](https://fluxcd.io/flux/components/helm/helmreleases/),
[Flux security](https://fluxcd.io/flux/security/best-practices/).
