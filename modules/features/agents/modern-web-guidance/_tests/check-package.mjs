import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, mkdirSync, openSync, closeSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const [binary, skillRoot, version] = process.argv.slice(2);
const work = mkdtempSync(join(tmpdir(), 'modern-web-guidance-check-'));
const env = { ...process.env, PATH: '/no-package-runners', DISABLE_TELEMETRY: '1' };
function run(args, { status = 0, stdio } = {}) {
  const result = spawnSync(binary, args, { cwd: work, env, stdio, encoding: 'utf8', timeout: 30000 });
  assert.ifError(result.error);
  assert.equal(result.status, status, result.stderr);
  return result;
}

assert.equal(run(['--version']).stdout.trim(), version);
const results = JSON.parse(run(['search', 'confirmation modal dialog']).stdout);
assert.ok(results.length > 0);
const catalog = JSON.parse(readFileSync(join(skillRoot, 'gen/guides.json'), 'utf8'));
const guideIds = new Set(catalog.map(guide => guide.id));
assert.ok(results.every(result => guideIds.has(result.id)));

function isGated(guide) {
  return guide.originTrials?.length || guide.volatileFeatures?.length;
}

// Search ranking can change without breaking the package. Choose a separate
// guide with a cross-reference to exercise retrieval independently of ranking.
const linked = catalog.find(guide =>
  !isGated(guide) &&
  readFileSync(join(skillRoot, 'guides', guide.category, `${guide.id}.md`), 'utf8').includes('modern-web-guidance retrieve'),
);
assert.ok(linked, 'Expected a retrievable guide with a cross-reference');
const outputPath = join(work, 'retrieved.md');
const output = openSync(outputPath, 'w');
try {
  run(['retrieve', linked.id], { stdio: ['ignore', output, 'pipe'] });
} finally {
  closeSync(output);
}
const guide = readFileSync(outputPath, 'utf8');
assert.ok(guide.includes(`--- Guide for ${linked.id} ---`));
assert.ok(guide.includes('modern-web-guidance retrieve'));
assert.ok(!guide.includes('npx'));

mkdirSync(join(work, 'scan-target'));
writeFileSync(join(work, 'scan-target/index.html'), '<!doctype html><html lang="en"><title>Test</title><body><p>Test</p></body></html>');
const scan = JSON.parse(run(['legacy-scan', join(work, 'scan-target'), '--json']).stdout);
assert.ok(scan && typeof scan === 'object');

const gated = catalog.find(isGated);
assert.ok(gated, 'Expected a guide that exercises the opt-in error path');
const denied = run(['retrieve', gated.id], { status: 1 });
assert.ok(denied.stderr.includes('modern-web-guidance set-allow-'));
assert.ok(!denied.stderr.includes('npx'));
console.log('Search, retrieval, scanning, and opt-in guidance work without package runners.');
