// The small window under Holdfast's button in Brave. It shows the block, and asks Brave for access to one site at a time.
import {originOf} from './core.js';

const $ = id => document.getElementById(id);
const make = (tag, words, look = '') => Object.assign(document.createElement(tag), {textContent: words, className: look});

function time(end) {
  const date = new Date(Math.ceil(end / 60) * 60000);
  return `${String(date.getHours()).padStart(2, '0')}:${String(date.getMinutes()).padStart(2, '0')}`;
}
export function names(sites) {
  const all = sites.map(s => s.name);
  if (all.length > 3) return `${all.length} sites`;
  return all.length > 1 ? `${all.slice(0, -1).join(', ')} and ${all.at(-1)}` : all[0];
}

let drawn = '';
async function show() {
  const state = await chrome.runtime.sendMessage('state').catch(() => null) ?? {block: null, waiting: [], canUseFiles: true, inPrivate: true, hasHelper: false};
  if (drawn === JSON.stringify(state)) return; // Drawing again would take the keyboard off a button.
  drawn = JSON.stringify(state);
  const {block, waiting} = state;
  const sentence = block ? `Blocking ${names(block.sites)} until ${time(block.end)}.` : 'Nothing is blocked.';
  $('main').className = sentence.length > 90 ? 'long' : '';
  $('main').replaceChildren(sentence, ...!block && state.hasList && !waiting.length ? [' ', make('span', 'To block another site, add it in Holdfast.', 'small')] : []);
  $('needs').replaceChildren(...!waiting.length ? [] : [make('b', `${names(waiting)} ${waiting.length === 1 ? 'needs' : 'need'} your OK.`),
    block ? ' Until then, new visits are blocked, but open tabs do not switch.' : ' Without it, a block stops new visits, but open tabs do not switch.']);
  $('waiting').replaceChildren(...waiting.map(({name, domains}) =>
    Object.assign(make('button', `Allow ${name}`), {onclick: () => ask(name, domains)})));
  $('small').hidden = !waiting.length;
  $('problems').replaceChildren(...[
    !state.hasHelper && "Holdfast can't see the current block. Quit Brave and open it again when it suits you. If this stays, run make install in the Holdfast folder.",
    !block && state.hasHelper && !state.hasList && "Holdfast can't see your list, so you can't allow new sites here yet. Quit Brave and open it again when it suits you. If this stays, run make install in the Holdfast folder.",
    !state.canUseFiles && 'Holdfast can\'t show its block page. In brave://extensions, open Holdfast\'s details and turn on "Allow access to file URLs".',
    !state.inPrivate && 'Private windows are not covered. In brave://extensions, open Holdfast\'s details and turn on "Allow in Private".',
  ].filter(Boolean).map(words => make('p', words, words.startsWith('Private') ? 'small' : '')));
}

// Brave shows its own question here. It must be asked straight from the click.
async function ask(name, domains) {
  const allowed = await chrome.permissions.request({origins: domains.map(originOf)}).catch(() => false);
  $('result').textContent = allowed ? `${name} is allowed.` : `${name} is not allowed yet. You can allow it here at any time.`;
  setTimeout(show, 200);
}

show();
setInterval(show, 1000); // The list or the block can change while this window is open.
