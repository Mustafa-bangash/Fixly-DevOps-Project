# Fixly | Learn Docker first, then record the demo

## Before recording — Learn Docker with Fixly

- A **Dockerfile** is a recipe. Our frontend recipe builds the React website and uses Nginx to serve it.
- An **image** is the package made from that recipe. For PostgreSQL, we use a ready-made image.
- A **container** is a copy of an image that we can start and stop.
- **Docker Compose** reads `docker-compose.yml` and starts the parts together.

**Remember the startup order**

1. `db` starts PostgreSQL to store our data.
2. `migrate` creates or updates the database tables, then stops.
3. `backend` starts the Node.js server that handles requests.
4. `frontend` starts the website that customers and providers see.

**Four services, three keep running.** The fourth finishes its setup job.

## Video part 1 — Start Fixly and show the app

- Open WSL Ubuntu in the Fixly DevOps project folder. Start Docker.
- Before recording, run `node docker/configure.mjs` only if `.env` is missing. Keep passwords off screen.
- Practise once with `docker compose up -d --build --wait`. The first build can take several minutes.
- For a visible start on camera, you can run `docker compose stop` after practice. This stops the local app and keeps its data.

### Step 1 — Start recording and run Fixly

```bash
docker compose up -d --wait
```

- **Look for** the three main services to become healthy and the terminal prompt to return.
- **Say** “One command starts Fixly. The app keeps running in the background while I use this terminal.”
- If it was already running, Compose may simply confirm it's healthy.

### Step 2 — Show the real website

- Open [http://localhost:8080](http://localhost:8080). Show the home page and sign-in screen.
- **Say** “Imagine my tap is leaking. I can use Fixly to find a plumber, compare prices and book the repair.”

### Step 3 — Explain our MVP scope

**Say** “MVP means minimum viable product. For this demo, we took the repair request and booking process from our Fixly final year project.”

1. **Authentication** — Customers and providers sign in to prove who they are.
2. **Authorization** — Fixly checks what each person can do. Only the customer who owns a request can accept an offer for it.
3. **Post a request** — The customer describes the leaking tap and submits the request.
4. **Place a bid** — In our local demo, a provider with a matching skill can bid while admin approval is pending. The provider views the request and offers a price, for example Rs 2,500.
5. **Compare offers** — The customer reviews the bids and can message a provider before choosing.
6. **Ask for a change** — The customer can ask in chat, “Can you include a 30-day warranty?” The provider can revise the warranty on a pending bid in **My Bids**.
7. **Book the repair** — The customer accepts one bid. Fixly creates a confirmed booking.

- For a live walkthrough, use an existing customer account and an email-verified provider account with the matching skill in separate browsers. A fresh database has no demo users.
- The separate admin website is outside this setup. New account verification needs email setup. Photo uploads need upload service credentials.

## Video part 2 — Show Docker

### Step 4 — Count the containers

```bash
docker compose ps -a
```

- **Say** “Docker lets us run each part of Fixly in a separate container. Compose starts them together.”
- Point to the three healthy rows. “The website, backend and database stay running.”
- Point to `migrate`. “It prepared the database tables and stopped. Exit code zero means it succeeded.” The `-a` includes stopped containers.

## Video part 3 — Kubernetes

### Step 5 — Prepare before recording

- **Kubernetes** keeps the number of app copies we ask for running. **Minikube** lets us use Kubernetes on this computer.
- Run `minikube status`. If stopped, run `minikube start` and wait for startup to finish.
- **kubectl** is the command we use to talk to Kubernetes. `--context minikube` selects our local cluster. `-n fixly` shows only Fixly resources.

### Step 6 — Show this one command on camera

```bash
kubectl --context minikube -n fixly get deployments,pods
```

- **Top half** — A deployment tells Kubernetes how many copies to keep running. Read **READY** as “ready copies out of requested copies.”
- **Bottom half** — A pod holds a container in our setup. Point to the two different frontend pod names.
- **Say when ready** “In Docker Compose we ran one copy of the website. Here we asked Kubernetes for two. Two out of two are ready. If one pod fails, Kubernetes works to replace it.”
- The backend and database should each show `1/1`. That's four running Fixly pods. A `Completed` migration has finished its job.

### How the parts fit together

![Fixly architecture showing Docker Compose, Kubernetes, monitoring and the paused Flux deployment](fixly-architecture.png)

| How we run Fixly | Website copies | Backend copies | Databases | Browser port |
|---|---:|---:|---:|---:|
| Docker Compose | 1 | 1 | 1 | 8080 |
| Kubernetes on Minikube | 2 | 1 | 1 | 18080 after forwarding |

- Each setup has its own database. A booking made in one won't appear in the other.
- **Updates** go from GitHub Actions to GitHub Packages. When active, Flux installs releases in Kubernetes.
- **Monitoring** uses Prometheus to collect numbers. Grafana can show them as charts.

### Optional practice after the main command

### Step 7 — Show networking and storage

```bash
kubectl --context minikube -n fixly get services,pvc
```

- **Look for** frontend, backend, db and `postgres-data` marked `Bound`.
- **Say** “Services give the parts stable addresses. The database has storage that stays when its pod is replaced.”

### Step 8 — Open the Kubernetes website

Run in a second terminal and leave it open.

```bash
kubectl --context minikube -n fixly port-forward service/frontend 18080:8080
```

- **Look for** `Forwarding`. Open [http://localhost:18080](http://localhost:18080).
- **Say** “Port 18080 now takes me to the website running in Kubernetes.”

### Step 9 — Check Kubernetes from the first terminal

```bash
bash k8s/verify.sh
```

- **If you see PASS**, say “Our Kubernetes checks reached the app and its database.”

## Video part 4 — Prove monitoring works

### Step 10 — Check which tools are running

```bash
kubectl --context minikube -n monitoring get pods
```

- **Look for** a ready Prometheus server pod before continuing.
- **Say** “Prometheus collects numbers that help us check the system.”

### Step 11 — Show live results

Use a separate terminal and leave it open. Skip this command if Prometheus is already open on port 9090.

```bash
kubectl --context minikube -n monitoring port-forward service/prometheus-server 9090:80
```

- When you see `Forwarding`, open [Prometheus](http://localhost:9090), enter `up` and click **Execute**.
- **Say** “Each row names something Prometheus checks. One means it collected data successfully. Zero means the last attempt failed.”
- Point to `kubernetes-nodes`. “Prometheus successfully collected data from our Kubernetes machine.”
- For a simple count, run `sum(up)`. On 19 December, all seven targets returned `1`. Read the live count on screen.
- Switch to [Grafana](http://localhost:3000/d/fixly-live-pods/fixly-c2b7-pod-resources). If needed, leave `kubectl --context minikube -n monitoring port-forward service/grafana 3000:80` running in another terminal.
- **Say** “Prometheus collects the measurements. Grafana shows how much CPU and memory our two website pods, backend and database use.”

- Show **Alert · Backend metrics**. If it says **FIRING**, say “Prometheus cannot collect the backend measurements. Alertmanager received this warning. The website can still be running.”
- **No data** means we cannot judge the HTTP error rate. **OK** under deployment replicas means the expected copies are available.
- Scroll to **Loki** and point to the latest timestamp. “Alloy collects these website logs. Loki stores them. Each GET /health with 200 shows a successful health check.”
- Before recording, check for recent timestamps. Loki pauses writes if its shared disk reaches the local 93.5% cutoff. Free disk space before restoring the normal 90% setting.

## Video part 5 — Prove automatic checks and releases

### Step 12 — Show a completed GitHub Actions run

```bash
gh run view 50368202577
```

- **Look for** check marks. Open [the same run](https://github.com/Mustafa-bangash/Fixly-DevOps-Project/actions/runs/50368202577) to show tests and security scans, then [Packages](https://github.com/Mustafa-bangash?tab=packages) to show a published version.
- **Say** “GitHub Actions checks proposed changes. When checks pass on main, it also publishes our release.”

### Step 13 — Check automatic deployment

```bash
kubectl --context minikube -n fixly-gitops get helmrelease fixly -o jsonpath='{.spec.suspend}{"\n"}'
```

- **If true**, say “Flux is paused. We published a release, but automatic installation is on hold.”
- If false or blank, run `kubectl --context minikube -n fixly-gitops get helmrelease fixly`. Check **READY** and the version before saying which release is installed.

## After the demo

- To restore approval checks, set `PROVIDER_BID_VERIFICATION_REQUIRED=true` in `.env` and run `docker compose up -d --no-deps --wait backend`.
