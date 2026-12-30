// Holdfast's worker. It learns the current block from the helper, sends blocked sites to the block page, and never closes a tab.
// Brave runs one copy for normal windows and one for private windows. Each moves its own tabs. The normal copy also keeps the
// redirect rules, which both share, and tells the helper how things are.
import {domainsOf, Ending, isStopPage, originOf, pageAddress, patterns, readBlock, rulesFor, siteOf} from './core.js';

const HELPER = 'local.holdfast.bridge';
const DEFAULTS = domainsOf(chrome.runtime.getManifest().host_permissions);
const isPrivate = chrome.extension.inIncognitoContext;
const sleep = ms => new Promise(done => setTimeout(done, ms));

let block = null; // {sites, end}, or null
let heard = false; // the helper has answered since this worker started
let canUseFiles = true;
let port = null, failures = 0;
let endedItself = null; // a block this copy ended without the helper
const ending = new Ending();
let countFrom = 0; // tabs that are switched because a block starts are not visits
const moving = new Set(); // tabs being switched right now
const moved = new Map(); // tabs on the block page: tab -> {site, updated}

// What was going on when this worker last ran. It counts only until the helper answers.
const remembered = (async () => {
  canUseFiles = await chrome.extension.isAllowedFileSchemeAccess();
  const {sites, end} = await chrome.storage.local.get(['sites', 'end']);
  if (heard) return;
  block = end * 1000 > Date.now() ? readBlock({sites, end}) : null;
  if (!block) await keepRules(null);
})();

// MARK: The helper

function openHelper() {
  if (port) return;
  port = chrome.runtime.connectNative(HELPER);
  port.onMessage.addListener(message => { failures = 0; hear(readBlock(message)); });
  port.onDisconnect.addListener(() => {
    void chrome.runtime.lastError; // The helper was stopped or is not installed. The popup says so.
    port = null;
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

async function tellHelper() {
  if (isPrivate || !port) return;
  const {origins} = await chrome.permissions.getAll();
  const message = {type: 'status', on: await chrome.extension.isAllowedFileSchemeAccess(), sites: domainsOf(origins ?? []), private: await chrome.extension.isAllowedIncognitoAccess()};
  try { port?.postMessage(message); } catch { /* It just went away. The next connection says it again. */ }
}

// MARK: Starting, changing and ending a block

async function apply(next) {
  await remembered;
  const before = block;
  block = next;
  if (!same(before, next) || !next) await keepRules(next);
  if (next && !isPrivate && !same(before?.sites, next.sites)) await dropOldAccess(next.sites);
  if (next) {
    if (!same(before?.sites, next.sites)) countFrom = performance.now() + 1500;
    await switchOpenTabs();
    // Again for tabs that were still loading.
    setTimeout(switchOpenTabs, 300);
    setTimeout(switchOpenTabs, 1000);
  }
  if (before?.end !== next?.end) await updateBlockPages();
  tellHelper();
}

async function keepRules(next) {
  if (isPrivate) return;
  const removeRuleIds = (await chrome.declarativeNetRequest.getDynamicRules()).map(rule => rule.id);
  const addRules = next ? rulesFor(next.sites, canUseFiles) : [];
  if (removeRuleIds.length || addRules.length) await chrome.declarativeNetRequest.updateDynamicRules({removeRuleIds, addRules});
  if (next) await chrome.storage.local.set({sites: next.sites, end: next.end});
  else await chrome.storage.local.clear();
}

// Access to a site that is no longer on the list is given back.
async function dropOldAccess(sites) {
  const keep = new Set([...DEFAULTS, ...sites.flatMap(s => s.domains)]);
  const {origins} = await chrome.permissions.getAll();
  const old = domainsOf(origins ?? []).filter(domain => !keep.has(domain));
  if (old.length) await chrome.permissions.remove({origins: old.map(originOf)}).catch(() => {});
}

// If the helper is gone, the block still ends on time.
function endOnTime() {
  if (!block || !ending.isOver(block.end, Date.now() / 1000, performance.now())) return;
  endedItself = block;
  work = work.then(() => apply(null)).catch(() => {});
}

// MARK: Tabs. Only ever changes what a tab shows.

async function switchOpenTabs() {
  if (!block) return;
  const tabs = await chrome.tabs.query({url: patterns(block.sites)}).catch(() => []);
  await Promise.all(tabs.map(tab => { const site = siteOf(tab.url ?? '', block?.sites ?? []); return site && switchTab(tab.id, site); }));
}

// Where a tab is: 'site' while it still shows a blocked site or the stop page, 'gone' if the user closed it, otherwise 'away'.
async function placeOf(id) {
  const tab = await chrome.tabs.get(id).catch(() => null);
  if (!tab) return 'gone';
  if (isStopPage(tab.url) || (tab.url && siteOf(tab.url, block?.sites ?? []))) return 'site';
  return tab.status === 'complete' ? 'away' : 'loading';
}

// Unloads the tab first. A page with unsent text can then not hold it, and Back cannot bring the page out of Brave's page cache.
async function switchTab(id, site, unload = true) {
  if (moving.has(id)) return;
  const ids = [id];
  moving.add(id);
  try {
    for (let tries = 0; tries < 3 && block; tries++) {
      if (unload) {
        const tab = await chrome.tabs.discard(id).catch(() => null);
        if (tab && tab.id !== id) { id = tab.id; ids.push(id); moving.add(id); }
      }
      if (canUseFiles) await chrome.tabs.update(id, {url: pageAddress(site, block.end)}).catch(() => {});
      else if (unload) await chrome.tabs.reload(id).catch(() => {}); // The rule then shows Brave's own "blocked" page.
      let place = 'site';
      for (let i = 0; i < 12 && place !== 'away' && place !== 'gone'; i++) { await sleep(50); place = await placeOf(id); }
      if (place === 'gone') return;
      if (place !== 'site') { if (canUseFiles) moved.set(id, {site, updated: 0}); return; }
      if (!canUseFiles) return;
    }
  } finally {
    // Late news about the switch itself must not count as the user going elsewhere.
    setTimeout(() => ids.forEach(one => moving.delete(one)), 150);
  }
}

// Shows the new end time, or "The block has ended", in tabs on the block page.
async function updateBlockPages() {
  for (const [id, page] of moved) {
    page.updated = performance.now();
    await chrome.tabs.update(id, {url: pageAddress(page.site, block?.end ?? 0)}).catch(() => moved.delete(id));
  }
  if (!block) moved.clear();
}

async function tabChanged(id, change, tab) {
  if (moving.has(id)) return;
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
    else if (/^[a-z0-9.-]{3,253}$/.test(domain ?? '') && !moving.has(id)) { await keepRules(block); await chrome.tabs.update(id, {url: `https://${domain}/`}).catch(() => {}); }
    return;
  }
  const site = block && siteOf(address, block.sites);
  if (site && !moving.has(id)) {
    if (performance.now() > countFrom) countVisit(site);
    return switchTab(id, site);
  }
  // The user went elsewhere in a tab that showed the block page. Forget it, or a new end time would pull them back.
  // News that comes right after our own change of the address is about that change. If in doubt, forget: then the tab only
  // keeps showing an old time.
  const page = moved.get(id);
  if (page && change.status === 'loading' && performance.now() - page.updated > 250) moved.delete(id);
}

chrome.tabs.onUpdated.addListener((id, change, tab) => { tabChanged(id, change, tab).catch(() => {}); });
chrome.tabs.onReplaced.addListener((now, old) => { if (moved.has(old)) { moved.set(now, moved.get(old)); moved.delete(old); } if (moving.has(old)) moving.add(now); });
chrome.tabs.onRemoved.addListener(id => { moved.delete(id); moving.delete(id); });

// MARK: Approvals, the popup and staying awake

chrome.permissions.onAdded.addListener(() => { work = work.then(async () => { await keepRules(block); await switchOpenTabs(); await tellHelper(); }).catch(() => {}); });
chrome.permissions.onRemoved.addListener(() => { tellHelper(); });

chrome.runtime.onMessage.addListener((message, from, reply) => {
  if (from.id !== chrome.runtime.id || message !== 'state') return false;
  (async () => {
    await remembered;
    const {origins} = await chrome.permissions.getAll(), allowed = new Set(domainsOf(origins ?? []));
    reply({
      block, canUseFiles, hasHelper: heard && !!port, inPrivate: await chrome.extension.isAllowedIncognitoAccess(),
      waiting: (block?.sites ?? []).filter(s => !s.domains.every(d => allowed.has(d))),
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
