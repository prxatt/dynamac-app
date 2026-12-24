import { mkdir, open, readFile, rename, rm } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { randomUUID } from 'node:crypto';
import lockfile from 'proper-lockfile';

// Every writer uses the SAME path/options. Lock the whole read-modify-write,
// then atomically replace the document so app/XPC readers never see half JSON.
export async function updateStatus(path, mutate) {
  path = resolve(path);
  await mkdir(dirname(path), { recursive: true, mode: 0o700 });
  const release = await lockfile.lock(path, {
    realpath: false, stale: 30_000, update: 5_000,
    retries: { retries: 100, factor: 1, minTimeout: 50, maxTimeout: 100, randomize: true },
  });
  let temporary;
  try {
    let doc;
    try { doc = JSON.parse(await readFile(path, 'utf8')); }
    catch (error) {
      if (error.code !== 'ENOENT') throw error;
      doc = { agents: {} };
    }
    if (!doc || typeof doc !== 'object' || Array.isArray(doc) ||
        !doc.agents || typeof doc.agents !== 'object' || Array.isArray(doc.agents) ||
        (doc.completions != null && (typeof doc.completions !== 'object' || Array.isArray(doc.completions)))) {
      throw new Error('Invalid status document; refusing to overwrite existing data');
    }
    mutate(doc);
    temporary = `${path}.${process.pid}.${randomUUID()}.tmp`;
    const handle = await open(temporary, 'wx', 0o600);
    try {
      await handle.writeFile(JSON.stringify(doc, null, 2), 'utf8');
      await handle.sync();
    } finally { await handle.close(); }
    await rename(temporary, path);
    temporary = undefined;
    return doc;
  } finally {
    try { if (temporary) await rm(temporary, { force: true }); }
    finally { await release(); }
  }
}

function trimCompletions(doc) {
  doc.completions = Object.fromEntries(Object.entries(doc.completions ?? {})
    .sort((a, b) => Date.parse(b[1].updatedAt) - Date.parse(a[1].updatedAt)).slice(0, 128));
}

export function setStatusEntry(doc, key, entry) {
  doc.agents[key] = entry;
  if (entry.state === 'completed') {
    doc.completions ??= {};
    doc.completions[key] = { task: entry.task, workspace: entry.workspace, live: false, state: 'completed', updatedAt: entry.updatedAt };
    trimCompletions(doc);
  } else if (doc.completions) {
    delete doc.completions[key];
  }
}

export function clearStatusEntries(doc, keys, now = new Date()) {
  for (const key of keys) {
    const entry = doc.agents[key];
    const age = entry ? now.getTime() - Date.parse(entry.updatedAt) : Infinity;
    if (entry && age >= -5000 && age <= 120000 && entry.state !== 'completed' &&
        (entry.state === 'working' || entry.state === 'needsYou' || (!entry.state && entry.live === true))) {
      doc.completions ??= {};
      doc.completions[key] = { task: entry.task, workspace: entry.workspace, live: false, state: 'completed', updatedAt: now.toISOString() };
    }
    delete doc.agents[key];
  }
  if (doc.completions) trimCompletions(doc);
}

/**
 * Row identity. A Claude Desktop MCP server is shared by every chat, so a Claude
 * report without a session or workspace would overwrite another chat's row.
 */
export function storeKeyFor(agent, workspace, session) {
  const id = session || workspace;
  if (!id && agent === 'Claude') {
    return { error: 'Claude reports need a stable session id. Generate one UUID at the start of this chat and pass it as `session` on every call so concurrent chats stay separate.' };
  }
  return { key: id ? `${agent}::${id}` : agent };
}
