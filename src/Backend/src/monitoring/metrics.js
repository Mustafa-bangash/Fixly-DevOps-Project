import http from "node:http";
import client from "@prometheus-io/client";

export function createHttpMetrics() {
  const registry = new client.Registry();

  client.collectDefaultMetrics({ register: registry });

  const requests = new client.Counter({
    name: "fixly_http_requests_total",
    help: "Total completed Fixly HTTP requests",
    labelNames: ["method", "status_code"],
    registers: [registry],
  });

  const duration = new client.Histogram({
    name: "fixly_http_request_duration_seconds",
    help: "Fixly HTTP request duration in seconds",
    labelNames: ["method", "status_code"],
    buckets: [0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5],
    registers: [registry],
  });

  function middleware(request, response, next) {
    if (request.path === "/health") {
      return next();
    }

    const started = process.hrtime.bigint();

    response.once("finish", () => {
      const labels = {
        method: request.method,
        status_code: String(response.statusCode),
      };

      const elapsed =
        Number(process.hrtime.bigint() - started) / 1e9;

      requests.inc(labels);
      duration.observe(labels, elapsed);
    });

    next();
  }

  return { registry, middleware };
}

export function startMetricsServer(registry, { port = 9464, host = process.env.FIXLY_BIND_HOST || "127.0.0.1" } = {}) {
  const server = http.createServer(async (request, response) => {
    if (request.method !== "GET" || request.url !== "/metrics") {
      response.writeHead(404);
      response.end("Not found");
      return;
    }

    try {
      const metrics = await registry.metrics();

      response.writeHead(200, {
        "Content-Type": registry.contentType,
        "Cache-Control": "no-store",
      });

      response.end(metrics);
    } catch {
      response.writeHead(500);
      response.end("Metrics collection failed");
    }
  });

  server.on("error", (error) => {
    console.error("Metrics server failed:", error.code);
  });

  server.listen(
    port,
    host,
    () => console.log(`Prometheus metrics server running on port ${server.address().port}`)
  );

  return server;
}
