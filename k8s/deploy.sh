#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "$0")/.."
exec 9> /tmp/fixly-deploy.lock
flock -n 9 || { echo 'Another deployment is running' >&2; exit 1; }
k() { minikube -p minikube kubectl -- --context minikube -n fixly "$@"; }
# Avoid competing writers once Flux owns the application.
if minikube -p minikube kubectl -- --context minikube get crd helmreleases.helm.toolkit.fluxcd.io >/dev/null 2>&1; then
  suspended=$(minikube -p minikube kubectl -- --context minikube -n fixly-gitops get helmrelease fixly --ignore-not-found -o jsonpath='{.spec.suspend}')
  exists=$(minikube -p minikube kubectl -- --context minikube -n fixly-gitops get helmrelease fixly --ignore-not-found -o name)
  if [[ -n "$exists" && "$suspended" != true ]]; then
    echo 'Flux owns application deployment. Suspend HelmRelease fixly in fixly-gitops before operator recovery.' >&2
    exit 1
  fi
fi
export FIXLY_REVISION="${FIXLY_REVISION:-local-$(date -u +%Y%m%dT%H%M%SZ)}"
export FIXLY_REMOTE="${FIXLY_REMOTE:-0}"
if [[ "$FIXLY_REMOTE" == 1 ]]; then
  : "${BACKEND_IMAGE:?}" "${FRONTEND_IMAGE:?}" "${MIGRATION_IMAGE:?}"
  for image in "$BACKEND_IMAGE" "$FRONTEND_IMAGE" "$MIGRATION_IMAGE"; do
    [[ "$image" =~ ^ghcr\.io/[a-z0-9._/-]+@sha256:[a-f0-9]{64}$ ]] || { echo 'Digest-pinned GHCR image required' >&2; exit 1; }
  done
else
  export BACKEND_IMAGE=fixly-backend:k8s FRONTEND_IMAGE=fixly-frontend:k8s MIGRATION_IMAGE=fixly-migrate:k8s
  if [[ "${SKIP_BUILD:-0}" != 1 ]]; then
    docker build -f docker/backend.Dockerfile --target migration -t "$MIGRATION_IMAGE" .
    docker build -f docker/backend.Dockerfile --target runtime -t "$BACKEND_IMAGE" .
    docker build -f docker/frontend.Dockerfile -t "$FRONTEND_IMAGE" .
    docker pull postgres:18-bookworm
  fi
  if [[ "${SKIP_LOAD:-0}" != 1 ]]; then
    for image in postgres:18-bookworm "$MIGRATION_IMAGE" "$BACKEND_IMAGE" "$FRONTEND_IMAGE"; do
      minikube -p minikube image load "$image" --daemon --overwrite=true
    done
  fi
  k apply -f k8s/namespace.yaml
fi
if [[ "$FIXLY_REMOTE" == 1 ]]; then
  # Routine releases never create, read, or overwrite credentials.
  node k8s/configure.mjs --config-only
else
  node k8s/configure.mjs
fi
k apply -f k8s/base
k rollout status deployment/db --timeout=240s
previous=$(k get job migrate --ignore-not-found -o json)
if [[ -n "$previous" ]]; then
  JOB_JSON="$previous" node --input-type=module -e '
    const job = JSON.parse(process.env.JOB_JSON);
    if (!job.status?.conditions?.some(c => ["Complete", "Failed"].includes(c.type) && c.status === "True")) {
      throw Error("Previous migration is still running; investigate before retrying");
    }'
  k delete job migrate --cascade=foreground --wait=true
fi
render() { k create --dry-run=client -f "$1" -o json | node k8s/render.mjs "$2"; }
# Prisma deploy uses advisory locking; one release at a time, no destructive reset.
# Schema changes must remain compatible with the old backend during migration.
render k8s/migration.yaml "$MIGRATION_IMAGE" | k create -f -
k wait --for=condition=complete job/migrate --timeout=300s
for app in backend frontend; do
  if [[ "$app" == backend ]]; then image=$BACKEND_IMAGE; else image=$FRONTEND_IMAGE; fi
  render "k8s/apps/$app.yaml" "$image" | k apply -f -
  k rollout status "deployment/$app" --timeout=240s
done
bash k8s/verify.sh
