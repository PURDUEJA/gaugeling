// A browser copy of Gaugeling's main window. Colors and limits match Sources/Theme.swift.
const $ = id => document.getElementById(id);
const frame = $('window'), slider = $('work');
const still = matchMedia('(prefers-reduced-motion: reduce)');
const ARC = 'M24.64 95.36A50 50 0 1 1 95.36 95.36'; // three quarters of a circle, open at the bottom
const HISTORY = 60, EVERY = 2000; // two minutes of readings, like the app
let fahrenheit = false;

const rider = kind => `<svg class="rider koi ${kind}" viewBox="0 0 100 50" aria-hidden="true"><use href="#koi"/></svg><svg class="rider star" viewBox="0 0 100 100" aria-hidden="true"><use href="#star"/></svg>`;
for (const id of ['cpu', 'gpu']) {
  $(id).querySelector('.dials').innerHTML = ['Load', 'Temp'].map(name => `
    <div class="dial ${name.toLowerCase()}"><svg viewBox="0 0 120 120" aria-hidden="true"><path class="track" d="${ARC}"/><path class="fill" pathLength="100" d="${ARC}"/></svg>
    <div class="arm" aria-hidden="true">${rider(name === 'Temp' ? 'gold' : '')}</div><p><b></b><span>${name}</span></p></div>`).join('');
}
frame.querySelectorAll('.meter').forEach(m => m.insertAdjacentHTML('beforeend', rider('')));

const degrees = c => fahrenheit ? `${Math.round(c * 9 / 5 + 32)}°F` : `${Math.round(c)}°C`;
const heat = c => c >= 95 ? 'hot' : c >= 80 ? 'warm' : 'cool';
const readings = w => ({ cpu: 4 + .94 * w, gpu: 2 + .86 * w, cpuTemp: 38 + .62 * w, gpuTemp: 36 + .52 * w, memory: 48 + .3 * w });
const wobble = (value, i) => Math.max(1, Math.min(99, value + 5 * Math.sin(i / 3) + 3 * Math.sin(i / 1.3)));
let tick = HISTORY;
const history = { cpu: [], gpu: [] };
for (let i = 0; i < HISTORY; i++) for (const id of ['cpu', 'gpu']) history[id].push(wobble(readings(+slider.value)[id], i));

function dial(card, name, fraction, text, level) {
  const d = $(card).querySelector('.' + name);
  d.style.setProperty('--f', Math.min(1, fraction));
  d.querySelector('b').textContent = text;
  if (level) d.dataset.heat = level;
}
function meter(id, percent) { $(id).querySelector('.meter').style.setProperty('--f', percent / 100); }

function show() {
  const r = readings(+slider.value);
  for (const id of ['cpu', 'gpu']) {
    dial(id, 'load', r[id] / 100, Math.round(r[id]) + '%');
    dial(id, 'temp', r[id + 'Temp'] / 110, degrees(r[id + 'Temp']), heat(r[id + 'Temp']));
    const points = history[id].map((v, i) => `${i * 10} ${(1 - v / 100) * 52 + 1}`).join('L');
    $(id).querySelector('.line').setAttribute('d', 'M' + points);
    $(id).querySelector('.area').setAttribute('d', `M0 54L${points}L590 54Z`);
  }
  $('cpu').querySelector('.detail').textContent = `Performance cores ${Math.round(r.cpu + 2)}%   ·   Efficiency cores ${Math.round(r.cpu - 2)}%`;
  $('memory').querySelector('b').textContent = Math.round(r.memory) + '%';
  $('memory').querySelector('p').textContent = (r.memory * .18).toFixed(1) + ' GB of 18 GB';
  meter('memory', r.memory); meter('storage', 57); meter('battery', 84);
  $('storage').querySelector('.t').textContent = degrees(41);
  $('battery').querySelector('.t').textContent = degrees(32);
  $('network').querySelector('b').textContent = (.4 + slider.value * .3).toFixed(1) + ' MB/s';
  slider.setAttribute('aria-valuetext', `CPU ${Math.round(r.cpu)}%, ${degrees(r.cpuTemp)}`);
  const level = heat(r.cpuTemp), limit = level === 'hot' ? 95 : 80;
  const text = level === 'cool' ? `Below ${degrees(80)}, the temperature dials keep their normal color.`
    : `The CPU has reached ${degrees(limit)}, so its temperature dial changed color${level === 'hot' ? ' again' : ''}.`;
  if ($('status').textContent !== text) $('status').textContent = text;
}

function record() {
  tick++;
  const r = readings(+slider.value);
  for (const id of ['cpu', 'gpu']) { history[id].shift(); history[id].push(wobble(r[id], tick)); }
  show();
}
slider.oninput = record;
$('themes').onchange = e => { frame.dataset.theme = e.target.value; };
frame.querySelector('.unit').onclick = e => {
  const unit = e.target.dataset.unit;
  if (!unit) return;
  fahrenheit = unit === 'F';
  frame.querySelectorAll('[data-unit]').forEach(b => b.setAttribute('aria-pressed', b.dataset.unit === unit));
  show();
};
$('controls').hidden = frame.querySelector('.unit').hidden = false;
// Browsers can restore an earlier choice when you come back to the page.
frame.dataset.theme = document.querySelector('[name=theme]:checked').value;
show();

// Like the app, it only updates while you can see it.
let timer;
new IntersectionObserver(([entry]) => {
  clearInterval(timer);
  frame.classList.toggle('paused', !entry.isIntersecting);
  if (entry.isIntersecting && !still.matches) timer = setInterval(() => { if (!document.hidden) record(); }, EVERY);
}).observe(frame);

const copy = $('copy-commands');
copy.hidden = !navigator.clipboard;
copy.onclick = async () => {
  try { await navigator.clipboard.writeText($('commands').textContent); $('copy-status').textContent = 'Copied'; }
  catch { $('copy-status').textContent = 'Could not copy. Select the commands instead.'; }
};
