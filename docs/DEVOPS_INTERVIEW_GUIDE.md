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
