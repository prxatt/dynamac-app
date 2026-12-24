#!/usr/bin/env node
/**
 * Dynamac status MCP — agents report what they're working on to ~/.dynamac/agent-status.json
 */

import { updateStatus, setStatusEntry, clearStatusEntries, storeKeyFor } from "./status-store.mjs";
import { homedir } from "node:os";
import { join } from "node:path";
import { Server } from "@modelcontextprotocol/sdk/server/index.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import {
  CallToolRequestSchema,
  ListToolsRequestSchema,
} from "@modelcontextprotocol/sdk/types.js";

const statusPath =
  process.env.DYNAMAC_STATUS_PATH ||
  join(homedir(), ".dynamac", "agent-status.json");

/** Normalize free-form agent labels to Dynamac HUD tools. */
function normalizeAgent(raw) {
  const name = String(raw ?? "").trim();
  const lower = name.toLowerCase();
  if (!name) return "";
  if (["cursor", "composer", "auto"].includes(lower)) return "Cursor";
  if (lower === "claude" || lower.startsWith("claude ")) return "Claude";
  if (["codex", "chatgpt", "openai", "openai codex"].includes(lower)) return "Codex";
  if (["Cursor", "Claude", "Codex"].includes(name)) return name;
  // Unknown labels still store under Cursor so LIVE status is never dropped.
  return "Cursor";
}

const server = new Server(
  { name: "dynamac-status", version: "1.0.0" },
  {
    capabilities: { tools: {} },
    instructions:
      "Dynamac shows this chat's live state in the Mac notch. Pick one stable session id (a UUID) when the chat starts and pass it as `session` on every set_agent_status and clear_agent_status call. " +
      "Call set_agent_status with state \"working\" when you start a task and refresh it at least every 60 seconds while working (a report expires after 120 seconds). " +
      "Use state \"needsYou\" only while a real decision from the user blocks you. Use state \"completed\" when a result is ready for the user. " +
      "Report usagePercent or usageLabel only when you actually know this conversation's context usage. Never estimate it, and never report account limits, credits or resets.",
  }
);

server.setRequestHandler(ListToolsRequestSchema, async () => ({
  tools: [
    {
      name: "set_agent_status",
      description:
        "Report what the agent is working on so Dynamac can show LIVE status in the Mac notch HUD.",
      inputSchema: {
        type: "object",
        properties: {
          agent: {
            type: "string",
            description:
              "Which agent app is reporting (Cursor / Claude / Codex). Composer and Auto map to Cursor; ChatGPT maps to Codex.",
          },
          task: {
            type: "string",
            description: "Short task summary (what you are doing right now)",
          },
          file: {
            type: "string",
            description: "Active file name or path, if known",
          },
          workspace: {
            type: "string",
            description: "Project / workspace folder path",
          },
          session: {
            type: "string",
            description:
              "Optional session id — defaults to workspace. For Codex, use the actual CODEX_THREAD_ID UUID when available to enable exact-thread local context telemetry. Use the same session when clearing.",
          },
          live: {
            type: "boolean",
            description: "True while actively generating or executing",
          },
          state: {
            type: "string",
            enum: ["working", "idle", "needsYou", "completed"],
            description: "Explicit lifecycle state. Completed reports a finished result; needsYou requires a real request; omit when unknown. Refresh reports while working; they expire after 120 seconds.",
          },
          usagePercent: {
            type: "number",
            description:
              "Optional conversation context USED percent 0–100 when known. Never account quota. Must agree with usageLabel.",
          },
          usageLabel: {
            type: "string",
            description:
              "Optional short usage label (e.g. \"62% context\" or \"128k tokens left\").",
          },
        },
        required: ["agent", "task"],
      },
    },
    {
      name: "clear_agent_status",
      description:
        "Clear LIVE status when a task finishes. Pass workspace/session to clear one row; pass all: true to clear every session for the agent.",
      inputSchema: {
        type: "object",
        properties: {
          agent: {
            type: "string",
            description:
              "Which agent to clear (Cursor / Claude / Codex). Composer and Auto map to Cursor; ChatGPT maps to Codex.",
          },
          workspace: {
            type: "string",
            description: "Same workspace passed to set_agent_status",
          },
          session: {
            type: "string",
            description:
              "Optional session id — defaults to workspace. Clears one row only.",
          },
          all: {
            type: "boolean",
            description:
              "When true, clears every session for this agent. Omit workspace/session unless targeting one row.",
          },
        },
        required: ["agent"],
      },
    },
  ],
}));

server.setRequestHandler(CallToolRequestSchema, async (request) => {
  const { name, arguments: args } = request.params;

  if (name === "set_agent_status") {
    const agent = normalizeAgent(args?.agent);
    const task = String(args?.task ?? "").trim();
    if (!agent) {
      return {
        content: [{ type: "text", text: "agent is required" }],
        isError: true,
      };
    }
    if (!task) {
      return {
        content: [{ type: "text", text: "task is required" }],
        isError: true,
      };
    }
    const workspace = args?.workspace ? String(args.workspace) : undefined;
    const session = args?.session ? String(args.session) : workspace;
    const { key: storeKey, error: keyError } = storeKeyFor(agent, workspace, args?.session ? String(args.session) : undefined);
    if (keyError) {
      return { content: [{ type: "text", text: keyError }], isError: true };
    }
    const usagePercentRaw = args?.usagePercent ?? args?.usage_percent;
    let usagePercent;
    if (usagePercentRaw != null && usagePercentRaw !== "") {
      const n = Math.round(Number(usagePercentRaw));
      if (Number.isFinite(n) && n >= 0 && n <= 100) usagePercent = n;
    }
    const usageLabelRaw = args?.usageLabel ?? args?.usage_label;
    const usageLabel =
      usageLabelRaw != null && String(usageLabelRaw).trim()
        ? String(usageLabelRaw).trim().slice(0, 80)
        : undefined;

    const state = args?.state;
    if (state != null && !["working", "idle", "needsYou", "completed"].includes(state)) {
      return { content: [{ type: "text", text: "Invalid lifecycle state" }], isError: true };
    }
    await updateStatus(statusPath, (doc) => {
      setStatusEntry(doc, storeKey, {
        task,
        file: args?.file ? String(args.file) : undefined,
        workspace,
        live: state === "completed" ? false : args?.live !== false,
        updatedAt: new Date().toISOString(),
        ...(state ? { state } : {}),
        ...(usagePercent != null ? { usagePercent } : {}),
        ...(usageLabel ? { usageLabel } : {}),
      });
      if (session && doc.agents[agent]) {
        delete doc.agents[agent];
      }
    });
    return {
      content: [{ type: "text", text: `Dynamac status updated for ${agent}` }],
    };
  }

  if (name === "clear_agent_status") {
    const agent = normalizeAgent(args?.agent);
    if (!agent) {
      return {
        content: [{ type: "text", text: "agent is required" }],
        isError: true,
      };
    }
    const session = args?.session ? String(args.session) : args?.workspace ? String(args.workspace) : undefined;
    const clearAll = args?.all === true;
    await updateStatus(statusPath, (doc) => {
      if (doc.agents) {
        if (session) {
          clearStatusEntries(doc, [`${agent}::${session}`]);
        } else if (clearAll) {
          for (const key of Object.keys(doc.agents)) {
            if (key === agent || key.startsWith(`${agent}::`)) {
              clearStatusEntries(doc, [key]);
            }
          }
        } else {
          clearStatusEntries(doc, [agent]);
        }
      }
    });
    return {
      content: [{ type: "text", text: `Cleared Dynamac status for ${agent}` }],
    };
  }

  return {
    content: [{ type: "text", text: `Unknown tool: ${name}` }],
    isError: true,
  };
});

const transport = new StdioServerTransport();
await server.connect(transport);
