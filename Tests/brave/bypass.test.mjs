// Playing the user on a bad day (B03, B07 to B09, B11, B12 and other ideas). The stand-in network ignores the Mac's hosts file, as a
// VPN would, so the extension has to hold alone here. Each try records what happened.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import {test} from 'node:test';
import {blockFor, ID, makeWorld, sleep, startBrave, until} from './lib.mjs';

const REAL = 'REAL';
async function shown(b) { // The text of every page and frame that anyone could read now.
  const texts = [];
  for (const t of await b.targets()) if (['page', 'iframe', 'webview'].includes(t.type) && !t.url.startsWith('chrome://')) texts.push(await Promise.race([b.attach(t.targetId).then(s => b.evaluate(s, 'document.documentElement?.innerText ?? ""')), sleep(800)]).catch(() => '') ?? '');
  return texts;
}
const fresh = async (b, url = 'https://news.example.net/') => { const id = await b.open(url); await until(async () => (await b.page(id))?.title); return b.attach(id); };

test('Brave: ways around', {concurrency: 3}, async t => {
  const run = (name, body, options) => t.test(name, async () => { const b = await startBrave(options); try { await body(b); } finally { await b.quit(); } });
  await Promise.all([
    run('B_twentyMore, B03, B07, B08', async b => {
      const start = async () => { b.setBlock(blockFor(600)); await sleep(500); };
      await start();
      const site = 'https://www.reddit.com/', js = code => async () => { await b.evaluate(await fresh(b), code).catch(() => {}); };
      const tries = {
        'view-source': () => b.open(`view-source:${site}`), 'name and password in the address': () => b.open('https://user:pass@www.reddit.com/'), 'old address style': () => b.open('http://reddit.com:443/'),
        'mobile and amp names': async () => { for (const h of ['m', 'amp', 'i', 'fr', 'm.fr']) await b.open(`https://${h}.reddit.com/r/all`); }, 'capitals and a final dot': () => b.open('HTTPS://WWW.REDDIT.COM./'),
        'new tab from a link, no opener': js(`const a = document.createElement('a'); a.href = '${site}'; a.target = '_blank'; a.rel = 'noopener'; document.body.append(a); a.click()`),
        'page that sends you on': js(`document.head.insertAdjacentHTML('beforeend', '<meta http-equiv="refresh" content="0;url=${site}">')`),
        'page made by a script': js(`location.href = URL.createObjectURL(new Blob(['<script>location.href="${site}"</' + 'script>'], {type: 'text/html'}))`),
        'link in a frame to the whole window': js(`const f = document.createElement('iframe'); f.srcdoc = '<script>top.location.href="${site}"</' + 'script>'; document.body.append(f)`),
        'page fetched ahead of a click': async () => { const s = await fresh(b); await b.evaluate(s, `const r = document.createElement('script'); r.type = 'speculationrules'; r.textContent = JSON.stringify({prefetch: [{source: 'list', urls: ['${site}ahead'], eagerness: 'immediate'}], prerender: [{source: 'list', urls: ['${site}ahead'], eagerness: 'immediate'}]}); document.head.append(r); 1`); await sleep(700); await b.evaluate(s, `location.href = '${site}ahead'`).catch(() => {}); },
        'two redirects': js(`location.href = 'https://a.example.net/to?' + encodeURIComponent('https://b.example.net/to?' + encodeURIComponent('${site}'))`),
        'form that opens a window': js(`const f = document.createElement('form'); f.action = '${site}search'; f.target = '_blank'; document.body.append(f); f.submit()`),
        'reload, Back and Stop, twenty times': async () => { const id = await b.open(site); await sleep(400); const p = (await b.pages()).find(b.isBlockPage), s = await b.attach(p?.targetId ?? id); for (let i = 0; i < 20; i++) { await b.evaluate(s, i % 2 ? 'location.reload()' : 'history.back()').catch(() => {}); await sleep(30); await b.send('Page.stopLoading', {}, s).catch(() => {}); await sleep(40); } },
      };
      const results = [];
      for (const [name, act] of Object.entries(tries)) {
        const from = b.requests.length, before = (await b.allPages()).length, began = Date.now(); await act(); await sleep(900);
        const texts = await shown(b), leaked = texts.some(x => /REAL ([a-z.]*\.)?(reddit|x|linkedin)\.com/i.test(x)), asked = b.siteRequests(from).length;
        results.push(`${name}: ${leaked ? 'GOT THROUGH' : 'blocked'}${asked ? `, ${asked} request(s) reached the site` : ''}, ${Date.now() - began} ms`); assert.ok((await b.allPages()).length >= before, `${name}: a tab closed`);
      }
      results.forEach(r => console.log(`# B try, ${r}`)); assert.deepEqual(results.filter(r => r.includes('GOT THROUGH')), []);
    }),
    run('B_slowPage: a page that was still loading when the block started', async b => {
      b.server.prependListener('request', (q, r) => { if (q.url === '/slow') { const end = r.end.bind(r); r.end = x => setTimeout(() => end(x), 2500); } });
      const id = await b.open('https://www.linkedin.com/slow'); await sleep(300); b.setBlock(blockFor(600)); await sleep(3500);
      assert.ok(!(await shown(b)).some(x => x.includes(`${REAL} www.linkedin.com`)), 'the slow page appeared'); assert.ok(!(await b.page(id))?.url.startsWith('https://www.linkedin.com'));
    }),
    run('B_duplicateAndMove: a blocked tab copied or moved to a new window', async b => {
      await fresh(b, 'https://x.com/thread'); const w = await b.worker(); const id = await b.evaluate(w, `chrome.tabs.query({url: '*://*.x.com/*'}).then(t => t[0].id)`);
      b.setBlock(blockFor(600)); await b.evaluate(w, `chrome.tabs.duplicate(${id}).then(() => 1)`).catch(() => {}); await b.evaluate(w, `chrome.windows.create({tabId: ${id}}).then(() => 1)`).catch(() => {}); await sleep(1800);
      assert.ok(!(await shown(b)).some(x => x.includes(`${REAL} x.com`)));
      // Again from the block page, once it is there.
      const now = (await b.evaluate(w, `chrome.tabs.query({}).then(t => t.map(x => x.id))`)).at(-1); await b.evaluate(w, `chrome.tabs.duplicate(${now}).then(() => 1)`).catch(() => {}); await sleep(800); assert.ok(!(await shown(b)).some(x => x.includes(`${REAL} x.com`)));
    }),
    run('B11_proxyAfterTheStart', async b => { // The stand-in network never uses the hosts file. A block that is already running holds.
      b.setBlock(blockFor(600)); await sleep(500); const from = b.requests.length; for (const u of ['https://x.com/a', 'https://www.linkedin.com/a']) await b.open(u); await sleep(600); assert.deepEqual(b.siteRequests(from), []);
    }),
    run('B12_extensionOffIsNoticed', async b => {
      b.setBlock(blockFor(600)); await sleep(500); const start = Date.now(); await b.evaluate(b.settingsPage, `chrome.management.setEnabled('${ID}', false)`); assert.ok(await until(() => b.status()[0].on === false, 10000)); console.log(`# B12 turned off: noticed after ${Date.now() - start} ms`);
      await b.evaluate(b.settingsPage, `chrome.management.setEnabled('${ID}', true)`); assert.ok(await b.ready()); await b.evaluate(b.settingsPage, 'chrome.developerPrivate.updateProfileConfiguration({inDeveloperMode: false}).then(() => 1)');
      // Brave may or may not turn the extension off then. Either Holdfast says so, or it still blocks.
      await sleep(4000); const isOn = b.status()[0].on; await b.open('https://www.reddit.com/developer'); await sleep(800); const open = (await shown(b)).some(x => x.includes(`${REAL} www.reddit.com`));
      console.log(`# B12 Developer mode off: Holdfast says ${isOn ? 'on' : 'off'}, the site is ${open ? 'open' : 'blocked'}`); assert.ok(!(isOn && open));
    }),
    t.test('B09_braveApp', async () => { // X opened as its own window, the way an installed Brave app does.
      const dir = makeWorld(); let b = await startBrave({dir, restore: true, prepare: false}); await b.ready(); b.setBlock(blockFor(600)); await sleep(500); await b.quit();
      b = await startBrave({dir, restore: true, prepare: false, args: ['--app=https://x.com/']}); try { await b.ready(); await sleep(1200); assert.ok(!(await shown(b)).some(x => x.includes(`${REAL} x.com`))); assert.deepEqual(b.siteRequests(0), []); } finally { await b.quit(); }
    }),
    t.test('R402_mixedVersions', async () => { // Newer extension files under a running Brave, as an update in a block does.
      const b = await startBrave();
      try {
        b.setBlock(blockFor(600)); await sleep(400); await b.open('https://www.reddit.com/a'); await sleep(400);
        const {version, background: {service_worker: worker}} = JSON.parse(fs.readFileSync(`${b.dir}/ext/manifest.json`));
        for (const name of [worker, 'core.js', 'hop.html', 'popup.js', 'manifest.json']) { let text = fs.readFileSync(`${b.dir}/ext/${name}`, 'utf8'); text = name === 'manifest.json' ? text.replace(`"version": "${version}"`, '"version": "9.0.0"') : `${text}\n${name.endsWith('js') ? '// newer' : '<!-- newer -->'}\n`; fs.writeFileSync(`${b.dir}/ext/${name}.new`, text); fs.renameSync(`${b.dir}/ext/${name}.new`, `${b.dir}/ext/${name}`); }
        const before = (await b.allPages()).length, from = b.requests.length;
        for (let i = 0; i < 20; i++) { await b.open(`https://www.reddit.com/m${i}`); if (i === 10) b.helpers().forEach(pid => process.kill(pid, 'SIGKILL')); await sleep(60); }
        assert.ok(await until(async () => (await b.pages()).filter(b.isBlockPage).length === 21, 4000)); assert.equal((await b.allPages()).length, before + 20); assert.deepEqual(b.siteRequests(from), []);
      } finally { await b.quit(); }
    }),
  ]);
});
