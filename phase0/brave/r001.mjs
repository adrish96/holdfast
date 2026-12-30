// R001: hosts file vs Brave's secure DNS. node r001.mjs SCRATCH off|automatic|secure|dead
import fs from 'node:fs'; import {brave, sleep, here} from './lib.mjs';
const mode = process.argv[3], dns = {off: {mode: 'off', templates: ''}, automatic: {mode: 'automatic', templates: ''}, secure: {mode: 'secure', templates: 'https://cloudflare-dns.com/dns-query'}, dead: {mode: 'secure', templates: 'https://127.0.0.1:9/dns-query'}}[mode];
const blocked = fs.readFileSync(here + '/../hosts/entries.txt', 'utf8').split('\n').filter(l => l.startsWith('0.0.0.0')).map(l => `https://${l.split(' ')[1]}/`).concat(['https://www.reddit.com/r/all', 'https://www.linkedin.com/feed/', 'https://www.linkedin.com/messaging/', 'https://www.linkedin.com/jobs/']);
const others = ['https://www.netflix.com/', 'https://github.com/', 'https://www.wikipedia.org/', 'https://www.apple.com/', 'https://t.co/', 'https://uk.linkedin.com/'];
const b = await brave(process.argv[2], {dns_over_https: dns});
try {
  await sleep(1000);
  const go = async u => { const s = await b.attach(await b.open('about:blank')); const r = await Promise.race([b.cdp('Page.navigate', {url: u}, s), sleep(15000).then(() => ({errorText: 'timeout'}))]); return [u, r.errorText || 'LOADED']; };
  const run = async l => { const out = []; for (let i = 0; i < l.length; i += 6) out.push(...await Promise.all(l.slice(i, i + 6).map(go))); return out; };
  const r = await run(blocked), n = {}; r.forEach(([, e]) => n[e] = (n[e] || 0) + 1);
  console.log(`${mode} | ${r.length} blocked addresses:`, JSON.stringify(n), 'loaded:', r.filter(x => x[1] === 'LOADED').map(x => x[0]).join(' ') || 'none');
  console.log(`${mode} | others:`, (await run(others)).map(([u, e]) => `${new URL(u).hostname} ${e}`).join(', '));
  console.log(`${mode} | setting kept:`, JSON.stringify(JSON.parse(fs.readFileSync(b.dir + '/profile/Local State', 'utf8')).dns_over_https));
} finally { await b.quit(); }
