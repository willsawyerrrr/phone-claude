import { randomUUID } from "node:crypto";
import type { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { SpanStatusCode, trace } from "@opentelemetry/api";
import { z } from "zod";
import type { Config } from "./config.js";
import { cancelCall, pollForAnswer, startCall } from "./client.js";
import { logger } from "./logger.js";
import { shutdownTelemetry } from "./telemetry.js";

const tracer = trace.getTracer("mcp-server");

/** Either a loaded config, or the error loading it threw. */
export type ConfigResult = { config: Config } | { error: Error };

function fallback(error: unknown) {
  const message = error instanceof Error ? error.message : String(error);
  return {
    content: [
      {
        type: "text" as const,
        text: `Could not get a phone answer (${message}). Ask the user in chat instead.`,
      },
    ],
    isError: true,
  };
}

/**
 * Registers the `ask_by_phone` tool on `server`, tracking each call's ID in
 * `activeCalls` from before its first request until it finishes. A
 * `configResult` error is reported through the tool's own chat fallback
 * rather than thrown, so a misconfigured process can still start and explain
 * itself.
 */
export function registerAskByPhoneTool(
  server: McpServer,
  configResult: ConfigResult,
  activeCalls: Set<string>,
): void {
  server.registerTool(
    "ask_by_phone",
    {
      title: "Ask by phone",
      description:
        "Calls the user's phone to ask a question and waits for their spoken answer. " +
        "Use this when blocked on a decision only the user can make and they are " +
        "likely away from the keyboard (e.g. no response in chat, or they've said " +
        "they're stepping away). Not for questions answerable in-chat.",
      inputSchema: {
        question: z
          .string()
          .describe("The question to ask the user, read aloud verbatim"),
        context: z
          .string()
          .optional()
          .describe("Background the user needs to answer"),
      },
    },
    ({ question, context }) =>
      tracer.startActiveSpan("ask_by_phone", async (span) => {
        try {
          if ("error" in configResult) {
            logger.error("ask_by_phone is misconfigured", {
              error: configResult.error.message,
            });
            span.setStatus({ code: SpanStatusCode.ERROR });
            return fallback(configResult.error);
          }
          const { config } = configResult;

          const callId = randomUUID();
          span.setAttribute("call.id", callId);
          activeCalls.add(callId);
          logger.info("Calling the phone", { "call.id": callId });
          try {
            await startCall(config, callId, question, context);
            const answer = await pollForAnswer(config, callId);
            logger.info("Call answered", { "call.id": callId });
            return { content: [{ type: "text" as const, text: answer }] };
          } catch (error) {
            const message =
              error instanceof Error ? error.message : String(error);
            logger.warn("Call failed", { "call.id": callId, error: message });
            span.setStatus({ code: SpanStatusCode.ERROR, message });
            return fallback(error);
          } finally {
            activeCalls.delete(callId);
          }
        } finally {
          span.end();
        }
      }),
  );
}

/**
 * Cancels every in-flight call, then exits — run on `SIGINT`/`SIGTERM` so an
 * interrupted `ask_by_phone` doesn't leave the phone ringing after the
 * process that was waiting on it is gone, and flushes buffered telemetry.
 * `cancelCall` bounds its own requests with a timeout, as does the exporter,
 * so this can't hang process shutdown.
 */
export function registerShutdownHandlers(
  configResult: ConfigResult,
  activeCalls: Set<string>,
): void {
  async function shutdown(signal: NodeJS.Signals): Promise<void> {
    logger.info("Shutting down", { signal, "calls.active": activeCalls.size });
    if ("config" in configResult) {
      const { config } = configResult;
      await Promise.all([...activeCalls].map((id) => cancelCall(config, id)));
    }
    await shutdownTelemetry();
    process.exit(signal === "SIGINT" ? 130 : 143);
  }

  process.on("SIGINT", () => void shutdown("SIGINT"));
  process.on("SIGTERM", () => void shutdown("SIGTERM"));
}
