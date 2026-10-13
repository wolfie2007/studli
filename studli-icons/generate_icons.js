const fs = require('fs');
const OUT = __dirname + '/out';
fs.mkdirSync(OUT + '/svg', { recursive: true });

/* ---------------- pen engine, tuned for 24px ---------------- */
const W = 1.8;                         // the one stroke weight
function noise(x, s) { return Math.sin(x * 1.3 + s) * .5 + Math.sin(x * 2.9 + s * 1.7 + 1.3) * .3 + Math.sin(x * 5.3 + s * 2.3 + .7) * .2 }
const dist = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]);

function resample(P, step) {
  const out = [P[0]]; let prev = P[0], need = step;
  for (let i = 1; i < P.length; i++) {
    let a = prev, b = P[i], d = dist(a, b);
    while (d >= need) { const t = need / d; a = [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]; out.push(a); d = dist(a, b); need = step }
    need -= d; prev = b;
  }
  const last = P[P.length - 1];
  if (dist(out[out.length - 1], last) > 1e-6) out.push(last);
  return out;
}
function rdp(p, eps) {
  if (p.length < 3) return p;
  const keep = new Uint8Array(p.length); keep[0] = keep[p.length - 1] = 1;
  const st = [[0, p.length - 1]];
  while (st.length) {
    const [a, b] = st.pop(); let md = 0, mi = -1;
    const ax = p[a][0], ay = p[a][1], dx = p[b][0] - ax, dy = p[b][1] - ay, l = Math.hypot(dx, dy) || 1e-9;
    for (let i = a + 1; i < b; i++) { const d = Math.abs((p[i][0] - ax) * dy - (p[i][1] - ay) * dx) / l; if (d > md) { md = d; mi = i } }
    if (md > eps) { keep[mi] = 1; st.push([a, mi], [mi, b]) }
  }
  return p.filter((_, i) => keep[i]);
}
// geometry primitives (all return arrays of [x,y])
function arc(cx, cy, rx, ry, a0, a1) {
  const n = Math.ceil(Math.abs(a1 - a0) / 4) + 1, o = [];
  for (let i = 0; i <= n; i++) { const a = (a0 + (a1 - a0) * i / n) * Math.PI / 180; o.push([cx + rx * Math.cos(a), cy + ry * Math.sin(a)]) }
  return o;
}
function Cb(p0, p1, p2, p3, n = 16) {
  const o = [];
  for (let i = 0; i <= n; i++) { const t = i / n, u = 1 - t; o.push([u*u*u*p0[0] + 3*u*u*t*p1[0] + 3*u*t*t*p2[0] + t*t*t*p3[0], u*u*u*p0[1] + 3*u*u*t*p1[1] + 3*u*t*t*p2[1] + t*t*t*p3[1]]) }
  return o;
}
function Q(p0, c, p1, n = 10) {
  const o = [];
  for (let i = 0; i <= n; i++) { const t = i / n, u = 1 - t; o.push([u*u*p0[0] + 2*u*t*c[0] + t*t*p1[0], u*u*p0[1] + 2*u*t*c[1] + t*t*p1[1]]) }
  return o;
}
function cat(...arrs) {
  const o = [];
  for (const a of arrs) for (const p of a) { if (o.length && dist(o[o.length - 1], p) < 1e-6) continue; o.push(p) }
  return o;
}
// polyline with rounded corners (r number or array); closed returns to start
function rp(pts, r, closed) {
  const n = pts.length, R = Array.isArray(r) ? r : pts.map(() => r), out = [];
  for (let i = 0; i < n; i++) {
    const cur = pts[i];
    if (!closed && (i === 0 || i === n - 1)) { out.push(cur); continue }
    const prev = pts[(i - 1 + n) % n], next = pts[(i + 1) % n];
    const lp = dist(prev, cur), ln = dist(cur, next);
    const ri = Math.min(R[i], lp / 2, ln / 2);
    if (ri <= 1e-6) { out.push(cur); continue }
    const p1 = [cur[0] + (prev[0] - cur[0]) / lp * ri, cur[1] + (prev[1] - cur[1]) / lp * ri];
    const p2 = [cur[0] + (next[0] - cur[0]) / ln * ri, cur[1] + (next[1] - cur[1]) / ln * ri];
    for (let k = 0; k <= 7; k++) { const t = k / 7, u = 1 - t; out.push([u*u*p1[0] + 2*u*t*cur[0] + t*t*p2[0], u*u*p1[1] + 2*u*t*cur[1] + t*t*p2[1]]) }
  }
  if (closed) out.push(out[0]);
  return out;
}
const mx = (pts, cx = 12) => pts.map(p => [2 * cx - p[0], p[1]]);
const xf = (pts, deg, tx = 0, ty = 0) => { const a = deg * Math.PI / 180, c = Math.cos(a), s = Math.sin(a); return pts.map(p => [p[0] * c - p[1] * s + tx, p[0] * s + p[1] * c + ty]) };
function dseg(p, a, b) { const dx = b[0] - a[0], dy = b[1] - a[1], t = Math.max(0, Math.min(1, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / (dx * dx + dy * dy))); return Math.hypot(p[0] - a[0] - t * dx, p[1] - a[1] - t * dy) }
function cutNear(pts, a, b, gap) {
  const P = resample(pts, .35), segs = []; let cur = [];
  for (const p of P) { if (dseg(p, a, b) >= gap) cur.push(p); else { if (cur.length) segs.push(cur); cur = [] } }
  if (cur.length) segs.push(cur);
  return segs.filter(s => s.length > 3);
}

/* ribbon: constant-width stroke outline with round caps, smooth curves */
function ribbonRing(pts, o) {
  o = Object.assign({ w: W }, o);
  const P = resample(pts, .3), h = o.w / 2;
  if (dist(P[0], P[P.length - 1]) < 1e-3) {
    P.pop(); const n = P.length, L = [], R = [];
    for (let i = 0; i < n; i++) {
      const a = P[(i - 1 + n) % n], b = P[(i + 1) % n], dx = b[0] - a[0], dy = b[1] - a[1], l = Math.hypot(dx, dy) || 1, nx = -dy / l, ny = dx / l;
      L.push([P[i][0] + nx * h, P[i][1] + ny * h]); R.push([P[i][0] - nx * h, P[i][1] - ny * h]);
    }
    return [cleanRing(L), cleanRing(R).reverse()];
  }
  const N = P.length, L = [], R = [];
  let tan0 = 0, tan1 = 0;
  for (let i = 0; i < N; i++) {
    const a = P[Math.max(i - 1, 0)], b = P[Math.min(i + 1, N - 1)], dx = b[0] - a[0], dy = b[1] - a[1], l = Math.hypot(dx, dy) || 1;
    const nx = -dy / l, ny = dx / l;
    if (i === 0) tan0 = Math.atan2(dy, dx); if (i === N - 1) tan1 = Math.atan2(dy, dx);
    L.push([P[i][0] + nx * h, P[i][1] + ny * h]); R.push([P[i][0] - nx * h, P[i][1] - ny * h]);
  }
  const cap = (c, th, from, to) => { const o2 = [], n = 10; for (let k = 1; k < n; k++) { const f = (from + (to - from) * k / n) * Math.PI / 180 + th; o2.push([c[0] + h * Math.cos(f), c[1] + h * Math.sin(f)]) } return o2 };
  const eps = .018;
  return [rdp(L, eps).concat(cap(P[N - 1], tan1, 90, -90), rdp(R, eps).reverse(), cap(P[0], tan0, -90, -270))];
}
function cleanRing(pts) {
  let P = resample(pts, .3);
  if (dist(P[0], P[P.length - 1]) < 1e-3) P.pop();
  const m = Math.floor(P.length / 2);
  const a = rdp(P.slice(0, m + 1), .018), b = rdp(P.slice(m).concat([P[0]]), .018);
  return a.concat(b.slice(1, -1));
}
function num(v) {
  let s = String(+v.toFixed(2));
  if (s.startsWith('0.')) s = s.slice(1); else if (s.startsWith('-0.')) s = '-' + s.slice(2);
  if (s === '-0') s = '0';
  return s;
}
function J(tokens) { let s = ''; tokens.forEach((t, i) => { if (i === 0) s += t; else if (t[0] === '-') s += t; else if (t[0] === '.' && tokens[i - 1].includes('.')) s += t; else s += ' ' + t }); return s }
function ringD(ring) {
  const q = ring.map(p => [Math.round(p[0] * 100) / 100, Math.round(p[1] * 100) / 100]);
  const first = [num(q[0][0]), num(q[0][1])], d = [];
  for (let i = 1; i < q.length; i++) { const dx = Math.round((q[i][0] - q[i - 1][0]) * 100) / 100, dy = Math.round((q[i][1] - q[i - 1][1]) * 100) / 100; if (dx || dy) d.push(num(dx), num(dy)) }
  return 'M' + J(first) + (d.length ? 'l' + J(d) : '') + 'z';
}

/* ---------------- icon DSL ---------------- */
const S = (pts, o) => ({ k: 's', segs: Array.isArray(pts[0][0]) ? pts : [pts], o: o || {} });
const F = (pts, holes) => ({ k: 'f', pts, holes: holes || [] });
const D = (cx, cy, r) => { const o = []; for (let i = 0; i <= 20; i++) { const a = i / 20 * Math.PI * 2, rr = r * 1; o.push([cx + rr * Math.cos(a), cy + rr * Math.sin(a)]) } return F(o) };
const OV = null;
const rect = (x, y, w, h, r) => rp([[x + w / 2, y], [x + w, y], [x + w, y + h], [x, y + h], [x, y]], [0, r, r, r, r], true);
const hash = s => [...s].reduce((a, c) => (a * 31 + c.charCodeAt(0)) % 997, 7);

function build(name, items) {
  const ink = [], fills = []; let k = 0; const base = hash(name);
  for (const it of items) {
    if (it.k === 's') for (const sg of it.segs) ink.push(ribbonRing(sg, Object.assign({}, it.o)).map(ringD).join(''));
    else {
      const rings = [cleanRing(it.pts)];
      for (const h of it.holes) if (h.k === 's') rings.push(...ribbonRing(h.segs[0], Object.assign({}, h.o))); else rings.push(cleanRing(h.pts || h));
      fills.push(rings.map(ringD).join(''));
    }
  }
  let body = '';
  for (const f of fills) body += `<path fill-rule="evenodd" d="${f}"/>`;
  if (ink.length) body += `<path d="${ink.join('')}"/>`;
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="currentColor">${body}</svg>`;
}

/* ---------------- geometry shared by variants ---------------- */
function starPts(cx, cy, Ro, Ri) {
  const v = [], r = [];
  for (let i = 0; i < 10; i++) { const a = (-90 + i * 36) * Math.PI / 180, rr = i % 2 ? Ri : Ro; v.push([cx + rr * Math.cos(a), cy + rr * Math.sin(a)]); r.push(i % 2 ? .8 : 1.15) }
  return rp(v, r, true);
}
function gearPts(cx, cy, ro, ri, n) {
  const v = [], r = [], step = 360 / n;
  for (let i = 0; i < n; i++) {
    const c = i * step;
    [[c - 17, ri], [c - 10.5, ro], [c + 10.5, ro], [c + 17, ri]].forEach(([a, rr]) => { const t = a * Math.PI / 180; v.push([cx + rr * Math.cos(t), cy + rr * Math.sin(t)]); r.push(rr === ro ? 1.1 : .9) });
  }
  return rp(v, r, true);
}
const plusPoly = (() => { const L = 5.4, t = 1.05, v = [[-t, -L], [t, -L], [t, -t], [L, -t], [L, t], [t, t], [t, L], [-t, L], [-t, t], [-L, t], [-L, -t], [-t, -t]].map(p => [p[0] + 12, p[1] + 12]); return rp(v, [.95, .95, .3, .95, .95, .3, .95, .95, .3, .95, .95, .3], true) })();
// book
const bookL = cat(Cb([12, 19.5], [10.2, 17.8], [7.4, 17.2], [4.9, 17.55]), Q([4.9, 17.55], [3.4, 17.7], [3.4, 16.3]), [[3.4, 7]], Q([3.4, 7], [3.4, 5.4], [4.9, 5.35]), Cb([4.9, 5.35], [7.5, 5], [10.2, 5.6], [12, 7.4]));
const bookR = mx(bookL);
const bookOutline = cat(bookL, mx(bookL).slice().reverse());
// paperclip
const clipLocal = cat(
  [[-1.5, -3.2], [-1.5, 3]], arc(0, 3, 1.5, 1.5, 180, 0), [[1.5, -5.5]],
  arc(-1.5, -5.5, 3, 3, 0, -180), [[-4.5, 3.5]], arc(0, 3.5, 4.5, 4.5, 180, 0), [[4.5, -4.5]]);
// marker (local, tip pointing down)
const markerBody = rp([[-3.1, -2], [-3.1, 2.6], [-2.2, 7.9], [2.2, 6.9], [3.1, 2.6], [3.1, -8.2], [-3.1, -8.2]], [0, 1, .9, .9, 1, 1.7, 1.7], true);
const bell = cat(Cb([5.5, 16.3], [6.5, 15.3], [6.9, 13.4], [6.9, 10.1]), arc(12, 10.1, 5.1, 5.1, 180, 360), Cb([17.1, 10.1], [17.1, 13.4], [17.5, 15.3], [18.5, 16.3]), Q([18.5, 16.3], [19.2, 17], [17.6, 17]), [[6.4, 17]], Q([6.4, 17], [4.8, 17], [5.5, 16.3]));
// restore
const RC = [12, 12.6], RR = 7.6, RA1 = -122;
const rEnd = [RC[0] + RR * Math.cos(RA1 * Math.PI / 180), RC[1] + RR * Math.sin(RA1 * Math.PI / 180)];
const rDir = [Math.sin(RA1 * Math.PI / 180), -Math.cos(RA1 * Math.PI / 180)], rNorm = [-rDir[1], rDir[0]];
const restoreHead = rp([[rEnd[0] + rDir[0] * 3.9, rEnd[1] + rDir[1] * 3.9], [rEnd[0] - rDir[0] * .3 + rNorm[0] * 3.4, rEnd[1] - rDir[1] * .3 + rNorm[1] * 3.4], [rEnd[0] - rDir[0] * .3 - rNorm[0] * 3.4, rEnd[1] - rDir[1] * .3 - rNorm[1] * 3.4]], .9, true);
// eye
const eyeShape = cat(Cb([3, 12], [5.6, 8], [8.6, 6.1], [12, 6.1]), Cb([12, 6.1], [15.4, 6.1], [18.4, 8], [21, 12]), Cb([21, 12], [18.4, 16], [15.4, 17.9], [12, 17.9]), Cb([12, 17.9], [8.6, 17.9], [5.6, 16], [3, 12]));
const slashA = [4.4, 4.6], slashB = [19.6, 19.4];

/* ---------------- the icons ---------------- */
const I = {
  about: () => [S(arc(12, 12, 9, 9, -130, 230), { over: OV }), D(12, 7.6, 1.2), S([[12.1, 11.3], [11.9, 16.9]])],
  add: () => [S([[12, 4.8], [12, 19.2]]), S([[4.8, 12], [19.2, 12]])],
  attach: () => [S(xf(clipLocal, 45, 12.3, 11.9))],
  back: () => [S(rp([[12, 5.4], [5.2, 12], [12, 18.6]], 1.4)), S([[6.7, 12], [19.4, 12]])],
  backup: () => [S(rect(3.5, 4.5, 17, 4.6, 1.9), { over: OV }), S(rp([[5.5, 9.1], [5.5, 19.2], [18.5, 19.2], [18.5, 9.1]], [0, 2, 2, 0])),
    S([[12, 11.8], [12, 16.6]]), S(rp([[9.7, 14.3], [12, 16.6], [14.3, 14.3]], .9))],
  checklist: () => [S(rp([[3.5, 7.9], [5.6, 10], [8.9, 5.6]], 1)), S([[12.2, 7.6], [20.5, 7.6]]),
    S(rp([[3.5, 17.5], [5.6, 19.6], [8.9, 15.2]], 1)), S([[12.2, 17.2], [20.5, 17.2]])],
  close: () => [S([[6, 6], [18, 18]]), S([[18, 6], [6, 18]])],
  'delete-lid': () => [S([[4, 6.7], [20, 6.7]]), S(rp([[9.4, 6.4], [9.4, 4.1], [14.6, 4.1], [14.6, 6.4]], 1.3))],
  'delete-body': () => [S(rp([[6.2, 6.7], [7.2, 19.4], [16.8, 19.4], [17.8, 6.7]], [0, 1.9, 1.9, 0])), S([[10.2, 10.6], [10.2, 16]]), S([[13.8, 10.6], [13.8, 16]])],
  delete: () => [].concat(I['delete-lid'](), I['delete-body']()),
  done: () => [S(rp([[4.6, 12.7], [9.3, 17.3], [19.4, 6.7]], 1.1))],
  folder: () => [S(rp([[3.5, 12.5], [3.5, 5.8], [8.8, 5.8], [10.7, 8.3], [20.5, 8.3], [20.5, 19], [3.5, 19]], [0, 1.9, 1.3, 1.3, 1.9, 1.9, 1.9], true), { over: OV })],
  image: () => [S(rect(3.5, 4.5, 17, 15, 2.5), { over: OV }), S(arc(8.7, 9.7, 1.9, 1.9, -60, 300)),
    S(rp([[3.9, 17.3], [9.4, 12.3], [13.2, 15.7], [16.2, 12.9], [20.1, 16.7]], 1.1))],
  library: () => [S(bookL), S(bookR), S([[12, 7.3], [12, 19.6]])],
  marker: () => [S(markerBody.length ? xf(markerBody, 45, 12.6, 11.6) : [], { over: OV }), S(xf([[-3.1, 2.6], [3.1, 2.6]], 45, 12.6, 11.6)), S([[3.8, 20.6], [9.6, 20.6]])],
  more: () => [D(5.5, 12, 1.6), D(12, 12, 1.6), D(18.5, 12, 1.6)],
  note: () => [S(rp([[4.8, 12], [4.8, 3.8], [14, 3.8], [19.2, 9], [19.2, 20.2], [4.8, 20.2]], [0, 1.9, 1.2, 1.2, 1.9, 1.9], true), { over: OV }),
    S(rp([[14, 4.1], [14, 9], [19, 9]], 1.1)), S([[8.3, 13.4], [15.7, 13.4]]), S([[8.3, 16.9], [13.4, 16.9]])],
  open: () => [S([[5.8, 18.2], [17.6, 6.4]]), S(rp([[9.6, 5.8], [18.2, 5.8], [18.2, 14.4]], 1))],
  pdf: () => [S(rp([[4, 12], [4, 3.6], [13.6, 3.6], [20, 10], [20, 20.4], [4, 20.4]], [0, 2, 1.3, 1.3, 2, 2], true)),
    S(rp([[13.6, 4], [13.6, 10], [19.6, 10]], 1.2)),
    S([[7, 17.6], [7, 12.8]], { w: 1.05 }), S(rp([[7, 12.8], [9, 12.8], [9, 15.4], [7, 15.4]], 1), { w: 1.05 }),
    S(rp([[11, 15.2], [11, 12.8], [13.2, 12.8], [13.2, 17.6], [11, 17.6]], [0, .4, 1.4, 1.4, .4], true), { w: 1.05 }),
    S(rp([[17.2, 12.8], [15.1, 12.8], [15.1, 17.6]], .4), { w: 1.05 }), S([[15.1, 15.2], [16.8, 15.2]], { w: 1.05 })],
  private: () => [S(rp([[12, 21], [5, 21], [5, 10.6], [19, 10.6], [19, 21]], [0, 2.4, 2.4, 2.4, 2.4], true), { over: OV }),
    S(cat([[8.2, 10.6], [8.2, 7.7]], arc(12, 7.7, 3.8, 3.8, 180, 360), [[15.8, 10.6]])), D(12, 15.1, 1.35), S([[12, 15.6], [12, 17.7]])],
  reminder: () => [S(xf(bell, 0, 0, -.6), { over: OV }), S([[12, 2.8], [12, 4.9]]), S(xf(Q([9.1, 19.4], [12, 22.2], [14.9, 19.4]), 0, 0, -.5))],
  restore: () => [S(arc(RC[0], RC[1], RR, RR, 168, RA1)), F(restoreHead)],
  search: () => [S(arc(10.6, 10.6, 6.9, 6.9, 40, 400), { over: OV }), S([[15.7, 15.7], [20.4, 20.4]])],
  settings: () => [S(gearPts(12, 12, 9.1, 6.6, 6), { over: OV }), S(arc(12, 12, 3, 3, -90, 270), {})],
  sort: () => [S([[3.8, 6.5], [13, 6.5]]), S([[3.8, 12], [10.8, 12]]), S([[3.8, 17.5], [8.6, 17.5]]),
    S([[18, 5.6], [18, 18.4]]), S(rp([[15.7, 8], [18, 5.6], [20.3, 8]], .9)), S(rp([[15.7, 16], [18, 18.4], [20.3, 16]], .9))],
  star: () => [S(starPts(12, 12.8, 9.4, 4.2), { over: OV })],
  'star-filled': () => [F(starPts(12, 12.8, 9.4, 4.2)), S(starPts(12, 12.8, 9.4, 4.2), { over: OV })],
  text: () => [S([[6.4, 4.8], [17.6, 4.8]]), S([[12, 5], [12, 12.8]]), S([[4.5, 16.4], [19.5, 16.4]]), S([[4.5, 20.3], [14, 20.3]])],
  theme: () => [F(cat(arc(12, 12, 9, 9, -90, 90), [[12, 3]])), S(arc(12, 12, 9, 9, -130, 230), { over: OV }), S([[12, 3.2], [12, 20.8]])],
  // flutter built-ins, redrawn so the whole set is one family
  eye: () => [S(eyeShape, { over: OV }), S(arc(12, 12, 3, 3, -90, 270), {})],
  'eye-off': () => [S(cutNear(eyeShape, slashA, slashB, 1.8)), S(cutNear(arc(12, 12, 3, 3, 224, 584), slashA, slashB, 1.8)), S([slashA, slashB])],
  'arrows-v': () => [S([[12, 4.8], [12, 19.2]]), S(rp([[9.4, 7.4], [12, 4.8], [14.6, 7.4]], .9)), S(rp([[9.4, 16.6], [12, 19.2], [14.6, 16.6]], .9))],
  'arrows-h': () => [S([[4.8, 12], [19.2, 12]]), S(rp([[7.4, 9.4], [4.8, 12], [7.4, 14.6]], .9)), S(rp([[16.6, 9.4], [19.2, 12], [16.6, 14.6]], .9))],
  'chevron-left': () => [S(rp([[14.8, 5.2], [8, 12], [14.8, 18.8]], 1.4))],
  'chevron-right': () => [S(rp([[9.2, 5.2], [16, 12], [9.2, 18.8]], 1.4))],
  minus: () => [S([[5, 12], [19, 12]])],
};
// active (selected) states: ink fill with knocked-out detail
const IA = {
  'library-active': () => [F(bookOutline, [S([[12, 7.3], [12, 19.6]], { w: 1.5 })]), S(bookL), S(bookR)],
  'search-active': () => [F(arc(10.6, 10.6, 6.9, 6.9, 0, 360), [S(arc(10.6, 10.6, 4, 4, 200, 262), { w: 1.4 })]), S(arc(10.6, 10.6, 6.9, 6.9, 40, 400), { over: OV }), S([[15.7, 15.7], [20.4, 20.4]], { w: 2.3 })],
  'add-active': () => [F(arc(12, 12, 9.4, 9.4, 0, 360), [plusPoly])],
  'settings-active': () => [F(gearPts(12, 12, 8.4, 6, 6), [arc(12, 12, 2.9, 2.9, 0, 360)]), S(gearPts(12, 12, 8.4, 6, 6), { over: OV })],
};

const all = {};
for (const [n, f] of Object.entries(I)) all[n] = build(n, f());
for (const [n, f] of Object.entries(IA)) all[n] = build(n, f());
fs.mkdirSync(OUT + '/svg', { recursive: true });
let total = 0;
for (const [n, s] of Object.entries(all)) { fs.writeFileSync(`${OUT}/svg/${n}.svg`, s); total += s.length }
fs.writeFileSync(OUT + '/all.json', JSON.stringify(all));
console.log(Object.keys(all).length, 'icons', total, 'bytes total', Math.max(...Object.values(all).map(s => s.length)), 'max');
module.exports = { S, F, D, arc, Cb, Q, cat, rp, mx, xf, build, rect, cutNear, W };
