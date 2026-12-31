const assert = require('node:assert/strict');
const { spawn, execFileSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const net = require('node:net');
const crypto = require('node:crypto');
const mongoose = require('../spendhike_backend/node_modules/mongoose');

const root = path.resolve(__dirname, '..');
const evidence = path.join(root, 'qa_evidence');
const backend = path.join(root, 'spendhike_backend');
const runId = 'RUN-20261231-07';
fs.mkdirSync(evidence, { recursive: true });

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
async function freePort() {
  const server = net.createServer();
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const port = server.address().port;
  await new Promise((resolve) => server.close(resolve));
  return port;
}
async function waitForPort(port) {
  const deadline = Date.now() + 12000;
  while (Date.now() < deadline) {
    const connected = await new Promise((resolve) => {
      const socket = net.connect(port, '127.0.0.1');
      socket.once('connect', () => { socket.destroy(); resolve(true); });
      socket.once('error', () => resolve(false));
    });
    if (connected) return;
    await sleep(150);
  }
  throw new Error(`Local port ${port} unavailable`);
}
function percentile(values, p) {
  if (!values.length) return null;
  const sorted = [...values].sort((a, b) => a - b);
  return Math.round(sorted[Math.ceil((p / 100) * sorted.length) - 1] * 10) / 10;
}
function memoryMb(pid) {
  if (!pid || process.platform !== 'win32') return null;
  try {
    const raw = execFileSync('powershell', ['-NoProfile', '-Command',
      `(Get-Process -Id ${pid} -ErrorAction Stop).WorkingSet64`], { encoding: 'utf8', timeout: 4000 });
    return Math.round(Number(raw.trim()) / 1048576 * 10) / 10;
  } catch { return null; }
}
function summarize(samples, elapsedMs) {
  const groups = {};
  for (const endpoint of [...new Set(samples.map((x) => x.endpoint))]) {
    const s = samples.filter((x) => x.endpoint === endpoint);
    const times = s.filter((x) => x.ok).map((x) => x.ms);
    groups[endpoint] = { requests: s.length, errors: s.filter((x) => !x.ok).length,
      p50Ms: percentile(times, 50), p95Ms: percentile(times, 95), p99Ms: percentile(times, 99),
      maxMs: times.length ? Math.round(Math.max(...times) * 10) / 10 : null };
  }
  return { requests: samples.length, errors: samples.filter((x) => !x.ok).length,
    observedRps: Math.round(samples.length / (elapsedMs / 1000) * 100) / 100,
    elapsedMs: Math.round(elapsedMs), endpoints: groups };
}

(async () => {
  const result = { runId, dateUtc: new Date().toISOString(),
    scope: 'Exploratory bounded load; loopback Node API; disposable MongoDB; synthetic accounts only',
    profile: { baseline: '8 reads, 1 request/second', load: '20 bursts, 4 requests/burst, 1 burst/second',
      peakConcurrency: 4, totalMeasuredRequestsCeiling: 88, requestTimeoutMs: 5000,
      earlyStopUnexpectedErrors: 3, hardRunLimitSeconds: 90 }, phases: {},
    stopReason: null, integrity: null, resourceSamplesMb: {}, conclusion: null };
  const mongoPort = await freePort(), apiPort = await freePort();
  const mongoDir = fs.mkdtempSync(path.join(os.tmpdir(), 'spendhike-load-mongo-'));
  const mongoExe = process.env.QA_MONGOD || 'C:\\Program Files\\MongoDB\\Server\\7.0\\bin\\mongod.exe';
  const mongoLog = fs.openSync(path.join(evidence, 'load-mongo.log'), 'w');
  const apiLog = fs.openSync(path.join(evidence, 'load-backend.log'), 'w');
  const mongo = spawn(mongoExe, ['--bind_ip', '127.0.0.1', '--port', String(mongoPort),
    '--dbpath', mongoDir, '--quiet', '--noauth'], { stdio: ['ignore', mongoLog, mongoLog] });
  let api;
  let unexpectedErrors = 0;
  const startWall = Date.now();
  try {
    await waitForPort(mongoPort);
    const dbUri = `mongodb://127.0.0.1:${mongoPort}/spendhike_load_${crypto.randomBytes(4).toString('hex')}`;
    await mongoose.connect(dbUri, { serverSelectionTimeoutMS: 3000 });
    const base = `http://127.0.0.1:${apiPort}`;
    api = spawn(process.execPath, ['dist/index.js'], { cwd: backend,
      env: { ...process.env, NODE_ENV: 'test', PORT: String(apiPort), BACKEND_SERVER: base,
        MONGODB_URI: dbUri, JWT_SECRET: 'load-only-' + crypto.randomBytes(24).toString('hex'),
        JWT_REFRESH_SECRET: 'load-refresh-' + crypto.randomBytes(24).toString('hex'),
        RESEND_API_KEY: '', SMTP_USER: '', SMTP_PASS: '' },
      stdio: ['ignore', apiLog, apiLog] });
    await waitForPort(apiPort);
    const unique = crypto.randomBytes(5).toString('hex');
    async function setup(method, route, token, data) {
      const response = await fetch(base + route, { method,
        headers: { ...(token ? { Authorization: `Bearer ${token}` } : {}),
          ...(data ? { 'Content-Type': 'application/json' } : {}) },
        ...(data ? { body: JSON.stringify(data) } : {}), signal: AbortSignal.timeout(5000) });
      assert.ok(response.ok, `${method} ${route} setup returned ${response.status}`);
      return response.json();
    }
    const a = await setup('POST', '/api/v1/auth/signup', null,
      { name: 'LoadA', email: `loada-${unique}@spendhike.app`, password: 'Synthetic-qa-42!' });
    const b = await setup('POST', '/api/v1/auth/signup', null,
      { name: 'LoadB', email: `loadb-${unique}@spendhike.app`, password: 'Synthetic-qa-42!' });
    const ag = (await setup('POST', '/api/v1/groups', a.accessToken, { name: 'Load A' })).group._id;
    const bg = (await setup('POST', '/api/v1/groups', b.accessToken, { name: 'Load B' })).group._id;
    for (let i = 0; i < 10; i++) {
      await setup('POST', '/api/v1/transactions', a.accessToken,
        { projectId: ag, type: 'DEBIT', amount: 1, description: 'Synthetic seed' });
      await setup('POST', '/api/v1/transactions', b.accessToken,
        { projectId: bg, type: 'DEBIT', amount: 1, description: 'Synthetic seed' });
    }
    const collection = mongoose.connection.db.collection('transactions');
    const groupCollection = mongoose.connection.db.collection('projectgroups');
    const groupAId = new mongoose.Types.ObjectId(ag), groupBId = new mongoose.Types.ObjectId(bg);
    const countBefore = await collection.countDocuments({ projectId: groupAId });
    const balanceBefore = (await groupCollection.findOne({ _id: groupAId })).totalBalance;
    result.resourceSamplesMb.before = { backend: memoryMb(api.pid), mongo: memoryMb(mongo.pid) };

    async function measured(phase, endpoint, method, route, token, data) {
      const started = performance.now();
      let status = 0, ok = false, error = null;
      try {
        const response = await fetch(base + route, { method,
          headers: { Authorization: `Bearer ${token}`,
            ...(data ? { 'Content-Type': 'application/json' } : {}) },
          ...(data ? { body: JSON.stringify(data) } : {}), signal: AbortSignal.timeout(5000) });
        status = response.status;
        ok = status === (method === 'POST' ? 201 : 200);
        await response.arrayBuffer();
        if (!ok) error = `HTTP ${status}`;
      } catch (e) { error = e.name || e.message; }
      const sample = { phase, endpoint, status, ok, ms: Math.round((performance.now() - started) * 10) / 10,
        ...(error ? { error } : {}) };
      if (!ok) unexpectedErrors++;
      return sample;
    }
    for (let i = 0; i < 3; i++) {
      await measured('warmup', 'transactions', 'GET', '/api/v1/transactions', a.accessToken);
    }
    const baseline = [];
    let phaseStart = performance.now();
    for (let i = 0; i < 8; i++) {
      if (Date.now() - startWall > 90000) { result.stopReason = 'Hard run limit'; break; }
      baseline.push(await measured('baseline', i % 2 ? 'profit-loss' : 'transactions', 'GET',
        i % 2 ? '/api/v1/reports/profit-loss' : '/api/v1/transactions', a.accessToken));
      if (unexpectedErrors >= 3) { result.stopReason = 'Three unexpected errors'; break; }
      await sleep(Math.max(0, 1000 - (performance.now() - phaseStart - i * 1000)));
    }
    result.phases.baseline = summarize(baseline, performance.now() - phaseStart);
    result.resourceSamplesMb.afterBaseline = { backend: memoryMb(api.pid), mongo: memoryMb(mongo.pid) };

    const load = [];
    let successfulWrites = 0;
    phaseStart = performance.now();
    if (!result.stopReason) for (let burst = 0; burst < 20; burst++) {
      if (Date.now() - startWall > 90000) { result.stopReason = 'Hard run limit'; break; }
      const batch = await Promise.all([
        measured('load', 'transaction-write', 'POST', '/api/v1/transactions', a.accessToken,
          { projectId: ag, type: 'DEBIT', amount: 1, description: 'Synthetic load' }),
        measured('load', 'transactions', 'GET', '/api/v1/transactions', a.accessToken),
        measured('load', 'transactions', 'GET', '/api/v1/transactions', b.accessToken),
        measured('load', 'profit-loss', 'GET', '/api/v1/reports/profit-loss', a.accessToken),
      ]);
      load.push(...batch);
      if (batch[0].ok) successfulWrites++;
      if (unexpectedErrors >= 3) { result.stopReason = 'Three unexpected errors'; break; }
      await sleep(Math.max(0, 1000 - (performance.now() - phaseStart - burst * 1000)));
    }
    result.phases.load = summarize(load, performance.now() - phaseStart);
    result.resourceSamplesMb.afterLoad = { backend: memoryMb(api.pid), mongo: memoryMb(mongo.pid) };
    const countAfter = await collection.countDocuments({ projectId: groupAId });
    const balanceAfter = (await groupCollection.findOne({ _id: groupAId })).totalBalance;
    const bCountAfter = await collection.countDocuments({ projectId: groupBId });
    result.integrity = { countBefore, countAfter, successfulWrites,
      countDeltaMatches: countAfter - countBefore === successfulWrites,
      balanceBefore, balanceAfter, balanceDeltaMatches: balanceAfter - balanceBefore === -successfulWrites,
      otherGroupCountUnchanged: bCountAfter === 10 };
    result.conclusion = result.phases.load.errors === 0 && result.integrity.countDeltaMatches &&
      result.integrity.balanceDeltaMatches && result.integrity.otherGroupCountUnchanged && !result.stopReason
      ? 'Local bounded run completed without unexpected API errors or ledger mismatch; no approved SLO comparison'
      : 'Local bounded run observed an error, stop condition, or ledger mismatch; inspect evidence';
    console.log(JSON.stringify({ phases: result.phases, integrity: result.integrity,
      resourcesMb: result.resourceSamplesMb, stopReason: result.stopReason, conclusion: result.conclusion }, null, 2));
  } catch (error) {
    result.stopReason = result.stopReason || error.message;
    result.conclusion = 'Run aborted; setup or execution failed';
    console.error(error);
    process.exitCode = 1;
  } finally {
    result.finishedUtc = new Date().toISOString();
    fs.writeFileSync(path.join(evidence, `${runId}-load-results.json`), JSON.stringify(result, null, 2));
    await mongoose.disconnect().catch(() => {});
    if (api) api.kill();
    mongo.kill();
    await new Promise((resolve) => {
      if (mongo.exitCode !== null || mongo.signalCode !== null) return resolve();
      mongo.once('exit', resolve); setTimeout(resolve, 2000).unref();
    });
    fs.closeSync(mongoLog); fs.closeSync(apiLog);
    const resolved = path.resolve(mongoDir);
    if (path.dirname(resolved) === path.resolve(os.tmpdir()) &&
        path.basename(resolved).startsWith('spendhike-load-mongo-') &&
        (mongo.exitCode !== null || mongo.signalCode !== null)) {
      fs.rmSync(resolved, { recursive: true, force: true });
    }
  }
})().catch((error) => { console.error(error); process.exitCode = 1; });
