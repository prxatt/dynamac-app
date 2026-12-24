import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, readFile, writeFile, mkdir, utimes, readdir, rm } from 'node:fs/promises';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { setTimeout as pause } from 'node:timers/promises';
import { updateStatus, setStatusEntry, clearStatusEntries } from '../status-store.mjs';
import { Client } from '@modelcontextprotocol/sdk/client/index.js';
import { StdioClientTransport } from '@modelcontextprotocol/sdk/client/stdio.js';

async function fixture(run) {
  const dir = await mkdtemp(join(tmpdir(), 'dynamac-status-test-'));
  try { await run(join(dir, 'status.json'), dir); }
  finally { await rm(dir, { recursive: true, force: true }); }
}

test('valid empty clear is preserved, and malformed data is not overwritten', async () => {
  await fixture(async path => {
    await updateStatus(path, doc => { doc.agents['Codex::one'] = { task: 'One' }; });
    await updateStatus(path, doc => { delete doc.agents['Codex::one']; });
    assert.deepEqual(JSON.parse(await readFile(path, 'utf8')), { agents: {} });
    await writeFile(path, '{partial');
    await assert.rejects(updateStatus(path, () => {}));
    assert.equal(await readFile(path, 'utf8'), '{partial');
    await writeFile(path, '{"agents":[]}');
    await assert.rejects(updateStatus(path, () => {}), /Invalid status document/);
  });
});

test('mutation failure releases the lock, retains old data and leaves no temp files', async () => {
  await fixture(async (path, dir) => {
    await updateStatus(path, doc => { doc.agents.keep = { task: 'Keep' }; });
    await assert.rejects(updateStatus(path, doc => { doc.agents.keep = {}; throw new Error('fail'); }), /fail/);
    assert.equal(JSON.parse(await readFile(path, 'utf8')).agents.keep.task, 'Keep');
    await updateStatus(path, doc => { doc.agents.other = {}; });
    assert.deepEqual(await readdir(dir), ['status.json']);
  });
});

test('an abandoned stale lock is recovered without dropping saved sessions', async () => {
  await fixture(async path => {
    await writeFile(path, '{"agents":{"keep":{"task":"Keep"}}}');
    await mkdir(`${path}.lock`);
    await utimes(`${path}.lock`, new Date(0), new Date(0));
    await updateStatus(path, doc => { doc.agents.new = {}; });
    assert.equal(JSON.parse(await readFile(path, 'utf8')).agents.keep.task, 'Keep');
  });
});

test('independent MCP processes preserve all sessions and readers see complete JSON', async () => {
  await fixture(async path => {
    const clients = [];
    let finished = false;
    let reads = 0;
    const reader = (async () => {
      while (!finished) {
        try {
          const doc = JSON.parse(await readFile(path, 'utf8'));
          assert.ok(doc.agents && !Array.isArray(doc.agents));
          reads++;
        } catch (error) { if (error.code !== 'ENOENT') throw error; }
        await pause(2);
      }
    })();
    try {
      await Promise.all(Array.from({ length: 8 }, async (_, i) => {
        const transport = new StdioClientTransport({
          command: process.execPath,
          args: [new URL('../index.mjs', import.meta.url).pathname],
          env: { ...process.env, DYNAMAC_STATUS_PATH: path },
          stderr: 'pipe',
        });
        const client = new Client({ name: `test-${i}`, version: '1.0' });
        clients.push(client);
        await client.connect(transport);
        for (let n = 0; n < 6; n++) {
          const result = await client.callTool({ name: 'set_agent_status', arguments: {
            agent: 'ChatGPT', session: `worker-${i}-${n}`, task: `Task ${n}`, state: 'working', live: true,
          } });
          assert.ok(!result.isError);
        }
      }));
      const doc = JSON.parse(await readFile(path, 'utf8'));
      assert.equal(Object.keys(doc.agents).length, 48);
      assert.equal(doc.agents['Codex::worker-0-0'].state, 'working');
      await clients[0].callTool({ name: 'clear_agent_status', arguments: { agent: 'Codex', session: 'worker-0-0' } });
      const cleared = JSON.parse(await readFile(path, 'utf8'));
      assert.equal(Object.keys(cleared.agents).length, 47);
      assert.equal(cleared.completions['Codex::worker-0-0'].state, 'completed');
      const completed = await clients[0].callTool({ name: 'set_agent_status', arguments: {
        agent: 'Codex', session: 'worker-0-0', task: 'Ready for review', state: 'completed',
      } });
      assert.ok(!completed.isError);
      assert.equal(JSON.parse(await readFile(path, 'utf8')).agents['Codex::worker-0-0'].live, false);
      await clients[0].callTool({ name: 'clear_agent_status', arguments: { agent: 'Codex', all: true } });
      assert.deepEqual(JSON.parse(await readFile(path, 'utf8')).agents, {});
      const invalid = await clients[0].callTool({ name: 'set_agent_status', arguments: { agent: 'Codex', task: 'Bad', state: 'invented' } });
      assert.equal(invalid.isError, true);
      assert.ok(reads > 0);
    } finally {
      finished = true;
      await reader;
      await Promise.all(clients.map(client => client.close()));
    }
  });
});


test('completion is explicit, session-specific, and consumed by new work', () => {
  const now = new Date('2026-10-09T12:00:00Z');
  const doc = { agents: {} };
  const entry = { task: 'Finished edit', workspace: '/test/one', live: true, state: 'working', updatedAt: now.toISOString(), usagePercent: 30 };
  setStatusEntry(doc, 'Codex::one', entry);
  setStatusEntry(doc, 'Codex::two', entry);
  clearStatusEntries(doc, ['Codex::one'], now);
  assert.equal(doc.agents['Codex::one'], undefined);
  assert.equal(doc.agents['Codex::two'].state, 'working');
  assert.equal(doc.completions['Codex::one'].state, 'completed');
  assert.equal(doc.completions['Codex::one'].live, false);
  assert.equal(doc.completions['Codex::one'].usagePercent, undefined);
  const saved = { ...doc.completions['Codex::one'] };
  clearStatusEntries(doc, ['Codex::one'], new Date(now.getTime() + 1000));
  assert.deepEqual(doc.completions['Codex::one'], saved);
  setStatusEntry(doc, 'Codex::one', entry);
  assert.equal(doc.completions['Codex::one'], undefined);
  setStatusEntry(doc, 'Codex::one', { ...entry, live: false, state: 'completed' });
  clearStatusEntries(doc, ['Codex::one'], now);
  assert.equal(doc.completions['Codex::one'].updatedAt, now.toISOString());
});

test('idle, expired, missing and malformed reports never invent a completion', () => {
  const now = new Date('2026-10-09T12:00:00Z');
  const doc = { agents: {
    idle: { live: true, state: 'idle', updatedAt: now.toISOString() },
    expired: { live: true, updatedAt: new Date(now.getTime() - 120001).toISOString() },
    future: { live: true, updatedAt: new Date(now.getTime() + 5001).toISOString() },
    malformed: { live: true, updatedAt: 'invalid' },
    unknown: { live: false, updatedAt: now.toISOString() },
  } };
  clearStatusEntries(doc, [...Object.keys(doc.agents), 'missing'], now);
  assert.deepEqual(doc.agents, {});
  assert.equal(doc.completions, undefined);
});

test('completion retention is bounded and newest results are preserved', () => {
  const doc = { agents: {} };
  for (let i = 0; i < 200; i++) {
    const updatedAt = new Date(1700000000000 + i * 1000).toISOString();
    setStatusEntry(doc, `Codex::${i}`, { task: 'Done', state: 'completed', updatedAt });
  }
  assert.equal(Object.keys(doc.completions).length, 128);
  assert.equal(doc.completions['Codex::71'], undefined);
  assert.equal(doc.completions['Codex::199'].state, 'completed');
});

test('malformed completion document is retained instead of overwritten', async () => {
  await fixture(async path => {
    const raw = '{"agents":{},"completions":[]}';
    await writeFile(path, raw);
    await assert.rejects(updateStatus(path, () => {}), /Invalid status document/);
    assert.equal(await readFile(path, 'utf8'), raw);
  });
});

test('Claude chats need a session id; server tells the model the lifecycle contract', async () => {
  await fixture(async path => {
    const client = new Client({ name: 'claude-chat', version: '1.0' });
    await client.connect(new StdioClientTransport({
      command: process.execPath,
      args: [new URL('../index.mjs', import.meta.url).pathname],
      env: { ...process.env, DYNAMAC_STATUS_PATH: path },
      stderr: 'pipe',
    }));
    try {
      const instructions = client.getInstructions();
      assert.match(instructions, /stable session id/);
      assert.match(instructions, /Never estimate/);
      const anonymous = await client.callTool({ name: 'set_agent_status', arguments: { agent: 'Claude', task: 'No chat id', state: 'working' } });
      assert.equal(anonymous.isError, true);
      await assert.rejects(readFile(path, 'utf8'), { code: 'ENOENT' });
      for (const id of ['chat-a', 'chat-b']) {
        const ok = await client.callTool({ name: 'set_agent_status', arguments: { agent: 'Claude', session: id, task: `Task ${id}`, state: 'working' } });
        assert.ok(!ok.isError);
      }
      const doc = JSON.parse(await readFile(path, 'utf8'));
      assert.deepEqual(Object.keys(doc.agents).sort(), ['Claude::chat-a', 'Claude::chat-b']);
      // Other agents keep their existing keying.
      const cursor = await client.callTool({ name: 'set_agent_status', arguments: { agent: 'Cursor', task: 'Legacy row' } });
      assert.ok(!cursor.isError);
      assert.ok(JSON.parse(await readFile(path, 'utf8')).agents.Cursor);
    } finally { await client.close(); }
  });
});
