const { test } = require('node:test');
const assert = require('node:assert/strict');
const { request } = require('playwright');
const { spawn } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const net = require('node:net');
const crypto = require('node:crypto');

const backend = path.resolve(__dirname, '..', 'spendhike_backend');
const evidence = path.resolve(__dirname, '..', 'qa_evidence');
const runId = 'RUN-20261231-06';
const results = [];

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
    await new Promise((resolve) => setTimeout(resolve, 150));
  }
  throw new Error('Disposable MongoDB did not start');
}
async function check(t, id, description, run) {
  await t.test(`${id} ${description}`, async () => {
    try {
      results.push({ id, status: 'Pass', detail: await run() });
    } catch (error) {
      results.push({ id, status: 'Fail', detail: error.message });
      throw error;
    }
  });
}

test(`${runId} Playwright authorization retest`, async (t) => {
  fs.mkdirSync(evidence, { recursive: true });
  const mongoPort = await freePort(), apiPort = await freePort();
  const mongoDir = fs.mkdtempSync(path.join(os.tmpdir(), 'spendhike-pw-mongo-'));
  const mongoExe = process.env.QA_MONGOD || 'C:\\Program Files\\MongoDB\\Server\\7.0\\bin\\mongod.exe';
  const dbUri = `mongodb://127.0.0.1:${mongoPort}/spendhike_pw_${crypto.randomBytes(4).toString('hex')}`;
  const base = `http://127.0.0.1:${apiPort}`;
  const mongo = spawn(mongoExe, ['--bind_ip', '127.0.0.1', '--port', String(mongoPort),
    '--dbpath', mongoDir, '--quiet', '--noauth'], { stdio: 'ignore' });
  let apiProcess, client;
  try {
    await waitForPort(mongoPort);
    apiProcess = spawn(process.execPath, ['dist/index.js'], {
      cwd: backend,
      env: { ...process.env, NODE_ENV: 'test', PORT: String(apiPort), BACKEND_SERVER: base,
        MONGODB_URI: dbUri, JWT_SECRET: 'pw-only-' + crypto.randomBytes(24).toString('hex'),
        JWT_REFRESH_SECRET: 'pw-refresh-' + crypto.randomBytes(24).toString('hex'),
        RESEND_API_KEY: '', SMTP_USER: '', SMTP_PASS: '' },
      stdio: 'ignore',
    });
    client = await request.newContext({ baseURL: base });
    const deadline = Date.now() + 12000;
    while (Date.now() < deadline) {
      try { if ((await client.get('/health')).ok()) break; } catch {}
      await new Promise((resolve) => setTimeout(resolve, 150));
    }
    const unique = crypto.randomBytes(5).toString('hex');
    const signup = async (name) => {
      const response = await client.post('/api/v1/auth/signup', { data: {
        name, email: `${name.toLowerCase()}-${unique}@spendhike.app`, password: 'Synthetic-qa-42!',
      } });
      assert.equal(response.status(), 201);
      return (await response.json()).accessToken;
    };
    const a = await signup('PlaywrightA'), b = await signup('PlaywrightB');
    const api = async (method, route, token, data) => {
      const response = await client.fetch(route, {
        method, headers: { Authorization: `Bearer ${token}` }, ...(data ? { data } : {}),
      });
      return { status: response.status(), body: await response.json() };
    };
    const groupA = await api('POST', '/api/v1/groups', a, { name: 'Playwright A group' });
    const groupB = await api('POST', '/api/v1/groups', b, { name: 'Playwright B group' });
    assert.equal(groupA.status, 201); assert.equal(groupB.status, 201);
    const ag = groupA.body.group._id, bg = groupB.body.group._id;
    assert.equal((await api('POST', '/api/v1/transactions', a,
      { projectId: ag, type: 'DEBIT', amount: 125.5 })).status, 201);
    assert.equal((await api('POST', '/api/v1/transactions', b,
      { projectId: bg, type: 'DEBIT', amount: 777 })).status, 201);

    await check(t, 'DEF-001', 'A cannot read B group or members', async () => {
      const group = await api('GET', `/api/v1/groups/${bg}`, a);
      const members = await api('GET', `/api/v1/groups/${bg}/members`, a);
      assert.equal(group.status, 404); assert.equal(members.status, 404);
      assert.equal((await api('GET', `/api/v1/groups/${bg}`, b)).status, 200);
      return 'A group/member reads 404; B own group read 200';
    });
    await check(t, 'DEF-002', 'A cannot write B ledger or change its balance', async () => {
      const before = (await api('GET', `/api/v1/groups/${bg}`, b)).body.group.totalBalance;
      const write = await api('POST', '/api/v1/transactions', a,
        { projectId: bg, type: 'DEBIT', amount: 9 });
      const after = (await api('GET', `/api/v1/groups/${bg}`, b)).body.group.totalBalance;
      const list = await api('GET', `/api/v1/transactions?projectId=${bg}`, b);
      assert.equal(write.status, 404); assert.equal(before, after);
      assert.equal(list.body.count, 1);
      return `A write 404; B balance ${before} -> ${after}; B transaction count 1`;
    });
    await check(t, 'DEF-003', 'A reports and CSV exclude B ledger', async () => {
      const report = await api('GET', '/api/v1/reports/profit-loss', a);
      const foreign = await api('GET', `/api/v1/reports/profit-loss?projectId=${bg}`, a);
      const csv = await client.get('/api/v1/reports/export/excel', {
        headers: { Authorization: `Bearer ${a}` },
      });
      const csvText = await csv.text();
      assert.equal(report.status, 200);
      assert.equal(report.body.report.numericExpenses, 125.5);
      assert.equal(foreign.status, 404);
      assert.equal(csv.status(), 200);
      assert.match(csvText, /125\.5/); assert.doesNotMatch(csvText, /777/);
      return 'A expenses 125.5; foreign filter 404; CSV excludes 777';
    });
  } finally {
    fs.writeFileSync(path.join(evidence, `${runId}-playwright-results.json`), JSON.stringify({
      runId, scope: 'Playwright APIRequestContext; loopback API; disposable MongoDB; synthetic accounts',
      results,
    }, null, 2));
    if (client) await client.dispose();
    if (apiProcess) apiProcess.kill();
    mongo.kill();
    await new Promise((resolve) => {
      if (mongo.exitCode !== null || mongo.signalCode !== null) return resolve();
      mongo.once('exit', resolve); setTimeout(resolve, 2000).unref();
    });
    const resolved = path.resolve(mongoDir);
    if (path.dirname(resolved) === path.resolve(os.tmpdir()) &&
        path.basename(resolved).startsWith('spendhike-pw-mongo-') &&
        (mongo.exitCode !== null || mongo.signalCode !== null)) {
      fs.rmSync(resolved, { recursive: true, force: true });
    }
  }
});
