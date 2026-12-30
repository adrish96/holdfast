// How a block starts, changes and ends, and what happens when parts go missing (R204, R207 to R209, R211, R401).
import assert from 'node:assert/strict';
import fs from 'node:fs';
import http from 'node:http';
import net from 'node:net';
import {test} from 'node:test';
import {blockFor, clock, ID, makeWorld, sleep, startBrave, until} from './lib.mjs';

// Unloading a tab gives it a new ID, so the new tab is found by what was not there before.
const opens = async (b, url) => { const known = new Set((await b.allPages()).map(t => t.targetId)); await b.open(url); return until(async () => { const t = (await b.allPages()).find(t => !known.has(t.targetId)); return t?.title && (b.isBlockPage(t) ? 'blocked' : t.url.startsWith('http') && (await text(b, t).catch(() => '')).includes('REAL') ? 'open' : null); }, 3000); };
const blockPages = async b => (await b.pages()).filter(b.isBlockPage);
const text = async (b, target) => b.evaluate(await b.attach(target.targetId), 'document.body.innerText.trim()');
const threePages = async b => { for (const url of ['https://www.reddit.com/a', 'https://x.com/a', 'https://www.linkedin.com/a']) await b.open(url); assert.ok(await until(async () => (await blockPages(b)).length === 3, 3000)); await sleep(300); };

test('Brave: life of a block', {concurrency: 4}, async t => {
  const run = (name, body, options) => t.test(name, async () => { const b = await startBrave(options); try { await body(b); } finally { await b.quit(); } });
  await Promise.all([
    run('R209_pageFollowsTheBlock, R209_pageStates', async b => {
      const block = blockFor(600); b.setBlock(block); await threePages(b);
      const names = {'x.com': 'X', 'reddit.com': 'Reddit', 'linkedin.com': 'LinkedIn'};
      const all = async words => { for (const page of await blockPages(b)) { const site = /site=([^&]+)/.exec(page.url)[1]; if (await text(b, page) !== words(names[site])) return false; } return true; };
      assert.ok(await all(name => `${name} is blocked until ${clock(block.end)}.`));
      const longer = {...block, end: block.end + 300}; let start = b.setBlock(longer);
      assert.ok(await until(() => all(name => `${name} is blocked until ${clock(longer.end)}.`), 2500)); console.log(`# R209 new time shown after ${Date.now() - start} ms`); assert.ok(Date.now() - start < 2000);
      // R209_leftTabIsNotPulledBack: the user goes elsewhere in one of these tabs. No change of the address comes first or last.
      await sleep(400);
      const left = (await blockPages(b))[0]; await b.send('Page.navigate', {url: 'https://news.example.net/'}, await b.attach(left.targetId)); await until(async () => (await b.page(left.targetId)).title === 'news.example.net'); await sleep(200);
      start = b.setBlock({...block, end: block.end + 600}); await sleep(800); assert.equal((await b.page(left.targetId)).url, 'https://news.example.net/', 'the user was pulled back');
      b.setBlock(null);
      assert.ok(await until(() => all(name => `The block has ended.\n\nOpen the ${name} page from before`), 2500), await text(b, (await blockPages(b))[0]));
      await sleep(300); assert.equal((await b.page(left.targetId)).url, 'https://news.example.net/'); assert.equal(await opens(b, 'https://www.reddit.com/after'), 'open');
    }),
    run('R207_endsOnTime with the helper gone', async b => {
      const block = blockFor(6); b.setBlock(block); await threePages(b);
      fs.renameSync(`${b.dir}/holdfast-bridge`, `${b.dir}/gone`); b.helpers().forEach(pid => process.kill(pid, 'SIGKILL'));
      await sleep(1000); assert.equal(await opens(b, 'https://www.reddit.com/still'), 'blocked');
      assert.ok(await until(async () => Date.now() / 1000 > block.end && await opens(b, 'https://www.reddit.com/now') === 'open', 12000)); const late = Date.now() / 1000 - block.end;
      console.log(`# R207 without the helper, open ${late.toFixed(1)} s after the end`); assert.ok(late < 5);
      assert.ok((await blockPages(b)).length >= 3);
    }),
    run('R207_endsOnTime with the file left in place', async b => {
      const block = blockFor(4); b.setBlock(block); await threePages(b);
      assert.ok(await until(async () => Date.now() / 1000 > block.end && await opens(b, 'https://x.com/now') === 'open', 12000)); const late = Date.now() / 1000 - block.end;
      console.log(`# R207 with an old file, open ${late.toFixed(1)} s after the end`); assert.ok(late < 5);
      await sleep(6000); assert.equal(await opens(b, 'https://x.com/later'), 'open', 'the old block came back');
      b.setBlock(blockFor(60)); await sleep(1000); assert.equal(await opens(b, 'https://x.com/next'), 'blocked', 'a new block must work');
    }),
    run('R401_clockJumpInBrave', async b => {
      // The Mac's clock jumps two hours ahead, so the end is suddenly in the past. The service corrects it two seconds later.
      const block = blockFor(600); b.setBlock(block); await threePages(b);
      const jumped = {...block, end: block.end - 7200}; b.setBlock(jumped);
      for (let i = 0; i < 6; i++) { assert.equal(await opens(b, `https://www.reddit.com/j${i}`), 'blocked', 'a site opened during the jump'); await sleep(200); }
      b.setBlock(block); await sleep(3500); assert.equal(await opens(b, 'https://www.reddit.com/after'), 'blocked');
      assert.match(await text(b, (await blockPages(b))[0]), new RegExp(`until ${clock(block.end)}`));
    }),
    run('R208_reconnects', async b => {
      const manage = code => b.evaluate(b.settingsPage, code), times = [];
      const ways = {
        'off and on': async () => { await manage(`chrome.management.setEnabled('${ID}', false)`); await sleep(300); assert.equal(b.status()[0].on, false, 'off was not noticed'); await manage(`chrome.management.setEnabled('${ID}', true)`); },
        reload: () => manage(`chrome.developerPrivate.reload('${ID}', {failQuietly: true}).then(() => 1)`),
        'helper killed': async () => { b.helpers().forEach(pid => process.kill(pid, 'SIGKILL')); },
      };
      for (let round = 0; round < 4; round++) for (const [name, act] of Object.entries(ways)) {
        const old = b.helpers(); await act();
        assert.ok(await until(() => { const now = b.helpers(); return now.length && !now.some(pid => old.includes(pid)); }, 6000), `${name}: no new helper`); assert.ok(await b.ready(5000), `${name}: did not come back`);
        const start = b.setBlock(blockFor(600 + round)); assert.ok(await until(async () => await opens(b, `https://www.reddit.com/${round}`) === 'blocked', 3000), name); times.push(Date.now() - start); assert.ok(times.at(-1) < 2000, name);
        b.setBlock(null); await sleep(300);
      }
      console.log(`# R208 a change arrived in ${times.join(', ')} ms after reconnecting`);
    }),
    run('R211_partsFail', async b => {
      b.setBlock(blockFor(600)); await threePages(b);
      const manage = code => b.evaluate(b.settingsPage, code), count = async () => [(await b.allPages()).length, (await blockPages(b)).length], before = await count();
      await manage(`chrome.management.setEnabled('${ID}', false)`); await sleep(800); assert.deepEqual(await count(), before, 'turned off');
      await manage(`chrome.management.setEnabled('${ID}', true)`); await sleep(800); assert.deepEqual(await count(), before, 'turned on');
      const manifest = JSON.parse(fs.readFileSync(`${b.dir}/ext/manifest.json`)); fs.writeFileSync(`${b.dir}/ext/manifest.json`, JSON.stringify({...manifest, version: '0.1.1'}));
      await manage(`chrome.developerPrivate.reload('${ID}', {failQuietly: true}).then(() => 1)`); await sleep(1000);
      assert.equal(await manage(`chrome.developerPrivate.getExtensionInfo('${ID}').then(i => i.version)`), '0.1.1'); assert.deepEqual(await count(), before, 'updated');
      b.helpers().forEach(pid => process.kill(pid, 'SIGKILL')); await sleep(500); assert.deepEqual(await count(), before, 'helper killed'); assert.ok(await until(() => b.helpers().length, 4000)); assert.ok(await b.ready()); await sleep(500);
      await b.send('Extensions.uninstall', {id: ID}); await sleep(800); assert.deepEqual(await count(), before, 'removed');
      fs.renameSync(`${b.dir}/ext`, `${b.dir}/ext-gone`); await sleep(500); assert.deepEqual(await count(), before, 'folder gone');
      assert.equal(b.status()[0].on, false);
    }),
    run('R208_fileAccessOffStillBlocks', async b => {
      await b.evaluate(b.settingsPage, `chrome.developerPrivate.updateExtensionConfiguration({extensionId: '${ID}', fileAccess: false}).then(() => 1)`);
      assert.ok(await until(() => b.status()[0]?.on === false, 8000), 'the status did not notice');
      const open = await b.open('https://www.reddit.com/open'); await until(async () => (await b.page(open))?.title === 'www.reddit.com');
      const before = (await b.allPages()).length, asked = b.requests.length; b.setBlock(blockFor(600)); await sleep(2000);
      assert.equal((await b.allPages()).length, before); const texts = await Promise.all((await b.pages()).map(p => text(b, p).catch(() => ''))); assert.ok(!texts.some(x => x.includes('REAL')), 'the open tab still shows the site');
      const id = await b.open('https://x.com/new'); await sleep(800); assert.ok(!(await text(b, {targetId: id}).catch(() => '')).includes('REAL')); assert.deepEqual(b.siteRequests(asked), []);
    }),
    t.test('R207_endedWhileClosed', async () => {
      const dir = makeWorld();
      let b = await startBrave({dir, restore: true, prepare: false}); await b.ready();
      b.setBlock(blockFor(600)); await sleep(500); await threePages(b); await b.quit();
      // Opened again during the block: everything is still blocked, from the first moment.
      b = await startBrave({dir, restore: true, prepare: false});
      try {
        assert.equal(await opens(b, 'https://www.reddit.com/restart'), 'blocked'); assert.ok(await until(async () => !(await b.pages()).some(p => /^https:\/\/(www\.)?(reddit|x|linkedin)\.com/.test(p.url)), 2000)); assert.deepEqual(b.siteRequests(0), []);
      } finally { await b.quit(); }
      fs.rmSync(`${dir}/data/current.json`);
      b = await startBrave({dir, restore: true, prepare: false});
      try { await b.ready(); const start = Date.now(); assert.ok(await until(async () => await opens(b, 'https://www.reddit.com/ended') === 'open', 3000), 'still blocked after the end'); assert.ok(Date.now() - start < 3000); await sleep(500); assert.ok(!(await b.allPages()).some(p => p.url.startsWith('chrome-extension:')), 'a tab was left on the stop page'); } finally { await b.quit(); }
    }),
    t.test('R204_proxyAndSecureDNS', async () => {
      // A proxy that looks up names by itself and ignores the hosts file, as a VPN would.
      let target; const seen = [];
      const proxy = http.createServer((q, r) => r.writeHead(502).end()); proxy.on('connect', (q, client, head) => { seen.push(q.url); if (!target) return client.destroy(); const server = net.connect(target, '127.0.0.1', () => { client.write('HTTP/1.1 200 OK\r\n\r\n'); server.write(head); server.pipe(client).pipe(server); }); server.on('error', () => client.destroy()); client.on('error', () => server.destroy()); });
      await new Promise(done => proxy.listen(0, '127.0.0.1', done));
      const b = await startBrave({args: [`--proxy-server=127.0.0.1:${proxy.address().port}`]});
      try {
        target = b.server.address().port;
        assert.equal(await opens(b, 'https://www.reddit.com/before'), 'open'); assert.ok(seen.some(s => s.startsWith('www.reddit.com')), 'the proxy is not used'); const count = seen.length;
        b.setBlock(blockFor(600)); assert.ok(await until(async () => (await blockPages(b)).length === 1, 2000));
        for (const url of ['https://x.com/home', 'https://old.reddit.com/', 'https://www.linkedin.com/messaging/']) assert.equal(await opens(b, url), 'blocked');
        assert.deepEqual(seen.slice(count).filter(s => /(reddit|linkedin|^x|twitter)\.com/.test(s)), []); assert.equal(await opens(b, 'https://news.example.net/'), 'open');
      } finally { await b.quit(); proxy.closeAllConnections(); proxy.close(); }
    }),
  ]);
});
