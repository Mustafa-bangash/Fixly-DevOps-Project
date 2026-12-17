#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "$0")/.."
k() { minikube -p minikube kubectl -- --context minikube -n fixly "$@"; }
k wait --for=condition=complete job/migrate --timeout=30s
for app in db backend frontend; do
  k rollout status "deployment/$app" --timeout=180s
  expected=1; [[ "$app" != frontend ]] || expected=2
  k get "deployment/$app" -o json | EXPECTED="$expected" node --input-type=module -e '
    let input=""; for await (const c of process.stdin) input+=c;
    const d=JSON.parse(input), n=Number(process.env.EXPECTED);
    if(d.spec.replicas!==n || d.status.readyReplicas!==n || d.status.updatedReplicas!==n || d.status.observedGeneration<d.metadata.generation) throw Error("Replica verification failed");'
done
[[ "$(k get pvc postgres-data -o jsonpath='{.status.phase}')" == Bound ]]
if [[ -n "${BACKEND_IMAGE:-}" ]]; then
  for app in backend frontend; do
    if [[ "$app" == backend ]]; then image=$BACKEND_IMAGE; else image=$FRONTEND_IMAGE; fi
    [[ "$(k get deployment "$app" -o jsonpath='{.spec.template.spec.containers[0].image}')" == "$image" ]]
    if [[ "${FIXLY_REMOTE:-0}" == 1 ]]; then
      k get pods -l "app=$app" -o json | EXPECTED_IMAGE="$image" node --input-type=module -e '
        let input=""; for await(const c of process.stdin) input+=c;
        const pods=JSON.parse(input).items.filter(p=>!p.metadata.deletionTimestamp);
        const image=process.env.EXPECTED_IMAGE;
        // CRI may report a platform/config digest instead of the registry manifest digest.
        // Require exact digest-pinned pod specs and ready, content-addressed runtime images.
        if(!pods.length || pods.some(p=>p.spec.containers[0].image!==image || !p.status.containerStatuses?.[0]?.ready || !/sha256:[a-f0-9]{64}$/.test(p.status.containerStatuses[0].imageID))) throw Error("Running pinned image verification failed");
        console.log("Verified pinned image:", image, "runtime IDs:", pods.map(p=>p.status.containerStatuses[0].imageID).join(", "));'
    fi
    [[ "$(k get deployment "$app" -o jsonpath='{.spec.template.metadata.annotations.fixly\.dev/revision}')" == "$FIXLY_REVISION" ]]
  done
fi
if [[ -n "${MIGRATION_IMAGE:-}" ]]; then
  [[ "$(k get job migrate -o jsonpath='{.spec.template.spec.containers[0].image}')" == "$MIGRATION_IMAGE" ]]
fi
node k8s/verify.mjs
k get pods,services,pvc,jobs
