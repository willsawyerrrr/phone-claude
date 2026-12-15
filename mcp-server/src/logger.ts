import { type Attributes, logs, SeverityNumber } from "@opentelemetry/api";

const otel = logs.getLogger("mcp-server");

const SEVERITY = {
  info: SeverityNumber.INFO,
  warn: SeverityNumber.WARN,
  error: SeverityNumber.ERROR,
} as const;

type Level = keyof typeof SEVERITY;

/**
 * Writes `message` to the console and emits it as an OpenTelemetry log record
 * carrying the active span's trace context. Never pass secrets or the
 * question and answer text.
 */
function log(level: Level, message: string, attributes: Attributes = {}): void {
  console[level](
    message,
    ...(Object.keys(attributes).length ? [attributes] : []),
  );
  otel.emit({
    severityNumber: SEVERITY[level],
    severityText: level.toUpperCase(),
    body: message,
    attributes,
  });
}

export const logger = {
  info: (message: string, attributes?: Attributes) =>
    log("info", message, attributes),
  warn: (message: string, attributes?: Attributes) =>
    log("warn", message, attributes),
  error: (message: string, attributes?: Attributes) =>
    log("error", message, attributes),
};
