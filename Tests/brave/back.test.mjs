// After a block, each tab goes back to the page it showed (R209, chunk 10). Every way back is a real click on the button.
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import fs from 'node:fs';
import {test} from 'node:test';
import {blockFor, clock, ID, makeWorld, root, sleep, startBrave, until} from './lib.mjs';

const CANT = "Holdfast can't reopen the page from before. You may find it in Brave's History menu.";
const text = (b, id) => b.attach(id).then(s => b.evaluate(s, 'document.body?.innerText.trim() ?? ""')).catch(() => ''); // Empty while a tab is being unloaded.
const history = async (b, id) => b.attach(id).then(s => b.send('Page.getNavigationHistory', {}, s)).then(h => h.entries.map(e => e.url), () => []); // Empty while a tab is being unloaded.
const blockPages = async b => (await b.pages()).filter(b.isBlockPage);
const loaded = (b, url) => until(async () => { for (const t of await b.pages()) if (t.url === url && (await text(b, t.targetId).catch(() => '')).startsWith('REAL')) return t; }, 6000, 50);
const openAll = async (b, urls) => { for (const url of urls) await b.open(url); for (const url of urls) assert.ok(await loaded(b, url), `did not load: ${url}`); };
const allBlocked = (b, count) => until(async () => (await blockPages(b)).length === count, 6000, 50);
// The tab on the block page whose history holds this address.
async function tabWith(b, url) { for (const t of await blockPages(b)) if ((await history(b, t.targetId)).includes(url)) return t.targetId; }
const buttonShows = (b, id, name) => until(async () => (await text(b, id).catch(() => '')) === `The block has ended.\n\nOpen the ${name} page from before`, 8000, 50);
async function click(b, id) {
  await b.send('Target.activateTarget', {targetId: id}); await sleep(100);
  const session = await b.attach(id), at = await b.evaluate(session, `(() => { const r = document.getElementById('back').getBoundingClientRect(); return {x: r.x + r.width / 2, y: r.y + r.height / 2, width: r.width}; })()`);
  assert.ok(at.width > 0, 'the button is not there');
  for (const type of ['mousePressed', 'mouseReleased']) await b.send('Input.dispatchMouseEvent', {type, x: at.x, y: at.y, button: 'left', clickCount: 1}, session);
}
// The stand-in server speaks only https. An http page then shows Brave's connection error, which must not be its "blocked" error.
const isShown = (url, words) => url.startsWith('https:') ? words.startsWith('REAL') : !!words && !/ERR_BLOCKED|blocked/i.test(words);
async function goesBack(b, url, name = 'LinkedIn') {
  const id = await tabWith(b, url); assert.ok(id, `no tab has ${url} in its history`);
  assert.ok(await buttonShows(b, id, name), `${url}: ${await text(b, id)}`);
  await click(b, id);
  assert.ok(await until(async () => (await b.page(id))?.url === url && isShown(url, await text(b, id).catch(() => '')), 6000, 50), `${url}: went to ${(await b.page(id))?.url}`);
}
const siteTexts = async b => { const all = []; for (const t of await b.pages()) all.push(await text(b, t.targetId).catch(() => '')); return all.filter(x => /REAL ([a-z.]*\.)?(reddit|x|linkedin|twitter)\.com/.test(x)); };
const profile = name => `https://www.linkedin.com/in/${name}/?trk=a%20b`;

test('R211_workerNameFollowsVersion', () => {
  // Brave keeps running the worker it had after an update, unless both its file name and the version are new.
  const read = name => fs.readFileSync(`${root}/Extension/${name}`), {version, background} = JSON.parse(read('manifest.json'));
  assert.equal(background.service_worker, `worker-${version}.js`);
  assert.deepEqual(fs.readdirSync(`${root}/Extension`).filter(f => /^(worker|bg)/.test(f)), [background.service_worker]);
  const code = createHash('sha256').update(read(background.service_worker)).update(read('core.js')).digest('hex');
  const record = JSON.parse(fs.readFileSync(`${root}/Tests/Fixtures/extension.json`));
  assert.equal(record[version], code, 'The worker changed. If this version was ever installed, give the file and the manifest a new version. Then record the code in Tests/Fixtures/extension.json: ' + code);
  assert.equal(new Set(Object.values(record)).size, Object.keys(record).length);
});

test('Brave: back after a block', {concurrency: 4}, async t => {
  const run = (name, body, options) => t.test(name, async () => { const b = await startBrave(options); try { await body(b); } finally { await b.quit(); } });
  await Promise.all([
    run('R209_eachTabGoesBack, R209_backAfterLonger, R209_nothingLoadsByItself, R209_secondBlock', async b => {
      const urls = [...['ana', 'ben', 'cleo', 'dan'].map(profile), 'https://www.reddit.com/r/one?x=1#part', 'https://x.com/someone/status/1'];
      await openAll(b, urls); await openAll(b, ['https://www.linkedin.com/feed/']);
      const inside = await loaded(b, 'https://www.linkedin.com/feed/'); await b.evaluate(await b.attach(inside.targetId), `history.pushState({}, '', '/in/eve/'); 1`); urls.push('https://www.linkedin.com/in/eve/');
      const more = Array.from({length: 13}, (_, i) => `https://www.reddit.com/r/more${i}`); await openAll(b, more);
      const tabs = (await b.allPages()).length; let block = blockFor(600); const from = b.requests.length; b.setBlock(block); assert.ok(await allBlocked(b, 20));
      for (let i = 0; i < 3; i++) { await sleep(400); block = {...block, end: block.end + 300}; b.setBlock(block); } await sleep(500);
      for (const url of urls) { const id = await tabWith(b, url), all = await history(b, id); assert.equal(all.at(-2), url, 'a new time added a step'); assert.match(await text(b, id), new RegExp(`is blocked until ${clock(block.end)}\\.$`)); }
      const ended = b.setBlock(null); assert.ok(await buttonShows(b, await tabWith(b, urls[0]), 'LinkedIn')); assert.ok(Date.now() - ended < 2000);
      await sleep(4000); assert.deepEqual(b.siteRequests(from), [], 'a page loaded by itself');
      await goesBack(b, urls[0]); assert.deepEqual(b.siteRequests(from), ['www.linkedin.com/in/ana/?trk=a%20b']);
      // A second block, before the user went back in the other tabs.
      block = blockFor(900); b.setBlock(block); await sleep(800); const asked = b.requests.length;
      const id = await tabWith(b, urls[1]); await click(b, id);
      assert.ok(await until(async () => { const tab = await tabWith(b, urls[1]); return tab && await text(b, tab) === `LinkedIn is blocked until ${clock(block.end)}.`; }, 3000, 50), 'the click in a second block'); await sleep(500);
      assert.deepEqual(b.siteRequests(asked), []); assert.deepEqual(await siteTexts(b), []);
      b.setBlock(null); await sleep(500);
      for (const url of urls) await goesBack(b, url, url.includes('reddit') ? 'Reddit' : url.includes('x.com') ? 'X' : 'LinkedIn');
      assert.equal((await b.allPages()).length, tabs);
    }),
    run('R209_openedDuringBlock, R202_backKeepsThePage, P03_noAddressKept', async b => {
      const before = profile('CANARY7291-before'), second = profile('CANARY7291-second'), open = await b.open(before); assert.ok(await loaded(b, before));
      b.setBlock(blockFor(600)); assert.ok(await allBlocked(b, 1)); await sleep(2000);
      const asked = b.requests.length, typed = profile('CANARY7291-typed'); await b.open(typed); await b.open('http://www.linkedin.com/in/plain/');
      const from = async (code, n) => { const url = `https://news.example.net/${n}`; await b.open(url); const tab = await loaded(b, url); await b.evaluate(await b.attach(tab.targetId), code).catch(() => {}); };
      await from(`const a = document.createElement('a'); a.href = '${profile('CANARY7291-link')}'; document.body.append(a); a.click()`, 1);
      await from(`location.href = 'https://news.example.net/to?' + encodeURIComponent('${profile('sent')}')`, 2);
      await from(`window.open('${profile('window')}'); 1`, 3);
      assert.ok(await allBlocked(b, 6), (await b.pages()).map(p => p.url).join('\n')); await sleep(300);
      // Another profile, typed in the tab that held one.
      await b.send('Page.navigate', {url: second}, await b.attach(await tabWith(b, before))).catch(() => {}); assert.ok(await until(() => tabWith(b, second), 3000)); await sleep(500);
      // Nothing keeps the address, apart from Brave's own history of each tab.
      const kept = JSON.stringify(await b.evaluate(await b.worker(), 'Promise.all([chrome.storage.local.get(), chrome.storage.session.get(), chrome.declarativeNetRequest.getDynamicRules()])')); assert.ok(kept.includes('linkedin.com')); assert.ok(!kept.includes('CANARY'));
      for (const name of fs.readdirSync(`${b.dir}/user`)) assert.ok(!fs.readFileSync(`${b.dir}/user/${name}`, 'utf8').includes('CANARY'));
      assert.ok(!(await blockPages(b)).some(p => p.url.includes('CANARY')));
      // Back, Reload and Stop, many times, while every page is read.
      const seen = []; let looking = true; const look = (async () => { while (looking) { seen.push(...await siteTexts(b)); await sleep(10); } })();
      for (const url of [second, typed]) for (let i = 0; i < 12; i++) {
        const id = await until(() => tabWith(b, url), 3000), session = await b.attach(id), now = await b.send('Page.getNavigationHistory', {}, session), page = now.entries.findLast(e => e.url === url);
        await b.send('Page.navigateToHistoryEntry', {entryId: page.id}, session).catch(() => {}); await sleep(i * 20);
        if (i % 3 === 1) await b.send('Page.reload', {}, session).catch(() => {}); if (i % 3 === 2) await b.send('Page.stopLoading', {}, session).catch(() => {});
        assert.ok(await until(() => tabWith(b, url), 3000), `round ${i}: ${url} is lost`);
      }
      await sleep(700); looking = false; await look; assert.deepEqual(seen, []); assert.deepEqual(b.siteRequests(asked), []);
      b.setBlock(null); await sleep(500);
      for (const url of [typed, 'http://www.linkedin.com/in/plain/', profile('CANARY7291-link'), profile('sent'), profile('window'), second]) await goesBack(b, url);
      assert.ok(open);
    }),
    run('R209_backAfterEveryEnd: on time, with the file left in place', async b => {
      const url = profile('late'), typed = profile('typed'); await openAll(b, [url]); const block = blockFor(6); b.setBlock(block); assert.ok(await allBlocked(b, 1)); await b.open(typed); assert.ok(await allBlocked(b, 2));
      await until(() => Date.now() / 1000 > block.end + 4.5, 15000); // R207: the extension waits 3 seconds for the service first.
      await goesBack(b, url); await goesBack(b, typed);
    }),
    run('R209_backAfterEveryEnd: with the helper gone, R209_partsRestart', async b => {
      const urls = ['before', 'worker', 'helper'].map(profile); await openAll(b, urls.slice(0, 1)); b.setBlock(blockFor(9)); assert.ok(await allBlocked(b, 1));
      // Brave stops the worker itself here. A visit wakes it.
      const worker = (await b.targets()).find(t => t.type === 'service_worker' && t.url.includes(ID)); await b.send('Target.closeTarget', {targetId: worker.targetId}).catch(() => {}); await sleep(300);
      await b.open(urls[1]); assert.ok(await allBlocked(b, 2), 'after the worker stopped');
      fs.renameSync(`${b.dir}/holdfast-bridge`, `${b.dir}/gone`); b.helpers().forEach(pid => process.kill(pid, 'SIGKILL')); await sleep(300);
      await b.open(urls[2]); assert.ok(await allBlocked(b, 3), 'after the helper stopped');
      for (const url of urls) assert.ok(await until(async () => (await text(b, await tabWith(b, url))).startsWith('The block has ended'), 25000, 200)); await sleep(4500);
      for (const url of urls) await goesBack(b, url);
    }),
    t.test('R209_backAfterBraveRestart, R209_missedNewEnd', async () => {
      const dir = makeWorld(), start = async () => { const b = await startBrave({dir, restore: true, prepare: false}); await b.ready(); return b; }, urls = [profile('before'), profile('typed'), profile('stays')];
      let b = await start(); try {
      await b.settings().then(s => b.evaluate(s, 'chrome.developerPrivate.updateProfileConfiguration({inDeveloperMode: true}).then(() => 1)')); await b.quit(); b = await start();
      const block = blockFor(14); await openAll(b, [urls[0], urls[2]]); b.setBlock(block); assert.ok(await allBlocked(b, 2)); await b.open(urls[1]); assert.ok(await allBlocked(b, 3)); await sleep(500); await b.quit();
      // In the block. It is made longer, and the restored pages do not hear of it.
      b = await start(); assert.ok(await allBlocked(b, 3), 'after the first restart'); const longer = {...block, end: block.end + 600}; b.setBlock(longer);
      await b.send('Target.activateTarget', {targetId: await tabWith(b, urls[0])}); await until(() => Date.now() / 1000 > block.end + 1, 30000, 200);
      assert.ok(await buttonShows(b, await tabWith(b, urls[0]), 'LinkedIn')); await click(b, await tabWith(b, urls[0]));
      assert.ok(await until(async () => { const id = await tabWith(b, urls[0]); return id && await text(b, id) === `LinkedIn is blocked until ${clock(longer.end)}.`; }, 4000, 50), 'the block page did not come back'); assert.deepEqual(b.siteRequests(0), []);
      b.setBlock(null); await sleep(600); await goesBack(b, urls[0]); await goesBack(b, urls[1]); await sleep(300); await b.quit();
      // After the end.
      b = await start(); await goesBack(b, urls[2]);
      } finally { await b.quit(); }
    }),
    run('R209_backAfterLonger with a full history', async b => {
      const url = profile('full'); await b.open('https://news.example.net/0'); const tab = await loaded(b, 'https://news.example.net/0'), session = await b.attach(tab.targetId);
      for (let i = 1; i < 55; i++) { await b.send('Page.navigate', {url: `https://news.example.net/${i}`}, session); await until(async () => (await b.page(tab.targetId))?.url.endsWith(`/${i}`), 2000, 5); }
      await b.send('Page.navigate', {url}, session); assert.ok(await loaded(b, url)); assert.equal((await history(b, tab.targetId)).length, 50);
      const block = blockFor(600); b.setBlock(block); assert.ok(await allBlocked(b, 1)); for (let i = 1; i < 4; i++) { await sleep(400); b.setBlock({...block, end: block.end + 300 * i}); } await sleep(400); b.setBlock(null); await goesBack(b, url);
    }),
    run('R202_noVisitIsStuck', async b => {
      const stuck = [];
      for (let round = 0; round < 6; round++) {
        b.setBlock(blockFor(600)); await sleep(700); const urls = Array.from({length: 8}, (_, i) => `https://www.reddit.com/edge/${round}-${i}`);
        await Promise.all(urls.map(async (url, i) => { await sleep(i * 25); await b.open(url); if (i === 2 + round % 4) b.setBlock(null); })); await sleep(2200);
        for (const t of await b.pages()) if (t.url.includes('/edge/') && !(await text(b, t.targetId)).startsWith('REAL')) stuck.push(t.url);
        for (const t of await b.pages()) await b.send('Target.closeTarget', {targetId: t.targetId}); // The test's own tabs.
      }
      assert.deepEqual(stuck, []);
    }),
    run('R209_noDeadButton, R209_wordsAfterTheEnd', async b => {
      const page = `file://${b.dir}/page/blocked.html`, ended = '#site=linkedin.com&name=LinkedIn&end=5', cant = name => `The block has ended.\n\n${CANT}\n\nOpen ${name}`;
      const show = async hash => { const id = await b.open(page + hash); await until(() => b.attach(id).then(s => b.evaluate(s, `document.readyState === 'complete' && document.title !== '' && typeof show === 'function'`)).catch(() => false)); await sleep(80); return id; };
      for (const [site, name] of [['x.com', 'X'], ['reddit.com', 'Reddit'], ['linkedin.com', 'LinkedIn'], ['example.com', 'example.com']]) {
        const id = await show(`#site=${site}&name=${name}&end=5`); assert.equal(await text(b, id), cant(name)); assert.equal(await b.evaluate(await b.attach(id), `document.getElementById('link').href`), `https://${site}/`);
        assert.equal(await text(b, await show(`#site=${site}&name=${name}&end=5&back=1`)), `The block has ended.\n\nOpen the ${name} page from before`);
      }
      for (const odd of ['2', '', 'true', '%201', '01', '%3Cimg%20src=x%20onerror=alert(1)%3E', '1'.repeat(5000)]) { const id = await show(`${ended}&back=${odd}`); assert.equal(await text(b, id), cant('LinkedIn'), odd.slice(0, 30)); assert.equal(await b.evaluate(await b.attach(id), 'document.images.length'), 0); }
      // The mark, in a tab with nothing behind it.
      const lonely = await show(`${ended}&back=1`); await click(b, lonely); assert.ok(await until(async () => await text(b, lonely) === cant('LinkedIn'), 4000)); assert.ok(b.isBlockPage(await b.page(lonely)));
      // By keyboard, and named for a screen reader.
      const url = profile('keys'); await openAll(b, [url]); b.setBlock(blockFor(600)); assert.ok(await until(() => tabWith(b, url), 3000)); await sleep(500); b.setBlock(null);
      const id = await tabWith(b, url); assert.ok(await buttonShows(b, id, 'LinkedIn')); await b.send('Target.activateTarget', {targetId: id}); const session = await b.attach(id);
      const {nodes} = await b.send('Accessibility.getFullAXTree', {}, session); assert.ok(nodes.some(n => n.role?.value === 'button' && n.name?.value === 'Open the LinkedIn page from before'));
      for (const type of ['keyDown', 'keyUp']) await b.send('Input.dispatchKeyEvent', {type, key: 'Tab', code: 'Tab', windowsVirtualKeyCode: 9}, session);
      assert.equal(await b.evaluate(session, 'document.activeElement.id'), 'back');
      for (const type of ['keyDown', 'keyUp']) await b.send('Input.dispatchKeyEvent', {type, key: 'Enter', code: 'Enter', windowsVirtualKeyCode: 13, text: type === 'keyDown' ? '\r' : undefined}, session);
      assert.ok(await loaded(b, url), 'the keyboard did not open the page');
    }),
    run('R209_leftTabIsNotPulledBack: Back pressed twice', async b => {
      const lost = [];
      for (const [i, gap] of [0, 30, 60, 100, 200, 400].entries()) {
        const news = `https://news.example.net/kept${i}`, url = profile(`left${i}`); await b.open(news); const tab = await loaded(b, news); await b.send('Page.navigate', {url}, await b.attach(tab.targetId)); assert.ok(await loaded(b, url));
        b.setBlock(blockFor(600)); assert.ok(await until(() => tabWith(b, url), 4000)); await sleep(1200);
        // The first Back leads to the blocked page and so to a new block page. The second one leads to the page before it.
        const go = async address => { for (const t of await b.pages()) { const s = await b.attach(t.targetId).catch(() => null), h = s && await b.send('Page.getNavigationHistory', {}, s).catch(() => null), entry = h?.entries.find(e => e.url === address); if (entry) return b.send('Page.navigateToHistoryEntry', {entryId: entry.id}, s).then(() => true, () => false); } };
        const old = await tabWith(b, url); assert.ok(await go(url)); assert.ok(await until(async () => { const now = await tabWith(b, url); return now && now !== old; }, 3000, 2)); await sleep(gap); assert.ok(await until(() => go(news), 2000, 5)); assert.ok(await loaded(b, news)); await sleep(600);
        b.setBlock(null); await sleep(700); if (!(await b.pages()).some(t => t.url === news)) lost.push(gap);
        for (const t of await b.pages()) await b.send('Target.closeTarget', {targetId: t.targetId}); // The test's own tabs.
      }
      assert.deepEqual(lost, [], 'the user was pulled off another page');
    }),
    run('R209_noDeadButton: a page that was still loading', async b => {
      b.server.prependListener('request', (q, r) => { if (q.url.startsWith('/in/slow')) { const end = r.end.bind(r); r.end = x => setTimeout(() => end(x), 1500); } });
      const url = profile('slow'); await b.open(url); await sleep(300); b.setBlock(blockFor(600)); assert.ok(await allBlocked(b, 1)); assert.deepEqual(await siteTexts(b), []); await sleep(500); b.setBlock(null); await goesBack(b, url); // The way back is slow as well.
    }),
    t.test('R402_updateDuringBlock', async () => {
      const dir = makeWorld(), old = name => fs.readFileSync(`${root}/Tests/Fixtures/extension-0.1.0/${name}`, 'utf8'), ext = `${dir}/ext`, now = fs.mkdtempSync(`${dir}/new-`);
      fs.cpSync(ext, now, {recursive: true}); fs.cpSync(`${dir}/page`, `${now}/page`, {recursive: true});
      for (const name of fs.readdirSync(ext)) if (name.startsWith('worker')) fs.rmSync(`${ext}/${name}`);
      const place = name => old(name).replace('file:///Library/Application%20Support/Holdfast', `file://${dir}`);
      for (const name of ['manifest.json', 'bg.js', 'core.js', 'hop.html', 'popup.html', 'popup.js', 'popup.css']) fs.writeFileSync(`${ext}/${name}`, place(name));
      for (const name of ['blocked.html', 'blocked.js', 'blocked.css']) fs.writeFileSync(`${dir}/page/${name}`, old(`page/${name}`));
      const start = async () => { const b = await startBrave({dir, restore: true, prepare: false}); await b.ready(); return b; }, rules = async b => (await b.evaluate(await b.worker(), 'chrome.declarativeNetRequest.getDynamicRules()')).map(r => r.action.type);
      let b = await start(); try {
      const urls = ['old', 'between', 'after'].map(profile);
      await openAll(b, [urls[0]]); b.setBlock(blockFor(600)); assert.ok(await allBlocked(b, 1)); assert.deepEqual([...new Set(await rules(b))], ['redirect'], 'the test needs the old extension');
      // The installer's order: page files, the extension's files, the manifest last, and then away with what only the old version had.
      for (const name of fs.readdirSync(`${now}/page`)) { fs.copyFileSync(`${now}/page/${name}`, `${dir}/page/.new`); fs.renameSync(`${dir}/page/.new`, `${dir}/page/${name}`); }
      const files = fs.readdirSync(now).filter(f => f !== 'page' && f !== 'manifest.json'); for (const name of [...files, 'manifest.json']) { fs.copyFileSync(`${now}/${name}`, `${ext}/.new`); fs.renameSync(`${ext}/.new`, `${ext}/${name}`); } fs.rmSync(`${ext}/bg.js`);
      const from = b.requests.length; await b.open(urls[1]); assert.ok(await allBlocked(b, 2), 'the old worker with the new files'); assert.deepEqual(b.siteRequests(from), []); await sleep(500); await b.quit();
      b = await start(); const worker = await b.worker(); assert.match(await b.evaluate(worker, 'self.serviceWorker.scriptURL'), /\/worker-[0-9.]+\.js$/, 'Brave still runs the old worker');
      assert.ok(await until(async () => (await rules(b)).every(type => type === 'block') && (await rules(b)).length === 3, 2000), 'old rules are left');
      await b.open(urls[2]); assert.ok(await until(() => tabWith(b, urls[2]), 3000)); assert.equal((await blockPages(b)).length, 3); await sleep(500); assert.deepEqual(b.siteRequests(0), []);
      b.setBlock(null); await goesBack(b, urls[2]); const id = await tabWith(b, urls[0]); assert.ok(!(await b.page(id)).url.includes('back=')); } finally { await b.quit(); }
    }),
  ]);
});
