// Holdfast's rules for the browser. Nothing here touches the browser, so tests can run it alone.

// The block page is an installed file, not a page of this extension: Brave closes an extension's own pages when it is turned off.
export const PAGE = 'file:///Library/Application%20Support/Holdfast/page/blocked.html';

// Names the Mac relies on, and endings that are not sites. The same rules are in Sources/HoldfastCore/Sites.swift.
const PROTECTED = ['apple.com', 'icloud.com', 'cdn-apple.com', 'mzstatic.com', 'icloud-content.com', 'apple-cloudkit.com',
  'aaplimg.com', 'me.com', 'mac.com', 'localhost', 'local', 'broadcasthost', 'arpa'];
const SECOND_LEVEL = ['ac', 'co', 'com', 'edu', 'go', 'gob', 'gouv', 'gov', 'mil', 'ne', 'net', 'nom', 'or', 'org', 'sch'];

const isUnder = (name, root) => name === root || name.endsWith('.' + root);
const isNumber = label => /^(0x[0-9a-f]*|[0-9]+)$/.test(label);
const isEnding = labels => labels.length === 1 || (labels.length === 2 && labels[1].length === 2 && SECOND_LEVEL.includes(labels[0]));

// Checks a typed site name. Returns {domain} or {refusal}.
export function readSite(typed) {
  if (!/^[\x21-\x7e]{1,1000}$/.test(typed) || typed.endsWith('\n')) return {refusal: 'malformed'};
  if (typed.includes('*')) return {refusal: 'wildcard'};
  if (/[/?#\\]/.test(typed)) return {refusal: 'pageAddress'};
  if (typed[0] === '[' || typed.split(':').length > 2) return {refusal: 'ipAddress'};
  if (/[:@]/.test(typed)) return {refusal: 'malformed'};
  const labels = typed.toLowerCase().replace(/\.$/, '').split('.');
  if (isNumber(labels.at(-1))) return {refusal: 'ipAddress'};
  if (labels.length === 2 && !labels[0] && labels[1]) return {refusal: 'bareEnding'};
  if (labels.includes('')) return {refusal: 'malformed'};
  while (labels.length > 1 && labels[0] === 'www') labels.shift();
  const domain = labels.join('.');
  if (PROTECTED.some(p => isUnder(domain, p))) return {refusal: 'protected'};
  if (isEnding(labels)) return {refusal: 'bareEnding'};
  const good = labels.every(l => /^[a-z0-9-]{1,63}$/.test(l) && !l.startsWith('-') && !l.endsWith('-'));
  if (!good || domain.length > 249 || !/^([a-z]{2,}|xn--.*)$/.test(labels.at(-1))) return {refusal: 'malformed'};
  return {domain};
}

// The same words as the command.
export function refusalWords(refusal, typed) {
  const shown = typed.slice(0, 60).replace(/[^\x20-\x7e]/g, '?');
  return {
    ipAddress: 'Holdfast blocks site names, not number addresses. Use a name like reddit.com.',
    wildcard: "Leave out the *. Use the site's name, like reddit.com.",
    bareEnding: `"${shown}" is not a full site name. Use the full name, like reddit.com.`,
    protected: `${shown} can't be blocked, because your Mac relies on it.`,
    pageAddress: "That is the address of a page. Use only the site's name, like linkedin.com.",
    malformed: 'That is not a site name. Use a name like reddit.com.',
  }[refusal];
}

// A block from the helper: {sites: [{name, domains}], end}. Anything odd means no block.
export function readBlock(message) {
  const {sites, end} = message ?? {};
  if (!Array.isArray(sites) || !sites.length || sites.length > 200 || !Number.isFinite(end)) return null;
  const good = sites.every(s => typeof s?.name === 'string' && /^[A-Za-z0-9.-]{1,253}$/.test(s.name)
    && Array.isArray(s.domains) && s.domains.length && s.domains.every(d => typeof d === 'string' && /^[a-z0-9.-]{3,253}$/.test(d)));
  return good ? {sites: sites.map(({name, domains}) => ({name, domains})), end} : null;
}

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
