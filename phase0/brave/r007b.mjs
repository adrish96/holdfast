// R007 follow-up: ways past the warning that never close a tab. Uses only APIs that need no new permission.
import {brave, until, sleep, short} from './lib.mjs';
const b = await brave(process.argv[2]);
try {
  await b.cdp('Extensions.loadUnpacked', {path: b.ext, enableInIncognito: true}); const w = await b.worker();
  for (const u of ['https://www.reddit.com/', 'https://www.linkedin.com/', 'https://x.com/']) {
    const id = await b.open(u), s = await b.attach(id); await until(() => b.ev(s, 'document.readyState==="complete"').catch(() => 0), 8000); await sleep(1000);
    await b.ev(s, 'window.addEventListener("beforeunload",e=>{e.preventDefault();e.returnValue="x"});1');
    for (const type of ['mousePressed', 'mouseReleased']) await b.cdp('Input.dispatchMouseEvent', {type, x: 5, y: 300, button: 'left', clickCount: 1}, s);
    await b.cdp('Target.detachFromTarget', {sessionId: s});
  }
  const list = () => b.ev(w, `chrome.tabs.query({}).then(t=>t.map(x=>({id:x.id,i:x.index,active:x.active,discarded:x.discarded,url:x.url||'(hidden)'})))`);
  console.log('before'); (await list()).forEach(t => console.log('  ', JSON.stringify({...t, url: short(t.url)})));
  console.log(await b.ev(w, `(async()=>{const out=[];for(const t of await chrome.tabs.query({url:['*://*.reddit.com/*','*://*.linkedin.com/*','*://*.x.com/*']})){const h=new URL(t.url).hostname+(t.active?' (in front)':' (background)');try{const d=await chrome.tabs.discard(t.id);const id=(d||t).id;await chrome.tabs.update(id,{url:chrome.runtime.getURL('blocked.html')});out.push(h+': unloaded, id '+t.id+' -> '+id)}catch(e){out.push(h+': '+e.message)}}return out.join('\\n')})()`));
  await sleep(2000); console.log('after'); (await list()).forEach(t => console.log('  ', JSON.stringify({...t, url: short(t.url)})));
} finally { await b.quit(); }
