// R007: a page with an unsaved-changes warning. Simulated handler on the real sites, logged out.
import {brave, until, sleep, SITES, short} from './lib.mjs';
const b = await brave(process.argv[2]);
try {
  await b.cdp('Extensions.loadUnpacked', {path: b.ext, enableInIncognito: true}); const w = await b.worker();
  const mk = async (u, listen) => { const id = await b.open(u), s = await b.attach(id); await until(() => b.ev(s, 'document.readyState==="complete"').catch(() => 0), 8000); await sleep(1500);
    await b.ev(s, 'window.addEventListener("beforeunload",e=>{e.preventDefault();e.returnValue="x"});1');
    for (const type of ['mousePressed', 'mouseReleased']) await b.cdp('Input.dispatchMouseEvent', {type, x: 5, y: 300, button: 'left', clickCount: 1}, s);
    console.log(u, 'user activation', await b.ev(s, 'navigator.userActivation.hasBeenActive')); if (listen) await b.cdp('Page.enable', {}, s); else await b.cdp('Target.detachFromTarget', {sessionId: s}); return id; };
  const ids = [await mk('https://www.reddit.com/'), await mk('https://www.linkedin.com/'), await mk('https://x.com/', true)];
  const show = async l => { const p = await b.pages(); console.log(l, ids.map(i => short(p.find(x => x.targetId === i)?.url || 'GONE')).join(' | '), 'tabs', p.length); };
  await show('before'); await b.setBlock({sites: SITES}); await sleep(3000); await show('3 s after block');
  console.log('dialogs seen:', JSON.stringify(b.events.filter(e => e.method === 'Page.javascriptDialogOpening').map(e => e.params.type)));
  console.log('log', JSON.stringify((await b.ev(w, 'log')).filter(x => /update/.test(x.kind)).map(({kind, id, msg}) => ({kind, id, msg}))));
} finally { await b.quit(); }
