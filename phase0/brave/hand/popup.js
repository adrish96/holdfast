const $ = id => document.getElementById(id);
async function show() {
  const s = await chrome.storage.local.get(null), t = await chrome.tabs.query({url: PATS}), mine = t.filter(x => (s.leave || []).includes(x.id)).length;
  $('ready').textContent = `Test tabs ready in this kind of window: ${t.length - mine}. Your own tabs left alone: ${mine}.`;
  const line = (n, r) => r && s.lastT0 === r.test ? `${n}: ${r.matched} found, ${r.plain} switched, ${r.unloaded} switched after unloading, ${r.failed} failed, ${r.ms} ms\n  other tabs: ${r.hidden} hidden from the extension, ${r.unrelatedSeen} seen\n  file access: ${r.fileAccess ? 'on' : 'OFF'}${r.error ? '\n  error: ' + r.error : ''}` : `${n}: no result yet`;
  $('out').textContent = `version ${chrome.runtime.getManifest().version}, block ${s.block ? 'ON' : 'off'}\n${line('Normal', s.resN)}\n${line('Private', s.resP)}`;
}
$('go').onclick = async () => { const t0 = Date.now(); await chrome.alarms.create('end', {delayInMinutes: 2}); await chrome.storage.local.set({block: {t0}, lastT0: t0}); };
$('end').onclick = () => chrome.storage.local.remove('block');
show(); setInterval(show, 300);
