<div align="center">

# 🛠️ Fixly

**A bidding-based marketplace for home maintenance services**

Post a repair request, compare provider offers, and follow the confirmed job from booking through completion.

[![Client React 19.3.0](https://img.shields.io/badge/Client-React%2019.3.0-087ea4?style=flat-square&logo=react&logoColor=white)](#technology-stack)
[![Express 5.2.1](https://img.shields.io/badge/API-Express%205.2.1-404040?style=flat-square&logo=express&logoColor=white)](#technology-stack)
[![Prisma 7.10.0](https://img.shields.io/badge/Data-Prisma%207.10.0-394868?style=flat-square&logo=prisma&logoColor=white)](#technology-stack)
[![Socket.IO 4.8.4](https://img.shields.io/badge/Realtime-Socket.IO%204.8.4-444444?style=flat-square&logo=socketdotio&logoColor=white)](#security-and-privacy)
[![OSRM 6.0.0](https://img.shields.io/badge/Routing-OSRM%206.0.0-267354?style=flat-square&logo=openstreetmap&logoColor=white)](#optional-road-routing)

[Explore the architecture](#system-architecture) · [Run locally](#local-setup) · [Test on mobile](#https-mobile-testing)

</div>

## Contents

- [Minikube deployment](#task-23-kubernetes-orchestration)
- [Team interview guide](docs/DEVOPS_INTERVIEW_GUIDE.md)

- [Project overview](#project-overview)
- [Capabilities and status](#capabilities-and-status)
- [System architecture](#system-architecture)
- [Service lifecycle](#service-lifecycle)
- [Technology stack](#technology-stack)
- [Repository structure](#repository-structure)
- [Local setup](#local-setup)
- [HTTPS mobile testing](#https-mobile-testing)
- [Security and privacy](#security-and-privacy)
- [Testing and development](#testing-and-development)
- [Documentation](#documentation)
- [Current limitations](#current-limitations)
- [FYP team and academic information](#fyp-team-and-academic-information)

## Project overview

Finding a provider for a home repair can mean repeating the same job description and comparing quotes that give different levels of detail. Fixly puts the request, service area, messages, offers and booking in one workflow. Providers can find relevant work and quote a price in PKR, an estimated arrival time and a proposal. Customers can compare offers alongside provider skills, verification and published ratings.

The marketplace uses **competitive bidding**. Eligible providers respond to a request, and the customer selects one offer. Acceptance records the agreed price and creates a booking for the chosen provider. The booking then supports service tracking, an outcome and an optional verified-booking review. After the service outcome, both participants can agree a revised cash amount, confirm settlement and record a disagreement. See [Cash payment management](docs/development/cash-payment-management.md). Providers may also offer an optional workmanship warranty; accepted terms activate after resolved, customer-confirmed completion and mutually confirmed settlement without an unresolved payment concern. See [Warranty offering and activation](docs/development/warranty-offering-activation.md). Customers can submit warranty claims and assigned providers can respond; accepted claims support mutually agreed revisit appointments, rescheduling and a separate repair journey with optional live location, identity confirmation, private evidence, outcomes and customer-confirmed successful closure. Eligible customers can escalate a claim into a separate warranty dispute, freezing its lifecycle and preserving evidence for future Admin review. See [Warranty claims management](docs/development/warranty-claims-management.md), [Warranty revisit scheduling](docs/development/warranty-revisit-scheduling.md), [Warranty repair tracking](docs/development/warranty-repair-tracking.md) and [Warranty dispute escalation](docs/development/warranty-dispute-escalation.md).

## Capabilities and status

| Role | Implemented | In progress or planned |
| --- | --- | --- |
| **Customer** | Email verification and account recovery, profile, request drafts with media and location, request submission and cancellation within lifecycle rules, offer comparison and acceptance, private messaging, bookings and completed repair history. In the journey preview, customers can follow travel, verify provider identity, and share location by consent. They can confirm completion or raise a concern after the provider reports an outcome, and leave one optional review after an eligible completion. | Detailed lifecycle acceptance is ongoing. Warranty claims, mutual revisit scheduling and separate repair tracking are implemented. Customer warranty dispute escalation is implemented; manual acceptance and Admin dispute review/resolution remain deferred. |
| **Service provider** | Registration and recovery, document and skill submission, verification status, eligible job feed, quote submission, My Bids, messaging, assigned bookings, private before/after repair evidence, service outcome and read-only received reviews. Departure, location sharing and arrival are available for enrolled preview bookings. Accepted warranty claims also support separate scheduled repair tracking and parts agreement records. | After-repair and review camera acceptance is pending. Earnings and payouts are not integrated. |
| **Admin** | The separate Admin API supports staff sign-in and sessions, customer search and account moderation, provider listing, document review, interview scheduling and results, skill assessment and final approval. | The standalone Admin web app is a UI prototype with mock data and local sign-in state. Connecting it to the Admin API and implementing the remaining operational modules are future work. |
| **Native mobile** | The marketplace web app supports mobile browser use and local HTTPS camera and location testing. | React Native and Expo are planned. The repository contains two web applications. |

## System architecture

```mermaid
flowchart LR
    Client["Marketplace web app<br/>Customer and provider"]
    AdminUI["Admin web app<br/>Mock prototype"]
    Map["MapLibre + public map tiles"]
    Cloud["Cloudinary<br/>Uploads and signed delivery"]
    Router["Private OSRM<br/>Pakistan road graph"]
    DB[("PostgreSQL")]

    subgraph Backend["Shared Node.js / Express process"]
        HTTP["Marketplace REST<br/>/api"]
        Realtime["Socket.IO<br/>Chat and booking updates"]
        Prisma["Prisma + PostgreSQL adapter"]
        AdminAPI["Separate Admin Express modules<br/>/api/admin"]
        AdminPG["Restricted Admin pg connection"]

        HTTP --> Prisma
        Realtime --> Prisma
        AdminAPI --> AdminPG
    end

    Client -->|REST| HTTP
    Client <-->|Socket.IO| Realtime
    Client --> Map
    AdminUI -.->|Planned API integration| AdminAPI
    Prisma --> DB
    AdminPG -->|Scoped grants and approved functions| DB
    HTTP -->|Media upload and cleanup| Cloud
    AdminAPI -->|Authorized verification document retrieval| Cloud
    Client -->|Permitted media delivery| Cloud
    HTTP -->|Authorized route coordinates| Router
```

The marketplace and Admin routes share one server process and database. Admin uses its own authentication, permissions and restricted database connection. The dashed line shows the intended integration of the current mock Admin UI. Schema and migration ownership live in [Backend/prisma](Backend/prisma).

## Service lifecycle

```mermaid
flowchart TD
    Draft["Customer creates a service request"]
    Bids["Eligible providers submit bids"]
    Choice["Customer compares offers and accepts one"]
    Booked["Confirmed booking"]
    Journey["Provider starts journey<br/>Optional live location"]
    Arrive["Provider marks arrival<br/>Live sharing ends"]
    Identity{"Customer verifies provider identity"}
    Blocked["Mismatch recorded<br/>Repair start blocked"]
    Before["Provider submits before-repair evidence"]
    Repair["Repair in progress"]
    Outcome["Provider reports outcome<br/>After-repair evidence required"]
    Decision{"Customer decision"}
    Concern["Open concern<br/>Completion blocked"]
    Complete["Completed booking"]
    Review["Optional verified-booking review"]

    Draft --> Bids --> Choice --> Booked
    Booked -->|Development journey preview| Journey
    Journey --> Arrive --> Identity
    Identity -->|Confirmed| Before --> Repair
    Identity -->|Mismatch| Blocked
    Booked -->|Eligible legacy direct start| Repair
    Repair --> Outcome --> Decision
    Decision -->|Raise concern| Concern
    Decision -->|Confirm completion| Complete --> Review
```

Preview enrollment applies to newly accepted bookings while enabled. Existing bookings retain their recorded lifecycle. Confirming completion acknowledges that the service ended, including when the reported repair outcome was partial or unresolved. [Journey enrollment](docs/development/job-journey-tracking.md) · [Completion rules](docs/development/job-completion-evidence.md) · [Provider reviews](docs/development/provider-reviews.md)

## Technology stack

Versions below are resolved from the tracked lockfiles unless otherwise noted. Client and Admin use independent lockfiles.

| Layer | Technology | Purpose |
| --- | --- | --- |
| 🖥️ Web UI | React **19.3.0** client / **19.3.1** Admin, Vite **8.3.4** / **8.3.8** | Marketplace and Admin prototype, with separate dev and build workflows |
| 🎨 Styling and icons | Tailwind CSS **4.3.3** client / **4.3.5** Admin, Lucide React **1.77.0** Admin | Responsive styling and Admin iconography |
| 🧭 Client state and validation | Redux Toolkit **2.13.0**, Zod **4.6.7**, Axios **1.20.0** | Session and application state, form schemas and REST calls |
| ⚙️ API | Node.js **22.12+** on the 22.x line for local setup, Express **5.2.1**, tsx **4.23.15** | REST services and the development runner |
| 🗄️ Persistence | PostgreSQL **18+** with UTF-8, Prisma **7.10.0**, pg **8.23.1** | Marketplace data, migrations and the restricted Admin database connection |
| 🔄 Real-time | Socket.IO and client **4.8.4** | Private chat and booking/location notifications |
| 🗺️ Maps and routing | MapLibre GL JS **6.19.0**, OpenFreeMap tiles, OSRM **6.0.0** | Map rendering and optional private road routes, distance and ETA |
| 📸 Media | Cloudinary SDK **2.11.0**, Sharp **0.35.5**, Multer **2.4.0**, FFmpeg / ffprobe | Storage, file upload handling, image decoding and request video processing |
| ✉️ Email | Brevo transactional HTTP API | Verification and password recovery email, plus customer moderation notifications |
| 🧪 Test tooling | Node.js test runner, PGlite **0.4.3**, disposable PostgreSQL | Client and API behavior, selected embedded database checks, real transaction and permission tests |

## Repository structure

```text
Fixly/
├── Backend/
│   ├── .env.example
│   ├── prisma7.config.ts
│   ├── prisma/                      # Schema, migrations, seeds and Admin grants
│   ├── src/
│   │   ├── app.js                   # HTTP and Socket.IO startup
│   │   ├── createApp.js             # Express route composition
│   │   ├── controllers/
│   │   ├── routes/
│   │   ├── services/
│   │   └── admin/                   # Separate auth, customers and providers modules
│   │       └── test/
│   ├── test/                        # Marketplace API and PostgreSQL suites
│   ├── docs/                        # API and Admin module guides
│   └── developer-notes/
├── Frontend/
│   ├── Fixly-Client/
│   │   ├── .env.example
│   │   ├── src/                     # Customer and provider web application
│   │   └── test/
│   └── Fixly-Admin/
│       └── src/                     # Admin web prototype and mock data
├── infrastructure/
│   └── osrm/                       # Compose, graph setup, updates and verification
├── docs/
│   └── development/                 # Marketplace workflow and feature guides
└── README.md
```

## Local setup

### 1. Install prerequisites and dependencies

Use Node.js 22.12 or later on the 22.x release line, npm, and a local PostgreSQL 18+ UTF-8 server with `psql`, `createuser` and `createdb`. Install FFmpeg and ffprobe on `PATH` to exercise request video uploads. Prepare your own Cloudinary account for media and a Brevo API key with an authorized sender for email flows. Docker Engine and Compose v2 are needed only for local OSRM.

From the repository root:

```sh
npm --prefix Backend ci
npm --prefix Frontend/Fixly-Client ci
npm --prefix Frontend/Fixly-Admin ci
cp Backend/.env.example Backend/.env
cp Frontend/Fixly-Client/.env.example Frontend/Fixly-Client/.env
```

For an existing setup, edit its local environment files in place. Keep secrets out of version control and use one assignment per variable, including `JWT_SECRET`.

### 2. Set up PostgreSQL and environment variables

Run these commands with a local PostgreSQL administrator that can create roles and databases. The first prompts for a password for the new development login.

```sh
createuser --pwprompt fixly_dev
createdb --owner=fixly_dev fixly_db
```

Set the following values in `Backend/.env`. Replace illustrative values with local configuration. Percent-encode special characters in database URL credentials.

```dotenv
NODE_ENV=development
PORT=5000
FIXLY_BIND_HOST=127.0.0.1
DATABASE_URL=postgresql://fixly_dev:replace-with-url-encoded-password@127.0.0.1:5432/fixly_db
JWT_SECRET=replace-with-a-locally-generated-secret
JWT_EXPIRES_IN=7d
CLIENT_URL=http://localhost:5173
CLOUDINARY_CLOUD_NAME=your-cloud-name
CLOUDINARY_API_KEY=your-cloudinary-key
CLOUDINARY_API_SECRET=your-cloudinary-secret
BREVO_API_KEY=your-brevo-key
BREVO_SENDER_EMAIL=verified-sender@example.invalid
BREVO_SENDER_NAME=Fixly
```

Generate a local JWT secret privately with `node -e "console.log(require('node:crypto').randomBytes(32).toString('base64url'))"`. In `Frontend/Fixly-Client/.env`, set `VITE_API_URL=http://localhost:5000`. An optional `VITE_SERVICE_MAP_STYLE_URL` overrides the default OpenFreeMap style. Leave the Admin settings blank until the Admin API is provisioned.

<details>
<summary>Optional marketplace settings</summary>

| Variable | Use |
| --- | --- |
| `EMERGENCY_BIDDING_DURATION_MINUTES` | Emergency bidding duration. Default 15, accepted range 15–30 minutes. |
| `JOB_JOURNEY_PREVIEW_ENABLED` | Set to `true` with `NODE_ENV=development` before accepting a new bid to enroll the booking. |
| `PROVIDER_BID_VERIFICATION_REQUIRED` | Keep the default strict policy. The [verification policy](docs/development/provider-bid-verification-policy.md) describes the local override. |
| `BOOKING_OSRM_URL` | Optional private routing origin. Leave blank for tracking without road routes or ETA. |
| `AUTH_COOKIE_SECURE` | Set to `true` when using the HTTPS mobile proxy. |

</details>

### 3. Apply migrations and seed service categories

From the repository root:

```sh
cd Backend
npx prisma validate --config prisma7.config.ts
npx prisma migrate deploy --config prisma7.config.ts
npx prisma generate --config prisma7.config.ts
npx tsx prisma/seedCategories.js
```

The category seed is guarded for development on loopback PostgreSQL port **5432**, database **`fixly_db`**. It inserts missing canonical categories and preserves existing entries. Review aliases such as Electrical before seeding because Electrician can be added alongside them.

### 4. Start the backend and both web apps

Use separate terminals from the repository root.

| Application | Command | Local address |
| --- | --- | --- |
| Express and Socket.IO | `cd Backend && npm run dev` | `http://localhost:5000` |
| Marketplace web | `cd Frontend/Fixly-Client && npm run dev -- --strictPort` | `http://localhost:5173` |
| Admin prototype | `cd Frontend/Fixly-Admin && npm run dev -- --host 127.0.0.1 --strictPort` | `http://127.0.0.1:5174` |

Use the exact marketplace origin configured in `CLIENT_URL` so the browser, CORS and Socket.IO agree. The [Admin prototype source](Frontend/Fixly-Admin/src/context/AdminContext.jsx) uses demo sign-in state and sample data. Use synthetic data when exploring it. The prototype requires no frontend environment file.

<details>
<summary>Provision the separate Admin API locally</summary>

The Admin API is optional for the marketplace setup. Its health endpoint is `/api/admin/health`. Authenticated endpoints require explicit staff provisioning and restricted PostgreSQL access. Run these steps only against your local development database.

1. If provisioning Admin on a fresh database, create its PostgreSQL **login** before running migrations. Use the name `fixly_admin_auth_runtime` with a privately chosen password, no role memberships, and no elevated attributes. On PostgreSQL setups where `PUBLIC` can create objects in the `public` schema, revoke that grant as the schema owner on the disposable local database. The runtime login must have neither schema creation privileges nor direct access to the marketplace `User` table.
2. After migrations, apply the grant files from `Backend` as the migration object owner. If the runtime role was created after migrations, also apply the scoped `GRANT EXECUTE` from the [customer moderation migration](Backend/prisma/migrations/20261121000100_customer_moderation/migration.sql) as its function owner. Use the local owner connection and enter its password when prompted.

   ```sh
   for grants in admin-auth-grants admin-customer-read-grants admin-customer-search-grants \
     admin-provider-read-grants admin-provider-document-review-grants \
     admin-provider-interview-grants admin-provider-approval-grants; do
     psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -U fixly_dev -d fixly_db -f "prisma/${grants}.sql" || break
   done
   ```

3. Set `ADMIN_FRONTEND_ORIGIN=http://127.0.0.1:5174` for the approved local test origin, and set `ADMIN_DATABASE_URL=postgresql://fixly_admin_auth_runtime:replace-with-url-encoded-password@127.0.0.1:5432/fixly_db`. Set `ADMIN_AUTH_KEY` to a generated 32-byte base64url value. The database host, port and name must match `DATABASE_URL`. `ADMIN_TRUSTED_PROXY_IPS` is optional and accepts exact trusted IPs.
4. Use a trusted local operator to provision a verified `ADMIN` user and the matching enabled `AdminStaff` row, with normalized email, dedicated bcrypt password hash, `admin:access`, and the required feature permissions. The optional `npx tsx prisma/seedAdmin.js` can create the underlying local `User` using privately supplied `ADMIN_FULL_NAME`, `ADMIN_EMAIL`, `ADMIN_PHONE` and `ADMIN_PASSWORD`. The separate staff password material can be generated privately with `node src/admin/scripts/password-material.js`.
5. For optional service catalog access, provision the distinct `fixly_admin_catalog_runtime` login, install `prisma/admin-service-catalog-grants.sql` as owner, and set `ADMIN_CATALOG_DATABASE_URL` for the same database target. Configure both PostgreSQL bind parameter logging limits to zero and assign catalog permissions explicitly. [Service catalog and rollout](Backend/docs/Module-4.3-Service-and-Category-Management/Feature-01-Service-Category-and-Subcategory-Management.md)
6. Restart Express and exercise `/api/admin/auth/session` and the authorized feature endpoints with an API client. The prototype browser UI does not use these endpoints. [Admin authentication and staff provisioning](Backend/developer-notes/admin-authentication-implementation.txt) · [Admin feature permissions](Backend/docs/Module-4.2-Service-Provider-Management/Feature-04-Provider-Skill-and-Final-Approval.md)

</details>

### Optional road routing

On Linux or WSL with Docker access, follow the [OSRM runbook](infrastructure/osrm/README.md) for system requirements and disk space. From the repository root:

```sh
(cd infrastructure/osrm && ./setup.sh && ./verify.sh)
```

The scripts prepare a Pakistan road graph and bind OSRM to `127.0.0.1:5001`. Set `BOOKING_OSRM_URL=http://127.0.0.1:5001` and restart Express. Location sharing remains available when routing is disabled or unavailable.

## HTTPS mobile testing

Use a trusted LAN, a disposable booking, and the development computer's LAN IPv4 address. Both devices must be on the same network. The phone must trust the local CA, and the certificate must include the selected IP in its subject alternative names. Install `mkcert` or use your organization's local CA. With `mkcert`, set these variables to match your setup:

```sh
# Replace the documentation address with your development computer's LAN IP.
export FIXLY_LAN_IP=192.0.2.10
export FIXLY_CERT_DIR="$HOME/.local/share/fixly-certs"
mkdir -p "$FIXLY_CERT_DIR"
mkcert -install
mkcert -cert-file "$FIXLY_CERT_DIR/fixly.pem" -key-file "$FIXLY_CERT_DIR/fixly-key.pem" "$FIXLY_LAN_IP" localhost 127.0.0.1
```

Use `mkcert -CAROOT` to locate `rootCA.pem`. Install that certificate as a trusted user CA on the test phone. Keep the CA private key and the server key on the development computer. Set the same `FIXLY_LAN_IP` in both terminals and export `FIXLY_CERT_DIR` in the frontend terminal if it differs from the default.

```sh
# Backend terminal, from Backend
PORT=5000 FIXLY_BIND_HOST=127.0.0.1 NODE_ENV=development JOB_JOURNEY_PREVIEW_ENABLED=true \
  CLIENT_URL="https://${FIXLY_LAN_IP}:5173" AUTH_COOKIE_SECURE=true npm run dev
```

```sh
# Frontend terminal, from Frontend/Fixly-Client
npm run dev:https -- --host "$FIXLY_LAN_IP"
```

Open `https://<your-LAN-IP>:5173` in Android Chrome. Sign in again on that HTTPS origin. Allow camera access when using **Take a photo**, and allow location access after choosing **Share My Location**. Vite serves the client and proxies `/api` and `/socket.io`, including WebSocket upgrades, to Express at `127.0.0.1:5000`. Allow LAN access to port **5173** and leave Express and OSRM on loopback. If the LAN IP changes, update the binding and origin and use a certificate covering the new IP. [Mobile tracking walkthrough](docs/development/live-location-tracking.md#optional-https-testing-on-android) · [Camera acceptance notes](docs/development/evidence-form-state-fix.md)

## Security and privacy

| Area | Implemented safeguards |
| --- | --- |
| **Marketplace access** | Role and ownership checks on REST and Socket.IO; verified-account and token-version checks; HttpOnly JWT session cookies with SameSite=Lax and Secure in HTTPS mode; exact frontend origin for credentialed requests. |
| **Admin access** | Separate staff sessions and credentials, explicit permissions, CSRF and origin checks, restricted PostgreSQL role, scoped reads and audited review or moderation operations. |
| **Real-time** | Messages persist before authorized broadcast. Journey and location notifications prompt participants to fetch a fresh authorized REST snapshot. Reconnect and polling recover missed updates. |
| **Media** | Cloudinary handles uploads. Sharp validates evidence and review image contents. Repair evidence and verification documents use authenticated storage with authorized delivery. Published review photos use a separate authenticated namespace and short-lived signed URLs. Review feeds omit customer contact details, precise booking locations and private repair evidence. |
| **Location** | Sharing is opt-in and booking-scoped. The active consent lease and latest usable fix expire. Arrival ends live sharing. The private OSRM router receives route coordinates without participant identity. |

[Pre-bid messaging](Backend/docs/pre-bid-messaging.md) · [Private repair evidence](docs/development/repair-progress-evidence.md) · [Location privacy](docs/development/live-location-tracking.md)

## Testing and development

Run focused suites for the areas you change. From the repository root:

```sh
(cd Frontend/Fixly-Client && node --test test/bookings.test.js test/liveLocation.test.js test/httpsMobile.test.js test/providerReviews.test.js)
(cd Frontend/Fixly-Client && npm run lint && npm run build)
(cd Frontend/Fixly-Admin && npm run build)
(cd Backend && npx prisma validate --config prisma7.config.ts)
(cd Backend && npx tsx --test test/customerOffers.test.js test/completedHistory.test.js)
(cd Backend && node --test src/admin/test/app.test.js src/admin/test/auth.test.js src/admin/test/providers.test.js)
python3 infrastructure/osrm/test-runtime.py
```

Backend tests cover authorization, state transitions, concurrency, database constraints and privacy. Use migrated **disposable PostgreSQL databases** for the real booking, bidding, location, evidence, review and Admin integration suites. Their feature guides document the fixture environment variables and database names. Selected tests mock Cloudinary or email. The frontend tests exercise web state and API boundaries. The OSRM runtime suite stubs Docker and HTTP, while `verify.sh` checks a running router.

For changes to persistence, review the Prisma schema and additive migrations together, validate the schema and regenerate the client. For changes to user flows, run the relevant API and frontend suites and record actual device or browser acceptance separately. Keep request fixtures, credentials and private media outside the repository.

## Documentation

| Topic | Guide |
| --- | --- |
| Request creation and location | [Repair request integration](Frontend/Fixly-Client/docs/repair-request-integration.md) · [Service location selection](docs/development/service-location-selection.md) |
| Discovery, bidding and booking | [Provider job feed](Backend/docs/provider-job-feed.md) · [Bid submission](docs/development/provider-bid-submission.md) · [Offer acceptance](docs/development/customer-bid-acceptance-backend.md) · [Confirmed booking](docs/development/confirmed-booking-frontend.md) |
| Journey through completion | [Live tracking](docs/development/live-location-tracking.md) · [Arrival and identity](docs/development/provider-arrival-verification.md) · [Completion and evidence](docs/development/job-completion-evidence.md) |
| Reviews and camera | [Provider reviews](docs/development/provider-reviews.md) · [Evidence form state and camera](docs/development/evidence-form-state-fix.md) |
| Admin and routing | [Customer management](Backend/docs/Module-4.1-Customer-Management) · [Provider management](Backend/docs/Module-4.2-Service-Provider-Management) · [OSRM runbook](infrastructure/osrm/README.md) |

## Current limitations

- The journey is a development preview and full manual lifecycle acceptance is ongoing. Android Chrome before-repair inline capture, preview persistence and a successful **Start Job** were confirmed by the project maintainer. After-repair and review camera acceptance are pending.
- A full browser reload ends an in-memory photo draft. Camera and geolocation require a secure origin and user permission. Routing uses the Pakistan road extract and does not provide live traffic.
- The Admin browser UI is a prototype. Online payments, commission collection, provider payouts, review moderation and replies, Admin warranty-dispute resolution, and normal booking dispute resolution are outside the implemented marketplace workflow.
- Socket.IO broadcasting and route caching are process-local. Multi-instance coordination and production rollout require separate work.

## FYP team and academic information

Verified team names, student identifiers, institution, program, and supervisor details are unavailable in the repository documentation. This section is reserved for approved academic attribution.

Warranty claims implementation and deployment: [Warranty claims management](docs/development/warranty-claims-management.md).

Warranty revisit scheduling implementation and deployment: [Warranty revisit scheduling](docs/development/warranty-revisit-scheduling.md).

Warranty repair architecture, APIs, migrations and verification: [Warranty repair tracking](docs/development/warranty-repair-tracking.md).

Warranty dispute rules, private evidence, migration and future Admin requirements: [Warranty dispute escalation](docs/development/warranty-dispute-escalation.md).


## DevOps Phase-2 readiness

See [Phase-2 implementation, verification and security findings](docs/PHASE-2-READINESS.md).

## Task 2.2: Docker containerization

Requirements: free Docker Engine (or a free Docker Desktop license where eligible),
Docker Compose v2 with health-conditioned dependencies, internet access for initial
image/package downloads, and Node.js 22+ only for the optional configuration/smoke
scripts. No paid service is required to build and start the stack.

From this repository root, generate local secrets without printing them:

```sh
node docker/configure.mjs
docker compose config --quiet
docker compose up --build
```

The configuration helper creates an ignored `.env` with mode 0600 and refuses to
overwrite an existing file. Alternatively copy `.env.docker.example` to `.env`
and fill all three required values using independent `openssl rand -hex 32`
outputs. Keep `APP_DB_PASSWORD` URL-safe (hex is recommended). Never use an existing
host database URL: Compose explicitly targets its own `db/fixly_docker` database.
Do not commit `.env`, publish `docker compose config` output, or expose Docker
inspection output containing runtime environment secrets.

Open **http://localhost:8080**. The same frontend serves both customers and providers.
For detached startup use `docker compose up -d --build --wait`. If port 8080 is
occupied, set both `FRONTEND_PORT` and `CLIENT_URL` in `.env` to the new port/origin.

### Services and startup

| Service | Purpose | Exposure |
| --- | --- | --- |
| `db` | PostgreSQL 18, dedicated `postgres_data` volume | Internal database network only |
| `migrate` | One-shot Prisma migrations and idempotent category seeding | No published ports |
| `backend` | Express on Node.js 24, generated Prisma Client | Internal port 5000 |
| `frontend` | React production assets served by non-root Nginx | `127.0.0.1:8080` |

Compose waits for PostgreSQL health, then successful migration/seeding, then backend
health before starting Nginx. The init job exits with code 0 on success; it is not
supposed to remain running. Migration failure blocks backend startup. PostgreSQL 18+ with UTF-8 is required by the existing catalog migration. The
named volume is mounted at `/var/lib/postgresql`, matching the official
[PostgreSQL 18 image layout](https://hub.docker.com/_/postgres). Fresh volumes
receive all existing SQL migrations via `prisma migrate deploy`; no `db push`,
reset or migration-history rewriting is used. The seed invokes the existing
`seedCategories` transaction to add eight canonical categories without overwriting
existing rows. The Docker wrapper restricts its target to `db/fixly_docker`; the
original seed CLI's localhost restrictions remain intact.

Both application images use multiple build stages, lockfile installs and non-root
runtime users. The backend runtime keeps production dependencies and the generated
client; development tooling/migrations live in the separate migration image.
Dockerfile-specific ignore files limit each context to the relevant application.
The Admin frontend, OSRM, developer notes, tests, host dependencies, generated
output and environment files are excluded from the build contexts. Prisma-generated
TypeScript runs with Node 24's native type stripping. No application source bind
mounts or existing host databases are used.

Nginx supports React deep links, same-origin `/api/` forwarding, Socket.IO polling
and WebSocket upgrades, plus `/health` and `/version` forwarding. `/nginx-health`
is a static Nginx liveness endpoint. Existing upload limits are respected by the
proxy's body-size ceiling; upstream authorization and file validators still apply.
The existing Express IP policy is unchanged, so anonymous rate limits behind this
single proxy share its address. Multi-user Internet deployment needs a separately
reviewed trusted-proxy/rate-limit design rather than enabling blanket trust.

### Authentication and optional free services

The runtime uses `NODE_ENV=production`; existing HttpOnly, SameSite=Lax and Secure
cookie policy is preserved. Use the documented `localhost` origin for local browser
testing (browsers commonly treat localhost as trustworthy). HTTP on a LAN IP or
ordinary domain is insufficient for Secure cookies. Internet/LAN deployment must
terminate HTTPS with a certificate, keep `CLIENT_URL` equal to the actual browser
origin, and restrict access appropriately. This Compose setup binds only loopback;
it does not provision TLS or a public ingress.

No email verification or provider approval bypass is enabled. For full registration,
OTP verification and password recovery, supply a Brevo free-account key and verified
sender in `.env`. Uploads require a Cloudinary free-account configuration. Leaving
these values blank still allows stack health, static UI, database and Socket.IO
checks; relevant user actions fail closed with their existing errors. Category
seeding creates no users or approved providers. The separate Admin deployment is
out of scope, so provider review/approval still requires the existing authorized
administration workflow. No OSRM container is deployed; the app retains its existing
no-road-routing fallback. Maintenance email campaigns remain disabled by default.

### Verification and lifecycle

```sh
docker compose ps --all
node docker/verify-stack.mjs
curl --fail http://localhost:8080/health
curl --fail http://localhost:8080/version
# Inspect startup and migration logs (avoid sharing logs containing private data).
docker compose logs migrate backend frontend
# Stop only this project. The database volume is retained.
docker compose down
# Subsequent startup uses that retained database and pending migrations only.
docker compose up -d --build --wait
```

The non-destructive smoke script uses read-only database queries and checks non-root users, Prisma database connectivity and
non-superuser login, applied migrations, category seed, SPA routes/assets,
unauthenticated API enforcement, cookie security flags, diagnostics, and Socket.IO polling/WebSocket
handshakes. To test another isolated project/origin set `COMPOSE_PROJECT_NAME` and
`FIXLY_TEST_ORIGIN` for the script. Test details and results are recorded in
[PHASE-2-READINESS.md](docs/PHASE-2-READINESS.md).

The volume survives container recreation and `down` without `--volumes`. Keep the
same `.env` passwords while reusing it: PostgreSQL init scripts only run on an empty
volume, so changing `.env` does not rotate database passwords. Back up data before
schema changes. Never run volume-removal/prune commands against databases you need.
The Compose project name scopes all containers, networks and volumes; the default
is `fixly-phase2`, overridable using `docker compose -p YOUR_UNIQUE_NAME ...`.

## Task 2.3 Kubernetes orchestration

Run from this DevOps repository root in PowerShell with Docker Desktop running,
Node 22.12+ and kubectl. Use a private local Minikube profile with the default
storage provisioner. The scripts explicitly target context `minikube` and namespace
`fixly`. Keep port 8080 free for the browser.

```powershell
minikube start -p minikube --driver=docker --cpus=2 --memory=3072
kubectl --context minikube get nodes,sc
powershell -NoProfile -ExecutionPolicy Bypass -File .\k8s\deploy.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\k8s\verify.ps1
kubectl --context minikube -n fixly port-forward svc/frontend 8080:8080
```

Leave the last command running and open http://localhost:8080. In a second shell
run `Invoke-RestMethod http://localhost:8080/health` and
`Invoke-RestMethod http://localhost:8080/version`. Ctrl+C stops the forward.
The frontend NodePort is also reachable from the node network. Windows Docker
networking can hide the node IP, so prefer the forward for the configured origin
and Secure cookies. Keep the cluster private. There is no TLS ingress.

Deployment builds the existing Docker targets, loads local images, prepares
configuration, waits for PostgreSQL and runs the migration/seed Job before
deploying Express and Nginx. Run one deployment at a time. To reapply with
unchanged images already loaded, append `-SkipBuild -SkipLoad` to deploy.ps1.
The script replaces the finished Job and refreshes application pods. Expect a
short API interruption. Keep one backend because workers and sockets are local
to each process. **Zero-downtime deployment is still pending.** Only the
frontend rolls between replicas. Authenticated customer and provider journeys
remain untested on Minikube. See [readiness notes](docs/PHASE-2-READINESS.md).

First deployment creates ignored `.env.k8s` with fresh credentials separate from
Compose. Keep it private and backed up with the database. For optional email and
media, fill its Brevo and Cloudinary fields with free-tier credentials and redeploy.
Never change the generated passwords against an initialized volume. Secrets are
accessible to authorized cluster readers. Never share secret dumps. Back up before
schema changes. Use `minikube stop` to pause the whole local cluster. Deleting the
namespace, PVC or profile can destroy the database.

## Task 2.4 — CI/CD and Flux continuous deployment

Implemented locally on `feature/cicd-pipeline` (2026-12-17), without committing,
pushing or merging. The [implementation and operator runbook](docs/GITOPS-PROPOSAL.md)
contains exact GitHub setup, trust policy and recovery commands. Earlier scan and
pipeline results are retained in [Phase 2 readiness](docs/PHASE-2-READINESS.md).

Protected main → GitHub-hosted tests/builds → unchanged Trivy HIGH/CRITICAL gate
(unfixed included) → GHCR images → one versioned Helm chart binding all three
image digests and source SHA → GitHub OIDC/Cosign signature → Flux pulls and
verifies → migration hook → app rollout → release health test. No automated Git
commits, self-hosted runners, incoming cluster API, PAT or Kubernetes credentials
in Actions are required. Public packages permit anonymous cluster pulls.

Flux 2.8.3 source/helm controllers are running in `fixly-gitops`, with digest-pinned
images and namespace-scoped controller permissions. The application chart uses a
restricted release account; PostgreSQL, its PVC, app config and existing Secrets
remain externally owned. Migration failure blocks workload changes. Health failure
marks the release failed; automatic uninstall/schema rollback/retry is disabled.
Backend remains one replica/Recreate, so deployments have downtime.

```bash
bash k8s/gitops/tools.sh
export PATH=/tmp/fixly-tools:$PATH
HELM=/tmp/fixly-tools/helm python3 k8s/gitops/prepare.py --check
bash k8s/gitops/install.sh
python3 k8s/gitops/test-local.py
minikube kubectl -- -n fixly-gitops get ocirepositories,helmreleases
flux reconcile source oci fixly-release -n fixly-gitops --context=minikube
flux reconcile helmrelease fixly -n fixly-gitops --context=minikube
bash k8s/verify.sh
```

Run bootstrap only against the existing configured Minikube. `deploy.sh` now
requires Flux suspension before operator recovery to avoid competing writers.
Local tests verified unsigned-source rejection, signed fixture acceptance, Flux
installation/drift repair, migration-before-update failure behavior, failed health
tests and corrected-release recovery. The actual chart health hook passed against
the current local app images: native modules, DB access, 8 categories, 51 migrations,
SPA/assets, health/version, authorization/cookies and Socket.IO.

**Not yet verified:** hosted Actions execution, public GHCR publication, real
GitHub OIDC signatures and automatic main-to-cluster app updates. The production
source currently reports GHCR DENIED until the new chart package is published and
public. The app remains healthy at `http://192.168.49.2:31255`.

Manual GitHub setup after reviewing/merging normally: retain main protections and
required checks; require PR `validate` and `pr-images`; allow the pinned Actions
and explicit package/OIDC permissions; make all three image packages plus
`fixly-devops-project-charts/fixly-app` public and grant this repository package
Write access if not inherited. Add no secrets. Then verify a first main release,
and observe a second reviewed main release deploy on the polling interval without
manual reconciliation. See the [exact five-step checklist](docs/GITOPS-PROPOSAL.md#exact-manual-github-configuration-not-performed).

Capacity: Flux reserves 200m CPU/256Mi RAM total and measured about 54MB RAM.
All node requests total 1450m/972Mi, but **Docker actually caps Minikube at 3.81GiB**,
although Kubernetes advertises host memory. Observed cluster usage was 1.70GiB;
host disk is 97% full (about 8.3GiB free). CPU/memory requests leave room for a small
future stack, but disk and real container memory need addressing before promising
Prometheus/Grafana/Loki capacity. No monitoring was installed. Business logic and
the original FYP repository were not modified in this continuation.
