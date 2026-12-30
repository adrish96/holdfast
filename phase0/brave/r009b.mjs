// R009 fallback: can open tabs, new visits and private windows reach a block page stored as a file? Direct trigger, no helper.
import fs from 'node:fs'; import {brave, until, sleep, SITES, short} from './lib.mjs';
const b = await brave(process.argv[2]), root = fs.realpathSync(b.dir), page = `file://${root}/block.html`;
const s2 = u => short(u.replace(root, '<dir>'));
try {
  fs.writeFileSync(root + '/block.html', '<!doctype html><title>Blocked file</title><h1>Blocked (file)</h1>');
  await b.cdp('Extensions.loadUnpacked', {path: b.ext, enableInIncognito: true}); const w = await b.worker();
  console.log('file access allowed:', await b.ev(w, 'chrome.extension.isAllowedFileSchemeAccess()'));
  await b.open('https://www.reddit.com/'); await b.ev(w, `chrome.windows.create({incognito:true,url:'https://www.linkedin.com/'}).then(()=>1)`); await sleep(3000);
  const pw = await b.worker(true); await b.setBlock({sites: SITES, page}); await sleep(1500);
  console.log('open tabs, normal then private:'); (await b.pages()).forEach(p => console.log('  ', s2(p.url), '|', p.title));
  const visit = async (label, url) => { const id = await b.open(url); await b.ev(pw, `chrome.windows.create({incognito:true,url:'${url}'}).then(()=>1)`).catch(e => console.log('private:', e.message)); const seen = new Set(); const old = new Set(['']); await until(async () => { for (const p of await b.pages()) if (p.targetId === id) seen.add(s2(p.url)); }, 3000, 20); console.log(label, 'normal:', [...seen].join(' -> ')); };
  const rules = redirect => b.ev(w, `chrome.declarativeNetRequest.updateDynamicRules({removeRuleIds:[1],addRules:[{id:1,action:{type:'redirect',redirect:${JSON.stringify(redirect)}},condition:{requestDomains:${JSON.stringify(SITES)},resourceTypes:['main_frame']}}]}).then(()=>'ok',e=>e.message)`);
  console.log('A. rule straight to file:', await rules({url: page})); await visit('  A', 'https://old.reddit.com/');
  console.log('   all:'); (await b.pages()).forEach(p => console.log('  ', s2(p.url), '|', p.title));
  console.log('B. rule to extension page, then hand over to file:', await rules({extensionPath: '/blocked.html'}));
  const hand = `chrome.tabs.onUpdated.addListener((id,c)=>{if((c.url||'').startsWith(PAGE))chrome.tabs.update(id,{url:${JSON.stringify(page)}}).catch(e=>note('hand-error',{msg:e.message}))});1`;
  await b.ev(w, hand); await b.ev(pw, hand); await visit('  B', 'https://www.linkedin.com/jobs/');
  console.log('   all:'); (await b.pages()).forEach(p => console.log('  ', s2(p.url), '|', p.title));
  for (const [n, x] of [['normal', w], ['private', pw]]) console.log(n, 'errors', JSON.stringify((await b.ev(x, 'log')).filter(l => /error/.test(l.kind)).map(l => l.msg)));
} finally { await b.quit(); }
