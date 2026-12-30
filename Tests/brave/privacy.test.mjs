// What the extension can see, ask for and store, and its small window (R209, R210, P03, V01d, V03, V12).
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import fs from 'node:fs';
import {test} from 'node:test';
import {domainsOf, Ending, pageAddress, readBlock, siteOf} from '../../Extension/core.js';
import {blockFor, clock, DEFAULT, ID, makeWorld, popup, root, setList, sleep, startBrave, until} from './lib.mjs';

const read = name => fs.readFileSync(`${root}/${name}`, 'utf8');
const sources = fs.readdirSync(`${root}/Extension`, {recursive: true}).filter(f => /\.(js|html|css|json)$/.test(f)).map(f => [f, read(`Extension/${f}`)]);

test('R206_sameCasesAsSwift', () => {
  const sites = [{name: 'X', domains: ['x.com', 'twitter.com']}, {name: 'Reddit', domains: ['reddit.com']}, {name: 'LinkedIn', domains: ['linkedin.com']}];
  const cases = JSON.parse(read('Tests/Fixtures/match.json'));
  for (const [url, site] of Object.entries(cases.blocked)) assert.equal(siteOf(url, sites)?.domains[0], site, url);
  for (const url of [...cases.allowed, 'file:///reddit.com', 'chrome://x.com', 'nonsense', '']) assert.equal(siteOf(url, sites), null, url);
});

test('R401_endingWaits', () => {
  const e = new Ending();
  assert.equal(e.isOver(100, 99, 0), false); assert.equal(e.isOver(100, 100, 1000), false); assert.equal(e.isOver(100, 103, 3999), false); assert.equal(e.isOver(100, 104, 4000), true);
  // A two-hour jump, corrected after two seconds. Then a later end.
  const f = new Ending(); f.isOver(5000, 0, 0); assert.equal(f.isOver(5000, 7200, 10), false); assert.equal(f.isOver(12200, 7202, 2010), false); assert.equal(f.isOver(12200, 12200, 9000), false); assert.equal(f.isOver(12200, 12203, 12000), true);
});

test('oddBlocksMeanNoBlock', () => {
  const good = {sites: [{name: 'X', domains: ['x.com']}], end: 5};
  assert.deepEqual(readBlock(good), good);
  for (const odd of [null, {}, {sites: [], end: 5}, {...good, end: 'x'}, {...good, end: Infinity}, {sites: [{name: '<b>', domains: ['x.com']}], end: 5}, {sites: [{name: 'X', domains: ['*']}], end: 5}, {sites: [{name: 'X', domains: []}], end: 5}, {sites: 'x', end: 5}]) assert.equal(readBlock(odd), null);
});

test('V03c_manifest', () => {
  const m = JSON.parse(read('Extension/manifest.json'));
  assert.deepEqual(m.permissions.toSorted(), ['alarms', 'declarativeNetRequestWithHostAccess', 'nativeMessaging', 'storage']);
  assert.deepEqual(domainsOf(m.host_permissions).toSorted(), ['linkedin.com', 'reddit.com', 'twitter.com', 'x.com']); assert.deepEqual(m.optional_host_permissions, ['*://*/*']);
  assert.deepEqual(Object.keys(m).filter(k => /content_scripts|externally|optional_permissions|devtools|update_url|sandbox|declarative_net/.test(k)), []);
  assert.deepEqual(m.web_accessible_resources, [{resources: ['hop.html'], matches: ['<all_urls>'], use_dynamic_url: true}]);
  assert.equal(JSON.parse(read('Resources/local.holdfast.bridge.json')).allowed_origins[0], `chrome-extension://${ID}/`); assert.ok(read('Sources/holdfast-bridge/Bridge.swift').includes(`chrome-extension://${ID}/`));
});

test('V03d_noFetchOrInjection, R205_torLeftAlone, R211_noClosingOrReloading', () => {
  const never = [/\bfetch\s*\(/, /XMLHttpRequest/, /WebSocket/, /EventSource/, /sendBeacon/, /WebTransport/, /RTCPeer/, /\beval\b/, /new Function/, /executeScript/, /insertCSS/, /userScripts/, /importScripts/, /innerHTML/, /insertAdjacent/, /document\.write/,
    /tabs\.remove/, /windows\.remove/, /window\.close/, /runtime\.reload/, /chrome\.management/, /\.onion/, /tor\b.*window/i, /chrome\.(settings|privacy|proxy|cookies|history|webNavigation|scripting|debugger|webRequest|tabCapture|bookmarks|downloads)/];
  for (const [file, text] of sources) for (const pattern of never) assert.ok(!pattern.test(text), `${file}: ${pattern}`);
  assert.ok(never.some(p => p.test('chrome.tabs.remove(1)')) && never.some(p => p.test('fetch("a")')));
  // Nothing is loaded from outside.
  for (const [file, text] of sources) if (file.endsWith('.html')) for (const [, target] of text.matchAll(/(?:src|href)="([^"]*)"/g)) assert.match(target, /^[a-z]+\.(js|css)$/, file);
});

test('V12_cannotReachService, P02_helperChecksInput', async () => {
  const program = `${root}/.build/signed/release/holdfast-bridge`, bytes = fs.readFileSync(program).toString('latin1');
  for (const word of ['local.holdfast.daemon', 'machServiceName', 'NSXPCConnection', 'HOLDFAST_TEST']) assert.ok(!bytes.includes(word), word);
  // Played by hand: the helper with a stand-in browser.
  const dir = makeWorld(), frame = value => { const body = Buffer.isBuffer(value) ? value : Buffer.from(typeof value === 'string' ? value : JSON.stringify(value)), head = Buffer.alloc(4); head.writeUInt32LE(body.length); return Buffer.concat([head, body]); };
  const talk = (messages, origin = `chrome-extension://${ID}/`) => spawnSync(`${dir}/holdfast-bridge`, [origin], {input: Buffer.concat(messages), env: {HOLDFAST_TEST_ROOT: dir}, timeout: 8000});
  const written = () => { try { return JSON.parse(fs.readFileSync(`${dir}/user/status.json`, 'utf8')); } catch { return null; } };
  const status = (extra = {}) => ({type: 'status', on: true, sites: ['x.com', 'twitter.com'], private: true, ...extra});
  assert.equal(talk([], 'chrome-extension://aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/').status, 1); assert.equal(talk([], '').status, 1); assert.equal(written(), null);
  const before = fs.readdirSync(`${dir}/data`);
  for (const bad of [{type: 'start', seconds: 60}, {type: 'exit'}, {type: 'erase'}, 'not json', '{', status({sites: 'x'}), status({on: 'yes'}), {}]) { const r = talk([frame(bad)]); assert.equal(r.status, 0); assert.equal(written(), null, JSON.stringify(bad)); }
  const huge = Buffer.alloc(4); huge.writeUInt32LE(2_000_000); assert.equal(talk([huge, Buffer.alloc(2_000_000, 97)]).status, 0); assert.equal(written(), null);
  talk([frame(status({sites: ['x.com', 'https://a.com/secret?q=1', '../../etc', 'a b.com', 'Example.com', 'x.com'], address: 'https://x.com/private-page', history: [1]}))]);
  assert.deepEqual(written().map(({browser, on, sites}) => ({browser, on, sites})), [{browser: 'Brave', on: false, sites: ['x.com']}, {browser: 'Brave private', on: false, sites: ['x.com']}]);
  assert.deepEqual(Object.keys(written()[0]).toSorted(), ['browser', 'on', 'seen', 'sites']);
  const counts = () => { try { return JSON.parse(fs.readFileSync(`${dir}/user/counts.json`, 'utf8')); } catch { return null; } };
  talk([frame({visit: 'x.com'})]); assert.equal(counts(), null, 'counted without a block');
  fs.writeFileSync(`${dir}/data/current.json`, JSON.stringify(blockFor(60, ['x.com'])));
  talk([{visit: 'reddit.com'}, {visit: 'X.com'}, {visit: 'x.com/secret'}, {visit: -1}, {visit: ['x.com']}, {visits: 'x.com'}].map(frame)); assert.equal(counts(), null, 'a bad count was taken');
  talk([frame({visit: 'x.com'}), frame({visit: 'twitter.com', address: 'https://x.com/private-page', count: 500})]);
  const day = new Date(), today = `${day.getFullYear()}-${String(day.getMonth() + 1).padStart(2, '0')}-${String(day.getDate()).padStart(2, '0')}`; assert.deepEqual(counts(), [{count: 2, day: today, site: 'x.com'}]);
  // During a block, only names from that block.
  fs.writeFileSync(`${dir}/data/current.json`, JSON.stringify(blockFor(60, ['x.com']))); const reply = talk([frame(status({sites: ['x.com', 'twitter.com', 'other.com']}))]);
  assert.deepEqual(written()[0].sites, ['x.com', 'twitter.com']); assert.deepEqual(JSON.parse(reply.stdout.subarray(4)).sites, [{domains: ['x.com', 'twitter.com'], name: 'X'}]);
  // An odd block does not touch the list. Here there is no list file, which means the default list.
  const defaults = [{domains: ['x.com', 'twitter.com'], name: 'X'}, {domains: ['reddit.com'], name: 'Reddit'}, {domains: ['linkedin.com'], name: 'LinkedIn'}];
  for (const odd of ['', '{', '{"sites":["apple.com"],"end":5}', '{"sites":["x.com"],"end":1e999}', '{"sites":["x.com","a b"],"end":5}', JSON.stringify({sites: Array(201).fill('x.com'), end: 5}), 'x'.repeat(1_000_100)]) { fs.writeFileSync(`${dir}/data/current.json`, odd); assert.deepEqual(JSON.parse(talk([]).stdout.subarray(4)), {end: 0, list: defaults, sites: []}, odd.slice(0, 40)); }
  fs.rmSync(`${dir}/data/current.json`); assert.deepEqual(fs.readdirSync(`${dir}/data`), before);
});

test('Brave: privacy and the small window', {concurrency: 3}, async t => {
  const run = (name, body, options) => t.test(name, async () => { const b = await startBrave(options); try { await body(b); } finally { await b.quit(); } });
  await Promise.all([
    run('R210_popupStates', async b => {
      const small = 'Brave will ask if Holdfast can access this site. This lets it block the site. It cannot see any site you have not allowed.', without = 'Without it, a block stops new visits, but open tabs do not switch.', still = 'Until then, new visits are blocked, but open tabs do not switch.';
      const words = async () => { await sleep(400); const p = await popup(b); assert.equal(await p.run(`document.querySelectorAll('input, form').length`), 0, 'nothing is typed here'); return p.words(); };
      assert.equal(await words(), 'Nothing is blocked. To block another site, add it in Holdfast.');
      setList(b.dir, []); assert.equal(await words(), 'Nothing is blocked. To block another site, add it in Holdfast.');
      setList(b.dir, [...DEFAULT, 'example.com']); assert.equal(await words(), `Nothing is blocked.\nexample.com needs your OK. ${without}\nAllow example.com\n${small}`);
      setList(b.dir, [...DEFAULT, 'example.com', 'example.org']); assert.equal(await words(), `Nothing is blocked.\nexample.com and example.org need your OK. ${without}\nAllow example.com\nAllow example.org\n${small}`);
      // A window that is already open follows the list.
      const open = await popup(b); setList(b.dir, [...DEFAULT, 'example.org']); assert.ok(await until(async () => (await open.words()).includes('\nAllow example.org\n') && !(await open.words()).includes('example.com'), 3000)); setList(b.dir, [...DEFAULT, 'example.com', 'example.org']); await sleep(400);
      const p = await popup(b), press = answer => p.run(`window.answer = ${answer}; document.querySelector('#waiting button').click(); new Promise(d => setTimeout(() => d(document.getElementById('result').textContent), 400))`);
      assert.equal(await press(false), 'example.com is not allowed yet. You can allow it here at any time.'); assert.equal(await press(true), 'example.com is allowed.'); assert.deepEqual(await p.run('asked'), [['*://*.example.com/*'], ['*://*.example.com/*']]);
      const block = blockFor(600); b.setBlock(block); setList(b.dir, DEFAULT); assert.equal(await words(), `Blocking X, Reddit and LinkedIn until ${clock(block.end)}.`);
      // In the block, but not on the list, and the other way round.
      const more = blockFor(600, [...DEFAULT, 'example.com']); b.setBlock(more); assert.equal(await words(), `Blocking 4 sites until ${clock(more.end)}.\nexample.com needs your OK. ${still}\nAllow example.com\n${small}`);
      setList(b.dir, [...DEFAULT, 'example.com', 'example.org']); assert.equal(await words(), `Blocking 4 sites until ${clock(more.end)}.\nexample.com and example.org need your OK. ${still}\nAllow example.com\nAllow example.org\n${small}`);
      assert.deepEqual(b.status()[0].sites.toSorted(), ['linkedin.com', 'reddit.com', 'twitter.com', 'x.com']);
      // An unknown list says so only when nothing is blocked.
      setList(b.dir, '{'); assert.equal(await words(), `Blocking 4 sites until ${clock(more.end)}.\nexample.com needs your OK. ${still}\nAllow example.com\n${small}`);
      b.setBlock(null); assert.equal(await words(), "Nothing is blocked.\nHoldfast can't see your list, so you can't allow new sites here yet. Quit Brave and open it again when it suits you. If this stays, run make install in the Holdfast folder.");
      setList(b.dir, DEFAULT); fs.renameSync(`${b.dir}/holdfast-bridge`, `${b.dir}/gone`); b.helpers().forEach(pid => process.kill(pid, 'SIGKILL'));
      assert.equal(await words(), "Nothing is blocked.\nHoldfast can't see the current block. Quit Brave and open it again when it suits you. If this stays, run make install in the Holdfast folder.");
    }),
    run('R210_popupStates: 200 sites waiting', async b => {
      const long = ['a'.repeat(60), 'b'.repeat(60), 'c'.repeat(60), 'd'.repeat(60), 'com'].join('.'); setList(b.dir, [long, ...Array.from({length: 199}, (_, i) => `site-number-${i}.example.com`)]); await sleep(500);
      const p = await popup(b); await b.send('Emulation.setDeviceMetricsOverride', {width: 350, height: 600, deviceScaleFactor: 1, mobile: false}, p.session);
      assert.ok((await p.words()).startsWith('Nothing is blocked.\n200 sites need your OK. Without it,')); assert.equal(await p.run(`document.querySelectorAll('button').length`), 200);
      const inView = what => p.run(`(r => r.height > 0 && r.top >= 0 && r.bottom <= innerHeight && r.right <= innerWidth)((${what}).getBoundingClientRect())`);
      await p.run(`window.answer = false; document.querySelector('button').click(); new Promise(d => setTimeout(d, 400))`); assert.ok(await inView(`document.getElementById('result')`), "Brave's answer is out of sight");
      await p.run(`document.querySelectorAll('button')[199].focus()`); assert.ok(await inView(`document.querySelectorAll('button')[199]`), 'the last button cannot be reached'); assert.ok(await p.run('document.documentElement.scrollWidth <= innerWidth'), 'it scrolls sideways');
    }),
    run('R210_popupProblems', async b => {
      const change = async code => { await b.evaluate(b.settingsPage, `chrome.developerPrivate.updateExtensionConfiguration({extensionId: '${ID}', ${code}}).then(() => 1)`); await sleep(1500); };
      await change('incognitoAccess: false'); assert.ok((await (await popup(b)).words()).endsWith('Private windows are not covered. In brave://extensions, open Holdfast\'s details and turn on "Allow in Private".'));
      assert.ok(await until(() => { const [a, z] = b.status(); return a?.on && z?.on === false; }, 6000));
      await change('fileAccess: false'); assert.ok((await (await popup(b)).words()).includes('Holdfast can\'t show its block page. In brave://extensions, open Holdfast\'s details and turn on "Allow access to file URLs".'));
    }),
    run('R209_addressIsOnlyText', async b => {
      const page = `file://${b.dir}/page/blocked.html`, end = Math.ceil(Date.now() / 1000) + 600, nothing = "This is Holdfast's block page. There is nothing to show here.";
      const show = async hash => { const id = await b.open(page + hash); await until(async () => (await b.page(id))?.title); await sleep(60); const s = await b.attach(id); return b.evaluate(s, `[document.body.innerText.trim(), document.querySelectorAll('img,script:not([src="blocked.js"])').length, document.getElementById('link').hidden]`); };
      for (const odd of ['', '#', '#site=<img src=x onerror=alert(1)>&name=X&end=5', `#site=javascript:alert(1)&name=X&end=5`, `#site=x.com@example.org&name=X&end=5`, `#site=x.com&name=<b>hi</b>&end=5`, `#site=x.com&name=X&end=soon`, `#site=${'a'.repeat(5000)}&name=X&end=5`, `#site=x.com/..&name=X&end=5`]) assert.deepEqual(await show(odd), [nothing, 0, true], odd.slice(0, 60));
      assert.deepEqual(await show(`#site=example.com&name=example.com&end=${end}`), [`example.com is blocked until ${clock(end)}.`, 0, true]);
      assert.deepEqual(await show('#site=linkedin.com&name=LinkedIn&end=5'), [`The block has ended.\n\nHoldfast can't reopen the page from before. You may find it in Brave's History menu.\n\nOpen LinkedIn`, 0, false]);
      // It changes by itself when the time comes.
      const soon = Math.ceil(Date.now() / 1000) + 2, id = await b.open(`${page}#site=x.com&name=X&end=${soon}`); await until(async () => (await b.page(id))?.title.startsWith('Blocked')); assert.ok(await until(async () => (await b.page(id)).title === 'The block has ended', 4000));
      assert.equal(pageAddress({name: 'X', domains: ['x.com']}, 5.2).split('#')[1], 'site=x.com&name=X&end=6'); assert.equal(pageAddress({name: 'X', domains: ['x.com']}, 6, true).split('#')[1], 'site=x.com&name=X&end=6&back=1');
    }),
    run('V03b_seesOnlyItsSites, V01d_noRequests, P03_noAddressLeaks', async b => {
      const worker = await b.worker(), traffic = [];
      b.listeners.push(m => { if (m.method === 'Network.requestWillBeSent') traffic.push(m.params.request.url); });
      await b.send('Network.enable', {}, worker);
      for (let i = 0; i < 9; i++) await b.open(`https://site${i}.example.net/`); await b.open('https://bank.example.org/?CANARY8842'); await b.open('https://www.reddit.com/r/seen'); await sleep(700);
      const seen = await b.evaluate(worker, 'chrome.tabs.query({}).then(t => t.map(x => [x.url, x.title, x.pendingUrl, x.favIconUrl]))'); assert.ok(seen.length > 11);
      assert.deepEqual(seen.flat().filter(Boolean).filter(x => /example|CANARY/.test(x)), []); assert.ok(seen.flat().includes('https://www.reddit.com/r/seen'));
      assert.deepEqual(await b.evaluate(worker, '[typeof chrome.history, typeof chrome.cookies, typeof chrome.scripting, typeof chrome.webNavigation, typeof chrome.debugger]'), Array(5).fill('undefined'));
      b.setBlock(blockFor(600)); await sleep(2000); await b.open('https://www.reddit.com/search?q=CANARY7291'); await sleep(900);
      assert.deepEqual(Object.keys(await b.evaluate(worker, 'chrome.storage.local.get()')).toSorted(), ['end', 'sites']); assert.ok(!JSON.stringify(await b.evaluate(worker, 'Promise.all([chrome.storage.local.get(), chrome.storage.session.get(), chrome.declarativeNetRequest.getDynamicRules()])')).includes('CANARY'));
      const page = (await b.pages()).find(b.isBlockPage), session = await b.attach(page.targetId); await b.send('Network.enable', {}, session); await b.send('Page.reload', {}, session); await sleep(500);
      b.setBlock(null); await sleep(800);
      assert.deepEqual(traffic.filter(u => !u.startsWith(`file://${b.dir}/page/`) && !u.startsWith(`chrome-extension://${ID}/`)), []); assert.ok(traffic.some(u => u.endsWith('blocked.js')), 'the recording did not work');
      assert.deepEqual(await b.evaluate(worker, 'chrome.storage.local.get()'), {});
      for (const name of fs.readdirSync(b.dir + '/user')) assert.ok(!fs.readFileSync(`${b.dir}/user/${name}`, 'utf8').includes('CANARY')); assert.deepEqual(fs.readdirSync(b.dir + '/user').toSorted(), ['counts.json', 'status.json']);
    }),
    run('R310_countsVisits', async b => {
      const counts = () => { try { return Object.fromEntries(JSON.parse(fs.readFileSync(`${b.dir}/user/counts.json`, 'utf8')).map(r => [r.site, r.count])); } catch { return {}; } };
      for (const url of ['https://www.reddit.com/a', 'https://x.com/a', 'https://www.linkedin.com/a', 'https://old.reddit.com/a']) await b.open(url); await sleep(700);
      b.setBlock(blockFor(600)); await sleep(2000); assert.deepEqual(counts(), {}, 'tabs that were open are not visits');
      await b.open('https://www.reddit.com/search?q=CANARY7291'); await sleep(500);
      const from = await b.open('https://news.example.net/'); await until(async () => (await b.page(from))?.title); await b.evaluate(await b.attach(from), 'document.getElementById("a").click()').catch(() => {}); await sleep(500);
      await b.evaluate(await b.worker(), `chrome.windows.create({incognito: true, url: 'https://old.reddit.com/private'}).then(() => 1)`); await sleep(900);
      await b.open('https://x.com/home'); await sleep(500);
      const page = (await b.pages()).find(b.isBlockPage), session = await b.attach(page.targetId); for (let i = 0; i < 2; i++) { await b.send('Page.reload', {}, session); await sleep(200); }
      assert.ok(await until(() => counts()['x.com'] === 1, 2000)); assert.deepEqual(counts(), {'reddit.com': 3, 'x.com': 1}); assert.ok(!fs.readFileSync(`${b.dir}/user/counts.json`, 'utf8').includes('CANARY'));
      b.setBlock(blockFor(900)); await sleep(1200); assert.deepEqual(counts(), {'reddit.com': 3, 'x.com': 1}, 'a longer block is not a visit');
    }),
    t.test('R310_twoWriters', async () => {
      // Two real helpers, as for normal and private windows, writing at the same time, with a delete in the middle.
      const {spawn} = await import('node:child_process'), dir = makeWorld(); fs.writeFileSync(`${dir}/data/current.json`, JSON.stringify(blockFor(600)));
      const frame = o => { const body = Buffer.from(JSON.stringify(o)), head = Buffer.alloc(4); head.writeUInt32LE(body.length); return Buffer.concat([head, body]); }, file = `${dir}/user/counts.json`;
      const helpers = [0, 1].map(() => spawn(`${dir}/holdfast-bridge`, [`chrome-extension://${ID}/`], {env: {HOLDFAST_TEST_ROOT: dir}, stdio: ['pipe', 'ignore', 'ignore']}));
      for (let i = 0; i < 500; i++) helpers.forEach(h => h.stdin.write(frame({visit: 'reddit.com'})));
      const seen = []; const all = Promise.all(helpers.map(h => new Promise(done => h.on('exit', done)))); helpers.forEach(h => h.stdin.end());
      let running = true; all.then(() => { running = false; }); while (running) { try { seen.push(JSON.parse(fs.readFileSync(file, 'utf8'))[0]?.count ?? 0); } catch (e) { if (e.code !== 'ENOENT') throw e; } await sleep(2); }
      assert.equal(JSON.parse(fs.readFileSync(file, 'utf8'))[0].count, 1000); assert.deepEqual(seen, seen.toSorted((a, z) => a - z), 'a count was lost on the way');
    }),
    t.test('R210_allowOneSite, P03_dropsOldAccess', async () => {
      // The granted sites are a stand-in, because only a person can answer Brave's question.
      const dir = makeWorld(), bg = `${dir}/ext/${JSON.parse(read('Extension/manifest.json')).background.service_worker}`;
      const manifest = JSON.parse(fs.readFileSync(`${dir}/ext/manifest.json`)); manifest.host_permissions.push('*://*.example.com/*'); fs.writeFileSync(`${dir}/ext/manifest.json`, JSON.stringify(manifest));
      fs.writeFileSync(`${dir}/ext/standin.js`, `const base = ['x.com','twitter.com','reddit.com','linkedin.com'].map(d => '*://*.' + d + '/*'); globalThis.granted = ['*://*.example.com/*', '*://*.old.example.org/*']; globalThis.dropped = [];
        chrome.permissions.getAll = async () => ({origins: [...base, ...granted]}); chrome.permissions.remove = async o => { dropped.push(...o.origins); granted = granted.filter(x => !o.origins.includes(x)); return true; };
        const real = chrome.runtime.getManifest(); chrome.runtime.getManifest = () => ({...real, host_permissions: base});`);
      fs.writeFileSync(bg, `import './standin.js';\n` + fs.readFileSync(bg, 'utf8'));
      setList(dir, [...DEFAULT, 'example.com']); // Without a list, the default one applies, and example.com goes at once.
      const b = await startBrave({dir});
      try {
        const worker = await b.worker(); await b.open('https://shop.example.com/cart'); await sleep(400);
        b.setBlock(blockFor(600, [...DEFAULT, 'example.com'])); assert.ok(await until(async () => (await b.pages()).some(t => b.isBlockPage(t) && t.url.includes('site=example.com')), 2000), 'an added site did not switch');
        assert.deepEqual(await b.evaluate(worker, 'dropped'), ['*://*.old.example.org/*']);
        b.setBlock(null); await sleep(400); setList(dir, DEFAULT); b.setBlock(blockFor(600)); await sleep(600); assert.deepEqual(await b.evaluate(worker, 'granted'), []); assert.ok(await until(() => !b.status()[0].sites.includes('example.com'), 4000));
      } finally { await b.quit(); }
    }),
  ]);
});
