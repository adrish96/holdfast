// The extension knows the saved list: it offers what still needs approval, and gives back access to sites that left (chunk 9).
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import fs from 'node:fs';
import {test} from 'node:test';
import {readBlock, readList, unwanted} from '../../Extension/core.js';
import {blockFor, clock, DEFAULT, ID, makeWorld, popup, root, setList, sleep, startBrave, until} from './lib.mjs';

const before = (version, file) => fs.readFileSync(`${root}/Tests/Fixtures/extension-${version}/${file}`, 'utf8'); // copies of older versions
const names = origins => origins.map(o => o.replace(/^\*:\/\/\*\.|\/\*$/g, ''));
const DOMAINS = ['linkedin.com', 'reddit.com', 'twitter.com', 'x.com'];
const small = 'Brave will ask if Holdfast can access this site. This lets it block the site. It cannot see any site you have not allowed.';
const cantSee = "Holdfast can't see your list, so you can't allow new sites here yet. Quit Brave and open it again when it suits you. If this stays, run make install in the Holdfast folder.";

// A Brave in which these sites were really approved. They are first in the manifest. When the shipped manifest is back, Brave keeps
// them as approvals. The helper is kept away meanwhile, so nothing is given back too early.
async function approved(domains, list) {
  const dir = makeWorld(), file = `${dir}/ext/manifest.json`, shipped = fs.readFileSync(file, 'utf8'), manifest = JSON.parse(shipped);
  setList(dir, list); manifest.host_permissions.push(...domains.map(d => d === '*' ? '*://*/*' : `*://*.${d}/*`)); fs.writeFileSync(file, JSON.stringify(manifest));
  fs.renameSync(`${dir}/holdfast-bridge`, `${dir}/away`);
  const b = await startBrave({dir, prepare: false}), page = b.settingsPage = await b.settings();
  await b.evaluate(page, 'chrome.developerPrivate.updateProfileConfiguration({inDeveloperMode: true}).then(() => 1)'); await b.send('Extensions.loadUnpacked', {path: `${dir}/ext`, enableInIncognito: true});
  await sleep(300); fs.writeFileSync(file, shipped); fs.renameSync(`${dir}/away`, `${dir}/holdfast-bridge`);
  await b.evaluate(page, `chrome.developerPrivate.reload('${ID}', {failQuietly: true}).then(() => 1)`); await sleep(300); assert.ok(await b.ready());
  b.allowed = async () => names(await b.evaluate(await b.worker(), 'chrome.permissions.getAll().then(p => p.origins)')).toSorted();
  b.allowedIs = (extra, ms = 2000) => until(async () => JSON.stringify(await b.allowed()) === JSON.stringify([...DOMAINS, ...extra].toSorted()), ms, 20);
  b.inSettings = code => b.evaluate(page, `chrome.developerPrivate.${code}.then(() => 1)`);
  return b;
}
const popupWords = async b => (await popup(b)).words();

test('P02_oddListMeansUnknown', () => {
  const good = [{name: 'X', domains: ['x.com', 'twitter.com']}, {name: 'example.com', domains: ['example.com']}];
  assert.deepEqual(readList({sites: [], end: 0, list: good}), good); assert.deepEqual(readList({list: []}), []);
  for (const odd of [undefined, null, 'x', {}, [null], ['x.com'], [{name: 'X'}], [{name: '<b>', domains: ['x.com']}], [{name: 'X', domains: []}], [{name: 'X', domains: ['*']}], Array(201).fill(good[0]), [...good, {name: 'a b', domains: ['a b']}]]) assert.equal(readList({sites: [], end: 0, list: odd}), null);
  for (const none of [null, undefined, 5]) assert.equal(readList(none), null);
  // An odd list never touches the block.
  assert.deepEqual(readBlock({sites: good, end: 5, list: 'x'}), {sites: good, end: 5});
  const kept = ['*://*/*', '*://*.com/*', 'https://www.x.com/*', '*://*.x.com/*', '*://*.linkedin.com/*', 'file:///*', '<all_urls>'];
  assert.deepEqual(unwanted([...kept, '*://*.example.com/*', '*://*.old.example.org/*', '*://*.notx.com/*'], DOMAINS, ['example.com']), ['*://*.old.example.org/*', '*://*.notx.com/*']);
});

test('P12_readsListAndBlock, P02_oddListIsUnknown: the helper alone', () => {
  const dir = makeWorld(), data = `${dir}/data`, file = `${data}/list.json`;
  const said = () => { const r = spawnSync(`${dir}/holdfast-bridge`, [`chrome-extension://${ID}/`], {input: Buffer.alloc(0), env: {HOLDFAST_TEST_ROOT: dir}, timeout: 8000}); assert.equal(r.status, 0); return JSON.parse(r.stdout.subarray(4, 4 + r.stdout.readUInt32LE(0))); };
  const defaults = [{domains: ['x.com', 'twitter.com'], name: 'X'}, {domains: ['reddit.com'], name: 'Reddit'}, {domains: ['linkedin.com'], name: 'LinkedIn'}], running = blockFor(600, ['reddit.com']);
  fs.writeFileSync(`${data}/state.json`, '{"sites":["canary8842.com"]}'); fs.writeFileSync(`${data}/current.json`, JSON.stringify(running));
  const block = {end: running.end, sites: [defaults[1]]};
  assert.deepEqual(said(), {...block, list: defaults}, 'no file means the default list');
  setList(dir, []); assert.deepEqual(said(), {...block, list: []}); setList(dir, ['x.com', 'example.com']); assert.deepEqual(said(), {...block, list: [defaults[0], {domains: ['example.com'], name: 'example.com'}]});
  const many = Array.from({length: 201}, (_, i) => `s${i}.com`); setList(dir, many.slice(1)); assert.equal(said().list.length, 200);
  const odd = {broken: '["x.com"', invalid: '["x.com","a b"]', protected: '["x.com","apple.com"]', tooMany: JSON.stringify(many), tooBig: ' '.repeat(1_000_100) + '[]', empty: '', object: '{}', numbers: '[1]'};
  for (const [name, text] of Object.entries(odd)) { setList(dir, text); assert.deepEqual(said(), block, name); }
  setList(dir, ['x.com']); fs.chmodSync(file, 0); assert.deepEqual(said(), block, 'no read access'); fs.rmSync(file);
  fs.mkdirSync(file); assert.deepEqual(said(), block, 'a folder'); fs.rmdirSync(file); fs.symlinkSync('nowhere', file); assert.deepEqual(said(), block, 'a dead link'); fs.rmSync(file);
  fs.writeFileSync(`${dir}/other.json`, '["x.com"]'); fs.symlinkSync(`${dir}/other.json`, file); assert.deepEqual(said(), block, 'a link'); fs.rmSync(file);
  // It changes nothing in the folder.
  setList(dir, ['x.com']); const look = () => fs.readdirSync(data).map(n => [n, fs.readFileSync(`${data}/${n}`, 'utf8'), fs.statSync(`${data}/${n}`).mtimeMs]), before = look(); assert.ok(!JSON.stringify(said()).includes('canary')); assert.deepEqual(look(), before);
  fs.chmodSync(data, 0); try { assert.deepEqual(said(), {end: 0, sites: []}, 'a closed folder'); } finally { fs.chmodSync(data, 0o755); }
  fs.renameSync(data, `${dir}/elsewhere`); assert.deepEqual(said(), {end: 0, sites: []}, 'no folder');
  // The largest message: far below Brave's limit of 1 MB.
  fs.renameSync(`${dir}/elsewhere`, data); const long = Array.from({length: 200}, (_, i) => [String(i).padStart(3, 'n').padEnd(60, 'a'), 'b'.repeat(60), 'c'.repeat(60), 'd'.repeat(60), 'com'].join('.')); setList(dir, long); fs.writeFileSync(`${data}/current.json`, JSON.stringify(blockFor(60, long)));
  const size = JSON.stringify(said()).length; assert.ok(size > 150_000 && size < 500_000, String(size));
});

test('V03c_manifestSame', () => {
  // Only the pictures of the icon came later. They are checked by name, and everything else is the same as in version 0.1.0.
  const {icons, action} = JSON.parse(fs.readFileSync(`${root}/Extension/manifest.json`, 'utf8'));
  assert.deepEqual(icons, {16: 'icon-16.png', 32: 'icon-32.png', 48: 'icon-48.png', 128: 'icon-128.png'}); assert.deepEqual(action.default_icon, {16: 'icon-16.png', 32: 'icon-32.png'});
  const plain = text => { const {version, background, icons, action: {default_icon, ...action}, ...rest} = JSON.parse(text); return {...rest, action, type: background.type, keys: Object.keys(background)}; };
  assert.deepEqual(plain(fs.readFileSync(`${root}/Extension/manifest.json`, 'utf8')), plain(before('0.1.0', 'manifest.json')));
  // Holdfast asks for access in one place, for the domains of a site that the worker named.
  const asks = fs.readdirSync(`${root}/Extension`).filter(f => f.endsWith('.js')).flatMap(f => fs.readFileSync(`${root}/Extension/${f}`, 'utf8').split('\n').filter(line => line.includes('permissions.request')));
  assert.deepEqual(asks.map(line => line.trim()), ['const allowed = await chrome.permissions.request({origins: domains.map(originOf)}).catch(() => false);']);
});

test('Brave: the saved list', {concurrency: 4}, async t => {
  const run = (name, start, body) => t.test(name, async () => { const b = await start(); try { await body(b); } finally { await b.quit(); } });
  await Promise.all([
    run('P03_givesBackAtOnce, P12_readsListAndBlock', () => approved(['example.com', 'example.org', 'unlisted.net'], [...DEFAULT, 'example.com', 'example.org']), async b => {
      assert.ok(await b.allowedIs(['example.com', 'example.org']), `at the start: ${await b.allowed()}`);
      await b.evaluate(await b.worker(), 'globalThis.taken = []; chrome.permissions.onRemoved.addListener(p => taken.push(p.origins)); 1');
      let start = setList(b.dir, [...DEFAULT, 'example.com']); assert.ok(await b.allowedIs(['example.com']), String(await b.allowed())); const took = [Date.now() - start];
      // On the list, but not in this block: it stays.
      b.setBlock(blockFor(600, ['x.com'])); await sleep(700); assert.ok(await b.allowedIs(['example.com'], 100)); b.setBlock(null); await sleep(300);
      // With a private window, there are two copies. Then "holdfast erase".
      await b.evaluate(await b.worker(), `chrome.windows.create({incognito: true, url: 'https://news.example.net/'}).then(() => 1)`); assert.ok(await b.worker(true));
      start = setList(b.dir, null); assert.ok(await b.allowedIs([])); took.push(Date.now() - start); await sleep(500);
      assert.deepEqual(await b.evaluate(await b.worker(), 'taken'), [['*://*.example.org/*'], ['*://*.example.com/*']], 'given back once each'); console.log(`# P03 access given back after ${took.join(', ')} ms`);
    }),
    run('P03_givesBackAtOnce: next to access to all sites', () => approved(['example.com', 'example.org', '*'], [...DEFAULT, 'example.com']), async b => {
      assert.ok(await until(async () => !(await b.allowed()).includes('example.org'), 2000)); const all = await b.allowed(); assert.deepEqual(DOMAINS.filter(d => !all.includes(d)), []); assert.ok(all.includes('example.com'));
    }),
    t.test('P03_givesBackAtOnce: a site removed while Brave was closed', async () => {
      const dir = makeWorld(), file = `${dir}/ext/manifest.json`, shipped = fs.readFileSync(file, 'utf8'), manifest = JSON.parse(shipped), start = () => startBrave({dir, restore: true, prepare: false});
      const allowed = async b => names(await b.evaluate(await b.worker(), 'chrome.permissions.getAll().then(p => p.origins)'));
      manifest.host_permissions.push('*://*.example.com/*'); fs.writeFileSync(file, JSON.stringify(manifest)); setList(dir, [...DEFAULT, 'example.com']);
      let b = await start(); try {
        assert.ok(await b.ready()); await b.quit(); fs.writeFileSync(file, shipped); b = await start(); assert.ok(await b.ready()); await sleep(500); assert.ok((await allowed(b)).includes('example.com'), 'the test needs a real approval'); await b.quit();
        setList(dir, DEFAULT); b = await start(); assert.ok(await b.ready()); assert.ok(await until(async () => !(await allowed(b)).includes('example.com'), 2000)); assert.equal((await allowed(b)).length, 4);
      } finally { await b.quit(); }
    }),
    run('P03_unknownTakesNothing', () => approved(['example.com'], [...DEFAULT, 'example.com']), async b => {
      const stays = async why => { await sleep(500); assert.ok(await b.allowedIs(['example.com'], 100), why); };
      await stays('at the start'); fs.chmodSync(`${b.dir}/data/list.json`, 0); await sleep(3700); assert.equal(await popupWords(b), `Nothing is blocked.\n${cantSee}`); await stays('unreadable');
      // A block without the site starts, runs and ends as always.
      await b.open('https://x.com/a'); await sleep(300); b.setBlock(blockFor(600, ['x.com'])); assert.ok(await until(async () => (await b.pages()).some(b.isBlockPage), 2000)); await stays('in a block'); b.setBlock(null); await stays('after a block');
      fs.renameSync(`${b.dir}/holdfast-bridge`, `${b.dir}/away`); b.helpers().forEach(pid => process.kill(pid, 'SIGKILL')); await sleep(300); setList(b.dir, DEFAULT); await stays('without the helper');
      assert.equal(await popupWords(b), "Nothing is blocked.\nHoldfast can't see the current block. Quit Brave and open it again when it suits you. If this stays, run make install in the Holdfast folder.");
      fs.renameSync(`${b.dir}/away`, `${b.dir}/holdfast-bridge`); assert.ok(await b.allowedIs([], 6000), 'the list is known again');
    }),
    run('R210_allowFromList', () => approved(['example.com'], [...DEFAULT, 'example.com', 'example.org']), async b => {
      // Access is really taken away and given in Brave's settings. Only the answer to Brave's question is a stand-in.
      await b.inSettings(`updateExtensionConfiguration({extensionId: '${ID}', hostAccess: 'ON_CLICK'})`); for (const d of DOMAINS) await b.inSettings(`addHostPermission('${ID}', '*://*.${d}/*')`); assert.ok(await b.allowedIs([]));
      let p = await popup(b); const both = 'example.com and example.org need your OK.', buttons = `Allow example.com\nAllow example.org\n${small}`;
      assert.equal(await p.words(), `Nothing is blocked.\n${both} Without it, a block stops new visits, but open tabs do not switch.\n${buttons}`);
      const press = async (n, answer) => p.run(`window.answer = ${answer}; document.querySelectorAll('button')[${n}].click(); new Promise(d => setTimeout(() => d(document.getElementById('result').textContent), 400))`);
      assert.equal(await press(1, false), 'example.org is not allowed yet. You can allow it here at any time.'); assert.deepEqual(await p.run('asked'), [['*://*.example.org/*']]);
      // In a block, with a tab open on the site.
      await b.open('https://shop.example.com/cart'); await until(async () => (await b.pages()).some(t => t.title === 'shop.example.com')); const block = blockFor(600, [...DEFAULT, 'example.com']); b.setBlock(block); await sleep(700); p = await popup(b);
      assert.equal(await p.words(), `Blocking 4 sites until ${clock(block.end)}.\n${both} Until then, new visits are blocked, but open tabs do not switch.\n${buttons}`);
      assert.ok((await b.pages()).some(t => t.url === 'https://shop.example.com/cart')); const start = Date.now(); await b.inSettings(`addHostPermission('${ID}', '*://*.example.com/*')`);
      assert.equal(await press(0, true), 'example.com is allowed.'); assert.ok(await until(async () => (await b.pages()).some(t => b.isBlockPage(t) && t.url.includes('site=example.com')), 2000), 'the open tab did not switch'); assert.ok(Date.now() - start < 2500);
      p = await popup(b); assert.equal(await p.words(), `Blocking 4 sites until ${clock(block.end)}.\nexample.org needs your OK. Until then, new visits are blocked, but open tabs do not switch.\nAllow example.org\n${small}`);
      // Three blocks start, and nothing asks.
      for (let i = 0; i < 3; i++) { b.setBlock(null); await sleep(250); b.setBlock(blockFor(600 + i)); await sleep(250); } assert.deepEqual(await p.run('asked'), []); assert.ok(await b.allowedIs(['example.com']));
      assert.ok(!(await b.targets()).some(t => /permission|prompt/i.test(t.url)));
    }),
    run('R210_coveredByAnother: part of a site that is allowed', () => approved(['example.com'], [...DEFAULT, 'news.linkedin.com', 'example.com', 'shop.example.com']), async b => {
      const all = [...DOMAINS, 'example.com', 'news.linkedin.com', 'shop.example.com'].toSorted();
      assert.ok(await until(() => JSON.stringify(b.status()[0]?.sites.toSorted()) === JSON.stringify(all), 6000), JSON.stringify(b.status())); assert.equal(await popupWords(b), 'Nothing is blocked. To block another site, add it in Holdfast.');
      const block = blockFor(600, ['news.linkedin.com', 'shop.example.com']); await b.open('https://shop.example.com/a'); await b.open('https://news.linkedin.com/a'); await b.open('https://example.com/other'); await sleep(500); b.setBlock(block);
      assert.ok(await until(async () => (await b.pages()).filter(b.isBlockPage).length === 2, 2000)); assert.ok((await b.pages()).some(t => t.url === 'https://example.com/other')); assert.equal(await popupWords(b), `Blocking news.linkedin.com and shop.example.com until ${clock(block.end)}.`);
    }),
    run('R304_undoneSiteOpensAgain', () => approved(['example.com'], [...DEFAULT, 'example.com']), async b => {
      const url = 'https://shop.example.com/cart?item=7', block = blockFor(600, [...DEFAULT, 'example.com']); await b.open(url); await b.open('https://x.com/a'); await sleep(500); b.setBlock(block); assert.ok(await until(async () => (await b.pages()).filter(b.isBlockPage).length === 2, 2000)); await sleep(500);
      // Undo takes the site from the block and from the list. The end stays the same.
      b.setBlock({...block, sites: DEFAULT}); setList(b.dir, DEFAULT); const text = async site => { const t = (await b.pages()).find(t => b.isBlockPage(t) && t.url.includes(`site=${site}`)); return t && b.evaluate(await b.attach(t.targetId), 'document.body.innerText.trim()').catch(() => ''); };
      assert.ok(await until(async () => await text('example.com') === 'The block has ended.\n\nOpen the example.com page from before', 2000), await text('example.com')); assert.equal(await text('x.com'), `X is blocked until ${clock(block.end)}.`);
      const page = (await b.pages()).find(t => t.url.includes('site=example.com')); await b.send('Target.activateTarget', {targetId: page.targetId}); await b.evaluate(await b.attach(page.targetId), `document.getElementById('back').click()`); assert.ok(await until(async () => (await b.page(page.targetId))?.url === url, 3000));
      b.setBlock({...block, end: block.end + 300, sites: DEFAULT}); await sleep(700); assert.equal((await b.page(page.targetId))?.url, url, 'pulled back'); assert.equal(await text('x.com'), `X is blocked until ${clock(block.end + 300)}.`);
    }),
    run('P02_listNotStored', () => startBrave(), async b => {
      const kept = async () => { await sleep(700); const w = await b.worker(); for (const f of ['status.json', 'counts.json']) if (fs.existsSync(`${b.dir}/user/${f}`)) assert.ok(!fs.readFileSync(`${b.dir}/user/${f}`, 'utf8').includes('canary')); return JSON.stringify(await b.evaluate(w, 'Promise.all([chrome.storage.local.get(), chrome.storage.session.get(), chrome.declarativeNetRequest.getDynamicRules(), chrome.declarativeNetRequest.getSessionRules()])')); };
      setList(b.dir, [...DEFAULT, 'canary8842.com']); assert.equal(await kept(), '[{},{},[],[]]'); assert.ok((await popupWords(b)).includes('Allow canary8842.com'), 'the test needs the list to be known');
      b.setBlock(blockFor(600)); await sleep(1600); await b.open('https://x.com/a'); const inBlock = await kept(); assert.ok(inBlock.includes('linkedin.com')); assert.ok(!inBlock.includes('canary'));
    }),
    ...[['the extension from before, with the new helper', 'extension'], ['the new extension, with the helper from before', 'helper'], ['the new small window, with the worker from before', 'worker']].map(([name, old]) => t.test(`R402_oldAndNew: ${name}`, async () => {
      const dir = makeWorld(), ext = `${dir}/ext`, was = f => before('0.2.0', f).replace('file:///Library/Application%20Support/Holdfast', `file://${dir}`);
      if (old !== 'helper') { const manifest = was('manifest.json'), worker = JSON.parse(manifest).background.service_worker; for (const f of ['manifest.json', worker, ...old === 'extension' ? ['core.js', 'popup.js', 'popup.html', 'popup.css'] : []]) fs.writeFileSync(`${ext}/${f}`, f === 'manifest.json' ? manifest : was(f)); if (old === 'worker') fs.writeFileSync(`${ext}/${worker}`, was(worker).replace("'./core.js'", "'./core-before.js'")), fs.writeFileSync(`${ext}/core-before.js`, was('core.js')); }
      // The helper from before sends the same message without the list, so a stand-in between Brave and the real one leaves it out.
      else { fs.renameSync(`${dir}/holdfast-bridge`, `${dir}/real`); fs.writeFileSync(`${dir}/holdfast-bridge`, `#!${process.execPath}
const real = require('child_process').spawn('${dir}/real', process.argv.slice(2), {stdio: ['pipe', 'pipe', 'inherit']}); process.stdin.pipe(real.stdin); real.on('exit', () => process.exit()); let all = Buffer.alloc(0);
real.stdout.on('data', d => { all = Buffer.concat([all, d]); while (all.length >= 4 && all.length >= 4 + all.readUInt32LE(0)) { const n = all.readUInt32LE(0), {list, ...rest} = JSON.parse(all.subarray(4, 4 + n)), body = Buffer.from(JSON.stringify(rest)), head = Buffer.alloc(4); head.writeUInt32LE(body.length); process.stdout.write(Buffer.concat([head, body])); all = all.subarray(4 + n); } });
`, {mode: 0o755}); }
      setList(dir, [...DEFAULT, 'example.com']); const b = await startBrave({dir}); try {
        const words = await popupWords(b); if (old === 'extension') assert.ok(words.startsWith('Nothing is blocked.\nAdded a site to your list?')); else assert.equal(words, `Nothing is blocked.\n${cantSee}`);
        await b.open('https://www.reddit.com/a'); await b.open('https://x.com/a'); await sleep(400); const block = blockFor(6); b.setBlock(block); assert.ok(await until(async () => (await b.pages()).filter(b.isBlockPage).length === 2, 2000));
        setList(dir, [...DEFAULT, 'example.com', 'example.org']); await sleep(400); assert.equal((await b.pages()).filter(b.isBlockPage).length, 2); if (old !== 'extension') assert.equal(await popupWords(b), `Blocking X, Reddit and LinkedIn until ${clock(block.end)}.`);
        await until(() => Date.now() / 1000 > block.end + 4.5, 15000); await b.open('https://www.linkedin.com/after'); assert.ok(await until(async () => { const t = (await b.pages()).find(t => t.url === 'https://www.linkedin.com/after'); return t && (await b.evaluate(await b.attach(t.targetId), 'document.body.innerText')).startsWith('REAL'); }, 3000), 'the block did not end');
        assert.equal((await b.evaluate(await b.worker(), 'chrome.permissions.getAll()')).origins.length, 4);
      } finally { await b.quit(); }
    })),
  ]);
});
