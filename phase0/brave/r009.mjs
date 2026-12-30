// R005 + R009 in a throwaway Brave profile. node r009.mjs SCRATCH ext|file
// Adds ONE temporary manifest to Chrome's per-user helper folder (the only place Brave looks), usable only by the
// test extension, and deletes it on exit. Turns off, reloads, updates and removes only the test extension, only in the throwaway profile.
import fs from 'node:fs'; import os from 'node:os'; import {brave, until, sleep, SITES, ID} from './lib.mjs';
const mode = process.argv[3], b = await brave(process.argv[2]), root = fs.realpathSync(b.dir);
const host = 'local.holdfast.phase0.r' + process.pid, man = `${os.homedir()}/Library/Application Support/Google/Chrome/NativeMessagingHosts/${host}.json`;
process.on('exit', () => fs.rmSync(man, {force: true}));
try {
  fs.mkdirSync(root + '/bridge'); fs.copyFileSync(new URL('bridge.py', import.meta.url), root + '/bridge/bridge.py'); fs.chmodSync(root + '/bridge/bridge.py', 0o755);
  fs.writeFileSync(man, JSON.stringify({name: host, description: 'Holdfast Phase 0 test, safe to delete', path: root + '/bridge/bridge.py', type: 'stdio', allowed_origins: [`chrome-extension://${ID}/`]}), {flag: 'wx'});
  fs.writeFileSync(b.ext + '/bg.js', fs.readFileSync(b.ext + '/bg.js', 'utf8').replace('local.holdfast.phase0', host) + '\nif (!chrome.extension.inIncognitoContext) connect();\n');
  const setFile = o => { fs.writeFileSync(root + '/tmp.json', JSON.stringify(o), {mode: 0o444}); const t = Date.now(); fs.renameSync(root + '/tmp.json', root + '/bridge/current.json'); return t; };
  await b.cdp('Extensions.loadUnpacked', {path: b.ext, enableInIncognito: true}); let w = await b.worker();
  const m = await b.attach(await b.open('chrome://extensions/')); await until(() => b.ev(m, 'typeof chrome==="object"&&!!chrome.developerPrivate&&!!chrome.management').catch(() => 0));
  fs.writeFileSync(root + '/block.html', '<!doctype html><title>Blocked file</title><h1>Blocked (file)</h1>');
  const block = {sites: SITES, ...(mode === 'file' ? {page: `file://${root}/block.html`} : {})}, isBlock = p => p.url.startsWith(mode === 'file' ? 'file:' : 'chrome-extension://' + ID);
  if (mode === 'file') console.log('file | redirect rule straight to a file:', await b.ev(w, `chrome.declarativeNetRequest.updateDynamicRules({addRules:[{id:9,action:{type:'redirect',redirect:{url:${JSON.stringify(block.page)}}},condition:{requestDomains:['example.net'],resourceTypes:['main_frame']}}]}).then(()=>'accepted',e=>e.message)`));
  const fill = async () => { w = await b.worker(); setFile({sites: []}); await sleep(400); const need = 3 - (await b.pages()).filter(isBlock).length;
    for (const u of ['https://www.reddit.com/', 'https://x.com/', 'https://www.linkedin.com/'].slice(0, Math.max(0, need))) await b.open(u);
    await sleep(2500); const t = setFile(block); const ok = await until(async () => (await b.pages()).filter(isBlock).length >= 3, 6000, 10); console.log(`${mode} | file changed, 3 tabs on block page: ${!!ok} after ${Date.now() - t} ms`); await sleep(500); };
  const step = async (name, f) => { await fill(); const a = await b.pages(); let err = ''; await f().catch(e => err = ' error: ' + e.message); await sleep(2000); const z = await b.pages();
    console.log(`${mode} | ${name}: tabs ${a.length} -> ${z.length}, on block page ${a.filter(isBlock).length} -> ${z.filter(isBlock).length}${err}`); };
  const reload = () => b.ev(m, `chrome.developerPrivate.reload('${ID}',{failQuietly:true}).then(()=>1)`);
  await step('turn off', () => b.ev(m, `chrome.management.setEnabled('${ID}',false)`)); await b.ev(m, `chrome.management.setEnabled('${ID}',true)`); await sleep(1000);
  await step('reload', reload);
  await step('update', async () => { const f = b.ext + '/manifest.json'; fs.writeFileSync(f, fs.readFileSync(f, 'utf8').replace('"0.1"', '"0.2"')); await reload(); });
  await step('remove', () => b.cdp('Extensions.uninstall', {id: ID}));
} finally { await b.quit(); }
