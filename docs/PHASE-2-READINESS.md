# DevOps Phase-2 readiness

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
