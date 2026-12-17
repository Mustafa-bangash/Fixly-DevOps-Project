# DevOps Phase-2 readiness

Current status (2026-12-17): Flux source/helm controllers are installed in
Minikube with scoped RBAC and signed OCI chart policy. Local integration and
application hook tests pass. Actual Actions/GHCR/OIDC/main-triggered deployment
remains unverified; production source currently reports GHCR DENIED pending
publication/public visibility. See the final Task 2.4 Flux section below and the
[implementation runbook](GITOPS-PROPOSAL.md). Earlier sections are historical.

Verified on 2026-12-13 in Fixly-DevOps-Project. Existing application routes,
authorization, persistence and business policies are retained. No commits or pushes
were made.

## Changes

- Client provider onboarding: replace effect-driven preview state with file-selection
  events and object URL cleanup; derive the unload guard from current unsaved state;
  display verification loading errors; remove the unused submission setter. No
  frontend ESLint rule was disabled.
- Backend: add ESLint correctness checks and recursive Node syntax checks (excluding
  generated Prisma code), database-free unit-test scripts, and an explicit Prisma
  validation script. The ESLint baseline covers undefined identifiers, duplicate
  definitions, unreachable code, invalid regexes and unsafe control flow; it is not
  a comprehensive style baseline.
- Public `GET /health` returns HTTP 200 `{ "status": "ok" }`.
- Public `GET /version` returns HTTP 200 `{ "version": "v1.0.0" }`, sourced
  from the backend package version. Both responses disable caching and expose no
  configuration. Health is process liveness, not database readiness; full server
  startup still requires the existing admin/database configuration.
- Root Git exclusions cover environment variants, private keys, credentials,
  local uploads, dependency directories, generated clients, caches and build output.
  Sanitized `.env.example` templates remain available. Lockfiles remain included.

## Reproduce verification

From `src/Frontend/Fixly-Client`:

```sh
npm ci
npm run lint
npm run build
```

From `src/Frontend/Fixly-Admin`:

```sh
npm ci
npm run build
```

The admin application has no existing lint script; frontend ESLint verification
refers to the client application.

From `src/Backend`:

```sh
npm ci
npm run lint
npm test
npm run prisma:validate
```

`npm test` delegates to `test:unit`: existing policy, calendar, cookie tests and the
new diagnostic HTTP test (22 tests). This intentionally does not execute database,
migration, live-email or integration tests. The HTTP test needs permission to bind
a loopback port; it passed outside the restricted execution sandbox.
Prisma validation uses `prisma7.config.ts` and does not connect to a database.

## Results and limitations

| Check | Result |
| --- | --- |
| Client ESLint | Passed, zero errors and warnings |
| Client production build | Passed; existing chunks exceed 500 kB warning |
| Admin production build | Passed |
| Backend ESLint and syntax checks | Passed |
| Backend unit tests | 22 passed, zero failed/skipped |
| Prisma schema validation | Passed |
| Git exclusions | Confirmed with `git check-ignore` for env variants, credentials, node_modules, generated Prisma and dist |

No application verification blockers remain for these checks. End-to-end operation,
production credentials, database provisioning/migrations and deployment are outside
this verification. The repository began with its application files untracked; no
commits or pushes were made. Publication files were subsequently staged as requested.

## Dependency security review

Commands: `npm audit --omit=dev --json` in all three packages, plus backend
`npm audit --json`. Audit results reflect the registry on the verification date;
a nonzero backend audit exit status is an unresolved finding, not a passing audit.
No forced or breaking dependency upgrades were applied. The final review applied a
scoped, tested Effect 3.x security override as described below.

| Package scope | Production audit |
| --- | --- |
| Client | 0 vulnerabilities |
| Admin | 0 vulnerabilities |
| Backend | 0 vulnerabilities after the scoped Effect fix |

### Resolved Prisma/Effect finding

Initial audit: `@prisma/client -> prisma@7.10.1 -> @prisma/config@7.10.1 ->
effect@3.20.0` produced three high package entries for one underlying advisory,
[GHSA-7589-6fvf-x4pw](https://github.com/advisories/GHSA-7589-6fvf-x4pw)
(CVE-2026-121707). Certain Effect template-literal schemas can cause regex denial
of service on untrusted input; Effect 3.22.1 contains the fix.

Registry inspection found stable Prisma 7 releases through 7.10.1 still pin
vulnerable Effect; the latest tag points at a Prisma 8 release candidate. Neither
that major upgrade nor npm's proposed downgrade to Prisma 6.12.0 was applied.
Instead, backend `package.json` and its lockfile now scope an npm override to
`@prisma/config -> effect@3.22.1`. This stays within Effect 3.x and leaves the
Prisma and business dependencies at their existing versions.

Validation after the override: backend lint/syntax checks, 22 unit tests, Prisma
configuration/schema validation and Prisma Client 7.10.1 generation all pass.
`npm ls effect @prisma/config prisma --omit=dev` confirms Effect 3.22.1 and
`npm audit --omit=dev --json` now reports zero findings in all three packages.
This validates the exercised Prisma tooling paths, not every database workflow.
Remove the scoped override when upstream Prisma pins a patched Effect version;
keep testing schema/client generation and database integration on future upgrades.

### Additional development findings

The full backend audit reports two moderate entries (`minimatch` and `nodemon`)
from [GHSA-g3hv-75wg-m249](https://github.com/advisories/GHSA-g3hv-75wg-m249)
and [GHSA-c859-jr93-m5j4](https://github.com/advisories/GHSA-c859-jr93-m5j4).
These do not appear in the production-only audit. Review a compatible nodemon
release with patched transitive minimatch; do not run the development watcher as
the production entrypoint. Production uses the existing `npm start` command.

## Final pre-publication review (2026-12-13)

Gitleaks 8.30.1 scanned the publication source, excluding Git internals,
node_modules, generated Prisma, dist/build output, private uploads and ignored
local configuration. The initial 619-file source snapshot produced one
`generic-api-key` finding in `docs/development/warranty-repair-tracking.md:124`.
Inspection confirmed it matched ordinary prose beginning “token versions”, not a
credential. Reworded it to “Session revisions”; no scanner rule,
allowlist, baseline or inline suppression was added.

An intermediate scan also matched the revised prose and a blank example password
field across a newline. Further clarified the prose and used an explicit non-secret
password placeholder. Final Gitleaks scan of an exact export of the 623-file Git index:
**zero findings**.
Redacted scan reports and snapshots are local under ignored `.security-review/`.
The source review covered environment templates, seed/admin scripts, documented
connection strings, fixture identities and candidate file names. Examples use
placeholder/reserved identities; the seed script reads credentials from the
environment. No actual credentials or private runtime exports were identified.
Secret-bearing example fields are blank or explicit non-secret placeholders. `.env.example` files are intentional
sanitized templates; actual `.env` files and variants are excluded.

Additional exclusions cover local registry credentials, netrc/pypirc configuration,
keystores and database export files. The staged-file review confirms no dependencies,
generated clients/builds, uploads, local scan reports, private keys or actual
environment files are included. Secret scanners cannot prove absence of all private
information, especially in binary media; rerun the review when publication content
changes. Existing static marketing assets are retained; runtime uploads are excluded.

Git does not retain empty directories. Added `.gitkeep` files in `docker`, `k8s`,
`.github/workflows` and `monitoring`; these and the existing `src` tree are staged
and therefore tracked in the index. Staging is reversible; nothing is committed or
pushed. There is no existing commit history to scan in this new repository.

To repeat the exact publication scan after staging intended changes:

```sh
mkdir -p .security-review/index-source
# Use a fresh/empty export directory to avoid stale files on subsequent runs.
git checkout-index --all --prefix=.security-review/index-source/
gitleaks dir .security-review/index-source --redact --no-banner \
  --report-format json --report-path .security-review/gitleaks-final.json
```

### Publication and deployment status

- No identified secret or production dependency security blocker remains for the
  reviewed publication source. Two moderate development-only nodemon/minimatch
  findings remain documented above; no forced upgrade was applied.
- At the pre-publication review, infrastructure directories contained placeholders.
  Task 2.2 implements Docker and Task 2.3 adds local Kubernetes. CI/CD and
  monitoring remain future work.
- The client large-chunk warning remains a performance follow-up. Production
  liveness does not establish database readiness. No public deployment was attempted during that review; Task 2.2 below records
  local container verification.

The initial full-source staged whitespace check also reported pre-existing trailing
whitespace/blank EOF lines in application files and migrations. These cosmetic
findings were left unchanged to avoid unrelated source edits.

## Task 2.2 — Docker containerization

The root `docker-compose.yml` defines PostgreSQL, a one-shot migration/category seed
job, Express, and the customer/provider React frontend behind Nginx. No separate
Admin frontend, OSRM, Kubernetes or CI/CD service is deployed. Existing business
source and migrations are unchanged. Runtime secrets stay in an ignored root `.env`;
`.env.docker.example` contains no real credentials and `docker/configure.mjs`
generates independent local secrets without printing them or replacing existing files.

`docker/backend.Dockerfile` uses Node 24 slim build/migration/runtime stages, Prisma
Client generation and production dependency pruning. `docker/frontend.Dockerfile`
builds React with a public `/api` base and copies only static output into unprivileged
Nginx. The backend runs as UID 1000 and Nginx as UID 101. Dockerfile-specific context
allowlists exclude Admin, host dependencies, local environment/generated files and
unnecessary infrastructure. A root `.dockerignore` supplies the same safe baseline.

PostgreSQL has an isolated persistent named volume and an internal database network;
no host database port is published. Its init script creates a non-superuser
`fixly_app` login/database owner. Only the two catalog audit parameters receive
explicit `SET` grants needed by the existing function declarations; no superuser or
role-creation capability is granted. Migrations run only after TCP database health;
Express starts only after successful migration and seed completion, and Nginx waits
for Express health. The initial PostgreSQL 17 trial correctly blocked application
startup at the catalog migration's explicit PostgreSQL 18+/UTF-8 check. The final
Compose file uses PostgreSQL 18 and the correct `/var/lib/postgresql` volume mount.
No migration was weakened or marked applied to bypass that requirement.

The Docker migration wrapper accepts only `fixly_app@db:5432/fixly_docker`, invokes
`prisma migrate deploy` and reuses the existing idempotent `seedCategories` function.
The existing seed CLI's localhost-only safety guard is retained. No users, provider
approvals or fixture data are seeded. PostgreSQL passwords and JWT keys are supplied
at runtime, never through image build arguments or copied files.

Nginx provides SPA fallback, same-origin API and diagnostics proxying, Socket.IO
polling and WebSocket upgrades, and a local static liveness check. Only its loopback
frontend port is published. The proxy ceiling accommodates existing upload limits;
Express still applies authentication, content validation and file limits. Marketplace
proxy trust policy remains unchanged; anonymous IP-based limits share the proxy IP.
Internet deployment requires a reviewed trusted-proxy policy rather than blanket
trust. Secure/HttpOnly/SameSite cookie policy and strict provider verification remain
unchanged. See README for HTTPS, Brevo/Cloudinary free-service configuration and the
existing authorized provider-review workflow needed for full user journeys.

### Docker verification results

Verified on 2026-12-13 using Docker Engine 29.1.3 / Compose 2.40.3 on linux/amd64.
Fresh-volume verification used the isolated project `fixly-task22-final`; it never
connected to a host database or an existing Compose database. The unrelated
`fixly-osrm-osrm-1` container was left running and unchanged.

| Check | Result |
| --- | --- |
| `docker compose config --quiet` | Passed; runtime secrets were not printed |
| Compose multi-stage `up -d --build` | All three custom image targets built successfully |
| Fresh PostgreSQL 18 UTF-8 database | Healthy; app login `fixly_app` is not superuser |
| Prisma generation and migration deployment | Passed; all 51 existing migrations applied |
| Canonical categories | Eight inserted on first initialization |
| Backend and frontend UID | 1000 and 101 respectively |
| Application health checks | Database, backend and Nginx healthy; migration job exited 0 |
| Frontend and SPA routes | `/`, `/provider/onboarding`, `/customer/dashboard` return HTML; JS assets accessible |
| API proxy and authentication | Anonymous `/api/auth/me` remains 401; logout response retains Secure/HttpOnly/SameSite=Lax flags |
| Diagnostics through Nginx | `/health` returns `ok`; `/version` returns `v1.0.0` |
| Socket.IO transport | Polling and WebSocket handshakes pass; anonymous namespace access rejected |
| Strict MVP settings | Production mode, provider verification required, journey preview disabled |
| Container recreation with retained volume | Passed smoke checks again; category-ID fingerprint unchanged |
| Repeat migration/seed | No pending migrations, no inserted categories, eight preserved |
| Runtime contents | Generated client present; host `.env`, tests and ESLint absent |
| Gitleaks 8.30.1 | Zero findings in the updated 635-file publication source snapshot |

Measured image sizes: backend approximately 199 MB, migration image 216 MB, frontend
39 MB (Docker `.Size`, decimal units). The runtime includes the existing production
Prisma peer-dependency graph; ESLint and other development-only tools are pruned.
Build warnings: existing client chunks over 500 kB, and this host's Compose Bake
fallback because buildx is absent. Both builds succeeded; no plugin installation or
paid resource was needed. No application source, package lockfile or migration was
changed for containerization.

Run `node docker/verify-stack.mjs` after startup to reproduce the smoke checks.
The test helpers use only built-in Node modules. Database queries are read-only;
the unauthenticated logout request checks response cookie flags without creating
or changing users. No live email or upload was attempted, and no OTP/provider
verification bypass was introduced.

### Remaining limits and local artifacts

Full registration/OTP/password recovery and uploads still require runtime credentials
for the existing Brevo and Cloudinary integrations (free tiers can be used). Provider
approval still uses the existing authorized review process; the separate Admin
frontend is intentionally excluded. HTTPS and a reviewed trusted-proxy policy are
needed before exposing the app beyond loopback. These are deployment prerequisites,
not failed local container checks. Task 2.2 did not include Kubernetes, CI/CD,
public ingress or monitoring.

The local test containers/networks are stopped/removed after verification without
removing volumes. Newly created test volumes `fixly-task22-review_postgres_data`
(PostgreSQL 17 trial), `fixly-task22-pg18_postgres_data` (permission trial), and
`fixly-task22-final_postgres_data` (successful verification) are retained. They hold
only disposable task-created database state. No pre-existing volume was deleted,
reset or upgraded. Reusing those volumes requires the matching private `.env`
from that test run. The default
`docker compose up --build` uses the separate `fixly-phase2` project and its own
new persistent volume, so the stopped test projects do not occupy its frontend port.

## Task 2.3 Kubernetes orchestration

Verified 2026-12-15 on Windows 11 with Docker Desktop, Minikube 1.39.0,
Kubernetes 1.37.0 and containerd. One Ready node uses the Docker driver, two
CPUs and 3072 MB. Follow the [PowerShell runbook](../README.md#task-23-kubernetes-orchestration)
and [team interview guide](DEVOPS_INTERVIEW_GUIDE.md).

| Workload | Copies | CPU request / limit per pod | Memory request / limit per pod |
| --- | --- | --- | --- |
| Nginx | 2 | 25m / 200m | 24 / 96 MiB |
| Express | 1 | 200m / 900m | 256 / 768 MiB |
| PostgreSQL | 1 | 150m / 700m | 192 / 512 MiB |
| Migration Job | 1 while running | 200m / 900m | 256 / 512 MiB |

Steady requests total 400m CPU and 496 MiB. This is a local smoke-test budget.
Large uploads and concurrent media processing have not been load tested.
PostgreSQL uses Recreate and a 2 GiB ReadWriteOnce claim at
`/var/lib/postgresql`. TCP pg_isready gates startup while the init script
creates the restricted login. The deployment script waits for the database
and a successful Job before updating applications. Existing pods can serve
during repeat migrations, so review future schema compatibility before updates.

The script normalizes Windows line endings for `docker/postgres-init.sh` and
adapts the Docker Nginx config to resolve the stable backend ClusterIP through
pod DNS. Service names preserve the guarded Docker migration target.
Startup and liveness use local HTTP endpoints. Backend readiness checks
HTTP and SQL, and Nginx readiness checks the proxied health endpoint.
An unavailable database can withdraw traffic without forcing API restarts.

`src/Backend/src/app.js` starts reminders, notification delivery and periodic
cleanup per process. The draft cleanup guard is process-local. Socket.IO uses
the default in-memory adapter. Scaling could duplicate work or split rooms
and polling sessions. Keep one backend with Recreate, including during updates.
A surge-free rolling update alone could overlap a terminating worker. Expect
brief downtime and client reconnects. Before scaling, coordinate workers and
add a shared adapter and polling affinity. Nginx uses RollingUpdate with one
surge pod and zero unavailable. Single-node local storage is not a backup.

### Live verification

| Check | Observed result |
| --- | --- |
| Host build and Minikube image list | Three local Fixly tags and postgres:18-bookworm loaded |
| Namespace and workloads | fixly, two Ready frontend pods, one Ready backend, one Ready db, Job Complete |
| Fresh and repeat Job | 51 migrations, eight categories, then no pending migrations and zero new categories |
| Persistence | Bound claim, identical SHA-256 of sorted category IDs before and after db rollout and after reseeding |
| Prisma | UTF-8 PostgreSQL 18+, fixly_app without superuser privilege |
| Frontend Service forward | SPA root, onboarding, dashboard and JS asset checks passed |
| Nginx proxy | Anonymous auth/me 401, logout Secure/HttpOnly/SameSite=Lax, polling and WebSocket open, anonymous socket rejected |
| Diagnostics via forward and node-local NodePort | /health ok and /version v1.0.0 |
| Repeat deployment | Recreate backend and frontend rolling revision 1 to 2 with the same images completed |
| Replica recovery | Deleted one frontend pod, observed its replacement and two Ready replicas, repeated smoke test passed |

Use `kubectl --context minikube -n fixly logs job/migrate` for seed results.
For a repeat demonstration on this test instance, run the deploy script with
`-SkipBuild -SkipLoad` and watch `kubectl --context minikube -n fixly get pods -w`
in another terminal. The verification script opens and closes its own temporary
loopback forward. It does not send email, create accounts or upload files.
The same optional integration and Admin limitations as Compose apply.

### Publication review and remaining work

The review repeated deployment with the loaded images and checked a fresh
isolated Compose database using the same Docker images. The Windows setup
now handles CRLF environment templates and forces LF for the PostgreSQL
init script. SQL errors stop initialization, and psql reads the app password
from the environment without putting it in command arguments. The Kubernetes
helper checks existing database credentials before updating Secrets.

**Zero-downtime deployment remains pending.** The frontend rollout test used
the same image. It does not prove uninterrupted service across releases.
The single backend stops during replacement. Coordinate workers and Socket.IO
before testing overlapping versions under traffic. Authenticated customer
and provider journeys, including OTP, uploads, bidding, booking and private
chat, were not exercised. Anonymous checks establish access controls and
transport connectivity only.

## Task 2.4 — CI/CD pipeline (2026-12-16, Linux; initial implementation)

The later Task 2.4 follow-up supersedes the scan blockers and runner design here.

Work is on `feature/cicd-pipeline` in the DevOps repository. No commits, pushes,
merges, original FYP changes, runner registration or runner startup were performed.
Previous stage results above are historical; this section records the Linux run.

### Implementation and release flow

- `.github/workflows/cicd.yml`: PR validation and push-to-main automatic release.
  `validate` runs backend/client lint, existing unit tests, Prisma validation and
  both frontend builds. `pr-images` builds/scans PR images without write access;
  `images` builds/scans main images then publishes to GHCR. All are hosted Ubuntu
  22.04 jobs. Actions use resolved 40-character commit references. Trivy is pinned
  to v0.69.3, fails HIGH/CRITICAL including unfixed findings, and scans backend,
  migration tooling and Nginx runtime. No vulnerability ignores were added.
- Main publication uses only the job's short-lived `GITHUB_TOKEN`, with package
  write permission confined to that main-only job. Images get `latest` and
  12-character SHA tags. Only after all scans/pushes succeed does `deploy` receive
  digest references and the full source SHA. It targets runner group
  `fixly-trusted`, label `fixly-deploy`, environment `fixly-local`.
- `k8s/deploy.sh` and `verify.sh` reuse the existing manifests, configuration,
  migrations, seed and smoke checks. Local bootstrap builds/loads images and
  creates isolated credentials. Remote mode requires GHCR digests and only
  updates ConfigMaps/resources; it never reads or overwrites Secrets. Migration
  failures block app replacement. Active Jobs are not deleted. Finished Jobs are
  replaced deliberately, with Prisma advisory locking and idempotent seeding.
- A `flock` serializes invocations sharing the same `/tmp`; Actions deployment
  concurrency serializes workflow releases. The proposed service has a private
  `/tmp`, so manual shells do not share its lock. No release is canceled
  mid-migration. Keep other deployment tools out of the cluster while
  a release runs; the old Windows script does not participate in the Linux lock.
  No automatic destructive migration, DB credential rotation or schema rollback.
- `k8s/kubectl.mjs` selects Minikube's compatible client on Linux; Windows keeps
  its original kubectl command and PowerShell entrypoints. The verifier uses an
  ephemeral loopback port so existing Compose containers cannot mask failures.
  Linux port-forward cleanup kills the whole Minikube/kubectl process group.
- `k8s/runner/` contains reviewed-before-use documentation, namespace Role/service
  account and an inactive systemd example. No Secret-read, RBAC modification or
  PVC deletion permissions. Deployment creation and pod exec can still access
  application credentials indirectly; only trusted code may use this identity.
  No cluster-admin kubeconfig should be installed on a deployment runner.
- Docker runtimes receive available OS updates. npm is removed from backend and
  migration final stages because direct Node/Prisma execution does not need it.
  Backend runtime remains unprivileged; Nginx returns to UID 101 after package
  updates. Unused nginx GeoIP/image-filter/njs/XSLT modules were removed because
  their exact ABI dependencies held nginx at a vulnerable version; the existing
  proxy uses none of them. nginx is updated from the configured Alpine repository.
  Application business logic is unchanged.

### Local verification

Environment: Ubuntu 22.04, Docker 29.1.3, Minikube 1.39.0, node Ready on Kubernetes
1.37.0. Host Node 22.23.4; images and proposed CI use Node 24. The local Docker
installation used its legacy builder (buildx is absent); multi-stage targets built
successfully. Hosted Ubuntu provides Docker BuildKit; that path remains unrun.

| Check | Local result |
| --- | --- |
| Backend ESLint and recursive syntax validation | Passed, 196 JS files |
| Backend unit tests | 22 passed, none failed/skipped; loopback test required execution outside the sandbox |
| Prisma schema validation | Passed |
| Client lint and production build | Passed; existing >500 kB chunk warning remains |
| Separate admin production build | Passed; no admin lint/test script exists |
| Workflow syntax | actionlint 1.7.11 passed, custom runner label configured |
| Shell/Node deployment script syntax | Passed |
| Initial Linux deployment | Database/backend 1 ready replica each, frontend 2 ready replicas; migration Job complete; 2 GiB PVC Bound |
| Smoke verification | Passed: non-root UIDs, non-superuser PostgreSQL/Prisma, 8 categories, 51 migrations, SPA/assets, anonymous authorization, secure logout cookie, health/version and Socket.IO polling/WebSocket |
| Repeat deployment | Passed; same PVC UID and all three Secrets' credential data unchanged (private in-memory comparison) |
| Final hardened image rollout | Passed complete migration/rollout/smoke verification after OS updates, npm removal and patched nginx; credentials/PVC unchanged |
| Scoped service-account verification | Config-only preparation and full smoke checks passed using a temporary 10-minute token; token file removed |
| RBAC authorization checks | Deployment patch allowed; Secret read and PVC deletion denied |
| Failure guards | Mutable remote tags and mismatched bootstrap DB credentials rejected before cluster writes |

Trivy/actionlint binaries were downloaded into `/tmp` and checked against their
published SHA256 checksum files. Scan reports remain local under `/tmp` and contain
package findings, not application credentials. Initial scans found 50 HIGH/CRITICAL
package findings each in backend/migration and 105 in frontend. Available OS
updates and removal of unused npm were applied afterward; final results follow.

### Backend coordination and downtime

`src/Backend/src/app.js` starts Socket.IO, case notification delivery, maintenance
reminder/email schedulers, moderation notifications and cleanup timers in every
process. `cleanupRunning` and scheduler `running` flags are process-local.
`bookingRouting.js` keeps a local Map; Socket.IO uses local rooms without a shared
adapter. Some durable dispatch paths already use transactions/claims (for example
case notifications use `FOR UPDATE SKIP LOCKED`, maintenance email uses persisted
claims), but that does not establish safe coordination for every worker or deliver
notifications across processes. Replica overlap is therefore still prohibited.

Backend remains **one replica/Recreate** with an expected API interruption and
socket disconnects. Frontend retains two replicas/RollingUpdate. Health checks and
a successful deployment do not demonstrate zero downtime. Before changing this:

1. Audit every scheduler, cleanup and dispatch path for distributed ownership,
   fencing, retries and idempotency; separate workers or implement reliable
   leadership/claiming where missing.
2. Add shared Socket.IO delivery and cross-process state; configure sticky
   routing for polling or explicitly test a supported alternative. Preserve
   authentication and reconnect behavior.
3. Implement graceful termination: stop worker intake, finish/recover claims,
   drain HTTP/socket connections, close DB clients, coordinate readiness and
   termination grace periods. Existing app has no complete drain lifecycle.
4. Use backward-compatible expand/contract migrations, add rollout safety
   settings, and test continuous authenticated traffic, sockets, worker side
   effects, failed migrations, rollout failure and rollback under pod replacement.

### GitHub execution and remaining gates

**No GitHub Actions execution or GHCR publication was performed.** Local image
builds/cluster checks do not prove hosted runner behavior, package permissions,
registry pulls or digest-based remote rollout. `/version` remains the existing
package version (`v1.0.0`); image digests and pod-template SHA annotations identify
the actual build. Remote verification requires ready pods with exact digest-pinned image specs,
records their content-addressed runtime IDs, and checks revision annotations.
CRI runtime IDs can differ from registry manifest/config/index digests, so they
are not compared as interchangeable values. This GHCR path still needs a real run.
Local final image content was checked separately by comparing Docker and CRI
root-filesystem layer hashes, and by matching running pod IDs to CRI image records;
both backend and frontend passed. Deployed nginx reports version 1.28.3.

Follow the exact manual setup in [README](../README.md#manual-github-setup-no-commitpushmerge-performed)
and the [runner review](../k8s/runner/README.md). A malicious PR can replace a
workflow's conditions and target a repository runner, so labels/main guards alone
are insufficient. Restrict runner-group access to the selected main workflow,
confirm availability without a paid plan, and test denied PR access before
registration. If the free account cannot enforce this boundary, keep automatic
deployment offline and review a separate private trusted deployment repository.
Do not enable a broadly accessible public-repository runner as a workaround.

Other limitations: public GHCR package visibility must be configured, private
package imagePullSecrets are not implemented, the deployment host/Minikube must
remain available, database backup/restore and rollback are operator responsibilities,
and authenticated customer/provider journeys, failure recovery and zero downtime
are unverified. No monitoring/logging stack or paid service was added.

### Initial Task 2.4 image scan results (superseded by follow-up)

Trivy v0.69.3, local vulnerability DB downloaded 2026-12-16, severity
HIGH/CRITICAL, unfixed included, no ignore file or exceptions:

| Image | Initial findings | Final findings | Gate |
| --- | --- | --- | --- |
| Backend runtime | 50 | 9 HIGH, 1 CRITICAL | Failed, release blocked |
| Migration toolchain | 50 | 9 HIGH, 1 CRITICAL | Failed, release blocked |
| Frontend runtime | 105 | 0 HIGH/CRITICAL | Passed |

The frontend required removing unused modules with exact old nginx ABI
requirements, then upgrading nginx to Alpine's 1.28.3-r12 package. A plain
`apk upgrade` or `--available` alone retained the vulnerable server. The configured
proxy does not use GeoIP, image-filter, njs or XSLT modules. Available Debian
updates fixed OS findings and removing npm removed its vulnerable `tar` tree.
The remaining findings are identical in both backend-derived images:

| Scanner CVE | Debian package(s) | Severity | Fixed version in scan |
| --- | --- | --- | --- |
| CVE-2023-45853 | zlib1g | CRITICAL | None reported |
| CVE-2025-69720 | libtinfo6, ncurses-base, ncurses-bin | HIGH | None reported |
| CVE-2026-16742 | libsystemd0, libudev1 | HIGH | None reported |
| CVE-2026-41992 | gzip | HIGH | None reported |
| CVE-2026-54369 | libacl1 | HIGH | None reported |
| CVE-2026-91094 | dpkg | HIGH | None reported |
| CVE-2026-9538 | perl-base | HIGH | None reported |

These are scanner findings, not confirmed application exploitability assessments.
They need upstream remediation or a separately reviewed security disposition.
No finding was silently suppressed and the CI gate remains failing for these
images. Local administrator deployment intentionally tests implementation behavior;
it does not certify the images for automatic publication. No failed scan was
represented as a green release. Every image scan is attempted after successful
builds even when another image scan fails; publishing still requires full success.

## Task 2.4 follow-up — OS vulnerability remediation and personal-repository deployment review

This follow-up supersedes the previous Task 2.4 scan blockers and runner-group
proposal. Earlier stage results remain historical. Work stays on
`feature/cicd-pipeline`; nothing is committed/pushed and the original FYP repo is
unchanged. No runner, GitOps controller, monitoring or logging stack was installed.

### Detailed baseline investigation

The two `/tmp/fixly-trivy-final-{backend,migrate}.json` baseline reports identify
Debian 12.15 OS targets, not npm targets: **10 package findings across 7 CVEs per
image**, 9 HIGH and 1 CRITICAL. The same affected package set is inherited through
the shared `node:24-bookworm-slim` base. `apt-get upgrade` had already installed
available Bookworm updates, so rerunning it could not clear these findings. The
frontend baseline was already zero HIGH/CRITICAL. No application dependency
upgrade is indicated by these remaining reports.

Every reported package/version in both baseline images is listed below. “None”
is the Trivy `FixedVersion` value for this Bookworm target, not a claim that no
other distribution/upstream version has a fix. Links point to Debian's source
advisories checked during this investigation.

| CVE | Reported binary package(s) | Installed version | Bookworm scan fixed version/status | Cause and known upstream/other-release fix |
| --- | --- | --- | --- | --- |
| [CVE-2023-45853](https://security-tracker.debian.org/tracker/CVE-2023-45853) | zlib1g | 1:1.2.13.dfsg-1+deb12u1 | None; will_not_fix; CRITICAL | MiniZip integer/heap overflow; Debian source fix 1:1.3.dfsg-2. Important attribution caveat below. |
| [CVE-2025-69720](https://security-tracker.debian.org/tracker/CVE-2025-69720) | libtinfo6, ncurses-base, ncurses-bin | 6.4-4 (each) | None; affected; HIGH (3 findings) | infocmp stack overflow; Debian unstable source fix 6.6+20251231-1. |
| [CVE-2026-16742](https://security-tracker.debian.org/tracker/CVE-2026-16742) | libsystemd0, libudev1 | 252.39-1~deb12u2 (each) | None; fix_deferred; HIGH (2 findings) | systemd-homed local privilege escalation; Debian unstable source fix 261.2-1. |
| [CVE-2026-41992](https://security-tracker.debian.org/tracker/CVE-2026-41992) | gzip | 1.12-1 | None; fix_deferred; HIGH | Mixed-format LZW/LZH decompression uses stale shared state and can read out of bounds; trixie fix 1.13-1+deb13u1. |
| [CVE-2026-54369](https://security-tracker.debian.org/tracker/CVE-2026-54369) | libacl1 | 2.3.1-3 | None; fix_deferred; HIGH | Path-based ACL functions follow attacker-controlled symlinks; upstream 2.4.0 / Debian unstable 2.4.0-1. |
| [CVE-2026-91094](https://security-tracker.debian.org/tracker/CVE-2026-91094) | dpkg | 1.21.23 | None; fix_deferred; HIGH | Quilt source-package symlink traversal during backup restoration can alter/delete files; unstable fix 1.23.12. |
| [CVE-2026-9538](https://security-tracker.debian.org/tracker/CVE-2026-9538) | perl-base | 5.36.0-7+deb12u4 | None; fix_deferred; HIGH | Archive::Tar trusts large entry sizes, allowing memory exhaustion; upstream Archive::Tar 3.10 / Debian unstable Perl 5.42.3-1. |

These reports use source-package attribution: an entry against `libsystemd0`
does not establish that systemd-homed is installed/reachable, nor does an ncurses
library finding establish use of infocmp in Fixly. Debian specifically explains
that the MiniZip code for CVE-2023-45853 was not built into the affected Bookworm
zlib binary packages; its source status is ignored there. We recorded this
vendor context without adding a suppression, VEX override or exception. Scanner
severity is retained as reported; it is not a proof of application exploitability.

Simply moving to Debian trixie would still leave several listed source-package
issues according to the vendor tables. Installing unstable packages into Bookworm
would mix distribution ABIs. The chosen fix replaces the Debian package set with
a supported, minimal Alpine runtime instead of performing unsafe package surgery.

### Changes and compatibility strategy

`docker/backend.Dockerfile` now pins Node 24 Alpine 3.23 by digest
`sha256:5628fc5dfc8988bba1d56977ef27a39c4d42e3f33f6cf59c207e19e1379c8b35`.
All dependency generation/pruning and runtime/migration stages use that same musl
base, upgrade OS packages and include OpenSSL and CA certificates. No Debian
node_modules/native binaries are copied to Alpine, and no glibc compatibility
shim was introduced. The old dpkg, GNU gzip, ncurses, systemd/udev, ACL and Perl
package set is absent; Alpine's zlib is independently packaged and updated.
No business logic, npm dependency versions or lockfiles were changed.

The existing non-root users, runtime/migration separation, generated Prisma client,
readiness checks, PVC, Secret safeguards and migration/seed implementation remain.
The frontend retains its earlier nginx patch and unused-module removal. All three
images are rebuilt, including frontend, before rescanning.

Prisma documents [Alpine/musl support](https://www.prisma.io/docs/guides/v7/deployment/docker)
and sharp documents [musl prebuilt binaries](https://sharp.pixelplumbing.com/install/).
Support documentation alone is insufficient: `docker/verify-stack.mjs` now hashes
and verifies a synthetic value with bcrypt and converts a generated PNG to JPEG
with sharp inside the actual backend. These checks run for both Compose and
Kubernetes without creating database rows. Migration execution and read-only
Prisma/database checks exercise the shipped adapter/client and schema tooling.

### Deployment architecture decision

The GitHub repository is public, personally owned and free. The proposed
organization/enterprise runner-group access boundary is **unavailable for this
repository**, as confirmed by [GitHub's runner-group scope](https://docs.github.com/en/actions/how-tos/manage-runners/self-hosted-runners/manage-access).
A workflow condition/custom label is not a replacement. We removed the active
self-hosted `deploy` job; all active jobs now run on GitHub-hosted Ubuntu.
`release-ready` reports successful main publication digests and explicitly states
that it is not cluster deployment. The runner service example is retired, and
`k8s/runner/README.md` directs users not to register it.

Recommended free replacement: [Flux pull-based GitOps proposal](GITOPS-PROPOSAL.md).
CI would publish a signed OCI Helm release containing the three image digests;
Flux inside Minikube would pull it using an exact main-workflow trust policy.
Kubernetes credentials stay out of GitHub and the API stays private. The chart
needs ordered/serialized migration hooks and post-deployment tests, with DB/PVC
and existing Secrets outside release ownership. This is a design, not installed
or verified automation. Installing a controller alone would not complete Task 2.4.

### Follow-up scan and application results

All three final multi-stage images were rebuilt. Trivy v0.69.3 refreshed/checked
its DB, and the retained baseline images were rescanned with the **same DB** used
for final images. Severity HIGH/CRITICAL, vulnerability scanner, exit code 1,
unfixed included; no ignore file, suppression or exception was introduced.
The original baseline tags are local only and were not published.

| Image | Before HIGH / CRITICAL | After HIGH / CRITICAL | Final gate |
| --- | --- | --- | --- |
| Backend | 9 / 1 | 0 / 0 | Passed |
| Migration | 9 / 1 | 0 / 0 | Passed |
| Frontend | 0 / 0 | 0 / 0 | Passed |

This continuation starts after the earlier nginx/npm fixes, so its baseline is
10/10/0, not the original 50/50/105. Findings count package/CVE pairs, not unique
CVEs. The sanitized [machine-readable summary](security/task-2.4-trivy-summary.json)
records the baseline/final image IDs, DB timestamps, OS targets, installed/fixed
versions, vendor status, advisory links and counts. Raw local reports are
`/tmp/fixly-security-{backend,migrate,frontend}.json` and the matching
`/tmp/fixly-security-before-*.json`. A passing HIGH/CRITICAL gate does not assert
that every lower-severity issue, application bug or future CVE is absent.

Backend lint/syntax (196 JS files), host unit tests (22), Prisma validation,
client lint/build and admin build passed again. All 22 backend unit tests also
passed **inside the final Node 24 Alpine runtime**, with read-only test sources
and no external network. The client retains its existing >500 kB chunk warning;
there is still no admin lint/test script.

To reproduce a final build/scan after installing the pinned Trivy version:

```bash
docker build --pull -f docker/backend.Dockerfile --target migration -t fixly-migrate:k8s .
docker build --pull -f docker/backend.Dockerfile --target runtime -t fixly-backend:k8s .
docker build --pull -f docker/frontend.Dockerfile -t fixly-frontend:k8s .
for image in fixly-backend:k8s fixly-migrate:k8s fixly-frontend:k8s; do
  trivy image --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed=false --exit-code 1 "$image" || exit 1
done
```

The dependency lockfiles were not changed. Compatibility tests, native probes
and migration execution are the evidence for keeping the application working;
the base-image change is not justified by image size alone.

The Minikube follow-up deployment passed with one ready backend, two ready frontend
replicas, one ready PostgreSQL instance and a completed migration Job. Its full
smoke check passed native bcrypt/sharp operations, non-root services, PostgreSQL
18+/non-superuser Prisma access, 8 categories/51 migrations, SPA/assets,
health/version, anonymous API enforcement, secure logout cookies and Socket.IO
polling/WebSocket. Private before/after comparisons confirmed identical credential
data in all three application Secrets and the same Bound 2 GiB PVC UID.

The running Minikube backend/frontend image contents also matched the scanned
local builds: Docker and CRI root-filesystem layer hashes matched, and live pod
image IDs matched the CRI image records. This avoids treating CRI manifest/config
IDs as interchangeable with Docker image IDs.

Compose follow-up verification also passed after its separate BuildKit rebuild:
all three app images built, the migration service exited successfully, and DB,
backend and frontend became healthy. The expanded Docker smoke test passed,
including bcrypt/sharp, 8 categories/51 migrations, non-root/non-superuser checks,
SPA/assets, authorization/cookie policy, health/version and Socket.IO. Private
before/after comparisons confirmed the database volume name and database/app
credential values were unchanged. No volume deletion/reset or credential rotation
was performed. Docker commands did not touch the unrelated OSRM stack.

Workflow validation with actionlint 1.7.11, Bash/Node script syntax and JSON summary
parsing passed. No app source/dependency/lockfile changes were made. The client
build retains its pre-existing chunk-size warning. Earlier Windows scripts remain
available but were not executed on this Linux host.

Remaining blockers are deployment integration, not the local HIGH/CRITICAL gate:
actual hosted Actions execution and GHCR publication/anonymous package pulls are
unverified because these changes were not committed/pushed. The Flux chart,
controller, signing/trust configuration, ordered migration/test hooks and failure
recovery still need implementation/review and an end-to-end test. Local manual
Kubernetes deployment is verified; automatic GitOps deployment is not. Backend
remains single-replica/Recreate, with expected downtime and no zero-downtime claim.
Authenticated end-user journeys and external email/media delivery are not covered
by these smoke checks. No runner was registered or started.

The exact independently rebuilt Compose backend, migration and frontend artifacts
were also scanned after deployment with the same DB and explicit
`--ignore-unfixed=false --severity HIGH,CRITICAL --exit-code 1`: all three passed
with zero HIGH/CRITICAL findings. Their separate image IDs and results are included
under `compose_rebuilds` in the sanitized scan summary. Thus both local build
paths have actual scan evidence; no assumption of identical build IDs was used.

## Task 2.4 — Flux implementation and local verification (2026-12-17)

This section supersedes earlier design-only and runner statements. Existing
uncommitted work was preserved on `feature/cicd-pipeline`. No commit/push/merge,
original FYP changes, business logic changes or monitoring installation occurred.

Implemented `.github/workflows/cicd.yml` release publication/signing and chart
validation, `k8s/gitops/{tools.sh,prepare.py,install.sh,rbac.yaml,flux.yaml}`,
`k8s/gitops/chart/` and disposable `test-local.py`. `deploy.sh` refuses competing
manual deployments while Flux is active. See [full architecture, commands,
GitHub configuration and recovery](GITOPS-PROPOSAL.md).

### Observed local evidence

| Check | Result and scope |
| --- | --- |
| Helm lint/schema/render | Passed; app-only objects, digest/SHA binding, migration pre-hooks, test hook, single Recreate backend/two frontend replicas |
| OIDC identity policy | Exact main identity accepted; foreign issuer/repository/workflow/branch/PR rejected by policy checks (real GitHub certificate flow unverified) |
| Workflow/static checks | actionlint 1.7.7 passed; Bash syntax, Python compilation, Node hook syntax and git diff whitespace checks passed |
| Negative release inputs | Missing migration, mutable image tag, foreign repository and short source SHA rejected |
| Flux install | 2.8.3; source-controller 1.8.3 and helm-controller 1.5.3, both ready; controller images pinned by digest |
| Production OCI source | Fails closed with GHCR DENIED; no automatic production chart installed |
| Local disposable OCI source | Unsigned chart rejected; same chart accepted after signing with disposable local test key; production OIDC policy never changed |
| Flux reconciliation | Signed fixture installed through source/helm controllers; manual ConfigMap drift repaired |
| Migration failure | Disposable pre-upgrade Job failed; HelmRelease stalled and resource marker remained at old version |
| Failed health test | Resources had updated, but test failure stalled release; no automatic schema rollback/uninstall |
| Recovery | Corrected fixture values triggered successful migration/test and Ready release |
| Hardened controller RBAC | Integration suite rerun after removing upstream cluster-wide bindings; source cannot read app Secrets, helm-controller lacks cluster-admin |
| Release account RBAC | Can patch backend; cannot delete app Secrets/PVCs or create RoleBindings |
| Real chart health Job | Passed on existing local app images/revision overrides: exact expected Deployment specs/readiness, native bcrypt/sharp, DB non-superuser, categories/migrations, HTTP proxy/API, SPA assets, cookie/auth and Socket.IO checks |
| Existing operator smoke | `bash k8s/verify.sh` passed; backend 1/1, frontend 2/2, DB 1/1; PVC Bound; 8 categories, 51 migrations |
| Backup | Private `/tmp/fixly-db-backup-QOJ8ZY28/fixly.dump` created via pg_dump; pg_restore --list passed. Data was not restored; no full restore rehearsal claim |
| Preservation | Integration test compares existing database-url/backend-secrets/PVC object UIDs and resourceVersions before/after; unchanged; no schema/data rollback performed |

The fixture uses temporary HTTP OCI on the private Minikube bridge and a disposable
Cosign key. It copies only app permissions into a separate test namespace; it does
not weaken production source verification. Fixtures are removed on success. Use
`python3 k8s/gitops/test-local.py --cleanup` after diagnosing a failed fixture.
The real chart health script was additionally rendered into a one-off Job using
current local images/revision; this tests the hook but is not a GHCR deployment.
The old completed `migrate` Job is not evidence that a new Flux migration ran.
Actual future schema changes and release artifact consistency still need reviewed
migrations and the real end-to-end main release. Current app manifests were not
rolled by these local fixtures. No claim of authenticated full user-journey testing.

Reproduce:

```bash
bash k8s/gitops/tools.sh
HELM=/tmp/fixly-tools/helm python3 k8s/gitops/prepare.py --check
bash k8s/gitops/install.sh
python3 k8s/gitops/test-local.py
bash k8s/verify.sh
minikube ssh -- sudo crictl stats
docker stats --no-stream minikube
minikube kubectl -- describe node minikube
df -h /
```

No new vulnerability scans were run for this configuration-only continuation;
2026-12-16 local app scan results above remain historical evidence. The Actions
release path still requires fresh successful Trivy scans, without suppressions,
severity changes or ignoring unfixed vulnerabilities.

### Capacity and monitoring readiness

Measured after starting the existing stopped Minikube profile:

- Kubernetes advertises 8 CPUs / 16253140Ki (~15.5GiB) memory, but Docker
  `HostConfig.Memory=4089446400` imposes an actual **3.81GiB** container cap.
  Use the smaller real bound for planning; advertised allocatable is misleading.
- Node requests: 1450m CPU / 972Mi memory; limits: 3100m / 2716Mi. Historical
  unrelated default-namespace demo pods remain untouched and have no requests.
- Flux total requests: 200m / 256Mi, limits 1000m / 1024Mi. CRI snapshot measured
  source ~24.15MB and helm ~30.23MB RAM, ~0.33% of one CPU combined; a point-in-time
  sample, not a load benchmark. Main app backend ~189.7MB, DB ~78.8MB,
  frontend ~16.3MB combined. Docker reported Minikube ~1.697GiB RAM / 3.809GiB.
- Existing DB PVC remains 2Gi Bound. Host filesystem 234G total, 214G used,
  **8.3G free, 97% used** after tool/controller pulls. No pruning occurred.

There is request-level CPU/RAM headroom; current real memory spare is about 2.1GiB,
with migration/test and rollout bursts still to budget. Do not declare monitoring
capacity sufficient yet. Before Prometheus/Grafana/Loki, safely reclaim or add disk
with owner review and increase the existing container's effective memory allocation
(target 8GiB if host headroom permits, preserving this cluster/PVC). Reconcile
Minikube configuration and verify the actual Docker cap afterward; do not delete
and recreate the cluster as a shortcut. Plan a small stack with bounded retention,
explicit resource limits and volume sizes. Monitoring remains unimplemented.

### Backend downtime investigation — minimum safe path

Evidence: `src/Backend/src/app.js` starts Socket.IO and several scheduled workers
inside every HTTP process; no SIGTERM draining exists. `chatSocket.js` uses default
process-local rooms; `liveLocationSocket.js` uses `fetchSockets()` and accesses
`socket.data`, `emit` and `leave`. `bookingRouting.js` has a process-local Map cache.
Kubernetes deliberately runs one backend replica with Recreate. Merely switching
to RollingUpdate/two replicas risks broken polling sessions, lost cross-pod events,
and overlapping background operations.

Minimum safe changes to design/test in a separate application change:

1. Add a Socket.IO-compatible shared adapter supporting remote `fetchSockets`,
   data/emit/leave operations (a PostgreSQL adapter is a candidate to evaluate
   against current Prisma/pg pool budget; Redis adds another service). Confirm
   version support and test all namespaces and authorization. Plain pub/sub room
   broadcasts alone do not cover current remote socket operations.
2. Preserve Engine.IO polling with end-to-end session affinity at the backend
   routing layer. Client-IP affinity at the backend Service sees frontend proxy
   IPs, so it alone cannot guarantee a browser's session if frontend replicas
   change. Use consistent routing/session cookies across proxies, or separately
   review a WebSocket-only client/server change and its compatibility tradeoffs.
3. Inventory schedulers before allowing process overlap. Some email/case/admin
   dispatch code already uses PostgreSQL advisory locks, SKIP LOCKED or persisted
   claims, so it is inaccurate to say every worker is unprotected. Cleanup's
   `cleanupRunning` flag is process-local. Use a single worker process/Deployment
   with scheduler flags, or distributed locking/leases for remaining tasks, and
   test external side-effect/idempotency behavior under concurrent processes.
4. Add graceful SIGTERM readiness withdrawal, stop scheduling new work, drain HTTP
   requests and Socket.IO connections, close DB pools, and bound termination with
   a grace period/preStop strategy. Clients must reconnect and restore authorized
   subscriptions; an existing WebSocket cannot move between pods without reconnect.
5. After those tests, enable at least two ready replicas (200m/256Mi each baseline),
   RollingUpdate maxUnavailable=0/maxSurge=1, compatible expand/contract migrations,
   and load-test rollout/recovery with polling, sockets, notifications and DB jobs.

No app behavior or backend replica strategy was changed here. HTTP availability
can be improved by these changes; uninterrupted existing socket connections across
pod termination must not be promised. Flux does not itself solve application HA.

### Outstanding external acceptance

Follow the runbook's five GitHub steps: preserve branch rules, allow pinned
hosted Actions and scoped package/OIDC permissions, publish all packages publicly,
verify the first main chart signature and migration/test results, then observe a
second main release deploy by polling without manual commands. Verify failed
hosted tests/scans publish no deployable signed chart. Actual GitHub, GHCR,
keyless OIDC verification and unattended production app upgrades are **unverified**.

## GitOps CI installer correction (2026-12-17)

The reported hosted run failed in `Validate GitOps release chart` because
`tools.sh` required unavailable `rg`. The empty pipeline input then caused the
secondary `sha256sum` diagnostic. This is new hosted failure evidence; previous
local results above remain historical and do not establish hosted acceptance.

The fix uses standard `awk` filename selection and explicitly rejects missing or
empty manifests, missing/duplicate artifact entries and malformed hashes before
checksum verification. Flux, Helm and Cosign remain version-pinned and checksum
verified before extraction/installation. Helm still checks its whole manifest.
No chart validation, signature/OIDC policy, scan gate or deployment trust changed.
`python3 k8s/gitops/test-tools.py` now runs in the existing CI chart step.

Local verification of this correction:

- Real `bash k8s/gitops/tools.sh`: passed with network access; all three
  upstream artifact checksums verified and version commands reported Flux 2.8.3,
  Helm 3.19.4 and Cosign 2.6.1. Tools were installed only under `/tmp/fixly-tools`.
- Offline installer regression suite: passed (2 tests, including 18 negative
  subcases across all three tools). Valid real archives install with no `rg` in
  PATH; missing/empty manifests, missing entries, malformed hashes, duplicates
  and mismatches reject the affected tool before installation.
- `bash -n k8s/gitops/tools.sh k8s/gitops/install.sh`: passed.
- Related installer/integration/prepare Python syntax and workflow YAML parsing:
  passed; `git diff --check`: passed. This is not an actionlint rerun.
- `HELM=/tmp/fixly-tools/helm python3 k8s/gitops/prepare.py --check`: passed using
  checksum-verified Helm 3.19.4. Strict Helm lint/schema/render, app-only ownership,
  digest/SHA binding, ordered hooks, invalid release rejection and OIDC policy
  checks all passed. Helm only suggested adding a chart icon.

The restricted environment's first download attempt failed DNS resolution;
network-enabled local verification was then used. No cluster fixtures, app smoke
checks or vulnerability scans were rerun for this installer-only change. No commit
or push was made. A fresh hosted Actions run and real GHCR/OIDC release verification
remain outstanding; local success must not be recorded as hosted success.
