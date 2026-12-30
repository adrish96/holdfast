// R403 without an install: the real service, menu bar app and helpers in a real block, with 50 tabs in a throwaway Brave.
// Usage: node Tests/brave/light.mjs [minutes]
import {execFileSync, spawnSync} from 'node:child_process';
import fs from 'node:fs';
import {makeWorld, root, sleep, startBrave, until} from './lib.mjs';

const minutes = process.argv[2] ?? '5', dir = makeWorld(), uid = process.getuid(), name = `local.holdfast.light.${process.pid}`, signed = `${root}/.build/signed/debug`;
for (const file of ['holdfastd', 'holdfast']) fs.copyFileSync(`${signed}/${file}`, `${dir}/${file}`);
fs.cpSync(`${signed}/Holdfast.app`, `${dir}/Holdfast.app`, {recursive: true}); fs.copyFileSync(`${root}/Resources/holdfastd.sb`, `${dir}/holdfastd.sb`);
fs.writeFileSync(`${dir}/hosts`, '127.0.0.1\tlocalhost\n');
const hash = path => /^CDHash=(\w+)/m.exec(spawnSync('/usr/bin/codesign', ['-dvvv', path]).stderr.toString())[1];
fs.writeFileSync(`${dir}/trust.json`, JSON.stringify({uid, hashes: [hash(`${dir}/holdfast`), hash(`${dir}/Holdfast.app`)]}), {mode: 0o644});
const settings = `<key>EnvironmentVariables</key><dict><key>HOLDFAST_TEST_ROOT</key><string>${dir}</string><key>HOLDFAST_TEST_SERVICE</key><string>${name}</string></dict><key>RunAtLoad</key>`;
const job = (from, to, label, change) => { fs.writeFileSync(to, change(fs.readFileSync(`${root}/Resources/${from}`, 'utf8')).replace('<key>RunAtLoad</key>', settings).replaceAll(label[0], label[1])); };
job('local.holdfast.daemon.plist', `${dir}/job.plist`, ['local.holdfast.daemon', name], t => t.replaceAll('/usr/local/libexec/holdfast/', `${dir}/`).replace('/usr/local/bin/holdfast', `${dir}/holdfast`).replace('/private/etc/hosts', `${dir}/hosts`).replace('/Library/Application Support/Holdfast', `${dir}/data`));
job('local.holdfast.app.plist', `${dir}/app.plist`, ['local.holdfast.app', `${name}.app`], t => t.replace('/usr/local/libexec/holdfast/Holdfast.app', `${dir}/Holdfast.app`));
const launchctl = (...words) => spawnSync('/bin/launchctl', words);
const b = await startBrave({dir});
try {
  launchctl('bootstrap', `gui/${uid}`, `${dir}/job.plist`); launchctl('bootstrap', `gui/${uid}`, `${dir}/app.plist`);
  for (let i = 0; i < 49; i++) await b.open(i % 5 ? `https://site${i}.example.net/` : `https://www.reddit.com/r/${i}`);
  await b.evaluate(await b.worker(), `chrome.windows.create({incognito: true, url: 'https://quiet.example.org/'}).then(() => 1)`); // A second helper.
  console.log(execFileSync(`${dir}/holdfast`, ['start', '--for', '3h'], {env: {HOLDFAST_TEST_ROOT: dir, HOLDFAST_TEST_SERVICE: name, HOME: dir}}).toString().trim());
  await until(async () => (await b.pages()).filter(b.isBlockPage).length === 10); await sleep(3000);
  console.log(`${(await b.allPages()).length} tabs, ${b.helpers().length} helpers, ${minutes} minutes`);
  // Not waited for in one go, so Brave's pipe is still read meanwhile.
  const {spawn} = await import('node:child_process'); const m = spawn('/bin/bash', [`${root}/scripts/measure.sh`, minutes, `${dir}/`], {stdio: 'inherit'}); await new Promise(done => m.on('exit', done));
  // Loading an allowed page of 2 MB and 50 parts, with and without the block, in turn.
  const page = 'https://heavy.example.net/heavy', part = Buffer.alloc(40_000, 97);
  b.server.removeAllListeners('request'); b.server.on('request', (q, r) => { if (q.url.startsWith('/part')) { r.setHeader('content-type', 'text/css'); return r.end(part); } r.setHeader('content-type', 'text/html'); r.end('<!doctype html><title>heavy</title>' + Array.from({length: 50}, (_, i) => `<link rel="stylesheet" href="/part${i}?${Math.random()}">`).join('')); });
  const target = await b.open(page), s = await b.attach(target); await sleep(500); const times = {on: [], off: []}, state = fs.readFileSync(`${dir}/data/current.json`);
  launchctl('bootout', `gui/${uid}/${name}`); // So the file can be taken away and put back here.
  for (let i = 0; i < 30; i++) for (const kind of ['on', 'off']) {
    if (kind === 'on') fs.writeFileSync(`${dir}/data/current.json`, state); else fs.rmSync(`${dir}/data/current.json`); await sleep(250);
    await b.send('Page.navigate', {url: `${page}?${kind}${i}`}, s); await until(() => b.evaluate(s, `location.search === '?${kind}${i}' && document.readyState === 'complete' && performance.getEntriesByType('navigation')[0].loadEventEnd > 0`).catch(() => false));
    times[kind].push(await b.evaluate(s, `performance.getEntriesByType('navigation')[0].loadEventEnd`));
  }
  const median = list => list.toSorted((x, y) => x - y)[Math.floor(list.length / 2)], on = median(times.on), off = median(times.off);
  console.log(`Loading an allowed page: ${on.toFixed(0)} ms in a block, ${off.toFixed(0)} ms without, ${((on / off - 1) * 100).toFixed(1)}% difference (limit 10%). ${on / off < 1.1 ? 'PASS' : 'FAIL'}`);
} finally { launchctl('bootout', `gui/${uid}/${name}`); launchctl('bootout', `gui/${uid}/${name}.app`); await b.quit(); }
