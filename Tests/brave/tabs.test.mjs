// Open tabs, new visits and private windows (R201 to R203, R206).
import assert from 'node:assert/strict';
import fs from 'node:fs';
import {after, before, test} from 'node:test';
import {blockFor, root, sleep, startBrave, until} from './lib.mjs';

let b;
before(async () => { b = await startBrave(); });
after(() => b?.quit());
const end = async () => { b.setBlock(null); await until(async () => (await b.evaluate(await b.worker(), 'chrome.declarativeNetRequest.getDynamicRules()')).length === 0); await sleep(100); };

test('R201_openTabsSwitch', async () => {
  const sites = ['https://www.reddit.com/r/all', 'https://x.com/home', 'https://www.linkedin.com/feed/', 'https://twitter.com/a', 'https://uk.linkedin.com/jobs/'];
  const worker = await b.worker(), took = [];
  await b.evaluate(worker, `chrome.windows.create({url: 'https://news.example.net/?CANARY8842'}).then(() => 1)`);
  for (let round = 0; round < 5; round++) {
    await b.evaluate(worker, `chrome.windows.create({url: ${JSON.stringify(sites.slice(0, 3))}}).then(() => 1)`);
    await b.evaluate(worker, `chrome.windows.create({url: ${JSON.stringify(sites.slice(3))}}).then(() => 1)`);
    await b.evaluate(worker, `chrome.windows.create({incognito: true, url: ${JSON.stringify([...sites.slice(0, 3), 'https://other.example.org/'])}}).then(() => 1)`);
    assert.ok(await until(async () => (await b.pages()).filter(t => t.title && sites.includes(t.url)).length === 8), 'the test pages did not load');
    const before = (await b.allPages()).length, start = b.setBlock(blockFor(600));
    const done = await until(async () => { const pages = await b.pages(); return !pages.some(t => sites.includes(t.url)) && pages.filter(b.isBlockPage).length >= 8 * (round + 1); }, 4000, 10);
    took.push(Date.now() - start);
    assert.ok(done, 'some tabs did not switch');
    await sleep(1200);
    assert.equal((await b.allPages()).length, before, 'the number of tabs changed');
    const others = (await b.pages()).filter(t => t.url.includes('example.'));
    assert.equal(others.length, 1 + round + 1, 'an unrelated tab changed');
    await end();
  }
  console.log(`# R201 switched 8 tabs in ${took.join(', ')} ms`);
  assert.ok(Math.max(...took) < 2000);
});

test('R201_leaveSiteWarning, R201_noEndlessUnload', async () => {
  const ids = [];
  for (const url of ['https://www.reddit.com/draft', 'https://x.com/draft', 'https://www.linkedin.com/draft']) {
    const id = await b.open(url); ids.push(id); await until(async () => (await b.page(id))?.title.includes('.com'));
    const session = await b.attach(id);
    await b.evaluate(session, `addEventListener('beforeunload', e => { e.preventDefault(); e.returnValue = 'x'; }); document.body.append(document.createElement('textarea')); 1`);
    await b.send('Input.dispatchMouseEvent', {type: 'mousePressed', x: 5, y: 5, button: 'left', clickCount: 1}, session);
    await b.send('Input.dispatchMouseEvent', {type: 'mouseReleased', x: 5, y: 5, button: 'left', clickCount: 1}, session);
  }
  const before = (await b.allPages()).length, asked = b.requests.length, start = b.setBlock(blockFor(600));
  assert.ok(await until(async () => !(await b.pages()).some(t => t.url.includes('/draft')), 4000, 10), 'a tab with unsent text did not switch');
  assert.ok(Date.now() - start < 2000);
  await sleep(1500);
  assert.equal((await b.allPages()).length, before);
  assert.deepEqual(b.requests.slice(asked), [], 'a site was asked for a page during the block');
  await end();
});

test('R202_everyWayIn', async () => {
  b.setBlock(blockFor(600)); await sleep(500);
  const ways = {
    link: 'document.getElementById("a").click()', script: 'location.href = "https://www.reddit.com/r/script"',
    form: 'document.getElementById("f").submit()', replace: 'location.replace("https://x.com/replaced")',
    redirect: 'location.href = "https://news.example.net/to?" + encodeURIComponent("https://www.reddit.com/r/redirected")',
  };
  const asked = b.requests.length;
  for (const [name, code] of Object.entries(ways)) {
    const id = await b.open(`https://news.example.net/${name}`); await until(async () => (await b.page(id))?.title === 'news.example.net');
    await b.evaluate(await b.attach(id), code).catch(() => {}); if (name === 'replace') b.opened.set(id, 'https://x.com/replaced');
    assert.ok(await until(async () => b.isBlockPage(await b.page(id)), 2000), `${name}: ${(await b.page(id)).url}`);
  }
  const typed = await b.open('https://www.reddit.com/typed');
  assert.ok(await until(async () => b.isBlockPage(await b.page(typed)), 2000), 'typed address');
  // A new window from a page.
  const from = await b.open('https://news.example.net/'); await until(async () => (await b.page(from))?.title === 'news.example.net');
  const known = new Set((await b.allPages()).map(t => t.targetId));
  await b.evaluate(await b.attach(from), 'window.open("https://www.linkedin.com/jobs/"); 1');
  assert.ok(await until(async () => b.isBlockPage((await b.allPages()).find(t => !known.has(t.targetId))), 2000), 'new window');
  // Private windows, typed and by link.
  await b.evaluate(await b.worker(), `chrome.windows.create({incognito: true, url: ['https://x.com/hidden', 'https://quiet.example.org/']}).then(() => 1)`);
  assert.ok(await until(async () => !(await b.pages()).some(t => t.url.startsWith('https://x.com/hidden')), 2500), 'private window');
  const quiet = (await b.pages()).find(t => t.url.includes('quiet')); b.opened.set(quiet.targetId, 'https://quiet.example.org/'); await until(async () => (await b.page(quiet.targetId)).title.includes('quiet'));
  await b.evaluate(await b.attach(quiet.targetId), ways.link).catch(() => {});
  assert.ok(await until(async () => b.isBlockPage(await b.page(quiet.targetId)), 2500), 'private link');
  const real = b.requests.slice(asked).filter(r => /(reddit|linkedin|\bx)\.com/.test(r.split('/')[0]));
  assert.deepEqual(real, [], 'a blocked site was asked for a page');
  await end();
});

test('R202_stopPageIsBrief', async () => {
  b.setBlock(blockFor(600)); await sleep(500);
  const longest = {}, before = (await b.allPages()).length, had = (await b.pages()).filter(b.isBlockPage).length;
  for (let round = 0; round < 5; round++) {
    const ids = await Promise.all(Array.from({length: 10}, (_, i) => b.open(`https://www.reddit.com/r/${round}-${i}`)));
    const start = Date.now();
    await until(async () => { const pages = await b.targets(); const n = pages.filter(b.isBlockPage).length; if (n < had + 10 * (round + 1)) longest[round] = Date.now() - start; return n >= had + 10 * (round + 1); }, 3000, 10);
  }
  console.log(`# R202 longest wait for the block page: ${Math.max(0, ...Object.values(longest))} ms`);
  assert.ok(Math.max(0, ...Object.values(longest)) < 1000);
  assert.equal((await b.allPages()).length, before + 50);
  for (const t of (await b.pages()).filter(b.isBlockPage)) await b.send('Target.closeTarget', {targetId: t.targetId}); // The test's own tabs.
  await end();
});

test('R202_backShowsNothing', async () => {
  const id = await b.open('https://www.reddit.com/r/secret'); await until(async () => (await b.page(id))?.title === 'www.reddit.com');
  b.setBlock(blockFor(600));
  const page = () => b.pages().then(all => all.find(t => b.isBlockPage(t)));
  assert.ok(await until(page, 3000)); await sleep(500);
  let session = await b.attach((await page()).targetId); const seen = [];
  const history = await b.send('Page.getNavigationHistory', {}, session);
  assert.ok(history.entries.some(e => e.url.includes('secret')), 'the test needs the old page in the history');
  // Every page target is read, because a caught Back gives the tab a new one.
  const sessions = new Map(), look = setInterval(async () => { for (const t of (await b.targets()).filter(t => t.type === 'page' && !t.url.startsWith('chrome'))) { if (!sessions.has(t.targetId)) sessions.set(t.targetId, b.attach(t.targetId)); sessions.get(t.targetId).then(s => b.evaluate(s, 'document.body?.innerText ?? ""')).then(text => seen.push(text), () => {}); } }, 15);
  for (let i = 0; i < 3; i++) {
    session = await b.attach((await b.page(id)).targetId); // Back was caught, so the tab was unloaded.
    const now = await b.send('Page.getNavigationHistory', {}, session), back = now.entries.findLast((e, n) => n < now.currentIndex && e.url.includes('reddit.com'));
    if (back) await b.send('Page.navigateToHistoryEntry', {entryId: back.id}, session).catch(() => {});
    await sleep(250); await b.send('Page.reload', {}, session).catch(() => {}); await b.send('Page.stopLoading', {}, session).catch(() => {}); await sleep(250);
  }
  clearInterval(look);
  assert.ok(seen.length > 20); assert.ok(!seen.some(text => /REAL ([a-z.]*\.)?(reddit|x|linkedin|twitter)\.com/.test(text)), 'the site was visible after Back');
  await end();
});

test('R203_subdomains, R206_othersUntouched', async () => {
  const cases = JSON.parse(fs.readFileSync(`${root}/Tests/Fixtures/match.json`));
  const more = ['https://a.b.x.com/', 'http://www.reddit.com/', 'https://www.linkedin.com:443/'];
  b.setBlock(blockFor(600)); await sleep(500);
  for (const url of [...Object.keys(cases.blocked), ...more]) { const id = await b.open(url); assert.ok(await until(async () => b.isBlockPage(await b.page(id)), 2500), url); }
  for (const url of cases.allowed) { const id = await b.open(url); assert.ok(await until(async () => (await b.page(id))?.title.length > 0 && !(await b.page(id)).url.startsWith('file:'), 2500), url); await sleep(100); assert.ok((await b.page(id)).url.startsWith('http'), url); }
  // Parts of other pages are never blocked, only whole pages.
  const id = await b.open('https://paper.example.org/'); await until(async () => (await b.page(id))?.title);
  const loaded = await b.evaluate(await b.attach(id), `new Promise(done => { const f = document.createElement('iframe'); f.src = 'https://platform.twitter.com/embed'; f.onload = () => done(true); document.body.append(f); setTimeout(() => done(false), 2000); })`);
  assert.ok(loaded && b.requests.some(r => r.startsWith('platform.twitter.com')), 'an embedded post was blocked');
  await end();
});

test('R203_offlineCache, R203_inPageMoves', async () => {
  const id = await b.open('https://www.reddit.com/app'); await until(async () => (await b.page(id))?.title === 'www.reddit.com');
  const session = await b.attach(id);
  await b.evaluate(session, `navigator.serviceWorker.register('/sw.js').then(() => navigator.serviceWorker.ready).then(() => 1)`);
  await until(() => b.evaluate(session, '!!navigator.serviceWorker.controller'));
  const moving = await b.open('https://www.linkedin.com/feed/'); await until(async () => (await b.page(moving))?.title.includes('linkedin'));
  const inPage = await b.attach(moving); await b.evaluate(inPage, `setInterval(() => history.pushState({}, '', '/messaging/' + Math.random()), 40); 1`);
  const start = b.setBlock(blockFor(600));
  assert.ok(await until(async () => (await b.pages()).filter(b.isBlockPage).length >= 2 && !(await b.pages()).some(t => /^https:\/\/www\.(reddit\.com\/app|linkedin\.com\/(feed|messaging))/.test(t.url)), 2500, 10)); assert.ok(Date.now() - start < 2000);
  // Brave lets a site's own worker answer before any rule applies, so the page can be there for a moment. See how long.
  const times = [];
  for (let i = 0; i < 5; i++) {
    const before = (await b.allPages()).length, asked = b.requests.length; let shown = 0, last = 0;
    const start = Date.now(); await b.open(`https://www.reddit.com/offline${i}`);
    const gone = await until(async () => { const old = (await b.pages()).some(t => t.url.includes(`/offline${i}`)); if (old) { shown ||= Date.now(); last = Date.now(); } return !old && Date.now() - start > 60; }, 2500, 5);
    assert.ok(gone, 'the site stayed open from its offline cache'); assert.equal((await b.allPages()).length, before + 1); assert.equal(b.requests.length, asked);
    times.push(last ? last - shown : 0);
  }
  console.log(`# R203 a page from the site's offline cache was open for ${times.join(', ')} ms`);
  assert.ok(Math.max(...times) < 500);
  await end();
});
