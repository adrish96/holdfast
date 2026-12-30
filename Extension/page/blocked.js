// Holdfast's block page. The site and end time are after the # in the address. This page requests, stores and sends nothing.
// Brave's own history keeps the address, like any other.
const [text, lost, back, link] = ['text', 'lost', 'back', 'link'].map(id => document.getElementById(id));
let nothingBehind = false;

function read() {
  const words = new URLSearchParams(location.hash.slice(1)), site = words.get('site') ?? '', name = words.get('name') ?? '', end = words.get('end') ?? '';
  const isSite = /^(?=.{3,253}$)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z][a-z0-9-]*[a-z0-9]$/.test(site);
  return isSite && /^[A-Za-z0-9.-]{1,253}$/.test(name) && /^\d{1,11}$/.test(end) ? {site, name, end: Number(end), canGoBack: words.get('back') === '1'} : null;
}

// Draws the heading only when its words change, so a screen reader keeps its place. Each part is a line of its own, by style only.
function say(size, ...parts) {
  if (text.textContent === parts.map(([words]) => words).join(' ')) return;
  text.className = size;
  text.replaceChildren(...parts.flatMap(([words, look = ''], i) => [i ? ' ' : '', Object.assign(document.createElement('span'), {textContent: words, className: look})]));
}

function show() {
  const block = read(), ended = !!block && Date.now() / 1000 >= block.end, canGoBack = ended && block.canGoBack && !nothingBehind;
  back.hidden = !canGoBack;
  lost.hidden = link.hidden = !ended || canGoBack;
  if (!block) {
    document.title = 'Holdfast';
    say('quarter', ["This is Holdfast's block page. There is nothing to show here."]);
  } else if (ended) {
    document.title = 'The block has ended';
    say('', ['The block'], ['has ended.']);
    back.textContent = `Open the ${block.name} page from before`;
    link.textContent = `Open ${block.name}`;
    link.href = `https://${block.site}/`;
  } else {
    // Rounded up to the next minute, so the site is never still blocked after the time shown.
    const end = new Date(Math.ceil(block.end / 60) * 60000);
    const time = `${String(end.getHours()).padStart(2, '0')}:${String(end.getMinutes()).padStart(2, '0')}`;
    document.title = `Blocked until ${time}`;
    say(block.name.length > 24 ? 'quarter' : block.name.length > 12 ? 'half' : '', [block.name], ['is blocked until', 'quiet'], [`${time}.`, 'time']);
  }
}

// The page from before is in this tab's history, right before the first block page. Only the browser knows its address.
back.addEventListener('click', () => {
  let leaving = false;
  addEventListener('beforeunload', () => { leaving = true; }, {once: true});
  history.go(-(navigation.currentEntry.index + 1));
  setTimeout(() => { if (!leaving) { nothingBehind = true; show(); } }, 2000);
});

// A new end time takes the place of the old one. As a new entry in the tab's history it could push out the page from before: Brave
// keeps 50 entries, and first drops pages that were left without a click.
navigation.addEventListener('navigate', event => {
  if (!event.hashChange || !event.cancelable || event.navigationType === 'traverse') return;
  event.preventDefault();
  history.replaceState(null, '', event.destination.url);
  show();
});
addEventListener('hashchange', show);
setInterval(show, 1000);
show();
