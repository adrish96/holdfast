importScripts('common.js');
const priv = chrome.extension.inIncognitoContext, KEY = priv ? 'resP' : 'resN';
const get = async k => (await chrome.storage.local.get(k))[k];
// The user's own tabs on these sites, open before the test was installed, are left alone.
chrome.runtime.onInstalled.addListener(async d => { if (d.reason === 'install' && !priv) await chrome.storage.local.set({leave: (await chrome.tabs.query({url: PATS})).map(t => t.id)}); });
chrome.tabs.onReplaced.addListener(async (now, old) => { const l = await get('leave') || []; if (!priv && l.includes(old)) await chrome.storage.local.set({leave: [...l, now]}); });
const sleep = ms => new Promise(r => setTimeout(r, ms));
async function onSite(id) { return (await chrome.tabs.query({url: PATS})).some(t => t.id === id); }
async function start(b) {
  const leave = priv ? [] : await get('leave') || [], res = {test: b.t0, matched: 0, plain: 0, unloaded: 0, failed: 0, ms: 0, unrelatedSeen: 0, hidden: 0, fileAccess: await chrome.extension.isAllowedFileSchemeAccess()};
  if (!priv) await chrome.declarativeNetRequest.updateSessionRules({removeRuleIds: [1], addRules: [{id: 1, action: {type: 'redirect', redirect: {url: PAGE}}, condition: {requestDomains: SITES, resourceTypes: ['main_frame'], ...(leave.length ? {excludedTabIds: leave} : {})}}]});
  for (const t of await chrome.tabs.query({})) { if (!t.url) res.hidden++; else if (!onList(t.url) && !t.url.startsWith('file:') && !t.url.startsWith('chrome-extension:')) res.unrelatedSeen++; }
  const tabs = (await chrome.tabs.query({url: PATS})).filter(t => !leave.includes(t.id)); res.matched = tabs.length;
  await Promise.all(tabs.map(async t => { try {
    chrome.tabs.update(t.id, {url: PAGE}).catch(() => {});
    for (let i = 0; i < 10 && await onSite(t.id); i++) await sleep(50);
    if (await onSite(t.id)) { const d = await chrome.tabs.discard(t.id), id = (d || t).id; await chrome.tabs.update(id, {url: PAGE}); for (let i = 0; i < 20 && await onSite(id); i++) await sleep(50); await onSite(id) ? res.failed++ : res.unloaded++; } else res.plain++;
    res.ms = Math.max(res.ms, Date.now() - b.t0);
  } catch (e) { res.failed++; res.error = e.message; } }));
  await chrome.storage.local.set({[KEY]: res});
}
const stop = async () => { if (!priv) await chrome.declarativeNetRequest.updateSessionRules({removeRuleIds: [1]}); };
chrome.storage.onChanged.addListener((c, area) => { if (area === 'local' && c.block) c.block.newValue ? start(c.block.newValue) : stop(); });
chrome.alarms.onAlarm.addListener(() => chrome.storage.local.remove('block'));
