// Throwaway. globalThis.log holds every address the browser gives this extension.
globalThis.log = []; globalThis.block = null;
const note = (kind, data) => log.push({t: Date.now(), kind, ...data});
const PAGE = chrome.runtime.getURL('blocked.html');
const pats = s => s.map(d => `*://*.${d}/*`);
const onList = u => { try { const h = new URL(u).hostname; return block && block.sites.some(d => h === d || h.endsWith('.' + d)); } catch { return false; } };
async function apply(b) {
  block = b;
  const old = (await chrome.declarativeNetRequest.getDynamicRules()).map(r => r.id);
  await chrome.declarativeNetRequest.updateDynamicRules({removeRuleIds: old, addRules: b ? [{id: 1, action: {type: 'redirect', redirect: {extensionPath: '/blocked.html'}}, condition: {requestDomains: b.sites, resourceTypes: ['main_frame']}}] : []}).catch(e => note('dnr-error', {msg: e.message}));
  if (!b) return;
  for (const t of await chrome.tabs.query({url: pats(b.sites)})) {
    note('match', {id: t.id, url: t.url, incognito: t.incognito});
    chrome.tabs.update(t.id, {url: b.page || PAGE}).then(() => note('updated', {id: t.id}), e => note('update-error', {id: t.id, msg: e.message}));
  }
}
chrome.tabs.onUpdated.addListener((id, c, t) => { if (c.url || t.url) note('onUpdated', {id, url: c.url || t.url}); if (onList(c.url || t.url)) chrome.tabs.update(id, {url: block.page || PAGE}); });
function connect() {
  const p = chrome.runtime.connectNative('local.holdfast.phase0');
  p.onMessage.addListener(m => { note('file', {m}); apply(m.sites && m.sites.length ? m : null); });
  p.onDisconnect.addListener(() => { note('disconnect', {msg: chrome.runtime.lastError?.message}); setTimeout(connect, 1000); });
}
note('start', {incognito: chrome.extension.inIncognitoContext}); // connect() is not called: the helper test (R005) has not run
