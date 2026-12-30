// Tries the hand-test extension in a throwaway profile before the user runs it.
import {brave, until, sleep} from './lib.mjs';
const b = await brave(process.argv[2]), dir = new URL('hand', import.meta.url).pathname;
const show = async l => { const p = await b.pages(); console.log(l, p.length, 'tabs:', p.map(x => x.url.startsWith('file:') ? 'BLOCKPAGE' : x.url.slice(0, 32)).join(' | ')); };
try {
  await b.open('https://www.reddit.com/'); await sleep(2500);                      // the user's own tab, open before install
  const {id} = await b.cdp('Extensions.loadUnpacked', {path: dir, enableInIncognito: true}); await sleep(1000);
  for (const u of ['https://x.com/', 'https://www.linkedin.com/', 'https://old.reddit.com/', 'https://example.com/']) await b.open(u);
  const pop = await b.attach(await b.open(`chrome-extension://${id}/popup.html`)); await until(() => b.ev(pop, 'typeof PATS!=="undefined"&&!!document.getElementById("ready").textContent').catch(() => 0));
  await b.ev(pop, `chrome.windows.create({incognito:true,url:['https://x.com/','https://www.linkedin.com/','https://example.org/']}).then(()=>1)`); await sleep(4000);
  const li = (await b.pages()).find(p => p.url.startsWith('https://www.linkedin')), s = await b.attach(li); await b.cdp('Target.activateTarget', {targetId: li.targetId}); await sleep(300);
  await b.ev(s, 'window.addEventListener("beforeunload",e=>{e.preventDefault();e.returnValue="x"});1');
  for (const type of ['mousePressed', 'mouseReleased']) await b.cdp('Input.dispatchMouseEvent', {type, x: 5, y: 300, button: 'left', clickCount: 1}, s); await b.cdp('Target.detachFromTarget', {sessionId: s});
  console.log(await b.ev(pop, 'document.getElementById("ready").textContent')); await show('before');
  await b.ev(pop, 'document.getElementById("go").click();1'); await sleep(3000); await show('after'); console.log(await b.ev(pop, 'document.getElementById("out").textContent'));
  await b.open('https://www.reddit.com/r/all'); await sleep(1500); await show('new visit');
  await b.ev(pop, 'document.getElementById("end").click();1'); await sleep(500); await b.open('https://www.reddit.com/r/all'); await sleep(2000); await show('ended');
} finally { await b.quit(); }
