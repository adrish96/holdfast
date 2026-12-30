// Holdfast's rules for the browser. Nothing here touches the browser, so tests can run it alone.

// The block page is an installed file, not a page of this extension: Brave closes an extension's own pages when it is turned off.
export const PAGE = 'file:///Library/Application%20Support/Holdfast/page/blocked.html';

export const isUnder = (name, root) => name === root || name.endsWith('.' + root);

const areSites = sites => Array.isArray(sites) && sites.length <= 200 && sites.every(s => typeof s?.name === 'string' && /^[A-Za-z0-9.-]{1,253}$/.test(s.name)
  && Array.isArray(s.domains) && s.domains.length && s.domains.every(d => typeof d === 'string' && /^[a-z0-9.-]{3,253}$/.test(d)));
const plain = sites => sites.map(({name, domains}) => ({name, domains}));

// A block from the helper: {sites: [{name, domains}], end}. Anything odd means no block.
export function readBlock(message) {
  const {sites, end} = message ?? {};
  return areSites(sites) && sites.length && Number.isFinite(end) ? {sites: plain(sites), end} : null;
}
// The saved list from the same message, or null when it is not known. An empty list is a real list.
export const readList = message => areSites(message?.list) ? plain(message.list) : null;

// The site an address belongs to, by whole labels of its real hostname.
export function siteOf(address, sites) {
  let url;
  try { url = new URL(address); } catch { return null; }
  if (url.protocol !== 'https:' && url.protocol !== 'http:') return null;
  const host = url.hostname.replace(/\.$/, '');
  return sites.find(s => s.domains.some(d => isUnder(host, d))) ?? null;
}

export const patterns = sites => sites.flatMap(s => s.domains.map(d => `*://*.${d}/*`));
export const originOf = domain => `*://*.${domain}/*`;
// Turns Brave's list of granted sites back into domains.
export const domainsOf = origins => origins.map(o => /^(?:\*|https?):\/\/(?:\*\.)?([a-z0-9.-]+)\/\*$/.exec(o)?.[1]).filter(Boolean);

// The access to give back: to single sites that are not wanted. Wider access, such as to all sites, is left alone, because Brave
// takes the default sites away together with it, and only the user can give them back.
export const unwanted = (origins, defaults, wanted) => origins.filter(origin => {
  const [domain] = domainsOf([origin]);
  return domain && !wanted.includes(domain) && !defaults.some(d => isUnder(d, domain) || isUnder(domain, d));
});

// The block page's address. Everything after the # stays in the browser and is never requested. Holdfast does not store it, but
// Brave's own history does, like any address. "back" says only that the page before is right behind it in the tab's history.
export const pageAddress = (site, end, back = false) => `${PAGE}#site=${site.domains[0]}&name=${site.name}&end=${Math.ceil(end)}${back ? '&back=1' : ''}`;

// The stop page, where the rules of version 0.1.0 led. Brave can show it under a random name instead of the extension's ID, so only the path counts.
export const isStopPage = address => /^chrome-extension:\/\/[^/]+\/hop\.html(#|$)/.test(address ?? '');

// Rules that block, one per site. Brave then shows its own error for a moment, under the site's address, until the worker moves
// the tab. That keeps the address in the tab's history. A redirect would erase it, and the tab could not go back after the block.
export const rulesFor = sites => sites.map((site, index) => ({
  id: index + 1,
  action: {type: 'block'},
  condition: {requestDomains: site.domains, resourceTypes: ['main_frame']},
}));

// Decides when the extension ends a block by itself: 3 seconds after it first saw the end pass, in case the helper is gone.
// Counted from that moment, so a changed clock gives the service time to correct the end.
export class Ending {
  since = null; end = null;
  isOver(end, wall, steady) {
    if (end !== this.end) { this.end = end; this.since = null; }
    if (wall < end) { this.since = null; return false; }
    this.since ??= steady;
    return steady - this.since >= 3000;
  }
}
