import {spawn} from 'node:child_process'; import fs from 'node:fs'; import path from 'node:path'; import os from 'node:os';
export const here = path.dirname(new URL(import.meta.url).pathname), ID = fs.readFileSync(here + '/id.txt', 'utf8').trim();
export const sleep = ms => new Promise(r => setTimeout(r, ms));
export async function until(f, ms = 15000, step = 25) { const t = Date.now(); for (;;) { const v = await f(); if (v) return v; if (Date.now() - t > ms) return null; await sleep(step); } }
export async function brave(scratch, localState) {
  const dir = fs.mkdtempSync(path.join(scratch, 'brave-')), prof = dir + '/profile', ext = dir + '/ext';
  fs.mkdirSync(prof); if (localState) fs.writeFileSync(prof + '/Local State', JSON.stringify(localState)); fs.cpSync(here + '/ext', ext, {recursive: true});
  const p = spawn('/Applications/Brave Browser.app/Contents/MacOS/Brave Browser', ['--user-data-dir=' + prof, '--remote-debugging-pipe', '--enable-unsafe-extension-debugging', '--no-first-run', '--no-default-browser-check', '--use-mock-keychain', '--disable-brave-update', '--window-size=900,600', 'about:blank'], {stdio: ['ignore', 'ignore', 'ignore', 'pipe', 'pipe']});
  let n = 0, buf = ''; const wait = new Map(), events = [];
  p.stdio[4].on('data', d => { buf += d; let i; while ((i = buf.indexOf('\0')) >= 0) { const m = JSON.parse(buf.slice(0, i)); buf = buf.slice(i + 1); if (m.id) { const w = wait.get(m.id); wait.delete(m.id); m.error ? w[1](new Error(m.error.message)) : w[0](m.result); } else events.push({t: Date.now(), ...m}); } });
  const cdp = (method, params = {}, sessionId) => new Promise((a, b) => { const id = ++n; wait.set(id, [a, b]); p.stdio[3].write(JSON.stringify({id, method, params, sessionId}) + '\0'); });
  const targets = async () => (await cdp('Target.getTargets')).targetInfos;
  const pages = async () => (await targets()).filter(t => t.type === 'page');
  const attach = async t => (await cdp('Target.attachToTarget', {targetId: t.targetId || t, flatten: true})).sessionId;
  const ev = async (s, expression, extra = {}) => { const r = await cdp('Runtime.evaluate', {expression, awaitPromise: true, returnByValue: true, ...extra}, s); if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text); return r.result.value; };
  const open = async url => (await cdp('Target.createTarget', {url})).targetId;
  // Direct trigger: no helper, no file. Measures the extension only.
  const setBlock = async o => { const ss = (await Promise.all([worker(), worker(true, 300)])).filter(Boolean); const t = Date.now(); await Promise.all(ss.map(s => ev(s, `apply(${JSON.stringify(o)})`))); return t; };
  const workers = async () => (await targets()).filter(t => t.type === 'service_worker' && t.url.includes(ID));
  const worker = async (priv = false, ms = 10000) => until(async () => { for (const w of await workers()) { const s = await attach(w); const r = await ev(s, 'typeof chrome==="object"&&!!chrome.extension&&Array.isArray(globalThis.log)&&(chrome.extension.inIncognitoContext?"p":"n")').catch(() => 0); if (r === (priv ? 'p' : 'n')) return s; } }, ms, 100);
  const quit = async () => { await Promise.race([cdp('Browser.close').catch(() => {}), sleep(3000)]); await until(() => p.exitCode !== null || p.signalCode, 5000) || p.kill(); };
  await cdp('Target.setDiscoverTargets', {discover: true});
  return {cdp, targets, pages, attach, ev, open, setBlock, workers, worker, quit, events, ext, dir, p};
}
export const SITES = ['x.com', 'twitter.com', 'reddit.com', 'linkedin.com'];
export const short = u => u.replace(ID, '<ext>').slice(0, 90);
