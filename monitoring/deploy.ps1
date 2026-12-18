param(
    [string]$Context = "minikube"
)

$ErrorActionPreference = "Stop"

function Invoke-Checked {
    param(
        [string]$Command,
        [string[]]$Arguments
    )

    & $Command @Arguments

    if ($LASTEXITCODE -ne 0) {
        throw "$Command failed with exit code $LASTEXITCODE"
    }
}

Push-Location $PSScriptRoot

try {
    Write-Host "===== CHECKING FIXLY CLUSTER ====="

    Invoke-Checked kubectl @(
        "--context", $Context,
        "-n", "fixly",
        "get", "deployment", "backend"
    )

    Write-Host "===== CONFIGURING HELM REPOSITORIES ====="

    Invoke-Checked helm @(
        "repo", "add", "prometheus-community",
        "https://prometheus-community.github.io/helm-charts",
        "--force-update"
    )

    Invoke-Checked helm @(
        "repo", "add", "grafana-community",
        "https://grafana-community.github.io/helm-charts",
        "--force-update"
    )

    Invoke-Checked helm @(
        "repo", "add", "grafana",
        "https://grafana.github.io/helm-charts",
        "--force-update"
    )

    Invoke-Checked helm @(
        "repo", "update",
        "prometheus-community", "grafana-community", "grafana"
    )

    Write-Host "===== BACKEND METRICS SERVICE ====="

    Invoke-Checked kubectl @(
        "--context", $Context,
        "apply", "-f",
        "prometheus/backend-metrics-service.yaml"
    )

    $common = @(
        "--namespace", "monitoring",
        "--create-namespace",
        "--kube-context", $Context,
        "--wait",
        "--timeout", "10m"
    )

    Write-Host "===== DEPLOYING PROMETHEUS AND ALERTMANAGER ====="

    Invoke-Checked helm (@(
        "upgrade", "--install",
        "prometheus", "prometheus-community/prometheus",
        "--version", "31.3.1",
        "--values", "prometheus/values.yaml",
        "--values", "prometheus/alerting-values.yaml"
    ) + $common)

    Write-Host "===== DEPLOYING LOKI ====="

    Invoke-Checked helm (@(
        "upgrade", "--install",
        "loki", "grafana-community/loki",
        "--version", "21.6.5",
        "--values", "loki/values.yaml"
    ) + $common)

    Write-Host "===== DEPLOYING ALLOY ====="

    Invoke-Checked helm (@(
        "upgrade", "--install",
        "alloy", "grafana/alloy",
        "--version", "1.17.0",
        "--values", "alloy/values.yaml"
    ) + $common)

    Write-Host "===== DEPLOYING GRAFANA ====="

    Invoke-Checked helm (@(
        "upgrade", "--install",
        "grafana", "grafana-community/grafana",
        "--version", "14.1.0",
        "--values", "grafana/values.yaml",
        "--values", "grafana/dashboard-values.yaml",
        "--set-file",
        "dashboards.default.fixly-overview.json=grafana/dashboards/fixly-overview.json",
        "--set-file",
        "dashboards.default.fixly-backend.json=grafana/dashboards/fixly-backend.json"
    ) + $common)

    Write-Host "===== MONITORING PODS ====="

    Invoke-Checked kubectl @(
        "--context", $Context,
        "-n", "monitoring",
        "get", "pods"
    )

    Write-Host "===== DEPLOYMENT COMPLETE =====" -ForegroundColor Green
}
finally {
    Pop-Location
}
