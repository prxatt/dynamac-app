#!/usr/bin/env node
/**
 * Claude Code hook -> Dynamac status. Reads one hook event from stdin and updates
 * ~/.dynamac/agent-status.json, so a Claude Code session reports without the model
 * having to call a tool. Reports only real facts: lifecycle events and the token
 * count of the last request. Never writes prompt text, never estimates context.
 */
import { open } from "node:fs/promises";
import { homedir } from "node:os";
import { basename, join } from "node:path";
import { updateStatus, setStatusEntry, clearStatusEntries } from "./status-store.mjs";
import { scan, summarize } from "./claude-local-usage.mjs";

const statusPath = process.env.DYNAMAC_STATUS_PATH || join(homedir(), ".dynamac", "agent-status.json");

/** Context size of the last request: input + cache tokens, read from the transcript tail. */
export async function lastContextTokens(transcriptPath) {
  if (!transcriptPath) return undefined;
  let handle;
  try {
    handle = await open(transcriptPath, "r");
    const { size } = await handle.stat();
    const length = Math.min(size, 256 * 1024);
    const buffer = Buffer.alloc(length);
    await handle.read(buffer, 0, length, size - length);
    const lines = buffer.toString("utf8").split("\n").reverse();
    for (const line of lines) {
      if (!line.includes('"usage"')) continue;
      let row;
      try { row = JSON.parse(line); } catch { continue; }
      const usage = row?.message?.usage;
      if (!usage || row.isSidechain) continue;
      const total = [usage.input_tokens, usage.cache_creation_input_tokens, usage.cache_read_input_tokens]
        .reduce((sum, n) => sum + (Number.isFinite(n) ? n : 0), 0);
      if (total > 0) return total;
    }
  } catch { /* unreadable transcript: report no context */ }
  finally { await handle?.close(); }
  return undefined;
}

export function tokenLabel(total) {
  if (!Number.isFinite(total) || total <= 0) return undefined;
  const text = total >= 1_000_000 ? `${(total / 1_000_000).toFixed(1)}m` : total >= 1000 ? `${Math.round(total / 1000)}k` : `${total}`;
  return `${text} tokens in context`;
}

/** Pure event -> report mapping, exported for tests. */
export function reportFor(event) {
  const folder = event.cwd ? basename(event.cwd) : "project";
  switch (event.hook_event_name) {
    case "UserPromptSubmit":
    case "PreToolUse":
    case "PostToolUse":
      return { state: "working", task: `Working in ${folder}` };
    case "Notification":
      return /permission|approve|needs? your/i.test(event.message ?? "")
        ? { state: "needsYou", task: "Needs your permission" } : undefined;
    case "Stop":
      return { state: "completed", task: `Finished in ${folder}` };
    case "SessionEnd":
      return { clear: true };
    default:
      return undefined;
  }
}

export async function handle(event, path = statusPath, now = new Date()) {
  const sessionId = String(event?.session_id ?? "");
  if (!sessionId) return;
  const report = reportFor(event);
  if (!report) return;
  const key = `Claude::${sessionId}`;
  if (report.clear) {
    await updateStatus(path, (doc) => clearStatusEntries(doc, [key], now));
    return;
  }
  const tokens = report.state === "completed" && !event.transcript_path ? undefined : await lastContextTokens(event.transcript_path);
  await updateStatus(path, (doc) => {
    const existing = doc.agents[key];
    // Tool heartbeats fire constantly; skip a write that would change nothing visible.
    if (event.hook_event_name === "PostToolUse" || event.hook_event_name === "PreToolUse") {
      const age = existing ? now.getTime() - Date.parse(existing.updatedAt) : Infinity;
      if (existing?.state === "working" && age < 10_000) return;
    }
    setStatusEntry(doc, key, {
      task: report.task,
      workspace: event.cwd,
      live: report.state !== "completed",
      updatedAt: now.toISOString(),
      state: report.state,
      // Exact context from the status line wins and is carried through; otherwise record the
      // measured token count and let the app decide whether the window size is known.
      ...(existing?.usageSource === "claudeCodeStatusLine" && now.getTime() - Date.parse(existing.usageObservedAt) < 600_000
        ? { usagePercent: existing.usagePercent, usageLabel: existing.usageLabel, usageSource: existing.usageSource, usageObservedAt: existing.usageObservedAt }
        : tokens ? { contextTokens: tokens, usageSource: "claudeTranscript", usageObservedAt: now.toISOString() } : {}),
    });
  });
}

/** Record the current 5-hour block from local files. At most once a minute; never throws. */
export async function refreshLocalUsage({ path = statusPath, root, cachePath = join(homedir(), ".dynamac", "cache", "claude-usage-index.json"), now = Date.now() } = {}) {
  try {
    let fresh = false;
    await updateStatus(path, (doc) => {
      const seen = Date.parse(doc.accountUsage?.claudeLocal?.observedAt);
      fresh = Number.isFinite(seen) && now - seen < 60_000;
    });
    if (fresh) return;
    const result = await scan({ root, cachePath, now, deadline: Date.now() + 20_000 });
    const summary = summarize(result.hourly, now, result.complete);
    await updateStatus(path, (doc) => {
      (doc.accountUsage ??= {}).claudeLocal = { ...summary, observedAt: new Date(now).toISOString() };
    });
  } catch { /* usage is a convenience; the hook must stay silent */ }
}

if (import.meta.url === `file://${process.argv[1]}`) {
  try {
    let raw = "";
    for await (const chunk of process.stdin) raw += chunk;
    const event = JSON.parse(raw);
    await handle(event);
    if (event.hook_event_name === "Stop" || event.hook_event_name === "UserPromptSubmit") {
      // Counting history can take seconds the first time, so it runs detached and never delays Claude Code.
      const { spawn } = await import("node:child_process");
      const { fileURLToPath } = await import("node:url");
      spawn(process.execPath, [fileURLToPath(new URL("./claude-local-usage-run.mjs", import.meta.url))], { detached: true, stdio: "ignore" }).unref();
    }
  } catch { /* a hook must never block or fail the Claude Code session */ }
}
