// Holdfast's worker. It learns the current block and the saved list from the helper, sends blocked sites to the block page, and never closes a tab.
// Brave runs one copy for normal windows and one for private windows. Each moves its own tabs. The normal copy also keeps the
// rules that block, which both share, and tells the helper how things are.
// The page a tab showed stays in that tab's own history, right before the block page. Holdfast keeps no address of a page itself.
// Give this file a new name with each new version. Otherwise Brave keeps running the old one, even after a restart.
import {domainsOf, Ending, isStopPage, isUnder, pageAddress, patterns, readBlock, readList, rulesFor, siteOf, unwanted} from './core.js';

const HELPER = 'local.holdfast.bridge';
const DEFAULTS = domainsOf(chrome.runtime.getManifest().host_permissions);
const isPrivate = chrome.extension.inIncognitoContext;
const sleep = ms => new Promise(done => setTimeout(done, ms));

let block = null; // {sites, end}, or null
let list; // the saved list, only in memory. null: the helper cannot read it. undefined: the helper is not answering
let heard = false; // the helper has answered since this worker started
let canUseFiles = true;
let port = null, failures = 0;
let endedItself = null; // a block this copy ended without the helper
const ending = new Ending();
let countFrom = 0; // tabs that are switched because a block starts are not visits
const moving = new Set(); // tabs being switched right now
const cameBack = new Set(); // of these, the ones that reached a site again, because the user pressed Back in that moment
const loads = new Map(); // of these, how often the tab began to load a page whose address the extension may not see
const moved = new Map(); // tabs on the block page: tab -> {site, back, end, updated}

// What was going on when this worker last ran. It counts only until the helper answers.
const remembered = (async () => {
  canUseFiles = await chrome.extension.isAllowedFileSchemeAccess();
  const {sites, end} = await chrome.storage.local.get(['sites', 'end']);
  if (heard) return;
  const saved = readBlock({sites, end});
  block = saved && end * 1000 > Date.now() ? saved : null;
  if (block) await keepRules(block); // Also replaces the rules of an older version.
  else await dropRules(saved);
})().catch(() => { block = null; }); // The helper's first message then sets everything again.

// Visits that were blocked just before the rules went away. They would stay on Brave's own "blocked" page. On a busy Mac, news of
// one came 0.1 seconds late, so everything within a second is loaded again, once.
let last = null, gone = 0;
const again = new Set(); // tabs that were loaded again since then
async function dropRules(old) {
  if (old) { last = old; gone = Infinity; again.clear(); }
  try { await keepRules(null); } finally { if (old) gone = performance.now() + 1000; }
}
async function loadAgain(id) {
  if (again.has(id)) return;
  again.add(id);
  do await sleep(300); while (gone === Infinity);
  // A new block may have started by now. It takes care of the tab itself.
  const tab = await chrome.tabs.get(id).catch(() => null);
  if (!block && !moving.has(id) && siteOf(tab?.url ?? '', last.sites)) await chrome.tabs.reload(id).catch(() => {});
}

// MARK: The helper

function openHelper() {
  if (port) return;
  port = chrome.runtime.connectNative(HELPER);
  port.onMessage.addListener(message => { failures = 0; list = readList(message); hear(readBlock(message)); });
  port.onDisconnect.addListener(() => {
    void chrome.runtime.lastError; // The helper was stopped or is not installed. The popup says so.
    port = null; list = undefined;
    setTimeout(openHelper, ++failures < 5 ? 1000 : 5000);
  });
  tellHelper();
}

const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
let work = Promise.resolve(); // one change at a time

function hear(next) {
  heard = true;
  if (next && same(next, endedItself)) return;
  endedItself = null;
  work = work.then(() => apply(next)).catch(() => {});
}

// One blocked visit. Only the site's name, never the address.
function countVisit(site) { try { port?.postMessage({visit: site.domains[0]}); } catch { /* Not counted. */ } }

// The domains that Brave allows. Brave does not list a part of an allowed site by itself, such as news.linkedin.com, so it is added
// here if it is wanted.
async function allowedDomains() {
  const {origins} = await chrome.permissions.getAll(), allowed = domainsOf(origins ?? []);
  return [...new Set([...allowed, ...wanted().flatMap(s => s.domains).filter(d => allowed.some(a => isUnder(d, a)))])];
}

async function tellHelper() {
  if (isPrivate || !port) return;
  const message = {type: 'status', on: await chrome.extension.isAllowedFileSchemeAccess(), sites: await allowedDomains(), private: await chrome.extension.isAllowedIncognitoAccess()};
  try { port?.postMessage(message); } catch { /* It just went away. The next connection says it again. */ }
}

// MARK: Starting, changing and ending a block

async function apply(next) {
  await remembered;
  const before = block;
  block = next;
  if (!next) await dropRules(before); else await keepRules(next);
  await giveBackAccess();
  if (next) {
    if (!same(before?.sites, next.sites)) countFrom = performance.now() + 1500;
    await switchOpenTabs();
    // Again for tabs that were still loading.
    setTimeout(switchOpenTabs, 300);
    setTimeout(switchOpenTabs, 1000);
  }
  await updateBlockPages();
  tellHelper();
}

async function keepRules(next) {
  if (isPrivate) return;
  const old = await chrome.declarativeNetRequest.getDynamicRules(), addRules = next ? rulesFor(next.sites) : [];
  const gist = rules => rules.map(({id, action, condition}) => [id, action.type, condition.requestDomains, condition.resourceTypes]);
  if (!same(gist(old), gist(addRules))) await chrome.declarativeNetRequest.updateDynamicRules({removeRuleIds: old.map(rule => rule.id), addRules});
  if (next) await chrome.storage.local.set({sites: next.sites, end: next.end});
  else await chrome.storage.local.clear();
}

// The sites that need access: in the block or on the list, each once.
const wanted = () => [...new Map([...block?.sites ?? [], ...list ?? []].map(s => [s.domains[0], s])).values()];

// Access to any other site is given back. While the list is not known, nothing is.
async function giveBackAccess() {
  if (isPrivate || !list) return;
  const {origins} = await chrome.permissions.getAll();
  if (!list) return; // The helper went away in the meantime.
  const old = unwanted(origins ?? [], DEFAULTS, wanted().flatMap(s => s.domains));
  if (old.length) await chrome.permissions.remove({origins: old}).catch(() => {});
}

// If the helper is gone, the block still ends on time.
function endOnTime() {
  if (!block || !ending.isOver(block.end, Date.now() / 1000, performance.now())) return;
  const over = endedItself = block;
  work = work.then(() => same(block, over) ? apply(null) : null).catch(() => {}); // Not if a newer block came first.
}

// MARK: Tabs. Only ever changes what a tab shows.

async function switchOpenTabs() {
  if (!block) return;
  const tabs = await chrome.tabs.query({url: patterns(block.sites)}).catch(() => []);
  await Promise.all(tabs.map(tab => {
    const site = siteOf(tab.url ?? '', block?.sites ?? []);
    if (!site || moving.has(tab.id)) return;
    if (canUseFiles && performance.now() > countFrom) countVisit(site); // It came while this worker was starting.
    return switchTab(tab.id, site);
  }));
}

// Where a tab is: 'site' while it still shows a blocked site or the stop page, 'gone' if the user closed it, otherwise 'away'.
async function placeOf(id) {
  const tab = await chrome.tabs.get(id).catch(() => null);
  if (!tab) return 'gone';
  if (isStopPage(tab.url) || (tab.url && siteOf(tab.url, block?.sites ?? []))) return 'site';
  return tab.status === 'complete' ? 'away' : 'loading';
}

// Moves a tab from a blocked page (back: true) or from the stop page of an older version (back: false) to the block page.
// Unloads the tab first. A page with unsent text can then not hold it, and Back cannot bring the page out of Brave's page cache.
async function switchTab(id, site, back = true) {
  if (moving.has(id)) return;
  const ids = [id];
  moving.add(id);
  try {
    for (let tries = 0; tries < 3 && block; tries++) {
      if (back) {
        const tab = await chrome.tabs.discard(id).catch(() => null);
        if (tab && tab.id !== id) { id = tab.id; ids.push(id); moving.add(id); }
        const now = await chrome.tabs.get(id).catch(() => null);
        if (!block) break;
        if (!siteOf(now?.url ?? '', block.sites)) return;
      }
      const end = block.end;
      cameBack.delete(id); loads.delete(id);
      if (canUseFiles) await chrome.tabs.update(id, {url: pageAddress(site, end, back)}).catch(() => {});
      else if (back) await chrome.tabs.reload(id).catch(() => {}); // The rule then shows Brave's own "blocked" page.
      let place = 'site';
      for (let i = 0; i < 12 && place !== 'away' && place !== 'gone' && !cameBack.has(id); i++) { await sleep(50); place = await placeOf(id); }
      if (place === 'gone') return;
      if (place !== 'site') { if (canUseFiles) { moved.set(id, {site, back, end, updated: -Infinity}); if (endOf(site) !== end) await updateBlockPages(); } return; }
      if (!canUseFiles) return;
    }
    // The block ended in the middle of this. Brave's own "blocked" page would stay, so load the page again once the rules are gone.
    if (!block && back) { await sleep(300); await chrome.tabs.reload(id).catch(() => {}); }
  } finally {
    // Late news about the switch itself must not count as the user going elsewhere.
    setTimeout(async () => {
      const isBack = cameBack.has(id), hasLeft = loads.get(id) > 1;
      ids.forEach(one => { moving.delete(one); cameBack.delete(one); loads.delete(one); });
      // The block page is one load. After a second one the user is on another page, for example by pressing Back twice.
      if (hasLeft) moved.delete(id);
      // But the user may have pressed Back in that moment. Nothing else would say so again.
      const tab = isBack && await chrome.tabs.get(id).catch(() => null);
      if (tab?.url) { moved.delete(id); tabChanged(id, {}, tab).catch(() => {}); }
    }, 150);
  }
}

// When a site opens again. 0: now, because the block is over or the user took back adding this site.
const endOf = site => block?.sites.some(s => s.domains[0] === site.domains[0]) ? block.end : 0;

// Shows the new end time, or "The block has ended", in tabs on the block page.
async function updateBlockPages() {
  for (const [id, page] of moved) {
    const end = endOf(page.site);
    if (page.end === end) continue;
    page.end = end; page.updated = performance.now();
    await chrome.tabs.update(id, {url: pageAddress(page.site, end, page.back)}).catch(() => moved.delete(id));
  }
  for (const [id, page] of moved) if (!page.end) moved.delete(id);
}

// News that comes right after our own change of a block page's address is about that change.
const isOurs = id => performance.now() - (moved.get(id)?.updated ?? -Infinity) < 250;

async function tabChanged(id, change, tab) {
  if (moving.has(id)) {
    if (change.url && canUseFiles) cameBack.add(id);
    if (!change.url && change.status === 'loading' && change.discarded === undefined && !isOurs(id)) loads.set(id, (loads.get(id) ?? 0) + 1);
    return;
  }
  const arrivedAt = performance.now();
  await remembered;
  // A worker that was just woken gives the helper a moment to answer.
  for (let i = 0; i < 10 && !heard; i++) await sleep(50);
  const address = tab.url ?? change.url ?? '';
  if (isStopPage(address)) {
    const domain = new URLSearchParams(new URL(address).hash.slice(1)).get('site');
    const site = block?.sites.find(s => s.domains[0] === domain);
    if (moving.has(id)) return;
    if (site) { countVisit(site); await switchTab(id, site, false); }
    // An old rule sent the tab here after the block had ended.
    else if (/^[a-z0-9.-]{3,253}$/.test(domain ?? '') && !moving.has(id)) { await (work = work.then(() => keepRules(block)).catch(() => {})); await chrome.tabs.update(id, {url: `https://${domain}/`}).catch(() => {}); }
    return;
  }
  if (!block && last && arrivedAt < gone && siteOf(address, last.sites)) return loadAgain(id);
  const site = block && siteOf(address, block.sites);
  if (site && !moving.has(id)) {
    if (performance.now() > countFrom) countVisit(site);
    return switchTab(id, site);
  }
  // The user went elsewhere in a tab that showed the block page. Forget it, or a new end time would pull them back.
  // If in doubt, forget: then the tab only keeps showing an old time.
  const page = moved.get(id);
  if (page && change.status === 'loading' && !isOurs(id)) moved.delete(id);
}

chrome.tabs.onUpdated.addListener((id, change, tab) => { tabChanged(id, change, tab).catch(() => {}); });
chrome.tabs.onReplaced.addListener((now, old) => { if (moved.has(old)) { moved.set(now, moved.get(old)); moved.delete(old); } if (moving.has(old)) moving.add(now); });
chrome.tabs.onRemoved.addListener(id => [moved, moving, cameBack, loads, again].forEach(tabs => tabs.delete(id)));

// MARK: Approvals, the popup and staying awake

chrome.permissions.onAdded.addListener(() => { work = work.then(async () => { await remembered; await giveBackAccess(); countFrom = performance.now() + 1500; if (block) await keepRules(block); await switchOpenTabs(); await tellHelper(); }).catch(() => {}); });
chrome.permissions.onRemoved.addListener(() => { tellHelper(); });

chrome.runtime.onMessage.addListener((message, from, reply) => {
  if (from.id !== chrome.runtime.id || message !== 'state') return false;
  (async () => {
    await remembered;
    const allowed = new Set(await allowedDomains());
    reply({
      block, canUseFiles, hasHelper: list !== undefined, hasList: !!list, inPrivate: await chrome.extension.isAllowedIncognitoAccess(),
      waiting: wanted().filter(s => !s.domains.every(d => allowed.has(d))),
    });
  })();
  return true;
});

// Turning the extension off and on wakes nothing by itself. This does, and it also checks the end of the block.
chrome.alarms.get('wake').then(alarm => { if (!alarm) chrome.alarms.create('wake', {periodInMinutes: 3 / 60}); });
chrome.alarms.onAlarm.addListener(() => { openHelper(); endOnTime(); tellHelper(); });
chrome.runtime.onStartup.addListener(openHelper);
chrome.runtime.onInstalled.addListener(openHelper);
setInterval(endOnTime, 500);
openHelper();
