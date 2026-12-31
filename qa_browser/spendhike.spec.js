const { test } = require('node:test');
const assert = require('node:assert/strict');
const { chromium } = require('playwright');
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');

const webRoot = path.resolve(__dirname, '..', 'build', 'web');
const evidenceDir = path.resolve(__dirname, '..', 'qa_evidence');
const mime = { '.html':'text/html', '.js':'text/javascript', '.json':'application/json',
  '.wasm':'application/wasm', '.css':'text/css', '.png':'image/png', '.svg':'image/svg+xml',
  '.ttf':'font/ttf' };
const localFont = [
  process.env.QA_FONT_PATH,
  'C:\\flutter\\src\\flutter\\engine\\src\\flutter\\txt\\third_party\\fonts\\Roboto-Regular.ttf',
  'C:\\Windows\\Fonts\\arial.ttf',
].find((p) => p && fs.existsSync(p));
if (!localFont) throw new Error('Set QA_FONT_PATH to a local TTF font for isolated browser testing.');
const font = fs.readFileSync(localFont);
const results = [];
const runId = process.env.QA_RUN_ID || 'RUN-20261231-02';

function staticServer() {
  return http.createServer((req, res) => {
    const pathname = decodeURIComponent(new URL(req.url, 'http://localhost').pathname);
    const file = path.resolve(webRoot, '.' + (pathname === '/' ? '/index.html' : pathname));
    if (!file.startsWith(webRoot + path.sep) || !fs.existsSync(file) || !fs.statSync(file).isFile()) {
      res.writeHead(404).end(); return;
    }
    res.setHeader('Content-Type', mime[path.extname(file)] || 'application/octet-stream');
    res.setHeader('Cache-Control', 'no-store');
    fs.createReadStream(file).pipe(res);
  });
}

async function check(t, id, description, run) {
  await t.test(`${id} ${description}`, async () => {
    try {
      const detail = await run();
      results.push({ id, status: 'Pass', detail });
    } catch (error) {
      results.push({ id, status: 'Fail', detail: error.message });
      throw error;
    }
  });
}

test(`${runId} Playwright Flutter web`, async (t) => {
  assert.ok(fs.existsSync(path.join(webRoot, 'index.html')), 'Run flutter build web --no-pub --no-web-resources-cdn first');
  fs.mkdirSync(evidenceDir, { recursive: true });
  const server = staticServer();
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const origin = `http://127.0.0.1:${server.address().port}`;
  const chrome = process.env.PLAYWRIGHT_CHROME_EXE || 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe';
  const browser = await chromium.launch({ headless: true, ...(fs.existsSync(chrome) ? { executablePath: chrome } : {}) });
  const blockedOrigins = new Set();
  let fontErrors = 0;
  async function open(viewport, mockLogin = false) {
    const context = await browser.newContext({ viewport, deviceScaleFactor: 1, serviceWorkers: 'block' });
    const mocked = [];
    await context.route('**/*', (route) => {
      const request = route.request();
      const u = new URL(request.url());
      if (['127.0.0.1','localhost'].includes(u.hostname) || ['blob:','data:'].includes(u.protocol)) return route.continue();
      if (u.hostname === 'fonts.gstatic.com') return route.fulfill({ status: 200, contentType: 'font/ttf', body: font });
      if (mockLogin && u.hostname === 'spendhike-server.onrender.com' && u.pathname === '/api/v1/auth/login') {
        mocked.push(`${request.method()} ${u.pathname}`);
        if (request.method() === 'OPTIONS') return route.fulfill({ status: 204, headers: {
          'access-control-allow-origin': origin, 'access-control-allow-methods': 'POST, OPTIONS',
          'access-control-allow-headers': 'content-type, authorization' } });
        return route.fulfill({ status: 401, contentType: 'application/json', headers: {
          'access-control-allow-origin': origin }, body: JSON.stringify({ success: false, message: 'Synthetic invalid credentials' }) });
      }
      blockedOrigins.add(u.origin);
      return route.abort();
    });
    const page = await context.newPage();
    page.on('pageerror', (error) => { if (error.message === 'Error') fontErrors++; });
    await page.goto(origin + '/', { waitUntil: 'load' });
    await page.locator('flt-semantics-placeholder').focus();
    await page.keyboard.press('Enter');
    await page.getByRole('button', { name: 'Login', exact: true }).waitFor({ timeout: 30000 });
    return { context, page, mocked };
  }
  try {
    await check(t, 'WEB-01', 'mobile login screen starts locally', async () => {
      const {context,page} = await open({width:390,height:844});
      try {
        assert.equal(await page.title(), 'SpendHike');
        assert.equal(await page.getByRole('textbox').count(), 2);
        assert.equal(await page.getByRole('button',{name:'Create an Account'}).count(), 1);
        assert.equal(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), true);
        await page.screenshot({path:path.join(evidenceDir,'playwright-mobile-login.png')});
        return '390×844: login fields and navigation visible; no horizontal document overflow';
      } finally { await context.close(); }
    });
    await check(t, 'WEB-02', 'login form rejects empty and malformed email locally', async () => {
      const {context,page} = await open({width:390,height:844});
      try {
        await page.getByRole('button',{name:'Login',exact:true}).click();
        await page.locator('flt-semantics-host').getByText('Please enter your email address',{exact:true}).first().waitFor();
        await page.getByRole('textbox',{name:'name@company.com'}).fill('not-an-email');
        await page.locator('flt-semantics-host input[type=password]').fill('synthetic-password');
        await page.getByRole('button',{name:'Login',exact:true}).click();
        await page.locator('flt-semantics-host').getByText('Please enter a valid email address',{exact:true}).first().waitFor();
        return 'Both validation errors rendered before any API request';
      } finally { await context.close(); }
    });
    await check(t, 'WEB-03', 'synthetic login response appears without remote call', async () => {
      const {context,page,mocked} = await open({width:390,height:844}, true);
      try {
        await page.getByRole('textbox',{name:'name@company.com'}).fill('qa-browser@example.test');
        await page.locator('flt-semantics-host input[type=password]').fill('synthetic-password');
        await page.getByRole('button',{name:'Login',exact:true}).click();
        await page.waitForTimeout(1200);
        const shown = await page.locator('body').innerText();
        assert.match(shown,/Synthetic invalid credentials/,`Mocked: ${mocked.join(', ')}; shown: ${shown}`);
        assert.ok(mocked.some((x)=>x === 'POST /api/v1/auth/login'), `Mocked requests: ${mocked}`);
        await page.screenshot({path:path.join(evidenceDir,'playwright-login-error.png')});
        return 'Synthetic 401 response displayed; deployed API request intercepted in Playwright';
      } finally { await context.close(); }
    });
    await check(t, 'WEB-04', 'mobile OTP tab changes fields without a request', async () => {
      const {context,page} = await open({width:390,height:844});
      try {
        await page.getByRole('button',{name:'Mobile & OTP'}).click();
        await page.getByText('MOBILE NUMBER',{exact:true}).waitFor();
        assert.equal(await page.getByText('EMAIL ADDRESS',{exact:true}).count(), 0);
        await page.screenshot({path:path.join(evidenceDir,'playwright-mobile-otp.png')});
        return 'OTP tab exposes mobile-number input';
      } finally { await context.close(); }
    });
    await check(t, 'WEB-05', 'signup navigation opens local form', async () => {
      const {context,page} = await open({width:390,height:844});
      try {
        await page.getByRole('button',{name:'Create an Account'}).click();
        await page.getByText('Create your account',{exact:true}).waitFor();
        await page.getByRole('button',{name:'Sign Up',exact:true}).waitFor();
        return 'Login to signup navigation rendered without an API request';
      } finally { await context.close(); }
    });
    await check(t, 'WEB-06', 'desktop login showcase renders locally', async () => {
      const {context,page} = await open({width:1280,height:800});
      try {
        await page.getByText('Real-time Financial Control',{exact:true}).waitFor();
        assert.equal(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), true);
        await page.screenshot({path:path.join(evidenceDir,'playwright-desktop-login.png')});
        return '1280×800: form and desktop showcase visible; no horizontal document overflow';
      } finally { await context.close(); }
    });
    assert.deepEqual([...blockedOrigins], [], `Unexpected outbound request origins: ${[...blockedOrigins]}`);
  } finally {
    fs.writeFileSync(path.join(evidenceDir,`${runId}-playwright-results.json`),JSON.stringify({
      runId, browser:'Playwright Chromium via installed Chrome',
      build:'flutter build web --no-pub --no-web-resources-cdn',
      scope:'loopback static server; external fonts fulfilled from local test font; deployed API intercepted or blocked',
      blockedOrigins:[...blockedOrigins], fontLoaderPageErrors:fontErrors, results,
    },null,2));
    await browser.close();
    await new Promise((resolve)=>server.close(resolve));
  }
});
