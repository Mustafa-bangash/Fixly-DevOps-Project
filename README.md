Fixly DevOps MVP
Fixly helps customers book home repairs. This repository packages the website, API and database with Docker, runs them on local Kubernetes and monitors them with Grafana.

Run Fixly · Kubernetes · Monitoring · Dashboard evidence · CI/CD
What you can demonstrate
1. Customers and providers sign in. Each role has permission to perform different actions.
2. A customer posts a repair request, such as a leaking tap.
3. A provider with the matching skill views the request and submits a bid.
4. The customer compares offers and can ask for changes in chat. The provider can revise the warranty on a pending bid.
5. The customer accepts one bid and Fixly creates a booking.

Choose Docker Compose for the quickest way to try the website. Choose Minikube to demonstrate Kubernetes and monitoring. Each setup has its own database. The links below open on the computer running Fixly. A public evaluator URL is still pending.
1. Run Fixly with Docker Compose
Use Ubuntu or WSL Ubuntu with Git, Docker running, Docker Compose v2 and Node.js 22.12 or newer. Run all commands from the repository root after cloning.
git clone https://github.com/Mustafa-bangash/Fixly-DevOps-Project.git
cd Fixly-DevOps-Project
First run only — Create local database passwords and a signing key. Skip this command if you already have a .env file.
node docker/configure.mjs
The home page and health checks work with the generated settings. For the full account flow, edit .env before starting.
Feature	Settings
Email verification and password recovery	BREVO_API_KEY and a verified BREVO_SENDER_EMAIL
Photo uploads	CLOUDINARY_CLOUD_NAME, CLOUDINARY_API_KEY, CLOUDINARY_API_SECRET
Keep credentials private. A new database contains service categories but no test users. By default, bidding requires an approved provider profile and matching approved skill. The separate admin website is outside this MVP. Prepare an approved test provider before recording.

Start the app — The first build may take several minutes.
docker compose up -d --build --wait
docker compose ps -a
Open Fixly and backend health. Expect {"status":"ok"}.
Service	Purpose	Expected status
frontend	Nginx serves the React website	Healthy
backend	Node.js and Express handle requests	Healthy
db	PostgreSQL stores application data	Healthy
migrate	Prepares database tables and service categories	Exited (0) means success
- After editing .env, run docker compose up -d --wait to apply changes.
- Run node docker/verify-stack.mjs to check the default setup. Look for PASS.
- If startup fails, inspect docker compose logs --tail=50 migrate backend privately.
- Stop with docker compose stop. Restart with docker compose up -d --wait. Your database volume stays in place.
<details>
<summary>Local classroom demo without an admin approval account</summary>For a private demo only, create compose.demo.yaml alongside docker-compose.yml with these contents.
services:
  backend:
    environment:
      PROVIDER_BID_VERIFICATION_REQUIRED: "false"
Apply it to the running backend with docker compose -f docker-compose.yml -f compose.demo.yaml up -d --no-deps --wait backend. An email-verified provider with a matching pending skill can now bid, and the customer can accept. The default verification script expects strict approval, so run it before applying this override.

To restore approval checks, remove any PROVIDER_BID_VERIFICATION_REQUIRED=false line from .env and run docker compose up -d --no-deps --force-recreate --wait backend. Keep this override off public servers.
</details>2. Run Fixly on Kubernetes
Install Minikube and kubectl in addition to the tools above. Keep Docker running. You can skip the Compose startup if you only want Kubernetes.

First deployment — Start the cluster, build the images, prepare the database and deploy the app.
minikube start -p minikube --driver=docker
bash k8s/deploy.sh
The first deployment creates .env.k8s. For email and uploads, add the same external service settings listed above to that file and rerun the deployment. Keep the generated database credentials. The manual deployment script stops if Flux already manages the release.

Existing deployment — Run minikube start if stopped. Check the current app without rebuilding it.
kubectl --context minikube -n fixly get deployments,pods
kubectl --context minikube -n fixly get services,pvc
bash k8s/verify.sh
Expect two ready frontend copies, one backend and one database. The migration job can show Completed. The database storage claim should show Bound.

Open the Kubernetes website — Stop Compose first if it uses port 8080. Keep this terminal open.
kubectl --context minikube -n fixly port-forward service/frontend 8080:8080
Open Fixly. This matches the configured sign-in address. To keep Compose running, use 18080:8080 instead for a separate Kubernetes health check.
3. Start monitoring
Monitoring reads data from Minikube. Install Helm and PowerShell 7 (pwsh) for the setup script. Use a new terminal in the project folder.

First installation — Run once after deploying Fixly. If monitoring is already installed, skip to the pod check.
pwsh -File monitoring/deploy.ps1
Check the services — Wait for the monitoring pods to be ready.
kubectl --context minikube -n monitoring get pods,services
Open Grafana — Leave this command running.
kubectl --context minikube -n monitoring port-forward service/grafana 3000:80
1. Open Grafana and sign in as admin. Retrieve the initial password privately in another terminal with the command below.
2. Open Dashboards. The setup script installs Fixly Application Monitoring and Fixly Backend HTTP Monitoring.
3. For the combined classroom view, go to Dashboards → New → Import. Upload [fixly.json](docs/evidence/grafana/fixly.json) from your checkout and select Import. Skip this step if Fixly · Pod Resources already exists.
4. Open Fixly · Pod Resources, select Last 15 minutes and refresh.
kubectl --context minikube -n monitoring get secret grafana -o jsonpath='{.data.admin-password}' | base64 --decode
Optional — To inspect metrics and alerts directly, run each command in its own terminal.
kubectl --context minikube -n monitoring port-forward service/prometheus-server 9090:80
kubectl --context minikube -n monitoring port-forward service/prometheus-alertmanager 9093:9093
- Prometheus — Run up. A value of 1 means the last collection succeeded for that target.
- Alertmanager — View active alerts. The MVP handles alerts locally. External notifications are not configured.
4. Read the dashboard

- CPU and memory — Prometheus collects resource usage for each Fixly pod.
- Logs — Alloy sends pod logs to Loki. The dashboard shows frontend health requests. In Grafana Explore, select Loki and run {namespace="fixly"} for all Fixly streams.
- Alerts — Prometheus checks backend metrics availability, deployment replicas and HTTP errors. Open Prometheus Alerts to check rule states. In the captured run, Alertmanager received a backend metrics alert. The HTTP error panel had no data. A successful website health check alone cannot confirm that backend metrics are available.
If logs are empty, check the time range, Loki and Alloy pod status, and available disk space. Loki can pause writes when storage is nearly full. Run pwsh -File monitoring/verify.ps1 for the full monitoring checks.

Press Ctrl+C in each forwarding terminal when finished. Run minikube stop to stop the local cluster without deleting its data.
5. Check builds and releases
GitHub Actions tests changes and scans images with Trivy. Successful releases from main publish images and a signed Helm package to GitHub Packages.

Flux can install releases in Kubernetes. Automatic updates were paused in the demo. If Flux is installed, check the current release separately from the GitHub build.