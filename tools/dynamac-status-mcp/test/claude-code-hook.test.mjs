import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, mkdir, writeFile, readFile, rm } from 'node:fs/promises';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { handle, reportFor, lastContextTokens } from '../claude-code-hook.mjs';

async function fixture(run) {
  const dir = await mkdtemp(join(tmpdir(), 'dynamac-hook-'));
  try { await run(join(dir, 'status.json'), dir); } finally { await rm(dir, { recursive: true, force: true }); }
}
const base = { session_id: 'abc', cwd: '/Users/x/Desktop/DynaMac' };

test('lifecycle: working, needs permission, completed, then session end', async () => {
  await fixture(async path => {
    const now = new Date();
    await handle({ ...base, hook_event_name: 'UserPromptSubmit', prompt: 'secret words' }, path, now);
    let doc = JSON.parse(await readFile(path, 'utf8'));
    assert.equal(doc.agents['Claude::abc'].state, 'working');
    assert.equal(doc.agents['Claude::abc'].task, 'Working in DynaMac');
    assert.ok(!JSON.stringify(doc).includes('secret words'));
    await handle({ ...base, hook_event_name: 'Notification', message: 'Claude needs your permission to use Bash' }, path, now);
    doc = JSON.parse(await readFile(path, 'utf8'));
    assert.equal(doc.agents['Claude::abc'].state, 'needsYou');
    await handle({ ...base, hook_event_name: 'Notification', message: 'Claude is waiting for your input' }, path, now);
    assert.equal(JSON.parse(await readFile(path, 'utf8')).agents['Claude::abc'].state, 'needsYou');
    await handle({ ...base, hook_event_name: 'Stop' }, path, now);
    doc = JSON.parse(await readFile(path, 'utf8'));
    assert.equal(doc.agents['Claude::abc'].state, 'completed');
    assert.equal(doc.agents['Claude::abc'].live, false);
    assert.equal(doc.completions['Claude::abc'].state, 'completed');
    await handle({ ...base, hook_event_name: 'SessionEnd' }, path, now);
    assert.equal(JSON.parse(await readFile(path, 'utf8')).agents['Claude::abc'], undefined);
  });
});

test('lifecycle updates keep the context the status line recorded; no token counts are written', async () => {
  await fixture(async path => {
    const { record } = await import('../claude-code-statusline.mjs');
    assert.equal(await record({ session_id: 'abc', context_window: { used_percentage: 41.6 } }, path), undefined, 'never creates a row');
    await handle({ ...base, hook_event_name: 'UserPromptSubmit' }, path);
    assert.equal(await record({ session_id: 'abc', context_window: { used_percentage: 41.6 } }, path, new Date()), 42);
    await handle({ ...base, hook_event_name: 'PostToolUse', transcript_path: '/nowhere' }, path);
    await handle({ ...base, hook_event_name: 'Stop' }, path);
    const row = JSON.parse(await readFile(path, 'utf8')).agents['Claude::abc'];
    assert.equal(row.state, 'completed');
    assert.equal(row.usagePercent, 42);
    assert.equal(row.usageLabel, '42% context');
    assert.equal(row.usageSource, 'claudeCodeStatusLine');
    assert.ok(!JSON.stringify(row).includes('contextTokens'), 'exact status-line context is not mixed with a token count');
  });
});

test('status line ignores missing or impossible numbers', async () => {
  const { contextUsedPercent } = await import('../claude-code-statusline.mjs');
  assert.equal(contextUsedPercent({}), undefined);
  assert.equal(contextUsedPercent({ context_window: { used_percentage: null } }), undefined);
  assert.equal(contextUsedPercent({ context_window: { used_percentage: 140 } }), undefined);
  assert.equal(contextUsedPercent({ context_window: { used_percentage: 0 } }), 0);
});

test('unknown events and missing session ids write nothing', async () => {
  await fixture(async path => {
    await handle({ hook_event_name: 'UserPromptSubmit' }, path);
    await handle({ ...base, hook_event_name: 'PreCompact' }, path);
    await assert.rejects(readFile(path, 'utf8'), { code: 'ENOENT' });
    assert.equal(reportFor({ hook_event_name: 'PreCompact' }), undefined);
  });
});

test('the script itself reads a hook event from stdin and writes the row', async () => {
  const { spawn } = await import('node:child_process');
  await fixture(async path => {
    const child = spawn(process.execPath, [new URL('../claude-code-hook.mjs', import.meta.url).pathname],
      { env: { ...process.env, DYNAMAC_STATUS_PATH: path }, stdio: ['pipe', 'ignore', 'ignore'] });
    child.stdin.end(JSON.stringify({ ...base, hook_event_name: 'UserPromptSubmit' }));
    await new Promise(resolve => child.on('close', resolve));
    assert.equal(JSON.parse(await readFile(path, 'utf8')).agents['Claude::abc'].state, 'working');
  });
});

test('without a status line the measured token count is recorded for the app to interpret', async () => {
  await fixture(async (path, dir) => {
    const transcript = join(dir, 't.jsonl');
    await writeFile(transcript, [
      JSON.stringify({ type: 'assistant', isSidechain: true, message: { usage: { input_tokens: 999999 } } }),
      JSON.stringify({ type: 'assistant', message: { usage: { input_tokens: 10, cache_creation_input_tokens: 2000, cache_read_input_tokens: 140000 } } }),
      '{broken',
    ].join('\n'));
    assert.equal(await lastContextTokens(transcript), 142010);
    assert.equal(await lastContextTokens(join(dir, 'missing.jsonl')), undefined);
    await handle({ ...base, hook_event_name: 'PostToolUse', transcript_path: transcript }, path);
    const row = JSON.parse(await readFile(path, 'utf8')).agents['Claude::abc'];
    assert.equal(row.contextTokens, 142010);
    assert.equal(row.usageSource, 'claudeTranscript');
    assert.equal(row.usageLabel, undefined, 'no percentage or label is invented by the hook');
  });
});

test('plan limits are recorded at account scope and impossible numbers are ignored', async () => {
  await fixture(async path => {
    const { record, planLimits } = await import('../claude-code-statusline.mjs');
    assert.equal(planLimits({}), undefined);
    assert.equal(planLimits({ rate_limits: { five_hour: { used_percentage: 120 } } }), undefined);
    await record({ session_id: 'nobody', rate_limits: { five_hour: { used_percentage: 23.5, resets_at: 1900000000 }, seven_day: { used_percentage: 41.2 } } }, path, new Date());
    const doc = JSON.parse(await readFile(path, 'utf8'));
    assert.equal(doc.accountUsage.claude.fiveHour.usedPercent, 23.5);
    assert.equal(doc.accountUsage.claude.fiveHour.resetsAt, 1900000000);
    assert.equal(doc.accountUsage.claude.sevenDay.usedPercent, 41.2);
    assert.deepEqual(doc.agents, {});
  });
});
