// R007: unload first, or only after a plain switch has raised the warning? Normal and private. node r007c.mjs SCRATCH first|after
import {brave, until, sleep, short} from './lib.mjs';
const mode = process.argv[3], b = await brave(process.argv[2]);
try {
  await b.cdp('Extensions.loadUnpacked', {path: b.ext, enableInIncognito: true}); const w = await b.worker();
  const urls = ['https://www.reddit.com/', 'https://www.linkedin.com/', 'https://x.com/'];
  for (const u of urls) await b.open(u);
  await b.ev(w, `chrome.windows.create({incognito:true,url:${JSON.stringify(urls)}}).then(()=>1)`); await sleep(5000);
  for (const p of (await b.pages()).filter(p => /reddit|linkedin|\/x\.com/.test(p.url))) { const s = await b.attach(p);
    await b.ev(s, 'window.addEventListener("beforeunload",e=>{e.preventDefault();e.returnValue="x"});1');
    for (const type of ['mousePressed', 'mouseReleased']) await b.cdp('Input.dispatchMouseEvent', {type, x: 5, y: 300, button: 'left', clickCount: 1}, s);
    await b.cdp('Target.detachFromTarget', {sessionId: s}); }
  for (const priv of [false, true]) { const s = await b.worker(priv);
    const list = () => b.ev(s, `chrome.tabs.query({}).then(t=>t.filter(x=>x.incognito===${priv}).map(x=>x.index+(x.active?'*':'')+' '+(x.url||'(hidden)')))`);
    console.log(mode, priv ? 'private' : 'normal', 'before', (await list()).map(short).join(' | '));
    const r = await Promise.race([b.ev(s, `(async()=>{const P=chrome.runtime.getURL('blocked.html'),q={url:['*://*.reddit.com/*','*://*.linkedin.com/*','*://*.x.com/*']},out=[];
      if('${mode}'==='after'){for(const t of await chrome.tabs.query(q))chrome.tabs.update(t.id,{url:P}).catch(()=>{});await new Promise(r=>setTimeout(r,1500));out.push('still on site after plain switch: '+(await chrome.tabs.query(q)).length)}
      const t0=Date.now();for(const t of await chrome.tabs.query(q)){try{const d=await chrome.tabs.discard(t.id);await chrome.tabs.update((d||t).id,{url:P});out.push('ok')}catch(e){out.push(e.message)}}out.push((Date.now()-t0)+' ms');return out.join(', ')})()`), sleep(12000).then(() => 'TIMED OUT')]);
    console.log('  ', r); await sleep(1000); console.log('   after', (await list()).map(short).join(' | ')); }
} finally { await b.quit(); }
