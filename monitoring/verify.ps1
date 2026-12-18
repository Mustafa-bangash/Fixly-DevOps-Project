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
    Write-Host "===== APPLICATION WORKLOADS ====="

    foreach ($deployment in @("backend", "frontend", "db")) {
        Invoke-Checked kubectl @(
            "--context", $Context,
            "-n", "fixly",
            "rollout", "status",
            "deployment/$deployment",
            "--timeout=120s"
        )
    }

    Write-Host "===== MONITORING WORKLOADS ====="

    Invoke-Checked kubectl @(
        "--context", $Context,
        "-n", "monitoring",
        "get", "pods,pvc"
    )

    Write-Host "===== SERVICE HEALTH CHECKS ====="

    $checks = @"
import assert from 'node:assert/strict';

async function request(url) {
  let lastError;

  for (let attempt = 1; attempt <= 3; attempt++) {
    try {
      const response = await fetch(url, {
        signal: AbortSignal.timeout(15000)
      });

      assert.equal(response.status, 200, url);
      return response;
    } catch (error) {
      lastError = error;

      console.warn(
        'Attempt ' + attempt + ' failed for ' +
        url + ': ' + error.message
      );

      if (attempt < 3) {
        await new Promise(resolve => setTimeout(resolve, 5000));
      }
    }
  }

  throw new Error('Health check failed for ' + url, {
    cause: lastError
  });
}

const prometheus =
  'http://prometheus-server.monitoring.svc.cluster.local';

const loki =
  'http://loki.monitoring.svc.cluster.local:3100';

await request(
  'http://backend.fixly.svc.cluster.local:5000/version'
);
console.log('PASS: Backend HTTP endpoint');

await request(
  'http://frontend.fixly.svc.cluster.local:8080/'
);
console.log('PASS: Frontend HTTP endpoint');

const metrics = await request(
  'http://backend-metrics.fixly.svc.cluster.local:9464/metrics'
);

assert.match(await metrics.text(), /fixly_http_requests_total/);
console.log('PASS: Backend metrics endpoint');

await request(prometheus + '/-/ready');
console.log('PASS: Prometheus readiness');

const quote = String.fromCharCode(34);

const query =
  'up{namespace=' + quote + 'fixly' + quote +
  ',service=' + quote + 'backend-metrics' + quote + '}';

const result = await (
  await request(
    prometheus + '/api/v1/query?query=' +
    encodeURIComponent(query)
  )
).json();

assert.equal(result.status, 'success');

assert.ok(
  result.data.result.some(item => item.value[1] === '1')
);

console.log('PASS: Prometheus backend metrics scrape');

await request(
  'http://grafana.monitoring.svc.cluster.local/api/health'
);

console.log('PASS: Grafana health');

await request(loki + '/ready');
console.log('PASS: Loki readiness');

const logs = await (
  await request(
    loki + '/loki/api/v1/label/app/values?since=24h'
  )
).json();

assert.equal(logs.status, 'success');

for (const app of ['backend', 'frontend', 'db']) {
  assert.ok(logs.data.includes(app), app);
}

console.log('PASS: Loki application log labels');

await request(
  'http://prometheus-alertmanager.monitoring.svc.cluster.local:9093/-/ready'
);

console.log('PASS: Alertmanager readiness');

const alertmanagers = await (
  await request(prometheus + '/api/v1/alertmanagers')
).json();

assert.ok(alertmanagers.data.activeAlertmanagers.length > 0);

console.log('PASS: Prometheus to Alertmanager connectivity');
"@

    $checks |
        kubectl --context $Context -n fixly exec -i deployment/backend -- node --input-type=module -

    if ($LASTEXITCODE -ne 0) {
        throw "Service health verification failed."
    }

    Write-Host "===== PROMETHEUS CONFIGURATION TEST ====="

    Invoke-Checked kubectl @(
        "--context", $Context,
        "-n", "monitoring",
        "exec", "deployment/prometheus-server",
        "-c", "prometheus-server",
        "--", "promtool", "check", "config",
        "/etc/config/prometheus.yml"
    )

    Write-Host "===== ALERT RULE UNIT TESTS ====="

    Get-Content -Raw prometheus/alert-rules.test.yaml |
        kubectl --context $Context -n monitoring exec -i deployment/prometheus-server -c prometheus-server -- env TMPDIR=/data promtool test rules /dev/stdin

    if ($LASTEXITCODE -ne 0) {
        throw "Alert rule unit tests failed."
    }

    Write-Host "===== ALL MONITORING CHECKS PASSED =====" -ForegroundColor Green
}
finally {
    Pop-Location
}
