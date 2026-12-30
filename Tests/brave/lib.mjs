// A throwaway headless Brave with Holdfast's real extension and real helper, and a stand-in web server for every site.
// It uses its own profile and its own home folder, so the user's Brave and the installed Holdfast are never touched.
import {execFileSync, spawn} from 'node:child_process';
import fs from 'node:fs';
import https from 'node:https';
import os from 'node:os';
import path from 'node:path';

export const root = path.resolve(import.meta.dirname, '../..');
export const ID = 'kkkjagjdbocejdkpanhimpnefdhoangi';
export const sleep = ms => new Promise(done => setTimeout(done, ms));
export async function until(check, ms = 5000, step = 20) {
  const start = Date.now();
  for (;;) {
    const value = await check();
    if (value) return value;
    if (Date.now() - start > ms) return null;
    await sleep(step);
  }
}

// A scratch folder with everything one test Brave needs. The extension is the shipped one, with only the block page's address changed.
export function makeWorld() {
  const dir = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), 'holdfast-brave-')));
  for (const name of ['data', 'user', 'profile', 'ext', 'home']) fs.mkdirSync(`${dir}/${name}`);
  fs.cpSync(`${root}/Extension`, `${dir}/ext`, {recursive: true, filter: from => !from.endsWith('/page')});
  fs.cpSync(`${root}/Extension/page`, `${dir}/page`, {recursive: true});
  const core = fs.readFileSync(`${dir}/ext/core.js`, 'utf8'), shipped = "'file:///Library/Application%20Support/Holdfast/page/blocked.html'";
  if (core.split(shipped).length !== 2) throw Error('core.js does not name the block page once');
  fs.writeFileSync(`${dir}/ext/core.js`, core.replace(shipped, `'file://${dir}/page/blocked.html'`));
  fs.copyFileSync(`${root}/.build/signed/debug/holdfast-bridge`, `${dir}/holdfast-bridge`);
  const hosts = `${dir}/home/Library/Application Support/Google/Chrome/NativeMessagingHosts`;
  fs.mkdirSync(hosts, {recursive: true});
  const manifest = JSON.parse(fs.readFileSync(`${root}/Resources/local.holdfast.bridge.json`, 'utf8'));
  fs.writeFileSync(`${hosts}/local.holdfast.bridge.json`, JSON.stringify({...manifest, path: `${dir}/holdfast-bridge`}));
  execFileSync('/usr/bin/openssl', ['req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-keyout', `${dir}/key.pem`, '-out', `${dir}/cert.pem`, '-days', '2', '-subj', '/CN=test'], {stdio: 'ignore'});
  return dir;
}

export async function startBrave({dir = makeWorld(), restore = false, args = [], prepare = true} = {}) {
  const requests = [];
  const server = https.createServer({key: fs.readFileSync(`${dir}/key.pem`), cert: fs.readFileSync(`${dir}/cert.pem`)}, (request, response) => {
    const host = request.headers.host, url = request.url;
    requests.push(host + url);
    if (url.startsWith('/to?')) { response.writeHead(302, {location: decodeURIComponent(url.slice(4))}); return response.end(); }
    if (url === '/sw.js') { response.setHeader('content-type', 'text/javascript'); return response.end("self.addEventListener('install',()=>skipWaiting());self.addEventListener('activate',e=>e.waitUntil(clients.claim()));self.addEventListener('fetch',e=>e.respondWith(new Response('<title>offline</title><h1>REAL offline</h1>',{headers:{'content-type':'text/html'}})))"); }
    response.setHeader('content-type', 'text/html');
    response.end(`<!doctype html><title>${host}</title><h1>REAL ${host}</h1><a id="a" href="https://www.reddit.com/r/clicked">x</a><form id="f" action="https://www.reddit.com/submit"><input name="q" value="1"></form>`);
  });
  await new Promise(done => server.listen(0, '127.0.0.1', done));
  const port = server.address().port;
  const flags = ['--headless=new', `--user-data-dir=${dir}/profile`, '--remote-debugging-pipe', '--enable-unsafe-extension-debugging', '--no-first-run', '--no-default-browser-check',
    '--use-mock-keychain', '--disable-brave-update', '--ignore-certificate-errors', `--host-resolver-rules=MAP * 127.0.0.1:${port}, EXCLUDE 127.0.0.1`, ...args];
  if (restore) flags.push(`--load-extension=${dir}/ext`, '--disable-features=DisableLoadExtensionCommandLineSwitch', '--restore-last-session'); else flags.push('about:blank');
  const app = spawn('/Applications/Brave Browser.app/Contents/MacOS/Brave Browser', flags,
    {stdio: ['ignore', 'ignore', 'ignore', 'pipe', 'pipe'], env: {...process.env, CFFIXED_USER_HOME: `${dir}/home`, HOLDFAST_TEST_ROOT: dir}});
  const exited = new Promise(done => app.on('exit', done));

  let count = 0, buffer = '';
  const waiting = new Map(), listeners = [];
  app.stdio[4].on('data', data => {
    buffer += data;
    let index;
    while ((index = buffer.indexOf('\0')) >= 0) {
      const message = JSON.parse(buffer.slice(0, index));
      buffer = buffer.slice(index + 1);
      if (!message.id) {
        // A tab that is unloaded never answers what it was asked before.
        if (message.method === 'Target.detachedFromTarget') for (const [id, [, bad, session]] of waiting) if (session === message.params.sessionId) { waiting.delete(id); bad(Error('The tab was unloaded')); }
        listeners.forEach(f => f(message)); continue;
      }
      const [good, bad] = waiting.get(message.id) ?? [];
      waiting.delete(message.id);
      message.error ? bad?.(Error(message.error.message)) : good?.(message.result);
    }
  });
  app.stdio[3].on('error', () => {});
  const send = (method, params = {}, sessionId) => new Promise((good, bad) => {
    const id = ++count;
    waiting.set(id, [good, bad, sessionId]);
    app.stdio[3].write(JSON.stringify({id, method, params, sessionId}) + '\0');
  });
  const targets = async () => (await send('Target.getTargets')).targetInfos;
  const attach = async targetId => (await send('Target.attachToTarget', {targetId, flatten: true})).sessionId;
  const evaluate = async (session, expression) => {
    const result = await send('Runtime.evaluate', {expression, awaitPromise: true, returnByValue: true, userGesture: true}, session);
    if (result.exceptionDetails) throw Error(result.exceptionDetails.exception?.description ?? result.exceptionDetails.text);
    return result.result.value;
  };

  const b = {
    dir, app, requests, send, targets, attach, evaluate, listeners, server,
    pages: async () => (await targets()).filter(t => t.type === 'page' && !t.url.startsWith('chrome://') && t.url !== 'about:blank'),
    allPages: async () => (await targets()).filter(t => t.type === 'page'),
    // Unloading gives a tab a new target, so a tab that is gone is found again by the address it was opened with.
    opened: new Map(),
    async page(targetId) {
      const all = (await targets()).filter(t => t.type === 'page'), same = all.find(t => t.targetId === targetId), url = b.opened.get(targetId);
      if (same || !url) return same;
      for (const t of all) { const h = await attach(t.targetId).then(s => send('Page.getNavigationHistory', {}, s)).catch(() => null); if (h?.entries.some(e => e.url === url)) return t; }
    },
    async open(url) { const id = (await send('Target.createTarget', {url})).targetId; b.opened.set(id, new URL(url).href); return id; },
    isBlockPage: t => t?.url.startsWith(`file://${dir}/page/blocked.html#`),
    async worker(isPrivate = false, ms = 5000) {
      return until(async () => {
        for (const t of await targets()) {
          if (t.type !== 'service_worker' || !t.url.includes(ID)) continue;
          const session = await attach(t.targetId).catch(() => null);
          if (session && await evaluate(session, 'globalThis.chrome?.extension?.inIncognitoContext').catch(() => null) === isPrivate) return session;
        }
      }, ms);
    },
    async settings() {
      const session = await attach(await b.open('chrome://extensions/'));
      await until(() => evaluate(session, '!!chrome.developerPrivate && !!chrome.management').catch(() => false));
      return session;
    },
    // Page requests to blocked sites since a moment. Brave's own housekeeping goes to the stand-in server too.
    siteRequests: from => requests.slice(from).filter(r => /^([^/]*\.)?(reddit|x|twitter|linkedin)\.com\//.test(r) && !r.endsWith('/favicon.ico')),
    // Replaces the current block file in one step, as the service does. Returns when.
    setBlock(block) {
      const file = `${dir}/data/current.json`;
      if (block) { fs.writeFileSync(`${file}.tmp`, JSON.stringify(block)); fs.renameSync(`${file}.tmp`, file); } else fs.rmSync(file, {force: true});
      return Date.now();
    },
    status: () => { try { return JSON.parse(fs.readFileSync(`${dir}/user/status.json`, 'utf8')); } catch { return []; } },
    // Fresh and on: the extension and the helper are talking.
    ready: (ms = 6000) => until(() => { const row = b.status()[0]; return row?.on && Date.now() / 1000 - row.seen < 8; }, ms),
    helpers: () => { try { return execFileSync('/usr/bin/pgrep', ['-f', `${dir}/holdfast-bridge`]).toString().trim().split('\n').map(Number); } catch { return []; } },
    async quit() {
      await Promise.race([send('Browser.close').catch(() => {}), sleep(2000)]);
      if (!await Promise.race([exited.then(() => true), sleep(4000)])) app.kill('SIGKILL');
      server.closeAllConnections(); server.close();
    },
  };
  await send('Target.setDiscoverTargets', {discover: true});
  if (prepare && !restore) {
    const settings = b.settingsPage = await b.settings();
    await evaluate(settings, 'chrome.developerPrivate.updateProfileConfiguration({inDeveloperMode: true}).then(() => 1)');
    const {id} = await send('Extensions.loadUnpacked', {path: `${dir}/ext`, enableInIncognito: true});
    if (id !== ID) throw Error(`The extension has another ID: ${id}`);
    if (!await b.ready()) throw Error('The extension and the helper did not connect');
  }
  return b;
}

export const DEFAULT = ['x.com', 'reddit.com', 'linkedin.com'];
export const blockFor = (seconds, sites = DEFAULT) => ({sites, end: Math.ceil(Date.now() / 1000) + seconds});
export const clock = end => { const d = new Date(Math.ceil(end / 60) * 60000); return `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`; };
// Replaces the saved list in one step, as the service does. null: no file, so the default list. Text is written as it is.
export function setList(dir, list) {
  const file = `${dir}/data/list.json`;
  if (list === null) fs.rmSync(file, {force: true}); else { fs.writeFileSync(`${file}.tmp`, typeof list === 'string' ? list : JSON.stringify(list)); fs.renameSync(`${file}.tmp`, file); }
  return Date.now();
}

// The small window, with a stand-in for Brave's own question, which cannot be answered without a person.
const askStandIn = `window.asked = []; chrome.permissions.request = async o => { asked.push(o.origins); return window.answer ?? true; };`;
export async function popup(b, prepare = '') {
  const targetId = await b.open('about:blank'), session = await b.attach(targetId);
  await b.send('Page.enable', {}, session); await b.send('Page.addScriptToEvaluateOnNewDocument', {source: askStandIn + prepare}, session);
  await b.send('Page.navigate', {url: `chrome-extension://${ID}/popup.html`}, session); await until(() => b.evaluate(session, `!!document.getElementById('main')?.textContent`)); await sleep(100);
  return {session, words: () => b.evaluate(session, 'document.body.innerText.replace(/\\n+/g, "\\n").trim()'), run: code => b.evaluate(session, code)};
}
