$ErrorActionPreference = 'Stop'
function Invoke-FixlyCheck {
    & kubectl --context minikube -n fixly @args
    if ($LASTEXITCODE) { throw 'Cluster check failed' }
}
Invoke-FixlyCheck get 'pods,services,pvc,jobs'
Invoke-FixlyCheck wait --for=condition=complete job/migrate --timeout=30s
foreach ($app in 'db','backend','frontend') {
    Invoke-FixlyCheck rollout status deployment/$app --timeout=180s
    $deployment = Invoke-FixlyCheck get deployment/$app -o json | ConvertFrom-Json
    $expected = if ($app -eq 'frontend') { 2 } else { 1 }
    if ($deployment.spec.replicas -ne $expected -or $deployment.status.readyReplicas -ne $expected) {
        throw "Expected $expected ready replicas for $app"
    }
}
$claim = Invoke-FixlyCheck get pvc postgres-data -o jsonpath='{.status.phase}'
if ($claim -ne 'Bound') { throw 'Postgres volume unbound' }
node "$PSScriptRoot/verify.mjs"
if ($LASTEXITCODE) { throw 'Stack verification failed' }
