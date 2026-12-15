import { ExpressInstrumentation } from "@opentelemetry/instrumentation-express";
import { HttpInstrumentation } from "@opentelemetry/instrumentation-http";
import { UndiciInstrumentation } from "@opentelemetry/instrumentation-undici";
import { startNodeSdk } from "@opentelemetry/sdk-node";
import { register } from "import-in-the-middle/register-hooks.mjs";

/**
 * Exports traces and logs over OTLP to `OTEL_EXPORTER_OTLP_ENDPOINT`. Loaded
 * with `node --import` so it patches `http` and Express before they are
 * imported.
 */
function start() {
  register();
  return startNodeSdk({
    resourceAttributes: {
      "service.namespace": "phone-claude",
      "service.name": "mcp-server",
    },
    metricReaders: [],
    instrumentations: [
      new HttpInstrumentation({
        // OAuth codes, state and client IDs arrive in query strings.
        redactedQueryParamsServer: [
          "code",
          "state",
          "client_id",
          "code_challenge",
        ],
      }),
      new ExpressInstrumentation(),
      new UndiciInstrumentation(),
    ],
  });
}

const sdk = process.env.OTEL_EXPORTER_OTLP_ENDPOINT ? start() : undefined;

/** Flushes buffered telemetry; a no-op when export is off. */
export async function shutdownTelemetry(): Promise<void> {
  await sdk?.shutdown();
}
