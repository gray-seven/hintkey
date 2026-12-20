// Shared drawing kit for the desktop family. Plain SVG strings, no dependencies.
// Every function takes the theme id ('acid' | 'poster') so one drawing works in both.
const PAL = {
  acid:   { bg: '#060606', line: '#F3EFE6', body: '#060606', dots: '#F3EFE6', light: '#F3EFE6', onLight: '#060606', accent: '#FF2D8A', key: '#060606', keySide: '#2A2A2B', base: '#060606' },
  poster: { bg: '#1F6B67', line: '#1B2232', body: '#B8C8C1', dots: '#1F6B67', light: '#F7EDD8', onLight: '#1B2232', accent: '#D94E22', key: '#F7EDD8', keySide: '#B9AD95', base: '#1B2232' },
};

// True halftone: dot radius follows fn(x, y) in 0..1. Returns one path.
function halftone(x, y, w, h, cell, angle, fn, color, max = 0.62) {
  const a = angle * Math.PI / 180, c = Math.cos(a), s = Math.sin(a), R = Math.hypot(w, h) / 2 + cell, cx = x + w / 2, cy = y + h / 2;
  let d = '';
  for (let u = -R; u <= R; u += cell) for (let v = -R; v <= R; v += cell) {
    const px = cx + u * c - v * s, py = cy + u * s + v * c;
    if (px < x - cell || px > x + w + cell || py < y - cell || py > y + h + cell) continue;
    const r = cell * max * Math.sqrt(Math.max(0, Math.min(1, fn(px, py))));
    if (r > cell * 0.07) d += `M${(px - r).toFixed(1)} ${py.toFixed(1)}a${r.toFixed(2)} ${r.toFixed(2)} 0 1 0 ${(2 * r).toFixed(2)} 0a${r.toFixed(2)} ${r.toFixed(2)} 0 1 0 ${(-2 * r).toFixed(2)} 0`;
  }
  return `<path d="${d}" fill="${color}"/>`;
}

// Print grain, laid over a finished composition.
function grainSVG(w, h, amount = 0.1, color = '1 1 1') {
  const [r, g, b] = color.split(' ');
  return `<svg width="${w}" height="${h}" style="position:absolute;left:0;top:0;pointer-events:none;z-index:50"><filter id="grain"><feTurbulence type="fractalNoise" baseFrequency=".9" numOctaves="2" seed="7"/><feColorMatrix values="0 0 0 0 ${r} 0 0 0 0 ${g} 0 0 0 0 ${b} 0 0 0 -1.6 1.1"/></filter><rect width="100%" height="100%" filter="url(#grain)" opacity="${amount}"/></svg>`;
}

// Perspective floor grid, the family's background motif.
function floorGrid(w, h, color, { horizon = 0, rows = 11, cols = 26, opacity = 0.5 } = {}) {
  let d = '';
  for (let i = 0; i < rows; i++) { const y = horizon + (h - horizon) * (i / (rows - 1)) ** 2.1; d += `M0 ${y.toFixed(1)}H${w}`; }
  for (let i = -cols; i <= cols; i++) d += `M${(w / 2 + i * w / cols * 0.42).toFixed(1)} ${horizon}L${(w / 2 + i * w / cols * 2.6).toFixed(1)} ${h}`;
  return `<path d="${d}" fill="none" stroke="${color}" stroke-width="1" opacity="${opacity}"/>`;
}

// Instrument ruler: minor, mid and major ticks.
function ruler(w, color, { step = 8, major = 10 } = {}) {
  let d = '';
  for (let i = 0; i * step <= w; i++) d += `M${i * step + .5} 0v${i % major === 0 ? 12 : i % 5 === 0 ? 8 : 4}`;
  return `<path d="${d}" stroke="${color}" fill="none"/>`;
}

// Four-point sparkle from the bulletin posters.
const sparkle = (x, y, r, color) => `<path d="M${x} ${y - r}Q${x} ${y} ${x + r} ${y}Q${x} ${y} ${x} ${y + r}Q${x} ${y} ${x - r} ${y}Q${x} ${y} ${x} ${y - r}Z" fill="${color}"/>`;

// macOS icon outline with continuous corners: rounded rect, 824 on a 1024 grid.
function squircle(x, y, s, r = s * .2237) {
  const a = 1.528665 * r;
  const P = (u, v, c) => c === 0 ? [x + s - u, y + v] : c === 1 ? [x + s - v, y + s - u] : c === 2 ? [x + u, y + s - v] : [x + v, y + u];
  const f = (c, ...q) => q.map(([u, v]) => P(u * r, v * r, c).map(n => n.toFixed(2)).join(' ')).join(' ');
  let d = 'M' + (x + a).toFixed(2) + ' ' + y;
  for (let c = 0; c < 4; c++) d += 'L' + f(c, [1.528665, 0]) + 'C' + f(c, [1.08849296, 0], [.86840694, 0], [.63149379, .07491139]) + 'C' + f(c, [.37282383, .16905956], [.16905956, .37282383], [.07491139, .63149379]) + 'C' + f(c, [0, .86840694], [0, 1.08849296], [0, 1.528665]);
  return d + 'Z';
}

// Display type with the family's offset. Use as <span class="disp" data-t="TEXT">TEXT</span>.
const KIT_CSS = `
.disp{position:relative;display:block;width:max-content;isolation:isolate;text-transform:uppercase;white-space:pre}
.disp::before{content:attr(data-t);position:absolute;left:0;top:0;z-index:-1;white-space:pre}
.acid .disp{font-family:Archivo;font-weight:900;font-stretch:125%;letter-spacing:-.025em;line-height:.9;color:#F3EFE6}
.acid .disp::before{color:transparent;-webkit-text-stroke:.022em #FF2D8A;transform:translate(.045em,.04em)}
.poster .disp{font-family:Unbounded;font-weight:800;letter-spacing:-.035em;line-height:1;color:#1F6B67}
.poster .disp::before{color:#D94E22;transform:translate(.045em,.045em)}
.lab{font:700 11px/1.4 "Space Mono";letter-spacing:.08em;text-transform:uppercase}
`;
