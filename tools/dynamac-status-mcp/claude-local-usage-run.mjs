#!/usr/bin/env node
// Detached worker: one scan at a time, never more often than the hook throttle allows.
import { open, rm, stat } from "node:fs/promises";
import { homedir } from "node:os";
import { join } from "node:path";
import { refreshLocalUsage } from "./claude-code-hook.mjs";

const lock = join(homedir(), ".dynamac", "cache", "claude-usage.lock");
try {
  try { if (Date.now() - (await stat(lock)).mtimeMs > 120_000) await rm(lock, { force: true }); } catch { /* none */ }
  const handle = await open(lock, "wx");
  await handle.close();
  try { await refreshLocalUsage(); } finally { await rm(lock, { force: true }); }
} catch { /* another scan is running, or the cache folder is missing */ }
