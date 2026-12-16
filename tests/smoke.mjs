// Smoke test: pull the parser and server adapters out of index.html and check them
// against a real Splash /metrics sample. Run with: node tests/smoke.mjs
import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';

const html = readFileSync(new URL('../index.html', import.meta.url), 'utf8');
const script = html.match(/<script type="module">([\s\S]*?)<\/script>/)[1];
const start = script.indexOf('// ---------- Prometheus text parsing');
const end = script.indexOf('async function loadModels');
const { prom, ADAPTERS } = new Function(script.slice(start, end) + '\nreturn { prom, ADAPTERS };')();

const sample = readFileSync(new URL('./fixtures/splash.prom', import.meta.url), 'utf8');
const a = ADAPTERS.splash.metrics(prom(sample));
assert.equal(a.out, 12022);
assert.equal(a.inp, 47422);
assert.equal(a.active, 1);
assert.equal(a.totals.requests, 30);
assert.equal(a.extra.thermal, 'fair');
assert.equal(a.extra.pressure, 'normal');
assert.ok(Math.abs(a.extra.cache - 0.9308) < 1e-3);

const b = ADAPTERS.splash.metrics(prom(sample.replace('12022', '12222')));
assert.equal((b.out - a.out) / 2, 100, 'live rate from counter delta');

const v = ADAPTERS.vllm.metrics(prom('vllm:generation_tokens_total{m="x"} 10\nvllm:num_requests_running 2\n' +
  'vllm:request_success_total{r="stop"} 3\nvllm:request_success_total{r="length"} 1'));
assert.deepEqual([v.out, v.active, v.totals.requests], [10, 2, 4]);

const l = ADAPTERS.llamacpp.metrics(prom('llamacpp:tokens_predicted_total 50\nllamacpp:prompt_tokens_total 200\nllamacpp:requests_processing 1'));
assert.deepEqual([l.out, l.inp, l.active], [50, 200, 1]);

assert.ok(!('x' in prom('# comment\nx_bucket{le="1"} 5').sum), 'histogram buckets are skipped');
// Addresses typed into the app: only plain http(s) may reach curl.
const sb = script.slice(script.indexOf('function safeBase'), script.indexOf('const get = '));
const safeBase = new Function(sb + '\nreturn safeBase;')();
assert.equal(safeBase('http://localhost:8000/'), 'http://localhost:8000');
for (const bad of ['file:///etc/passwd', '-o/tmp/x', '--config x', 'ftp://x', 'http://u:p@localhost:1', 'http://localhost:8000 -o x', 'localhost:8000'])
  assert.equal(safeBase(bad), null, bad);

console.log('smoke test passed');
