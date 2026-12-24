#!/usr/bin/env node
/**
 * Claude Code statusLine command -> Dynamac context. Claude Code passes real context-window
 * numbers on stdin; this records the used percentage on the session's existing status row and
 * prints a short line for Claude Code's own status bar. It never creates a row, never refreshes
 * the row's liveness, and writes nothing when the numbers are missing (early in a session).
 */
import { homedir } from "node:os";
import { join } from "node:path";
import { updateStatus } from "./status-store.mjs";

const statusPath = process.env.DYNAMAC_STATUS_PATH || join(homedir(), ".dynamac", "agent-status.json");

/** Used percentage 0-100 from Claude Code's context_window, or undefined when not reported. */
export function contextUsedPercent(input) {
  const value = input?.context_window?.used_percentage;
  if (!Number.isFinite(value) || value < 0 || value > 100) return undefined;
  return Math.round(value);
}

/** Plan limits (Pro and Max only): used percentage and reset time for each window, or undefined. */
export function planLimits(input) {
  const read = (w) => {
    const used = w?.used_percentage;
    if (!Number.isFinite(used) || used < 0 || used > 100) return undefined;
    const raw = w?.resets_at;
    const resetsAt = Number.isFinite(raw) ? raw : (typeof raw === "string" && Number.isFinite(Date.parse(raw)) ? Date.parse(raw) / 1000 : undefined);
    return { usedPercent: used, ...(resetsAt > 0 ? { resetsAt } : {}) };
  };
  const fiveHour = read(input?.rate_limits?.five_hour), sevenDay = read(input?.rate_limits?.seven_day);
  return fiveHour || sevenDay ? { ...(fiveHour ? { fiveHour } : {}), ...(sevenDay ? { sevenDay } : {}) } : undefined;
}

export async function record(input, path = statusPath, now = new Date()) {
  const sessionId = String(input?.session_id ?? "");
  const used = contextUsedPercent(input);
  const limits = planLimits(input);
  if (limits) {
    // Account scope: one record for the plan, whichever chat reported it.
    await updateStatus(path, (doc) => { (doc.accountUsage ??= {}).claude = { ...limits, observedAt: now.toISOString() }; });
  }
  if (!sessionId || used === undefined) return undefined;
  let wrote = false;
  await updateStatus(path, (doc) => {
    const entry = doc.agents[`Claude::${sessionId}`];
    if (!entry) return;
    wrote = true;
    entry.usagePercent = used;
    entry.usageLabel = `${used}% context`;
    entry.usageSource = "claudeCodeStatusLine";
    entry.usageObservedAt = now.toISOString();
  });
  return wrote ? used : undefined;
}

if (import.meta.url === `file://${process.argv[1]}`) {
  let line = "";
  try {
    let raw = "";
    for await (const chunk of process.stdin) raw += chunk;
    const input = JSON.parse(raw);
    const used = contextUsedPercent(input);
    await record(input);
    if (used !== undefined) line = `${100 - used}% context left`;
  } catch { /* a status line must never fail the session */ }
  process.stdout.write(line);
}
