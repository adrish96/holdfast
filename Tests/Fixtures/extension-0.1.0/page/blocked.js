// Holdfast's block page. The site and end time are after the # in the address. This page requests, stores and sends nothing.
// Brave's own history keeps the address, like any other.
const text = document.getElementById('text'), link = document.getElementById('link');

function read() {
  const words = new URLSearchParams(location.hash.slice(1)), site = words.get('site') ?? '', name = words.get('name') ?? '', end = words.get('end') ?? '';
  const isSite = /^(?=.{3,253}$)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z][a-z0-9-]*[a-z0-9]$/.test(site);
  return isSite && /^[A-Za-z0-9.-]{1,253}$/.test(name) && /^\d{1,11}$/.test(end) ? {site, name, end: Number(end)} : null;
}

function show() {
  const block = read();
  link.hidden = true;
  if (!block) {
    document.title = 'Holdfast';
    text.textContent = "This is Holdfast's block page. There is nothing to show here.";
  } else if (Date.now() / 1000 >= block.end) {
    document.title = 'The block has ended';
    text.textContent = 'The block has ended.';
    link.textContent = `Open ${block.name}`;
    link.href = `https://${block.site}/`;
    link.hidden = false;
  } else {
    // Rounded up to the next minute, so the site is never still blocked after the time shown.
    const end = new Date(Math.ceil(block.end / 60) * 60000);
    const time = `${String(end.getHours()).padStart(2, '0')}:${String(end.getMinutes()).padStart(2, '0')}`;
    document.title = `Blocked until ${time}`;
    text.textContent = `${block.name} is blocked until ${time}.`;
  }
}

addEventListener('hashchange', show);
setInterval(show, 1000);
show();
