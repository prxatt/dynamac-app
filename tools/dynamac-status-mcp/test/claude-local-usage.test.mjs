import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, mkdir, writeFile, appendFile, rm } from 'node:fs/promises';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { lineTokens, scan, summarize } from '../claude-local-usage.mjs';

const row = (iso, n, id) => JSON.stringify({ type: 'assistant', timestamp: iso, requestId: `r${id}`, message: { id: `m${id}`, usage: { input_tokens: n, output_tokens: 0, cache_read_input_tokens: 0 } } }) + '\n';

test('only lines with real usage count; no prompt text is read or kept', () => {
  assert.equal(lineTokens('{"type":"user","message":{"content":"secret"}}'), undefined);
  assert.equal(lineTokens('not json "usage"'), undefined);
  assert.equal(lineTokens(row('2026-10-22T10:00:00Z', 0, 1)), undefined);
  assert.equal(lineTokens(row('2026-10-22T10:00:00Z', 7, 2)).tokens, 7);
});

test('blocks start at the first message hour, last five hours and split on gaps', () => {
  const t = (h) => `2026-10-22T${String(h).padStart(2, '0')}:00:00.000Z`;
  const hourly = { [t(1)]: 100, [t(3)]: 50, [t(7)]: 10, [t(8)]: 5 };
  const now = Date.parse(t(9));
  const s = summarize(hourly, now);
  assert.equal(s.blockStart, Date.parse(t(7)) / 1000);
  assert.equal(s.blockEnd, Date.parse(t(12)) / 1000);
  assert.equal(s.blockTokens, 15);
  assert.equal(s.peakBlockTokens, 150, 'the earlier block is the busiest');
  assert.equal(summarize(hourly, Date.parse(t(20))).blockTokens, undefined, 'no block is current once it has ended');
});

test('scan is incremental, de-duplicates streamed lines and ignores half-written ones', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'dynamac-usage-'));
  try {
    const root = join(dir, 'projects', 'p'); await mkdir(root, { recursive: true });
    const file = join(root, 's.jsonl'); const cachePath = join(dir, 'cache.json');
    const now = Date.parse('2026-10-22T10:30:00Z');
    await writeFile(file, row('2026-10-22T10:05:00Z', 100, 1) + row('2026-10-22T10:06:00Z', 100, 1) + '{"timestamp":"2026-10-22T10:07:00Z","message":{"usage":{"input_tok');
    let { hourly } = await scan({ root: join(dir, 'projects'), cachePath, now });
    assert.equal(Object.values(hourly).reduce((a, b) => a + b, 0), 100, 'duplicate id counted once, partial line skipped');
    await appendFile(file, 'ens":5}}}\n' + row('2026-10-22T10:20:00Z', 50, 2));
    ({ hourly } = await scan({ root: join(dir, 'projects'), cachePath, now }));
    assert.equal(Object.values(hourly).reduce((a, b) => a + b, 0), 155, 'the completed line now counts');
    ({ hourly } = await scan({ root: join(dir, 'projects'), cachePath, now }));
    assert.equal(Object.values(hourly).reduce((a, b) => a + b, 0), 155, 'a second scan adds nothing');
  } finally { await rm(dir, { recursive: true, force: true }); }
});

test('the hook records the local block at account scope and throttles to once a minute', async () => {
  const { refreshLocalUsage } = await import('../claude-code-hook.mjs');
  const { readFile } = await import('node:fs/promises');
  const dir = await mkdtemp(join(tmpdir(), 'dynamac-usage-hook-'));
  try {
    const root = join(dir, 'projects', 'p'); await mkdir(root, { recursive: true });
    await writeFile(join(root, 's.jsonl'), row('2026-10-22T10:05:00Z', 1000, 1));
    const path = join(dir, 'status.json'); const cachePath = join(dir, 'cache.json');
    const now = Date.parse('2026-10-22T10:30:00Z');
    await refreshLocalUsage({ path, root: join(dir, 'projects'), cachePath, now });
    const first = JSON.parse(await readFile(path, 'utf8')).accountUsage.claudeLocal;
    assert.equal(first.blockTokens, 1000);
    assert.equal(first.complete, true);
    assert.equal(first.peakWeekTokens, 1000);
    assert.equal(first.blockEnd, Date.parse('2026-10-22T15:00:00Z') / 1000);
    await appendFile(join(root, 's.jsonl'), row('2026-10-22T10:20:00Z', 500, 2));
    await refreshLocalUsage({ path, root: join(dir, 'projects'), cachePath, now: now + 10_000 });
    assert.equal(JSON.parse(await readFile(path, 'utf8')).accountUsage.claudeLocal.blockTokens, 1000, 'throttled');
    await refreshLocalUsage({ path, root: join(dir, 'projects'), cachePath, now: now + 90_000 });
    assert.equal(JSON.parse(await readFile(path, 'utf8')).accountUsage.claudeLocal.blockTokens, 1500);
  } finally { await rm(dir, { recursive: true, force: true }); }
});

test('weekly: rolling seven days compared with your own busiest week; an unfinished history is flagged', async () => {
  const day = (d, h = 0) => `2026-10-${String(d).padStart(2, '0')}T${String(h).padStart(2, '0')}:00:00.000Z`;
  const hourly = { [day(1)]: 700, [day(3)]: 300, [day(15)]: 200, [day(20)]: 100 };
  const s = summarize(hourly, Date.parse(day(21)), false);
  assert.equal(s.weekTokens, 300, 'days 15 and 20 are inside the last seven days; days 1 and 3 are not');
  assert.equal(s.peakWeekTokens, 1000, 'days 1 to 3 were the busiest week');
  assert.equal(s.complete, false);
  assert.equal(summarize(hourly, Date.parse(day(21))).complete, true);
});

test('a scan past its deadline stops cleanly, keeps progress and reports incomplete', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'dynamac-usage-deadline-'));
  try {
    const root = join(dir, 'projects', 'p'); await mkdir(root, { recursive: true });
    await writeFile(join(root, 'a.jsonl'), row('2026-10-22T10:05:00Z', 10, 1));
    const result = await scan({ root: join(dir, 'projects'), cachePath: join(dir, 'c.json'), now: Date.parse('2026-10-22T10:30:00Z'), deadline: 0 });
    assert.equal(result.complete, false);
    const again = await scan({ root: join(dir, 'projects'), cachePath: join(dir, 'c.json'), now: Date.parse('2026-10-22T10:30:00Z') });
    assert.equal(again.complete, true);
    assert.equal(Object.values(again.hourly).reduce((a, b) => a + b, 0), 10);
  } finally { await rm(dir, { recursive: true, force: true }); }
});
