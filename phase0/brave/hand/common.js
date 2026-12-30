// Throwaway hand test. Stores counts only, never an address.
const SITES = ['x.com', 'twitter.com', 'reddit.com', 'linkedin.com'], PATS = SITES.map(d => '*://*.' + d + '/*');
const PAGE = 'file:///path/to/holdfast/phase0/brave/hand/blocked.html';
const onList = u => { try { const h = new URL(u).hostname; return SITES.some(d => h === d || h.endsWith('.' + d)); } catch { return false; } };
