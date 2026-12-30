// The look of the block page and of the small window (docs/plan/chunk-13.md), in a throwaway Brave.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import test from 'node:test';
import {blockFor, clock, DEFAULT, ID, makeWorld, popup, root, setList, sleep, startBrave, until} from './lib.mjs';

const pictures = `${root}/build/pictures`, far = Math.ceil(Date.now() / 1000) + 7200, read = file => fs.readFileSync(`${root}/${file}`, 'utf8');
const long = ['a'.repeat(60), 'b'.repeat(60), 'c'.repeat(60), 'd'.repeat(60), 'com'].join('.');
fs.mkdirSync(pictures, {recursive: true});

// Contrast of every text with what is behind it: [tag and class, size, contrast].
const contrast = `(() => { const lin = v => (v /= 255) <= .04045 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4, L = c => { const [r, g, b] = c.match(/[\\d.]+/g).map(Number); return .2126 * lin(r) + .7152 * lin(g) + .0722 * lin(b); };
  const C = (a, z) => { const [x, y] = [L(a), L(z)].sort((p, q) => q - p); return (x + .05) / (y + .05); }, bg = getComputedStyle(document.body).backgroundColor, lit = document.activeElement;
  return {texts: [...document.querySelectorAll('h1,h1 span,p,a,button,b,p span')].filter(e => e.getClientRects().length && e.textContent).map(e => { const s = getComputedStyle(e); return [e.tagName + '.' + e.className, parseFloat(s.fontSize), C(s.color, s.backgroundColor === 'rgba(0, 0, 0, 0)' ? bg : s.backgroundColor)]; }),
    ring: lit === document.body ? null : [getComputedStyle(lit).outlineStyle, C(getComputedStyle(lit).outlineColor, bg)]}; })()`;
function readable({texts, ring}, where) {
  assert.ok(texts.length); for (const [what, size, value] of texts) assert.ok(value >= (size >= 24 ? 3 : 4.5), `${where}: ${what} at ${size} has ${value}`);
  if (ring) { assert.equal(ring[0], 'solid', where); assert.ok(ring[1] >= 3, `${where}: ring ${ring[1]}`); }
}
async function tools(b, session) {
  const size = (width, height) => b.send('Emulation.setDeviceMetricsOverride', {width, height, deviceScaleFactor: 1, mobile: false}, session);
  const mode = value => b.send('Emulation.setEmulatedMedia', {features: [{name: 'prefers-color-scheme', value}]}, session);
  const shoot = async name => fs.writeFileSync(`${pictures}/${name}.png`, Buffer.from((await b.send('Page.captureScreenshot', {format: 'png'}, session)).data, 'base64'));
  const key = async (key, code, text) => { for (const type of ['keyDown', 'keyUp']) await b.send('Input.dispatchKeyEvent', {type, key, code: key, windowsVirtualKeyCode: code, text: type === 'keyDown' ? text : undefined}, session); };
  await b.send('Page.enable', {}, session); await b.send('Emulation.setFocusEmulationEnabled', {enabled: true}, session);
  return {size, mode, shoot, key, run: code => b.evaluate(session, code)};
}
// A tab with the block page, and a way to change what is after the #.
async function blockPage(b) {
  const session = await b.attach(await b.open('about:blank')), t = await tools(b, session), page = `file://${b.dir}/page/blocked.html`;
  return {...t, session, async go(hash) { await b.send('Page.navigate', {url: 'about:blank'}, session); await b.send('Page.navigate', {url: page + hash}, session); assert.ok(await until(() => t.run(`document.readyState === 'complete' && location.href.startsWith('file:')`).catch(() => false), 4000, 5)); }};
}
const state = (name, site, more) => `#site=${site}&name=${name}&end=${more}`;

test('P03_onlyIconsAdded', () => {
  const {icons, action, ...now} = JSON.parse(read('Extension/manifest.json')), {action: before, ...old} = JSON.parse(read('Tests/Fixtures/extension-0.3.0/manifest.json'));
  assert.deepEqual(now, old); const {default_icon, ...rest} = action; assert.deepEqual(rest, before); assert.ok(icons && default_icon);
  const policy = text => text.match(/<meta http-equiv="Content-Security-Policy" content="([^"]*)">/)[1]; assert.equal(policy(read('Extension/page/blocked.html')), "default-src 'none'; script-src file:; style-src file:"); assert.equal(policy(read('Extension/page/blocked.html')), policy(read('Tests/Fixtures/extension-0.3.0/page/blocked.html')));
  for (const file of ['page/blocked.html', 'page/blocked.css', 'page/blocked.js', 'popup.html', 'popup.css', 'popup.js']) assert.ok(!/url\(|@import|@font-face|<style|style=|\.style\b|cssText/.test(read(`Extension/${file}`)), file);
});

// Two at a time: another file runs next to this one, and its tests measure how fast Holdfast is.
test('Brave: the look', {concurrency: 2}, async t => {
  const run = (name, start, body) => t.test(name, async () => { const b = await start(); try { await body(b); } finally { await b.quit(); } });
  const plain = () => startBrave({prepare: false});
  await Promise.all([
    run('R209_blockPageLook, R309_pagesReadable', plain, async b => {
      const p = await blockPage(b); await p.size(1280, 800);
      const seen = `(() => { const h = document.getElementById('text'), s = getComputedStyle(h), grey = [...h.children].map(e => getComputedStyle(e).color !== s.color); return {words: document.body.innerText.trim(), size: s.fontSize, weight: s.fontWeight, left: h.getBoundingClientRect().left, tops: [...h.children].map(e => Math.round(e.getBoundingClientRect().top)), grey}; })()`;
      const ended = 'The block has ended.';
      const states = {
        blocking: [state('LinkedIn', 'linkedin.com', far), {words: `LinkedIn is blocked until ${clock(far)}.`, size: '148px', weight: '600', left: 96, tops: [268, 416, 564], grey: [false, true, false]}],
        ended: [state('LinkedIn', 'linkedin.com', '5&back=1'), {words: `${ended}\n\nOpen the LinkedIn page from before`, size: '148px', weight: '600', left: 96, grey: [false, false]}],
        lost: [state('LinkedIn', 'linkedin.com', 5), {words: `${ended}\n\nHoldfast can't reopen the page from before. You may find it in Brave's History menu.\n\nOpen LinkedIn`, size: '148px', weight: '600', left: 96, grey: [false, false]}],
        nothing: ['', {words: "This is Holdfast's block page. There is nothing to show here.", size: '37px', weight: '600', left: 96}],
      };
      for (const [name, [hash, want]] of Object.entries(states)) {
        await p.go(hash); const got = await p.run(seen); for (const [what, value] of Object.entries(want)) assert.deepEqual(got[what], value, `${name}: ${what}`);
        if (name === 'ended') { assert.equal(got.tops[1] - got.tops[0], 148, 'two lines'); await p.key('Tab', 9); assert.equal(await p.run('document.activeElement.id'), 'back'); }
        if (name === 'lost') { await p.key('Tab', 9); assert.equal(await p.run('document.activeElement.id'), 'link'); }
        for (const mode of ['light', 'dark']) { await p.mode(mode); readable(await p.run(contrast), `${name} ${mode}`); await p.shoot(`page-${name}-${mode}`); }
      }
    }),
    run('R209_fitsEveryWindow', plain, async b => {
      const p = await blockPage(b), names = [['X', 'x.com'], ['LinkedIn', 'linkedin.com'], ['example.com', 'example.com'], ['abcdefgh-ijklmnop.qr.com', 'x.com'], ['WWWWWWWWWWWWWWWWWWWW.com', 'x.com'], [`${long}.example`.slice(0, 253), 'x.com']]; let cases = 0;
      for (const [width, height] of [[1280, 800], [1728, 1000], [640, 400], [500, 700], [1000, 300], [320, 256]]) { await p.size(width, height); for (const [name, site] of names) for (const more of [far, '5&back=1', 5]) {
        await p.go(state(name, site, more)); const where = `${width}x${height} ${name.slice(0, 26)} ${more}`; cases++;
        const got = await p.run(`(() => { const h = document.getElementById('text'), t = h.querySelector('.time'), size = parseFloat(getComputedStyle(h).fontSize); return {size, top: h.getBoundingClientRect().top + scrollY, sideways: document.documentElement.scrollWidth > innerWidth, over: document.documentElement.scrollHeight - innerHeight, lines: t ? t.getBoundingClientRect().height / size : 1, words: h.innerText}; })()`);
        assert.ok(!got.sideways, `${where} scrolls sideways`); assert.ok(got.top >= 0, `${where} is cut off above`); assert.ok(got.size >= 28, `${where} is small`); assert.ok(got.lines < 1.3, `${where} breaks the time`); if (width >= 640 && height >= 400 && name.length <= 24) assert.ok(got.over <= 0, `${where} scrolls by ${got.over}`);
        assert.equal(got.words, more === far ? `${name} is blocked until ${clock(far)}.` : 'The block has ended.');
      } }
      assert.equal(cases, 108);
    }),
    run('R209_headingIsOneSentence', plain, async b => {
      const p = await blockPage(b), spoken = async () => (await b.send('Accessibility.getFullAXTree', {}, p.session)).nodes.filter(n => !n.ignored && n.role?.value === 'heading').map(n => n.name.value);
      await p.go(state('LinkedIn', 'linkedin.com', far)); assert.deepEqual(await spoken(), [`LinkedIn is blocked until ${clock(far)}.`]);
      await p.run(`window.was = [...document.getElementById('text').childNodes]; 1`); await sleep(3000); assert.ok(await p.run(`was.length >= 5 && was.every(n => n.isConnected)`), 'the heading was drawn again');
      await p.run(`location.hash = '${state('LinkedIn', 'linkedin.com', far + 900)}'; 1`); assert.ok(await until(async () => (await spoken())[0] === `LinkedIn is blocked until ${clock(far + 900)}.`, 2000));
    }),
    run('R210_popupLook, R309_pagesReadable', () => startBrave(), async b => {
      const p = await popup(b), t = await tools(b, p.session), small = 'Brave will ask if Holdfast can access this site. This lets it block the site. It cannot see any site you have not allowed.'; await t.size(320, 600);
      const style = what => p.run(`(e => { const s = getComputedStyle(e); return [s.fontSize, s.fontWeight].join(' '); })(document.querySelector('${what}'))`);
      const check = async (name, words) => { await sleep(1300); assert.equal(await p.words(), words, name); for (const mode of ['light', 'dark']) { await t.mode(mode); readable(await p.run(contrast), `${name} ${mode}`); await t.shoot(`popup-${name}-${mode}`); } assert.equal(await p.run('document.body.offsetWidth'), 320); assert.equal(await style('#main'), '24px 600'); assert.ok(await p.run(`[...document.querySelectorAll('[hidden]')].every(e => !e.getClientRects().length)`)); };
      await check('idle', 'Nothing is blocked. To block another site, add it in Holdfast.'); assert.equal(await style('#main .small'), '13px 400');
      setList(b.dir, [...DEFAULT, 'example.com']); await check('idle-waiting', `Nothing is blocked.\nexample.com needs your OK. Without it, a block stops new visits, but open tabs do not switch.\nAllow example.com\n${small}`); assert.equal(await style('#needs b'), '14px 600'); assert.equal(await style('button'), '14px 600'); assert.equal(await style('#small'), '13px 400'); assert.ok(await p.run(`document.querySelector('button').offsetHeight >= 32`));
      const block = blockFor(600, [...DEFAULT, 'example.com']); b.setBlock(block); await check('blocking-waiting', `Blocking 4 sites until ${clock(block.end)}.\nexample.com needs your OK. Until then, new visits are blocked, but open tabs do not switch.\nAllow example.com\n${small}`);
      const usual = blockFor(600); setList(b.dir, DEFAULT); b.setBlock(usual); await check('blocking', `Blocking X, Reddit and LinkedIn until ${clock(usual.end)}.`);
    }),
    // The real window under the button, which Brave makes as large as its content.
    ...[[], ['--disable-features=OverlayScrollbar']].map(args => run(`R210_popupLongNames, the real window ${args.length ? 'with scroll bars' : ''}`, () => startBrave({args}), async b => {
      await b.open('https://news.example.net/'); await sleep(300); const three = [long, long.replace(/com$/, 'org'), long.replace(/com$/, 'net')];
      const open = async () => {
        assert.equal(await b.evaluate(await b.worker(), `chrome.windows.getLastFocused().then(w => chrome.action.openPopup({windowId: w.id})).then(() => 'open', e => e.message)`), 'open');
        const found = await until(async () => (await b.targets()).find(t => t.url.endsWith('popup.html')), 3000), session = await b.attach(found.targetId); assert.ok(await until(() => b.evaluate(session, `!!document.getElementById('main')?.textContent`), 3000)); await sleep(300); return session;
      };
      const sideways = `document.documentElement.scrollWidth > document.documentElement.clientWidth`;
      let s = await open(); if (!args.length) assert.equal(await b.evaluate(s, 'innerWidth'), 320); assert.equal(await b.evaluate(s, sideways), false); await b.send('Page.close', {}, s).catch(() => {}); await sleep(300);
      setList(b.dir, three); b.setBlock(blockFor(600, three)); await sleep(700); s = await open(); assert.equal(await b.evaluate(s, sideways), false); assert.equal(await b.evaluate(s, `document.querySelectorAll('button').length`), 3);
      assert.ok(await b.evaluate(s, `[...document.querySelectorAll('button, p')].filter(e => e.textContent && !e.hidden).every(e => { e.scrollIntoView({block: 'end'}); const r = e.getBoundingClientRect(); return r.bottom <= innerHeight + 1 && r.right <= innerWidth && r.height > 0; })`), 'something cannot be reached');
    })),
    run('R309_popupKeyboard', () => startBrave(), async b => {
      setList(b.dir, [...DEFAULT, 'example.com', 'example.org']); await sleep(500); const p = await popup(b), t = await tools(b, p.session); await t.size(320, 600);
      for (let i = 0; i < 2 && await p.run(`document.activeElement.tagName !== 'BUTTON'`); i++) await t.key('Tab', 9);
      assert.equal(await p.run('document.activeElement.textContent'), 'Allow example.com'); await sleep(3000); assert.equal(await p.run('document.activeElement.textContent'), 'Allow example.com', 'the keyboard left the button');
      for (const mode of ['light', 'dark']) { await t.mode(mode); const now = await p.run(contrast); assert.ok(now.ring); readable(now, `ring ${mode}`); await t.shoot(`popup-focus-${mode}`); }
      await t.key('Enter', 13, '\r'); await sleep(300); assert.deepEqual(await p.run('asked'), [['*://*.example.com/*']]); assert.equal(await p.run(`document.getElementById('result').textContent`), 'example.com is allowed.');
    }),
    // From the version that is installed today, in the middle of a block.
    t.test('R402_newLookSameWorker', async () => {
      const dir = makeWorld(), old = `${root}/Tests/Fixtures/extension-0.3.0`; fs.cpSync(`${dir}/ext`, `${dir}/newext`, {recursive: true}); fs.cpSync(`${dir}/page`, `${dir}/newpage`, {recursive: true});
      for (const name of fs.readdirSync(`${dir}/ext`)) if (name.endsWith('.png')) fs.rmSync(`${dir}/ext/${name}`); for (const name of ['manifest.json', 'popup.css', 'popup.js']) fs.copyFileSync(`${old}/${name}`, `${dir}/ext/${name}`); fs.cpSync(`${old}/page`, `${dir}/page`, {recursive: true});
      const icon = async b => b.evaluate(await b.settings(), `chrome.developerPrivate.getExtensionInfo('${ID}').then(i => i.iconUrl)`);
      let b = await startBrave({dir, restore: true});
      try {
        assert.ok(await b.ready()); const plainIcon = await icon(b), block = blockFor(600); await b.open('https://www.reddit.com/a'); await sleep(400); b.setBlock(block); assert.ok(await until(async () => (await b.pages()).filter(b.isBlockPage).length === 1)); const tabs = (await b.allPages()).length;
        for (const [from, to] of [['newpage', 'page'], ['newext', 'ext']]) for (const name of fs.readdirSync(`${dir}/${from}`)) { fs.copyFileSync(`${dir}/${from}/${name}`, `${dir}/${to}/.new`); fs.renameSync(`${dir}/${to}/.new`, `${dir}/${to}/${name}`); }
        await sleep(300); assert.equal((await b.allPages()).length, tabs); const p = await popup(b); assert.ok((await p.words()).startsWith(`Blocking X, Reddit and LinkedIn until ${clock(block.end)}.`));
        const asked = b.requests.length; await b.open('https://www.reddit.com/b'); assert.ok(await until(async () => (await b.pages()).filter(b.isBlockPage).length === 2)); assert.deepEqual(b.siteRequests(asked), []);
        await b.quit(); b = await startBrave({dir, restore: true}); assert.ok(await b.ready()); const w = await b.worker();
        assert.equal(await b.evaluate(w, `self.serviceWorker.scriptURL.split('/').pop()`), JSON.parse(read('Extension/manifest.json')).background.service_worker); assert.ok((await b.evaluate(w, 'chrome.permissions.getAll()')).origins.length >= 4); assert.notEqual(await icon(b), plainIcon, 'Brave does not list the icon');
        await b.open('https://www.linkedin.com/c'); assert.ok(await until(async () => (await b.pages()).some(t => b.isBlockPage(t) && t.url.includes('linkedin'))));
      } finally { await b.quit(); }
    }),
  ]);
});
