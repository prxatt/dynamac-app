/**
 * Claude Code usage from files already on this Mac, no credentials and no network: the token counts
 * Claude Code writes to ~/.claude/projects/**\/*.jsonl. This is the same local data ccusage reads.
 * It describes YOUR use (the current 5-hour block, and how it compares to your own busiest block).
 * It is not the plan limit, which only Anthropic knows.
 */
import { readdir, stat, open, readFile, writeFile, mkdir } from "node:fs/promises";
import { homedir } from "node:os";
import { dirname, join } from "node:path";

const HOUR = 3_600_000;
const BLOCK = 5 * HOUR;
const KEEP = 36 * 24 * HOUR;
const WEEK = 7 * 24 * HOUR;

const hourKey = (ms) => new Date(Math.floor(ms / HOUR) * HOUR).toISOString();

/** Token total for one transcript line, or undefined when it carries no usage. */
export function lineTokens(line) {
  if (!line.includes('"usage"')) return undefined;
  let row;
  try { row = JSON.parse(line); } catch { return undefined; }
  const usage = row?.message?.usage;
  const at = Date.parse(row?.timestamp);
  if (!usage || !Number.isFinite(at)) return undefined;
  const tokens = [usage.input_tokens, usage.output_tokens, usage.cache_creation_input_tokens, usage.cache_read_input_tokens]
    .reduce((sum, n) => sum + (Number.isFinite(n) && n > 0 ? n : 0), 0);
  if (tokens <= 0) return undefined;
  return { at, tokens, id: `${row?.message?.id ?? ""}:${row?.requestId ?? ""}` };
}

async function walk(dir, out, minMtime) {
  let entries;
  try { entries = await readdir(dir, { withFileTypes: true }); } catch { return; }
  for (const entry of entries) {
    const path = join(dir, entry.name);
    if (entry.isDirectory()) await walk(path, out, minMtime);
    else if (entry.name.endsWith(".jsonl")) {
      try { if ((await stat(path)).mtimeMs >= minMtime) out.push(path); } catch { /* vanished */ }
    }
  }
}

/** Incremental scan: each file is read once, then only the bytes appended since last time. */
export async function scan({ root = join(homedir(), ".claude", "projects"), cachePath, now = Date.now(), deadline = Infinity } = {}) {
  let cache = { files: {} };
  try { cache = JSON.parse(await readFile(cachePath, "utf8")); } catch { /* first run */ }
  // v2 widened the history window from 9 to 36 days; an older index would silently miss the older lines.
  if (cache.version !== 2) cache = { version: 2, files: {} };
  cache.files ??= {};
  const paths = [];
  await walk(root, paths, now - KEEP);
  const live = new Set(paths);
  for (const known of Object.keys(cache.files)) if (!live.has(known)) delete cache.files[known];
  // Newest files first, so the current block is right even before the whole history is counted.
  const dated = [];
  for (const path of paths) { try { dated.push([path, (await stat(path)).mtimeMs]); } catch { /* vanished */ } }
  dated.sort((a, b) => b[1] - a[1]);
  let complete = true;
  for (const [path] of dated) {
    if (Date.now() > deadline) { complete = false; break; }
    const { size } = await stat(path);
    let entry = cache.files[path];
    if (!entry || size < entry.offset) entry = cache.files[path] = { offset: 0, hourly: {} };
    if (size === entry.offset) continue;
    const handle = await open(path, "r");
    try {
      const length = size - entry.offset;
      const buffer = Buffer.alloc(length);
      await handle.read(buffer, 0, length, entry.offset);
      const text = buffer.toString("utf8");
      // Only whole lines count; a half-written last line is read next time.
      const end = text.lastIndexOf("\n") + 1;
      const seen = new Set();
      for (const line of text.slice(0, end).split("\n")) {
        const hit = lineTokens(line);
        if (!hit || now - hit.at > KEEP || (hit.id !== ":" && seen.has(hit.id))) continue;
        seen.add(hit.id);
        const key = hourKey(hit.at);
        entry.hourly[key] = (entry.hourly[key] ?? 0) + hit.tokens;
      }
      entry.offset += Buffer.byteLength(text.slice(0, end), "utf8");
    } finally { await handle.close(); }
    if (cachePath) { await mkdir(dirname(cachePath), { recursive: true }); await writeFile(cachePath, JSON.stringify(cache)); }
  }
  if (cachePath) {
    await mkdir(dirname(cachePath), { recursive: true });
    await writeFile(cachePath, JSON.stringify(cache));
  }
  const hourly = {};
  for (const file of Object.values(cache.files)) for (const [key, n] of Object.entries(file.hourly)) hourly[key] = (hourly[key] ?? 0) + n;
  return { hourly, complete };
}

/** Group hours into 5-hour blocks (each starts at the hour of its first message), like ccusage. */
export function summarize(hourly, now = Date.now(), complete = true) {
  const hours = Object.entries(hourly).map(([k, n]) => [Date.parse(k), n]).filter(([t, n]) => Number.isFinite(t) && n > 0).sort((a, b) => a[0] - b[0]);
  const blocks = [];
  for (const [t, n] of hours) {
    const last = blocks[blocks.length - 1];
    if (last && t < last.end) last.tokens += n;
    else blocks.push({ start: t, end: t + BLOCK, tokens: n });
  }
  const last = blocks[blocks.length - 1];
  const current = last && now < last.end ? last : undefined;
  const past = blocks.filter((b) => b !== current).map((b) => b.tokens);
  // Busiest rolling 7 days in the history, to compare this week with your own best.
  let peakWeek = 0, windowSum = 0, from = 0;
  for (let i = 0; i < hours.length; i++) {
    windowSum += hours[i][1];
    while (hours[i][0] - hours[from][0] >= WEEK) windowSum -= hours[from++][1];
    peakWeek = Math.max(peakWeek, windowSum);
  }
  const weekTokens = hours.filter(([t]) => now - t < WEEK).reduce((sum, [, n]) => sum + n, 0);
  return {
    ...(current ? { blockStart: current.start / 1000, blockEnd: current.end / 1000, blockTokens: current.tokens } : {}),
    peakBlockTokens: Math.max(0, ...past, current?.tokens ?? 0),
    weekTokens,
    peakWeekTokens: Math.max(peakWeek, weekTokens),
    // Peaks are only meaningful once the whole history has been counted.
    complete,
  };
}
