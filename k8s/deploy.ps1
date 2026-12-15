param([switch]$SkipBuild, [switch]$SkipLoad)
$ErrorActionPreference = 'Stop'
function Invoke-Checked {
    param($command)
    & $command @args
    if ($LASTEXITCODE -ne 0) { throw "$command failed ($LASTEXITCODE)" }
}
function Invoke-FixlyKubectl {
    Invoke-Checked kubectl --context minikube -n fixly @args
}
Push-Location "$PSScriptRoot/.."
try {
    Invoke-FixlyKubectl get nodes
    if (!$SkipBuild) {
        Invoke-Checked docker build -f docker/backend.Dockerfile --target migration -t fixly-migrate:k8s .
        Invoke-Checked docker build -f docker/backend.Dockerfile --target runtime -t fixly-backend:k8s .
        Invoke-Checked docker build -f docker/frontend.Dockerfile -t fixly-frontend:k8s .
        Invoke-Checked docker pull postgres:18-bookworm
    }
    if (!$SkipLoad) {
        foreach ($image in 'postgres:18-bookworm','fixly-migrate:k8s','fixly-backend:k8s','fixly-frontend:k8s') {
            Invoke-Checked minikube -p minikube image load $image --daemon --overwrite=true
        }
    }
    Invoke-FixlyKubectl apply -f k8s/namespace.yaml
    Invoke-Checked node k8s/configure.mjs
    Invoke-FixlyKubectl apply -f k8s/base
    Invoke-FixlyKubectl rollout status deployment/db --timeout=240s
    $previous = Invoke-FixlyKubectl get job migrate --ignore-not-found -o json
    if ($previous) {
        $job = $previous | ConvertFrom-Json
        if (!($job.status.conditions | Where-Object { $_.type -in 'Complete','Failed' -and $_.status -eq 'True' })) {
            throw 'Migration still in progress'
        }
        Invoke-FixlyKubectl delete job migrate --cascade=foreground
    }
    Invoke-FixlyKubectl create -f k8s/migration.yaml
    Invoke-FixlyKubectl wait --for=condition=complete job/migrate --timeout=300s
    Invoke-FixlyKubectl logs job/migrate --tail=6
    foreach ($app in 'backend','frontend') {
        # Force a fresh pod template even with reused local tags.
        $revision = [guid]::NewGuid().ToString()
        $manifest = Invoke-FixlyKubectl set env --local -f "k8s/apps/$app.yaml" "FIXLY_REVISION=$revision" -o yaml
        $manifest | kubectl --context minikube -n fixly apply -f -
        if ($LASTEXITCODE) { throw "Cannot deploy $app" }
        Invoke-FixlyKubectl rollout status deployment/$app --timeout=240s
    }
    Invoke-FixlyKubectl get 'pods,svc,pvc'
} finally {
    Pop-Location
}
