# Fixly evaluator deployment

The public app needs a separate Linux server running Docker Compose, a stable public IP and a DNS name pointing to that IP. Allow inbound TCP ports 80 and 443. The local Grafana evidence comes from Minikube.

## On the separate server

1. Copy a clean checkout including `compose.production.yml`. Keep the local database and local `.env` on your computer.
2. Run `node docker/configure.mjs` to create fresh database passwords and a signing secret. Keep the file private.
3. In the new `.env`, set `FIXLY_HOST` to the real DNS name without https or a path. Set the Brevo key and verified sender for registration, plus Cloudinary credentials for uploads.
4. Run these commands from the repository root.

```bash
docker compose -f docker-compose.yml -f compose.production.yml config --quiet
docker compose -f docker-compose.yml -f compose.production.yml up -d --build --wait
docker compose -f docker-compose.yml -f compose.production.yml ps -a
```

Caddy handles HTTPS. The production project uses its own database volume and requires provider approval. Prepare a separate customer and approved provider for testing through the authorized admin workflow. The admin website is outside this deployment.

## Before submission

- From another network, open the HTTPS address, check /health and test sign-in, bidding and booking. Give the evaluator the homepage address. Share test credentials privately.
- Submit the Grafana dashboard JSON and screenshots showing live CPU, memory and Loki logs. Identify the monitored environment as Minikube. These screenshots do not verify the separate public server.
