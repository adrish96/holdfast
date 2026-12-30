// R002 + new visits, triggered directly. node r002.mjs SCRATCH
import {brave, until, sleep, SITES, short} from './lib.mjs';
const b = await brave(process.argv[2]);
try {
  await b.cdp('Extensions.loadUnpacked', {path: b.ext, enableInIncognito: true});
  const s = await b.worker(), urls = ['https://x.com/', 'https://www.reddit.com/r/all', 'https://www.linkedin.com/'];
  const bad = p => /^https?:\/\/([^/]*\.)?(x|twitter|reddit|linkedin)\.com(\/|$)/.test(p.url);
  for (let round = 1; round <= 3; round++) {
    await b.setBlock(null); const old = new Set((await b.pages()).map(p => p.targetId));
    await Promise.all([...urls, 'https://example.com/?CANARY8842'].map(u => b.open(u)));
    await b.ev(s, `chrome.windows.create({incognito:true,url:${JSON.stringify([...urls, 'https://example.org/?CANARY8842'])}}).then(()=>1)`);
    await until(async () => (await b.pages()).filter(p => !old.has(p.targetId) && p.title && !p.title.startsWith('http')).length >= 8, 8000); await sleep(1500);
    const before = await b.pages(), hit = before.filter(bad).length, t0 = await b.setBlock({sites: SITES});
    const ok = await until(async () => !(await b.pages()).some(bad), 8000, 10), ms = Date.now() - t0, after = await b.pages();
    console.log(`round ${round}: ${hit} blocked-site tabs, all switched ${!!ok} in ${ms} ms, tabs ${before.length} -> ${after.length}, unrelated tabs intact ${after.filter(p => /example\.(com|org)/.test(p.url)).length}/${2 * round}`);
    if (round === 1) after.forEach(p => console.log('   ', short(p.url)));
  }
  for (const priv of [false, true]) { const l = await b.ev(await b.worker(priv), 'log'); console.log(priv ? 'private' : 'normal', 'worker errors:', JSON.stringify(l.filter(x => /error/.test(x.kind))), '| unrelated address received:', /CANARY|example\./.test(JSON.stringify(l))); }
  const t = await Promise.all(['https://www.reddit.com/r/all', 'https://uk.linkedin.com/', 'https://x.com/home', 'https://www.netflix.com/', 'https://notreddit.com/', 'https://www.google.com/search?q=reddit.com'].map(async u => [u, await b.open(u)])); await sleep(4000);
  const now = await b.pages(); for (const [u, id] of t) console.log('new visit', u, '->', short(now.find(p => p.targetId === id)?.url || 'GONE'));
  await b.setBlock(null); const id = await b.open('https://www.reddit.com/'); await sleep(2000); console.log('after end ->', short((await b.pages()).find(p => p.targetId === id).url));
} finally { await b.quit(); }
