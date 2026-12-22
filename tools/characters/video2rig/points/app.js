import { Model } from '/model.js';

const $ = id => document.getElementById(id);
const COLOUR = { L: '#4aa8ff', R: '#ff6158', C: '#ffd24a', P: '#58d68d' };
const KIND = {
  miss: ['#e0a24a', 'модель мимо точки'], jump: ['#c78bff', 'точка скачет'],
  height: ['#5fd0c5', 'спереди и сбоку на разной высоте'], blind: ['#8a8d95', 'программа её не видит'],
};
const MINE = '-points', NEAR = 12;      // правки не дальше стольких кадров друг от друга соединяются сами
const S = { t: 0, sel: null, v: 0, range: [null, null], show: { points: 1, small: 0, bones: 1, mesh: 0, light: 0 }, undo: [], redo: [], playing: false, allIssues: false };
let info = null, pts, px, imgs = [], drag = null, hover = null, issues = [], views = [], model = null, orbit = { yaw: -.6, pitch: .15, zoom: 1 }, load = 0, dirty = true;
const boneCache = new Map();

// ----- сервер
async function api(path, opt) {
  const r = await fetch(path, opt);
  if (!r.ok) throw new Error((await r.json().catch(() => ({}))).error || `ошибка ${r.status}`);
  return r;
}
const post = (path, body) => api(path, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
const q = (extra = {}) => new URLSearchParams({ p: $('project').value, c: $('clip').value, ...extra });
const floats = async path => new Float32Array(await (await api(path)).arrayBuffer());
function say(text, kind = '') { $('say').textContent = text; $('say').className = kind; }
const fail = e => { console.error(e); say(e.message, 'bad'); };
const redraw = () => { dirty = true; };

// ----- точки
const T = () => info.frames, K = () => info.points.length;
const id = (v, k) => `${info.points[k].label}|${info.views[v].name}`;
const keysOf = (v, k) => info.edits.keys[id(v, k)] || [];
const conf = (t, v, k) => pts[((t * info.views.length + v) * K() + k) * 3 + 2];
function pos(t, v, k) {
  if (drag?.moved && t === S.t && v === drag.v && drag.from.has(k)) { const p = drag.from.get(k); return [p[0] + drag.dx, p[1] + drag.dy]; }
  const i = ((t * info.views.length + v) * K() + k) * 3;
  return [pts[i], pts[i + 1]];
}
const modelPos = (t, v, k) => { const i = ((t * info.views.length + v) * K() + k) * 2; return [px[i], px[i + 1]]; };
const shown = k => info.points[k].main || S.show.small;

// ----- правки: каждое изменение — новая копия, сразу на диск
const copy = x => JSON.parse(JSON.stringify(x));
function change(fn, note = '') {
  const next = copy(info.edits); fn(next);
  for (const k in next.keys) if (!next.keys[k].length) delete next.keys[k];
  if (JSON.stringify(next) === JSON.stringify(info.edits)) return;
  S.undo.push(info.edits); S.redo = []; info.edits = next; save(note);
}
function step(from, to) { if (!S[from].length) return; S[to].push(info.edits); info.edits = S[from].pop(); save(); }
let saving = false, again = false;
async function save(note = '') {
  info.stale = true; panel(); redraw();
  if (saving) { again = true; return; }
  saving = true;
  const mine = load, body = { p: $('project').value, c: $('clip').value };
  try {
    do {
      again = false;
      const got = new Float32Array(await (await post('/api/edits', { ...body, edits: info.edits })).arrayBuffer());
      if (mine !== load) return;
      if (!again) pts = got;
    } while (again);
    say(`${note || 'Правки сохранены'}. Нажми «Пересчитать модель», чтобы увидеть результат`, 'go');
    redraw(); await loadIssues();
  } catch (e) { fail(new Error(`Правка не сохранилась: ${e.message}`)); } finally { saving = false; }
}
function setKey(ed, v, k, t, x, y) {
  const keys = ed.keys[id(v, k)] ||= [], xy = [Math.round(x * 10) / 10, Math.round(y * 10) / 10];
  const same = keys.find(a => a[0] === t);
  if (same) { [same[1], same[2]] = xy; return; }
  const prev = keys.filter(a => a[0] < t).pop(), next = keys.find(a => a[0] > t);
  const mode = !next ? 'free' : prev && prev[3] !== 'free' ? prev[3] : next[0] - t <= NEAR ? 'shift' : 'free';
  if (prev && prev[3] === 'free' && t - prev[0] <= NEAR) prev[3] = 'shift';
  keys.push([t, ...xy, mode]); keys.sort((a, b) => a[0] - b[0]);
}
const range = () => { const [a, b] = S.range; return a === null || b === null ? null : [Math.min(a, b), Math.max(a, b)]; };
function hold() {
  const r = range(), k = S.sel; if (!r || k === null) return;
  const at = Math.min(Math.max(S.t, r[0]), r[1]), used = info.views.filter((_, v) => v === S.v || conf(at, v, k) >= .5).map(v => v.title.toLowerCase());
  change(ed => info.views.forEach((view, v) => {
    if (v !== S.v && conf(at, v, k) < .5) return;             // в другом виде точка не видна — её место неизвестно
    const p = pos(at, v, k).map(a => Math.round(a * 10) / 10), old = ed.keys[id(v, k)] || [];
    const inside = old.filter(a => a[0] >= r[0] && a[0] <= r[1]).pop(), rest = old.filter(a => a[0] < r[0] || a[0] > r[1]);
    const after = rest.some(a => a[0] > r[1]);
    rest.push([r[0], ...p, 'line'], [r[1], ...p, inside && after ? inside[3] : 'free']);
    ed.keys[id(v, k)] = rest.sort((a, b) => a[0] - b[0]);
  }), `Стоит на месте с ${r[0]} по ${r[1]} (${used.join(' и ')})`);
}
// Меняются и свои правки: на отрезке стороны меняет всё, что видно на экране.
function swapKeys(ed, v, group, a, b) {
  const cut = k => {
    const keys = copy(ed.keys[id(v, k)] || []);
    for (const [t, u] of [[a - 1, a], [b, b + 1]]) {
      const seg = keys.find((q, i) => q[3] !== 'free' && q[0] <= t && keys[i + 1]?.[0] >= u); if (!seg) continue;
      const mode = seg[3];
      for (const f of [t, u]) if (!keys.some(q => q[0] === f)) keys.push([f, ...pos(f, v, k).map(x => Math.round(x * 10) / 10), mode]);
      keys.sort((x, y) => x[0] - y[0]);
    }
    const inside = q => q[0] >= a && q[0] <= b;
    return [keys.filter(inside), keys.filter(q => !inside(q))];
  };
  info.points.forEach((p, k) => {
    if (p.group !== group || p.twin < k) return;
    const [i1, o1] = cut(k), [i2, o2] = cut(p.twin);
    for (const [key, list] of [[k, [...o1, ...i2]], [p.twin, [...o2, ...i1]]]) {
      list.sort((x, y) => x[0] - y[0]);
      list.forEach((q, i) => { const n = list[i + 1]; if (!n || (q[0] < a) !== (n[0] < a) || (q[0] > b) !== (n[0] > b)) q[3] = 'free'; });
      ed.keys[id(v, key)] = list;
    }
  });
}

// ----- загрузка
async function loadProjects() {
  S.projects = await (await api('/api/projects')).json();
  const now = $('project').value;
  $('project').replaceChildren(...S.projects.map(p => new Option(p.name, p.name)));
  if (S.projects.some(p => p.name === now)) $('project').value = now;
  if (!S.projects.length) cover('Нет персонажей: в папке video2rig/work нужен проект с ригом и роликами');
}
function fillClips(want) {
  const p = S.projects.find(p => p.name === $('project').value), sel = $('clip');
  const name = c => c.name + (c.done ? ' ✓' : '') + (c.edits ? ` · правок ${c.edits}` : '');
  const group = (title, list) => { const g = document.createElement('optgroup'); g.label = title; g.append(...list.map(c => new Option(name(c), c.name))); return g; };
  const read = p.clips.filter(c => c.read), raw = p.clips.filter(c => !c.read);
  sel.replaceChildren(...(read.length ? [group('Прочитанные', read)] : []), ...(raw.length ? [group('Ещё не прочитанные', raw)] : []));
  sel.value = p.clips.some(c => c.name === want) ? want : (read[0] || raw[0]).name;
}
function cover(text, read = false) { $('cover').hidden = !text; $('covertext').textContent = text || ''; $('read').hidden = !read; }
const fitName = t => t === MINE ? 'мой пересчёт' : t === '' ? 'первая подгонка' : `подгонка ${t.replace(/^-/, '')}`;

async function openClip(keep = false) {
  const mine = ++load, p = S.projects.find(p => p.name === $('project').value), c = p.clips.find(c => c.name === $('clip').value);
  stop(); location.hash = `${p.name}/${c.name}`;
  if (!keep) { info = null; S.t = 0; S.sel = null; S.range = [null, null]; S.undo = []; S.redo = []; S.allIssues = false; boneCache.clear(); }
  if (!c.read) {
    info = null; model?.setBones(null); issues = []; panel(); redraw();
    return cover(p.reader ? 'Программа ещё не читала этот ролик: точек нет. Чтение идёт около минуты и занимает видеокарту.' : 'Для этого персонажа программа ещё не обучена читать точки.', p.reader);
  }
  if (!keep) cover('Загружаю ролик…');
  try {
    const want = keep === true ? null : keep;
    const got = await (await api('/api/clip?' + q(want ? { fit: want } : {}))).json(), points = await floats('/api/points?' + q());
    if (mine !== load) return;
    info = got; pts = points; px = null;
    if (!keep) { buildViews(); await Promise.all([loadFrames(mine), loadMesh()]); }
    if (mine !== load) return;
    $('fit').replaceChildren(...(info.tags.length ? info.tags.map(t => new Option(fitName(t), t)) : [new Option('ещё нет', '')]));
    if (info.tag !== null) $('fit').value = info.tag;
    await loadFit(); if (mine !== load) return;
    cover(''); panel(); redraw();
    say(info.stale && info.tags.length ? 'Модель посчитана до последних правок' : '');
  } catch (e) { if (mine === load) { cover(e.message); fail(e); } }
}
async function loadFrames(mine) {
  let n = 0; const all = T() * info.views.length;
  imgs = info.views.map(v => Array.from({ length: T() }, (_, t) => { const im = new Image(); im.src = '/frame?' + q({ v: v.name, t }); return im; }));
  await Promise.all(imgs.flat().map(im => im.decode().then(() => { if (mine === load && ++n % 20 === 0) cover(`Загружаю ролик… ${Math.round(100 * n / all)}%`); })));
}
let meshOf = '';
async function loadMesh() {
  const p = $('project').value; if (!model || meshOf === p) return;
  const [mesh, parts] = await Promise.all([api('/api/mesh?' + q()).then(r => r.arrayBuffer()), api('/api/parts?' + q()).then(r => r.json())]);
  model.setMesh(mesh, parts, f => '/api/texture?' + new URLSearchParams({ p, f }), redraw); meshOf = p;
}
async function loadFit() {
  if (info.tag === null) { px = null; model?.setBones(null); return loadIssues(); }
  const mine = load, tag = info.tag;
  if (!boneCache.has(tag)) boneCache.set(tag, await Promise.all([floats('/api/bones?' + q({ fit: tag })), floats('/api/model?' + q({ fit: tag }))]));
  if (mine !== load || tag !== info.tag) return;
  const [b, m] = boneCache.get(tag); model?.setBones(b, info.bones); px = m; redraw(); await loadIssues();
}
async function loadIssues() {
  const mine = load, got = await (await api('/api/issues?' + q(info.tag === null ? {} : { fit: info.tag }))).json();
  if (mine === load) { issues = got; panel(); redraw(); }
}

// ----- виды
function buildViews() {
  for (const v of views) v.box.remove();
  views = [...info.views.map((view, v) => ({ view, v })), { model: true }].map(o => {
    const box = document.createElement('div'); box.className = 'view' + (o.model ? ' model' : '');
    const name = document.createElement('b'); name.textContent = o.model ? 'Модель' : o.view.title;
    const canvas = document.createElement('canvas'); box.append(name, canvas); $('views').append(box);
    const w = { ...o, box, canvas, ctx: canvas.getContext('2d') };
    if (!o.model) frameUp(w);
    canvas.addEventListener('pointerdown', e => down(e, w)); canvas.addEventListener('pointermove', e => move(e, w));
    canvas.addEventListener('pointerup', e => up(e, w)); canvas.addEventListener('pointercancel', () => { drag = null; redraw(); });
    canvas.addEventListener('pointerleave', () => { if (hover) { hover = null; redraw(); } });
    canvas.addEventListener('wheel', e => { e.preventDefault(); zoom(e, w); }, { passive: false });
    canvas.addEventListener('dblclick', e => { if (o.model) orbit = { yaw: -.6, pitch: .15, zoom: 1 }; else if (!hit(w, ...local(e))) frameUp(w); redraw(); });
    size.observe(canvas); return w;
  });
}
const size = new ResizeObserver(list => {
  for (const { target: c } of list) { const r = devicePixelRatio || 1; c.width = Math.max(1, Math.round(c.clientWidth * r)); c.height = Math.max(1, Math.round(c.clientHeight * r)); }
  redraw();
});
function frameUp(w) {           // кадр крупно: только место, где двигается персонаж
  let a = [1e9, 1e9], b = [-1e9, -1e9];
  for (let t = 0; t < T(); t += 2) for (let k = 0; k < K(); k++) if (conf(t, w.v, k) > .5) {
    const p = pos(t, w.v, k); for (const i of [0, 1]) { a[i] = Math.min(a[i], p[i]); b[i] = Math.max(b[i], p[i]); }
  }
  if (a[0] > b[0]) { a = [0, 0]; b = [w.view.w, w.view.h]; }
  const m = 45 * info.scale;
  w.cx = (a[0] + b[0]) / 2; w.cy = (a[1] + b[1]) / 2; w.bw = b[0] - a[0] + 2 * m; w.bh = b[1] - a[1] + 2 * m; w.zoom = 1;
}
const scaleOf = w => Math.min(w.canvas.width / w.bw, w.canvas.height / w.bh) * w.zoom;
const toScreen = (w, p) => { const s = scaleOf(w); return [(p[0] - w.cx) * s + w.canvas.width / 2, (p[1] - w.cy) * s + w.canvas.height / 2]; };
const toImage = (w, x, y) => { const s = scaleOf(w); return [(x - w.canvas.width / 2) / s + w.cx, (y - w.canvas.height / 2) / s + w.cy]; };
const local = e => { const r = e.target.getBoundingClientRect(), k = e.target.width / r.width; return [(e.clientX - r.left) * k, (e.clientY - r.top) * k]; };
const px1 = () => devicePixelRatio || 1;
function hit(w, x, y) {
  if (!S.show.points) return null;
  let best = null, d0 = 11 * px1();
  for (let k = 0; k < K(); k++) if (shown(k)) {
    const p = toScreen(w, pos(S.t, w.v, k)), d = Math.hypot(p[0] - x, p[1] - y) - (k === S.sel ? 4 : 0);
    if (d < d0) { d0 = d; best = { k, all: [k] }; }
  }
  if (best) return best;
  d0 = 6 * px1();
  for (const [a, b] of info.lines) {
    const p = toScreen(w, pos(S.t, w.v, a)), r = toScreen(w, pos(S.t, w.v, b)), l = (r[0] - p[0]) ** 2 + (r[1] - p[1]) ** 2 || 1;
    const u = Math.min(1, Math.max(0, ((x - p[0]) * (r[0] - p[0]) + (y - p[1]) * (r[1] - p[1])) / l));
    const d = Math.hypot(p[0] + u * (r[0] - p[0]) - x, p[1] + u * (r[1] - p[1]) - y);
    if (d < d0) { d0 = d; best = { k: b, all: [a, b], line: true }; }
  }
  return best;
}
function below(k) { const out = [k]; for (const i of out) for (const [a, b] of info.lines) if (a === i && !out.includes(b)) out.push(b); return out; }
function down(e, w) {
  if (!info) return;
  e.target.setPointerCapture(e.pointerId); stop();
  const [x, y] = local(e);
  if (w.model) { drag = { w, x, y, orbit: { ...orbit } }; return; }
  const h = e.button === 0 ? hit(w, x, y) : null; S.v = w.v;
  if (h) {
    S.sel = h.k;
    const all = e.shiftKey && !h.line ? below(h.k) : h.all;
    drag = { w, v: w.v, x, y, dx: 0, dy: 0, moved: false, from: new Map(all.map(k => [k, pos(S.t, w.v, k)])) };
  } else drag = { w, x, y, pan: [w.cx, w.cy] };
  panel(); redraw();
}
function move(e, w) {
  if (!info) return;
  const [x, y] = local(e);
  if (!drag) {
    const h = w.model ? null : hit(w, x, y), key = h && `${w.v}:${h.all}`;
    if (key !== (hover && hover.key)) { hover = h && { ...h, key, v: w.v }; redraw(); }
    if (!w.model) w.canvas.style.cursor = h ? 'move' : 'crosshair';
    return;
  }
  const dx = x - drag.x, dy = y - drag.y;
  if (drag.orbit) { orbit.yaw = drag.orbit.yaw + dx / 200; orbit.pitch = Math.min(1.4, Math.max(-.5, drag.orbit.pitch + dy / 200)); }
  else if (drag.pan) { const s = scaleOf(w); w.cx = drag.pan[0] - dx / s; w.cy = drag.pan[1] - dy / s; }
  else { const s = scaleOf(w); if (Math.hypot(dx, dy) > 3 * px1()) drag.moved = true; drag.dx = dx / s; drag.dy = dy / s; }
  redraw();
}
function up() {
  const d = drag; if (!d) return;
  if (d.moved) {
    const at = [...d.from].map(([k, p]) => [k, p[0] + d.dx, p[1] + d.dy]);
    drag = null;
    for (const [k, x, y] of at) { const i = ((S.t * info.views.length + d.v) * K() + k) * 3; pts[i] = x; pts[i + 1] = y; pts[i + 2] = 1; }   // не прыгает, пока сервер отвечает
    change(ed => { for (const [k, x, y] of at) setKey(ed, d.v, k, S.t, x, y); });
  }
  drag = null; redraw();
}
function zoom(e, w) {
  if (!info) return;
  const f = Math.exp(-e.deltaY / 500);
  if (w.model) { orbit.zoom = Math.min(8, Math.max(.4, orbit.zoom * f)); return redraw(); }
  const [x, y] = local(e), a = toImage(w, x, y); w.zoom = Math.min(12, Math.max(.3, w.zoom * f));
  const b = toImage(w, x, y); w.cx += a[0] - b[0]; w.cy += a[1] - b[1]; redraw();
}

// ----- рисование
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2], unit = a => { const l = Math.hypot(...a); return a.map(x => x / l); };
const mix = (a, x, b, y) => a.map((q, i) => q * x + b[i] * y);
function middle() { const c = info.centre, u = info.up; return mix(c, 1, u, info.floor + info.height / 2 - dot(c, u)); }
function overlay(w) {
  const { A, b, D } = w.view, s = scaleOf(w), g = 4 * info.height, c = dot(D, middle());
  return [[...A[0].map(x => x * s), (b[0] - w.cx) * s + w.canvas.width / 2], [...A[1].map(x => x * s), (b[1] - w.cy) * s + w.canvas.height / 2], [...D.map(x => x / g), -c / g]];
}
function around(w) {
  const u = info.up, f0 = info.views[0], F = unit(mix(f0.D, 1, u, -dot(f0.D, u))), R = unit(f0.A[0]), c = Math.cos(orbit.yaw), s = Math.sin(orbit.yaw), cp = Math.cos(orbit.pitch), sp = Math.sin(orbit.pitch);
  const r = mix(R, c, F, s), h = mix(F, c, R, -s), d = mix(h, cp, u, -sp), v = mix(u, cp, h, sp), C = middle();
  const k = Math.min(w.canvas.height, w.canvas.width * 1.1) / (1.55 * info.height) * orbit.zoom, g = 4 * info.height;
  return { rows: [[...r.map(x => x * k), w.canvas.width / 2 - dot(r, C) * k], [...v.map(x => -x * k), w.canvas.height / 2 + dot(v, C) * k], [...d.map(x => x / g), -dot(d, C) / g]], R, F, C };
}
function drawModel(w) {
  const { ctx, canvas: c } = w, { rows, R, F, C } = around(w);
  ctx.clearRect(0, 0, c.width, c.height);
  const base = mix(C, 1, info.up, -info.height / 2), at = p => [dot(rows[0], p) + rows[0][3], dot(rows[1], p) + rows[1][3]], h = info.height / 2;
  ctx.strokeStyle = '#3b3f47'; ctx.lineWidth = px1(); ctx.beginPath();
  for (let i = -4; i <= 4; i++) for (const [p, r] of [[R, F], [F, R]]) {
    const o = mix(base, 1, p, i * h / 2); ctx.moveTo(...at(mix(o, 1, r, -2 * h))); ctx.lineTo(...at(mix(o, 1, r, 2 * h)));
  }
  ctx.stroke();
  if (px) model?.draw(ctx, c.width, c.height, rows, S.t, 1);
  else { ctx.fillStyle = '#9b9ea6'; ctx.font = `${14 * px1()}px "Segoe UI"`; ctx.textAlign = 'center'; ctx.fillText('Нажми «Пересчитать модель»', c.width / 2, c.height / 2); }
}
function drawView(w) {
  const { ctx, canvas: c, v } = w, r = px1(), s = scaleOf(w), o = toScreen(w, [0, 0]);
  ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.clearRect(0, 0, c.width, c.height);
  ctx.filter = S.show.light ? 'brightness(1.35)' : 'none';
  ctx.drawImage(imgs[v][S.t], ...o, w.view.w * s, w.view.h * s); ctx.filter = 'none';
  if (S.show.mesh && px) model?.draw(ctx, c.width, c.height, overlay(w), S.t, .65);
  const line = (a, b) => { ctx.beginPath(); ctx.moveTo(...a); ctx.lineTo(...b); ctx.stroke(); };
  if (S.show.bones && px && S.t < px.length / (info.views.length * K() * 2)) {
    ctx.lineWidth = 2 * r; ctx.setLineDash([5 * r, 4 * r]);
    for (const [a, b] of info.lines) { ctx.strokeStyle = '#ffffffb0'; line(toScreen(w, modelPos(S.t, v, a)), toScreen(w, modelPos(S.t, v, b))); }
    ctx.setLineDash([]);
  }
  if (!S.show.points) return;
  for (const [a, b] of info.lines) {
    const on = hover?.v === v && hover.line && hover.all[0] === a && hover.all[1] === b;
    ctx.globalAlpha = Math.min(conf(S.t, v, a), conf(S.t, v, b)) > .5 ? .95 : .4; ctx.strokeStyle = COLOUR[info.points[b].side]; ctx.lineWidth = (on ? 5 : 2.5) * r;
    line(toScreen(w, pos(S.t, v, a)), toScreen(w, pos(S.t, v, b)));
  }
  // Высота выбранной точки из другого вида.
  if (S.sel !== null && info.views.length === 2) {
    const other = 1 - v, y = toScreen(w, [0, pos(S.t, other, S.sel)[1] + (v ? info.lift : -info.lift)])[1];
    if (conf(S.t, other, S.sel) > .5) { ctx.globalAlpha = .8; ctx.strokeStyle = '#fff'; ctx.lineWidth = r; ctx.setLineDash([2 * r, 5 * r]); line([0, y], [c.width, y]); ctx.setLineDash([]); }
  }
  for (let k = 0; k < K(); k++) if (shown(k)) {
    const [x, y] = toScreen(w, pos(S.t, v, k)), sure = conf(S.t, v, k), key = keysOf(v, k).some(a => a[0] === S.t), m = info.points[k].main ? 1 : .6;
    const R = (key ? 5.5 : 5) * r * m;
    ctx.globalAlpha = sure > .35 ? 1 : .55; ctx.beginPath();
    if (key) ctx.rect(x - R, y - R, 2 * R, 2 * R); else ctx.arc(x, y, R, 0, 7);
    ctx.fillStyle = sure > .5 ? COLOUR[info.points[k].side] : '#0009'; ctx.fill(); ctx.lineWidth = 1.5 * r; ctx.strokeStyle = sure > .5 ? '#000b' : COLOUR[info.points[k].side]; ctx.stroke();
    if (k === S.sel) { ctx.globalAlpha = v === S.v ? 1 : .5; ctx.beginPath(); ctx.arc(x, y, 10 * r, 0, 7); ctx.strokeStyle = '#fff'; ctx.lineWidth = 2 * r; ctx.stroke(); }
  }
  ctx.globalAlpha = 1;
  if (hover?.v === v && !drag) {
    const [x, y] = toScreen(w, pos(S.t, v, hover.k)), text = hover.line ? hover.all.map(k => info.points[k].title).join(' — ') : info.points[hover.k].title;
    ctx.font = `${13 * r}px "Segoe UI"`; ctx.textAlign = 'left'; const tw = ctx.measureText(text).width, tx = Math.min(x + 14 * r, c.width - tw - 8 * r);
    ctx.fillStyle = '#000c'; ctx.fillRect(tx - 5 * r, y - 26 * r, tw + 10 * r, 20 * r); ctx.fillStyle = '#fff'; ctx.fillText(text, tx, y - 11 * r);
  }
}
const time = $('time'), PADL = 118;
const xOf = t => (PADL + (time.clientWidth - PADL - 12) * t / Math.max(T() - 1, 1)), tOf = x => Math.min(T() - 1, Math.max(0, Math.round((x - PADL) / (time.clientWidth - PADL - 12) * (T() - 1))));
function drawTime() {
  const c = time.getContext('2d'), r = px1(), w = time.clientWidth, h = time.clientHeight, sel = S.sel, step = (xOf(1) - xOf(0)) || 1;
  if (time.width !== Math.round(w * r) || time.height !== Math.round(h * r)) { time.width = Math.round(w * r); time.height = Math.round(h * r); }
  c.setTransform(r, 0, 0, r, 0, 0); c.clearRect(0, 0, w, h); c.font = '12px "Segoe UI"'; c.textBaseline = 'middle';
  const row = i => 26 + i * 22, name = sel === null ? '' : info.points[sel].title;
  c.fillStyle = '#9b9ea6'; ['сомнения', 'все правки', name].forEach((s, i) => c.fillText(s, 0, row(i), PADL - 14));
  const rg = range(); if (rg) { c.fillStyle = '#e0a24a30'; c.fillRect(xOf(rg[0]) - step / 2, 12, xOf(rg[1]) - xOf(rg[0]) + step, h - 14); }
  else for (const a of S.range) if (a !== null) { c.fillStyle = '#e0a24a'; c.fillRect(xOf(a), 12, 1, h - 14); }
  c.fillStyle = '#9b9ea6'; c.textAlign = 'center'; for (let t = 0; t < T(); t += 10) c.fillText(t, xOf(t), 6); c.textAlign = 'left';
  for (const e of [...issues].reverse()) { c.fillStyle = KIND[e.kind][0] + Math.round(Math.min(1, .15 + e.size / 80) * 255).toString(16).padStart(2, '0'); c.fillRect(xOf(e.from) - step / 2, row(0) - 6, xOf(e.to) - xOf(e.from) + step, 12); }
  c.fillStyle = '#b9bcc4'; for (const t of new Set(Object.values(info.edits.keys).flat().map(k => k[0]))) c.fillRect(xOf(t) - 1.5, row(1) - 5, 3, 10);
  for (const e of [...info.edits.swap, ...info.edits.off]) { c.fillStyle = '#b9bcc455'; c.fillRect(xOf(e.from) - step / 2, row(1) - 5, xOf(e.to) - xOf(e.from) + step, 10); }
  if (sel !== null) {
    const keys = keysOf(S.v, sel); c.fillStyle = c.strokeStyle = COLOUR[info.points[sel].side];
    keys.forEach((k, i) => {
      if (keys[i + 1] && k[3] !== 'free') { c.lineWidth = 2; c.setLineDash(k[3] === 'shift' ? [4, 3] : []); c.beginPath(); c.moveTo(xOf(k[0]), row(2)); c.lineTo(xOf(keys[i + 1][0]), row(2)); c.stroke(); c.setLineDash([]); }
      c.fillRect(xOf(k[0]) - 4, row(2) - 4, 8, 8);
    });
    for (const e of info.edits.off) if (e.point === id(S.v, sel)) { c.globalAlpha = .35; c.fillRect(xOf(e.from), row(2) - 2, Math.max(xOf(e.to) - xOf(e.from), 3), 4); c.globalAlpha = 1; }
  }
  c.fillStyle = '#fff'; c.fillRect(xOf(S.t) - 1, 12, 2, h - 14);
}
let last = 0;
function loop(now) {
  requestAnimationFrame(loop);
  const fps = 24 * +$('speed').value, ahead = Math.floor((now - last + 2) * fps / 1000);     // не успевает — пропускает кадры, а не замедляется
  if (S.playing && info && ahead >= 1) { last += ahead * 1000 / fps; S.t = (S.t + ahead) % T(); panel(); dirty = true; }
  if (!dirty) return; dirty = false;
  if (!info || !imgs.length || !$('cover').hidden) { time.getContext('2d').clearRect(0, 0, 1e5, 1e5); return; }
  for (const w of views) w.model ? drawModel(w) : drawView(w);
  drawTime();
}

// ----- панель
function go(t) { S.t = Math.min(T() - 1, Math.max(0, t)); panel(); redraw(); }
function stop() { S.playing = false; $('play').textContent = 'Играть'; }
function button(text, fn, title) { const b = document.createElement('button'); b.textContent = text; if (title) b.title = title; b.onclick = fn; return b; }
let panelKey = '';
function panel() {
  const on = !!info, k = S.sel, r = range();
  $('frame').textContent = on ? `кадр ${S.t} из ${T() - 1}` : '';
  $('undo').disabled = !S.undo.length; $('redo').disabled = !S.redo.length;
  $('run').disabled = !on || !!S.job; $('export').disabled = !on || !!S.job || !info.tags.length; $('play').disabled = $('prev').disabled = $('next').disabled = !on; $('fit').disabled = !on || !info.tags.length;
  const has = on && k !== null;
  $('pbox').hidden = !has; $('pnone').hidden = has;
  $('ptitle').textContent = has ? `${info.points[k].title}, ${info.views[S.v].title.toLowerCase()}` : 'Точка не выбрана';
  if (has) {
    const keys = keysOf(S.v, k), here = keys.some(a => a[0] === S.t), i = keys.findLastIndex(a => a[0] <= S.t), c = conf(S.t, S.v, k);
    const missed = px && modelPos(S.t, S.v, k), p = pos(S.t, S.v, k), d = missed && c > 0 ? Math.round(Math.hypot(missed[0] - p[0], missed[1] - p[1]) / info.scale) : null;
    $('pinfo').textContent = (here ? 'Поставлена тобой.' : i >= 0 && i < keys.length - 1 && keys[i][3] !== 'free' ? 'Идёт между твоими правками.' : c > .5 ? 'Программа видит её уверенно.' : c > 0 ? 'Программа не уверена.' : 'Точке не верим.')
      + (d === null ? '' : ` Модель в ${d} px от неё.`);
    $('modes').hidden = !(i >= 0 && i < keys.length - 1);
    for (const b of document.querySelectorAll('[data-mode]')) b.classList.toggle('on', i >= 0 && keys[i][3] === b.dataset.mode);
    $('delkey').disabled = !here; $('delall').disabled = !keys.length;
  }
  $('range').textContent = r ? `${r[0]}–${r[1]}` : S.range.some(a => a !== null) ? '— отметь и второй край' : 'не отмечен';
  $('in').disabled = $('out').disabled = !on; $('norange').disabled = S.range.every(a => a === null);
  $('hold').disabled = $('off').disabled = !(r && has);
  $('swapname').textContent = `Поменять левую и правую${on ? ' (' + info.views[S.v].title.toLowerCase() + ')' : ''}:`;
  for (const b of document.querySelectorAll('[data-swap]')) b.disabled = !(r && on);
  // Списки перестраиваются только когда изменились: иначе проигрывание съедает щелчки по ним.
  const key = JSON.stringify([on && info.edits.swap, on && info.edits.off, issues, S.allIssues]); if (key === panelKey) return; panelKey = key;
  $('spans').replaceChildren(...(on ? ['swap', 'off'] : []).flatMap(kind => info.edits[kind].map((e, i) => {
    const row = document.createElement('div'), name = document.createElement('span'); row.className = 'edit';
    const [label, view] = kind === 'off' ? e.point.split('|') : ['', e.view], where = info.views.find(v => v.name === view)?.title.toLowerCase();
    name.textContent = `${e.from}–${e.to}: ` + (kind === 'off' ? `не верить, ${info.points.find(p => p.label === label)?.title}` : e.group === 'legs' ? 'ноги поменяны' : 'руки поменяны') + `, ${where}`;
    row.append(name, button('Убрать', () => change(ed => { ed[kind].splice(i, 1); if (kind === 'swap') swapKeys(ed, info.views.findIndex(v => v.name === e.view), e.group, e.from, e.to); }))); return row;
  })));
  $('count').textContent = on ? issues.length || '— нет' : '';
  const list = S.allIssues ? issues : issues.slice(0, 12);
  $('issues').replaceChildren(...list.map(e => {
    const b = button('', () => {
      stop(); const [label] = e.point.split('|'); S.sel = info.points.findIndex(p => p.label === label); S.v = e.view; go(e.at);
    });
    b.style.setProperty('--c', KIND[e.kind][0]);
    const small = document.createElement('small'); small.textContent = `${KIND[e.kind][1]}${e.kind === 'blind' ? '' : `, до ${Math.round(e.size)} px`}`;
    b.append(`${e.from}–${e.to} ${e.title}${e.kind === 'height' || e.kind === 'blind' ? '' : ', ' + info.views[e.view].title.toLowerCase()}`, document.createElement('br'), small); return b;
  }), ...(issues.length > 12 && !S.allIssues ? [button(`Показать все ${issues.length}`, () => { S.allIssues = true; panel(); })] : []));
}

// ----- пересчёт
async function watch() {
  try {
    const j = await (await api('/api/job')).json();
    if (j.running) { S.job = j; say(`${j.clip}: ${j.step || 'начинаю'}… ${Math.round(Date.now() / 1000 - j.started)} с`, 'go'); panel(); return setTimeout(watch, 700); }
    const was = S.job; S.job = null; panel(); if (!was) return;
    if (j.error) return say(`Не получилось — ${j.error}`, 'bad');
    const here = was.project === $('project').value && was.clip === $('clip').value, clip = $('clip').value;
    if (was.kind === 'export') return say(`Анимация сохранена: ${j.file}` + (here && info?.stale ? ' (последние правки не вошли: модель не пересчитана)' : ''), 'go');
    await loadProjects(); fillClips(clip);
    if (here) { boneCache.delete(MINE); await openClip(was.kind === 'fit' ? MINE : false); }
    say(`Готово за ${j.took} с${here ? '' : `: ${was.clip}`}`, 'go');
  } catch (e) { S.job = null; panel(); fail(e); }
}
async function start(kind) {
  if (saving) return setTimeout(() => start(kind), 100);
  try { S.job = await (await post('/api/job', { kind, p: $('project').value, c: $('clip').value, fit: info?.tag })).json(); panel(); watch(); } catch (e) { fail(e); }
}

// ----- управление
$('project').onchange = () => { fillClips(); openClip(); };
$('clip').onchange = () => openClip();
$('fit').onchange = () => { info.tag = $('fit').value; loadFit().then(() => { panel(); }).catch(fail); };
$('undo').onclick = () => step('undo', 'redo'); $('redo').onclick = () => step('redo', 'undo');
$('run').onclick = () => start('fit'); $('read').onclick = () => start('read'); $('export').onclick = () => start('export');
$('prev').onclick = () => { stop(); go(S.t - 1); }; $('next').onclick = () => { stop(); go(S.t + 1); };
$('play').onclick = () => { if (!info) return; S.playing = !S.playing; last = performance.now(); $('play').textContent = S.playing ? 'Пауза' : 'Играть'; };
const mark = i => { if (!info) return; S.range[i] = S.t; const [a, b] = S.range; if (a !== null && b !== null && a > b) S.range[1 - i] = null; panel(); redraw(); };
$('in').onclick = () => mark(0); $('out').onclick = () => mark(1); $('norange').onclick = () => { S.range = [null, null]; panel(); redraw(); };
$('hold').onclick = hold;
$('off').onclick = () => { const r = range(); change(ed => ed.off.push({ point: id(S.v, S.sel), from: r[0], to: r[1] })); };
for (const b of document.querySelectorAll('[data-swap]')) b.onclick = () => { const r = range(); change(ed => { ed.swap.push({ view: info.views[S.v].name, group: b.dataset.swap, from: r[0], to: r[1] }); swapKeys(ed, S.v, b.dataset.swap, ...r); }); };
for (const b of document.querySelectorAll('[data-mode]')) b.onclick = () => change(ed => { const key = ed.keys[id(S.v, S.sel)].findLast(a => a[0] <= S.t); key[3] = b.dataset.mode; });
const delKey = () => { if (info && S.sel !== null) change(ed => { const n = id(S.v, S.sel), keys = ed.keys[n]; if (!keys) return; const i = keys.findIndex(a => a[0] === S.t); if (i < 0) return; keys.splice(i, 1); if (i === keys.length && i) keys[i - 1][3] = 'free'; }); };
$('delkey').onclick = delKey; $('delall').onclick = () => change(ed => { delete ed.keys[id(S.v, S.sel)]; });
for (const b of document.querySelectorAll('[data-show]')) b.onclick = () => { S.show[b.dataset.show] ^= 1; b.classList.toggle('on', !!S.show[b.dataset.show]); redraw(); };
let scrub = null;
time.onpointerdown = e => { if (!info) return; time.setPointerCapture(e.pointerId); stop(); const t = tOf(e.offsetX); scrub = e.shiftKey ? t : -1; if (scrub >= 0) S.range = [t, t]; go(t); };
time.onpointermove = e => { if (scrub === null) return; const t = tOf(e.offsetX); if (scrub >= 0) S.range = [Math.min(scrub, t), Math.max(scrub, t)]; go(t); };
time.onpointerup = time.onpointercancel = () => { scrub = null; };
addEventListener('keydown', e => {
  if (!info || e.target.matches('select, input')) return;
  const ctrl = e.ctrlKey || e.metaKey, act = {
    ArrowLeft: () => { stop(); go(S.t - (e.shiftKey ? 10 : 1)); }, ArrowRight: () => { stop(); go(S.t + (e.shiftKey ? 10 : 1)); },
    Space: () => $('play').click(), Delete: delKey, KeyI: () => mark(0), KeyO: () => mark(1), Escape: () => { S.sel = null; panel(); redraw(); },
  }, ctl = { KeyZ: () => e.shiftKey ? step('redo', 'undo') : step('undo', 'redo'), KeyY: () => step('redo', 'undo') };
  const fn = ctrl ? ctl[e.code] : act[e.code]; if (!fn) return;
  e.preventDefault(); if (e.target.matches('button')) e.target.blur(); fn();
});
new ResizeObserver(redraw).observe(time);

try { model = new Model(); } catch (e) { fail(e); }
requestAnimationFrame(loop);
try {
  await loadProjects();
  const [p, c] = decodeURIComponent(location.hash.slice(1)).split('/');
  if (S.projects.some(x => x.name === p)) $('project').value = p;
  if (S.projects.length) { fillClips(c); await openClip(); watch(); }
} catch (e) { cover(e.message); fail(e); }
