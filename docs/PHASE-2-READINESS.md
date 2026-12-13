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
- The infrastructure directories contain placeholders, not deployable Docker,
  Kubernetes, CI workflow or monitoring configuration. Those implementations are
  still deployment blockers, along with external secret provisioning, database
  setup/migrations and deployment integration verification.
- The client large-chunk warning remains a performance follow-up. Production
  liveness does not establish database readiness. No deployment was attempted.

The initial full-source staged whitespace check also reported pre-existing trailing
whitespace/blank EOF lines in application files and migrations. These cosmetic
findings were left unchanged to avoid unrelated source edits.
