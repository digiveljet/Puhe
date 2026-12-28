// The app's particle orb (Sources/Puhe/Views/ParticleOrb.swift) on a canvas, and a scripted dictation around it.
const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
const $ = id => document.getElementById(id);
const clamp = (x, lo, hi) => Math.max(lo, Math.min(hi, x));

const orb = (() => {
  const palette = [[33, 201, 245], [59, 130, 245], [140, 92, 245], [217, 69, 240], [255, 122, 107]];
  const colour = h => {
    const s = (h - Math.floor(h)) * 5, i = Math.floor(s) % 5, f = s - Math.floor(s), a = palette[i], b = palette[(i + 1) % 5];
    return [a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f];
  };
  let seed = 7;
  const rnd = () => { seed = (seed + 0x6D2B79F5) | 0; let t = Math.imul(seed ^ seed >>> 15, 1 | seed); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; };
  const unit = () => { const z = rnd() * 2 - 1, a = rnd() * 2 * Math.PI, r = Math.sqrt(1 - z * z); return [r * Math.cos(a), z, r * Math.sin(a)]; };
  const make = (kind, n) => Array.from({ length: n }, () => ({
    kind, d: unit(), k: unit(), speed: (.08 + rnd() * .22) * (rnd() < .5 ? -1 : 1), phase: rnd() * 2 * Math.PI,
    shell: { surface: .86 + rnd() * .28, haze: .25 + rnd() * .6, aura: 1.25 + rnd() * .6, sparkle: .9 + rnd() * .3 }[kind],
    size: kind === 'haze' ? .7 + rnd() * .9 : .5 + rnd() ** 2.2 * 2.6,
  }));
  const particles = [...make('surface', 540), ...make('haze', 170), ...make('aura', 90), ...make('sparkle', 40)];

  const canvas = $('orb'), gc = canvas.getContext('2d'), side = 112;
  const plasma = Object.assign(document.createElement('canvas'), { width: side, height: side });
  const pc = plasma.getContext('2d'), image = pc.createImageData(side, side);
  let energy = 0, shimmer = 0, focus = 0, spin = .6, drift = 3, twinkle = 0, morph = 9, t = 0, last = 0, frame = 0;
  const target = { level: 0, brightness: 0, thinking: false };

  function drawPlasma(phase) {
    const px = image.data;
    for (let row = 0; row < side; row++) for (let col = 0; col < side; col++) {
      const o = (row * side + col) * 4, u = (col + .5) / side * 2 - 1, v = (row + .5) / side * 2 - 1, r = Math.hypot(u, v);
      if (r >= 1) { px[o + 3] = 0; continue; }
      const bulge = 2.5 * (1 + .5 * r * r);
      let x = u * bulge, y = v * bulge;
      for (const [k, fold] of [[1, .5], [2, .183], [3, .102]]) {
        x += fold * Math.sin(1.7 * k * y + phase * (.9 + .23 * k) + 1.3 * k);
        y += fold * Math.sin(1.7 * k * x - phase * (.7 + .19 * k) + 2.1 * k);
      }
      const a = 1 - Math.abs(Math.sin(1.7 * x + .9 * y + phase * .6)), b = 1 - Math.abs(Math.sin(2.2 * y - 1.3 * x - phase * .45));
      const filament = a ** 9 * (.7 + .5 * Math.sin(2.3 * v + 1.4 * x + phase * .8)) + b ** 11 * (.575 + .425 * Math.sin(2.6 * u - 1.2 * y - phase * .7));
      const gas = .68 + .32 * Math.sin(x + .7 * y - phase * .3), rim = 1 - r;
      const glow = (.22 + .2 * energy) * gas + (.6 + .3 * energy) * filament;
      const c = colour(.38 + .17 * Math.sin(.8 * x - .6 * y + phase * .2) + .05 * filament), heat = Math.min(.35, .3 * filament * filament);
      px[o] = c[0] + (237 - c[0]) * heat; px[o + 1] = c[1] + (219 - c[1]) * heat; px[o + 2] = c[2] + (255 - c[2]) * heat;
      px[o + 3] = 255 * Math.min(.92, glow * rim * rim * (3 - 2 * rim) * (.45 + .55 * Math.min(1, r / .4)) * 1.5);
    }
    pc.putImageData(image, 0, 0);
  }

  function draw(dt) {
    t += dt;
    energy += (target.level - energy) * Math.min(1, dt * (target.level > energy ? 2.5 : 1.2));
    shimmer += (target.brightness - shimmer) * Math.min(1, dt * 2);
    focus += (target.thinking - focus) * Math.min(1, dt * 2);
    spin += dt * (.12 + .45 * focus + .75 * energy); drift += dt * .35 * (1 + 7 * energy);
    twinkle += dt * (.8 + shimmer); morph += dt * (1 + 6 * energy);

    const w = canvas.clientWidth, h = canvas.clientHeight, dpr = Math.min(2, devicePixelRatio || 1);
    if (canvas.width !== Math.round(w * dpr)) { canvas.width = Math.round(w * dpr); canvas.height = Math.round(h * dpr); }
    gc.setTransform(dpr, 0, 0, dpr, 0, 0); gc.clearRect(0, 0, w, h);
    const cx = w / 2, cy = h / 2, edge = Math.min(w, h) / 2, base = edge * .42 * (1 - .18 * focus), radius = base * (.78 + 1.1 * energy), dot = base / 45 * .8;

    const night = gc.createRadialGradient(cx, cy, radius * .2, cx, cy, radius * 1.75);
    night.addColorStop(0, 'rgb(15 8 46 / .42)'); night.addColorStop(.5, 'rgb(15 8 46 / .14)'); night.addColorStop(1, 'rgb(15 8 46 / 0)');
    gc.fillStyle = night; gc.beginPath(); gc.arc(cx, cy, radius * 1.75, 0, 7); gc.fill();
    const pr = Math.min(radius * 1.55, edge);
    drawPlasma(morph * .22); gc.imageSmoothingQuality = 'high'; gc.drawImage(plasma, cx - pr, cy - pr, pr * 2, pr * 2);

    const lobe = .03 + .38 * energy, ripple = .01 + .05 * shimmer, tilt = .42 + .12 * Math.sin(t * .08);
    const ss = Math.sin(spin), cs = Math.cos(spin), st = Math.sin(tilt), ct = Math.cos(tilt);
    for (const p of particles) {
      const [kx, ky, kz] = p.k, [dx, dy, dz] = p.d, angle = drift * p.speed, s = Math.sin(angle), c = Math.cos(angle), kd = (kx * dx + ky * dy + kz * dz) * (1 - c);
      const x0 = dx * c + (ky * dz - kz * dy) * s + kx * kd, y0 = dy * c + (kz * dx - kx * dz) * s + ky * kd, z0 = dz * c + (kx * dy - ky * dx) * s + kz * kd;
      const lon = Math.atan2(z0, x0), lat = Math.asin(clamp(y0, -1, 1));
      const deform = lobe * (.55 * Math.sin(2 * lon + morph * .25) * Math.cos(lat) + .45 * Math.sin(3 * lat - morph * .4 + lon)) + ripple * Math.sin(7 * lon + 5 * lat + morph * 1.2 + p.phase);
      let shell = p.shell;
      if (p.kind === 'surface' || p.kind === 'sparkle') shell = 1 + (shell - 1) * (.5 + 2 * energy);
      if (p.kind === 'aura') shell = (1 + (shell - 1) * (.4 + 2.4 * energy)) * (1 + .05 * Math.sin(t * .35 + p.phase));
      const reach = Math.min(1.9, shell * (1 + deform));
      const vx = (x0 * cs + z0 * ss) * reach, vz0 = (-x0 * ss + z0 * cs) * reach, vy0 = y0 * reach, vy = vy0 * ct - vz0 * st, vz = vy0 * st + vz0 * ct;
      const persp = 1.6 / (2.4 - clamp(vz, -1.6, 1.2)), depth = clamp((vz / Math.max(reach, .01) + 1) / 2, 0, 1);
      const x = cx + vx * radius * persp, y = cy - vy * radius * persp;
      let alpha = .1 + .9 * depth * depth, size = p.size * dot * (.5 + .75 * depth) * (1 + .18 * energy), rgb;
      if (p.kind === 'surface') alpha *= .78 + .32 * energy;
      if (p.kind === 'haze') alpha *= .4;
      if (p.kind === 'aura') { alpha *= (.35 + .4 * energy) * (1 - .6 * focus); size *= .8; }
      if (p.kind === 'sparkle') { alpha = (.25 + .75 * (.5 + .5 * Math.sin(twinkle + p.phase))) * (.4 + .6 * shimmer) * (.5 + .5 * depth); rgb = [235, 230, 255]; }
      alpha *= (1 - .25 * focus) * clamp((edge - Math.hypot(x - cx, y - cy)) / (.22 * edge), 0, 1);
      if (alpha < .02) continue;
      rgb ??= colour(lon / (2 * Math.PI) + .5 + lat * .12 + t * .006);
      gc.fillStyle = `rgb(${rgb[0] | 0} ${rgb[1] | 0} ${rgb[2] | 0})`;
      if (alpha >= .3) { gc.globalAlpha = Math.min(1, alpha) * (p.kind === 'sparkle' ? .35 : .2); gc.beginPath(); gc.arc(x, y, size / 2 + 2.4 * dot, 0, 7); gc.fill(); }
      gc.globalAlpha = Math.min(1, alpha); gc.beginPath(); gc.arc(x, y, size / 2, 0, 7); gc.fill();
    }
    gc.globalAlpha = 1;
  }

  // Like the app: it only moves while it listens, then settles and stops.
  function tick(now) {
    frame = 0;
    if (now - last >= 24) { draw(Math.min(.05, (now - last) / 1000)); last = now; }
    if (target.level || target.thinking || energy > .02) run();
  }
  const run = () => { if (!frame && !still) frame = requestAnimationFrame(tick); };
  draw(0);
  addEventListener('resize', () => draw(0));
  return { listen(level, brightness) { Object.assign(target, { level, brightness, thinking: false }); run(); }, think() { Object.assign(target, { level: 0, brightness: 0, thinking: true }); run(); }, rest() { Object.assign(target, { level: 0, brightness: 0, thinking: false }); } };
})();

const samples = [
  { before: 'Hi Anna,\n', says: "The new settings page is ready for testing. Could you try it before Friday?" },
  { before: 'Moi Mikko,\n', says: 'Voisitko lähettää sen laskun perjantaina? Kiitos!', lang: 'fi' },
  { before: 'Fix the login page.\n', says: 'Deploy the Supabase functions first, then add a test for the empty password case.' },
];
const stage = $('stage'), chip = $('chip'), doc = $('doc'), hold = $('hold');
let next = 0, running = null, hideTimer = 0, touched = false;

const escape = s => s.replace(/[&<>]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;' }[c]));
const showDoc = (sample, text) => { doc.lang = sample.lang ?? 'en'; doc.innerHTML = `${escape(sample.before)}${text ? `<b class="new">${escape(text)}</b>` : ''}<span class="caret"></span>`; };

function start() {
  clearTimeout(hideTimer);
  const sample = samples[next++ % samples.length], words = sample.says.split(' ');
  let at = .45;
  const times = words.map(word => at += .13 + word.length * .036);
  const began = performance.now(), elapsed = () => (performance.now() - began) / 1000;
  const heard = delay => words.filter((_, i) => times[i] <= elapsed() - delay).join(' ');
  showDoc(sample, '');
  stage.classList.add('down', 'live');
  chip.innerHTML = '<i></i><time>0:00</time><span class="said"><span></span></span><kbd>esc</kbd>';
  chip.classList.add('on');
  const timer = setInterval(() => {
    const t = elapsed(), talking = t > .4 && t < times.at(-1) + .1;
    orb.listen(talking ? .46 + .16 * Math.sin(t * 5.1) * Math.sin(t * 1.7) : .04, talking ? .3 + .3 * Math.sin(t * 7) : 0);
    chip.querySelector('time').textContent = `0:${String(Math.floor(t) % 60).padStart(2, '0')}`;
    const said = chip.querySelector('.said'), live = heard(.35).replace(/[.,?!]$/, '');
    if (said.textContent !== live) { said.firstChild.textContent = live; said.classList.toggle('long', said.firstChild.offsetWidth > said.clientWidth); }
  }, 100);
  running = { sample, heard, timer, length: times.at(-1) + .7 };
  return running;
}

function stop() {
  if (!running) return;
  const { sample, heard, timer } = running;
  running = null; clearInterval(timer); stage.classList.remove('down');
  const said = heard(0), text = said && !/[.?!]$/.test(said) ? said.replace(/,$/, '') + '.' : said;
  // A tap is not a dictation, in the app or here.
  if (!text) { chip.classList.remove('on'); stage.classList.remove('live'); orb.rest(); next--; return; }
  chip.innerHTML = 'Transcribing'; orb.think();
  hideTimer = setTimeout(() => {
    showDoc(sample, text); orb.rest();
    if (touched) { $('status').lang = sample.lang ?? 'en'; $('status').textContent = text; } stage.classList.remove('live');
    chip.innerHTML = '<svg viewBox="0 0 14 14" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M2 7.5 5.5 11 12 3.5"/></svg>Pasted';
    hideTimer = setTimeout(() => chip.classList.remove('on'), 2000);
  }, 220);
}

const press = event => { event.preventDefault(); touched = true; if (running) { clearInterval(running.timer); running = null; } start(); };
hold.addEventListener('pointerdown', event => { if (event.button === 0) { hold.setPointerCapture(event.pointerId); hold.focus({ preventScroll: true }); press(event); } });
for (const end of ['pointerup', 'pointercancel', 'blur']) hold.addEventListener(end, stop);
hold.addEventListener('keydown', event => {
  if (event.key === 'Escape' && running) { clearInterval(running.timer); running = null; stage.classList.remove('down', 'live'); chip.classList.remove('on'); orb.rest(); }
  if ((event.key === ' ' || event.key === 'Enter') && !event.repeat) press(event); else if (event.key === ' ') event.preventDefault();
});
hold.addEventListener('keyup', event => { if (event.key === ' ' || event.key === 'Enter') stop(); });
hold.addEventListener('contextmenu', event => event.preventDefault());

// VoiceOver, Voice Control and switches send a click without a press, so it plays the whole sentence.
const play = () => { const run = start(); setTimeout(() => { if (running === run) stop(); }, run.length * 1000); };
hold.addEventListener('click', event => { if (event.detail === 0 && !running) { touched = true; play(); } });

// Shown once by itself, so the page explains itself before anyone touches it.
if (!still) new IntersectionObserver((entries, observer) => {
  if (!entries[0].isIntersecting) return;
  observer.disconnect();
  setTimeout(() => { if (!touched) play(); }, 900);
}, { threshold: .6 }).observe(stage);
