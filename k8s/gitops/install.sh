#!/usr/bin/env bash
# Operator-only bootstrap. No Git writes, registry password or Secret replacement.
set -Eeuo pipefail
cd "$(dirname "$0")/../.."
export PATH="${FIXLY_TOOLS_DIR:-/tmp/fixly-tools}:$PATH"
k() { minikube -p minikube kubectl -- --context minikube "$@"; }
command -v flux >/dev/null
# Existing database and credentials are prerequisites; never print their contents.
k -n fixly get deployment db >/dev/null
for name in database-url backend-secrets; do k -n fixly get secret "$name" -o name >/dev/null; done
flux install --version=v2.8.3 --namespace=fixly-gitops \
  --components=source-controller,helm-controller --watch-all-namespaces=false --export > /tmp/fixly-flux-install.yaml
# Keep controller requests modest, with explicit limits and reconciliation isolation.
python3 - <<'PY'
import yaml
p='/tmp/fixly-flux-install.yaml'
objects=list(yaml.safe_load_all(open(p)))
# Replace upstream cluster-wide bindings with namespace-only controller policy.
objects=[o for o in objects if o['kind'] != 'ClusterRoleBinding' and not (o['kind']=='ClusterRole' and o['metadata']['name']!='crd-controller-fixly-gitops')]
for obj in objects:
    if obj['kind']=='ClusterRole':
        obj['kind']='Role';obj['metadata']['namespace']='fixly-gitops'
        obj['rules']=[r for r in obj['rules'] if 'nonResourceURLs' not in r and r.get('resources') != ['serviceaccounts/token']]
        for r in obj['rules']:
            if 'namespaces' in r.get('resources',[]):r['resources'].remove('namespaces')
    if obj.get('kind')=='Deployment':
        c=obj['spec']['template']['spec']['containers'][0]
        c['image']={'source-controller':'ghcr.io/fluxcd/source-controller@sha256:7382d002cffeed2d877331353f95797e89c0aa7ecb432e661eeeda3e590b3293','helm-controller':'ghcr.io/fluxcd/helm-controller@sha256:b150af0cd7a501dafe2374b1d22c39abf0572465df4fa1fb99b37927b0d95d75'}[obj['metadata']['name']]
        c['resources']={'requests':{'cpu':'100m','memory':'128Mi'},'limits':{'cpu':'500m','memory':'512Mi'}}
        if obj['metadata']['name']=='helm-controller':
            c['args'] += ['--no-cross-namespace-refs=true','--default-service-account=fixly-release']
objects.append({'apiVersion':'rbac.authorization.k8s.io/v1','kind':'RoleBinding','metadata':{'name':'fixly-controllers','namespace':'fixly-gitops'},'roleRef':{'apiGroup':'rbac.authorization.k8s.io','kind':'Role','name':'crd-controller-fixly-gitops'},'subjects':[{'kind':'ServiceAccount','name':n,'namespace':'fixly-gitops'} for n in ['source-controller','helm-controller']]})
open(p,'w').write(yaml.safe_dump_all(objects))
PY
k apply -f /tmp/fixly-flux-install.yaml
k apply -f k8s/gitops/rbac.yaml
# Remove only the upstream broad bindings from an earlier bootstrap, if present.
k delete clusterrolebinding cluster-reconciler-fixly-gitops crd-controller-fixly-gitops --ignore-not-found
k -n fixly-gitops rollout status deployment/source-controller --timeout=300s
k -n fixly-gitops rollout status deployment/helm-controller --timeout=300s
# Explicitly adopt only known application resources; DB, PVC, Secrets remain external.
for resource in deployment/backend deployment/frontend service/backend service/frontend configmap/nginx; do
  k -n fixly annotate "$resource" meta.helm.sh/release-name=fixly meta.helm.sh/release-namespace=fixly-gitops --overwrite
  k -n fixly label "$resource" app.kubernetes.io/managed-by=Helm --overwrite
done
k apply -f k8s/gitops/flux.yaml
