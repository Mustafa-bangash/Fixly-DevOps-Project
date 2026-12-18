import assert from "node:assert/strict";
import { EventEmitter, once } from "node:events";
import test from "node:test";
import {
  createHttpMetrics,
  startMetricsServer,
} from "../../src/monitoring/metrics.js";

function simulateRequest(metrics, path, method, statusCode) {
  const response = new EventEmitter();
  response.statusCode = statusCode;

  let nextCalled = false;

  metrics.middleware({ path, method }, response, () => {
    nextCalled = true;
  });

  assert.equal(nextCalled, true);

  response.emit("finish");
}

async function openServer(t, registry) {
  const server = startMetricsServer(registry, {
    port: 0,
    host: "127.0.0.1",
  });

  t.after(() =>
    new Promise((resolve, reject) => {
      server.close((error) => {
        if (error) reject(error);
        else resolve();
      });
    })
  );

  await once(server, "listening");
  return `http://127.0.0.1:${server.address().port}`;
}

test("Counts completed HTTP requests", async () => {
  const metrics = createHttpMetrics();

  simulateRequest(metrics, "/version", "GET", 200);
  simulateRequest(metrics, "/version", "GET", 200);

  const output = await metrics.registry.metrics();

  assert.match(
    output,
    /^fixly_http_requests_total\{method="GET",status_code="200"\} 2$/m
  );
});

test("Records HTTP status codes and request duration", async () => {
  const metrics = createHttpMetrics();

  simulateRequest(metrics, "/version", "GET", 200);
  simulateRequest(metrics, "/example", "POST", 500);

  const output = await metrics.registry.metrics();

  assert.match(
    output,
    /^fixly_http_requests_total\{method="POST",status_code="500"\} 1$/m
  );

  assert.match(
    output,
    /^fixly_http_request_duration_seconds_count\{method="GET",status_code="200"\} 1$/m
  );

  const match = output.match(
    /^fixly_http_request_duration_seconds_sum\{method="GET",status_code="200"\} ([^\s]+)$/m
  );

  assert.ok(match);
  assert.ok(Number.isFinite(Number(match[1])));
  assert.ok(Number(match[1]) >= 0);
});

test("Excludes health-check requests", async () => {
  const metrics = createHttpMetrics();

  simulateRequest(metrics, "/health", "GET", 200);

  const output = await metrics.registry.metrics();

  assert.doesNotMatch(
    output,
    /^fixly_http_requests_total\{/m
  );
});

test("Keeps metrics registries isolated", async () => {
  const first = createHttpMetrics();
  const second = createHttpMetrics();

  simulateRequest(first, "/version", "GET", 200);

  assert.match(
    await first.registry.metrics(),
    /^fixly_http_requests_total\{/m
  );

  assert.doesNotMatch(
    await second.registry.metrics(),
    /^fixly_http_requests_total\{/m
  );
});

test("Serves metrics and rejects unsupported requests", async (t) => {
  const metrics = createHttpMetrics();

  simulateRequest(metrics, "/version", "GET", 200);

  const url = await openServer(t, metrics.registry);

  const response = await fetch(`${url}/metrics`);

  assert.equal(response.status, 200);
  assert.equal(response.headers.get("cache-control"), "no-store");
  assert.equal(
    response.headers.get("content-type"),
    metrics.registry.contentType
  );

  assert.match(await response.text(), /fixly_http_requests_total/);

  const invalidPath = await fetch(`${url}/version`);
  assert.equal(invalidPath.status, 404);

  const invalidMethod = await fetch(`${url}/metrics`, {
    method: "POST",
  });

  assert.equal(invalidMethod.status, 404);
});

test("Handles metrics collection failures", async (t) => {
  const registry = {
    async metrics() {
      throw new Error("Simulated collection failure");
    },
  };

  const url = await openServer(t, registry);

  const response = await fetch(`${url}/metrics`);

  assert.equal(response.status, 500);
  assert.equal(await response.text(), "Metrics collection failed");
});
