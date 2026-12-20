// hintkey's character: an unplugged mouse asleep under a quilt of keys. Drawn in code, 1024 artboard.
// mouseArt({theme, detail, ...}) -> svg inner markup. detail 2 = 256 px and up, 1 = 64-128 px, 0 = 16-32 px.
function warpPath(pts, w) { return pts.map((p, i) => { const q = w(...p); return (i ? 'L' : 'M') + q[0].toFixed(1) + ' ' + q[1].toFixed(1); }).join('') + 'Z'; }
function rrPts(x, y, w, h, r) {
  const o = [];
  const a = (cx, cy, s) => { for (let i = 0; i <= 8; i++) { const t = s + i / 8 * Math.PI / 2; o.push([cx + r * Math.cos(t), cy + r * Math.sin(t)]); } };
  const l = (x1, y1, x2, y2) => { const n = Math.max(8, Math.ceil(Math.hypot(x2 - x1, y2 - y1) / 20)); for (let i = 1; i < n; i++) o.push([x1 + (x2 - x1) * i / n, y1 + (y2 - y1) * i / n]); };
  a(x + w - r, y + h - r, 0); l(x + w - r, y + h, x + r, y + h); a(x + r, y + h - r, Math.PI / 2); l(x, y + h - r, x, y + r);
  a(x + r, y + r, Math.PI); l(x + r, y, x + w - r, y); a(x + w - r, y + r, Math.PI * 1.5); l(x + w, y + r, x + w, y + h - r);
  return o;
}
function mouseArt(o = {}) {
  const P = PAL[o.theme || 'acid'], acid = (o.theme || 'acid') === 'acid', d = o.detail ?? 2, sw = d === 2 ? 14 : d === 1 ? 20 : 34;
  const id = 'm' + (mouseArt.n = (mouseArt.n || 0) + 1);
  const S = (w = sw, c = P.line) => `stroke="${c}" stroke-width="${w}" stroke-linejoin="round" stroke-linecap="round"`;
  const X0 = o.x0 ?? -40, X1 = o.x1 ?? 1064, top = o.foldY ?? 620, bot = o.bottom ?? 1090, cols = o.cols ?? 4, rows = o.rows ?? (d ? 3 : 1);
  const warp = (x, y) => { const u = (x - 512) / 240, b = Math.exp(-u * u), f = Math.max(0, 1 - (y - top) / 560); return [x + (x - 512) * .05 * b, y - 66 * b * f]; };
  if (!d) return tinyMouse(o, P, acid);
  const body = 'M512 190C646 190 712 288 720 430C725 560 720 700 698 800H326C304 700 299 560 304 430C312 288 378 190 512 190Z';
  const pillow = 'M170 182C248 142 372 154 512 154S776 142 854 182C892 204 868 262 872 350S892 506 856 534C780 566 640 554 512 554S244 566 168 534C132 506 152 440 152 350S132 204 170 182Z';
  const onP = P.onLight;
  let g = `<defs><clipPath id="${id}c"><path d="${body}"/></clipPath><clipPath id="${id}p"><path d="${pillow}"/></clipPath></defs>`;
  if (o.bg !== null) g += `<rect x="-60" y="-60" width="1144" height="1144" fill="${o.bg || P.bg}"/>`;

  // pillow: the one big light shape, so the dark mouse reads at any size
  if (d) {
    g += `<path d="${pillow}" fill="${P.light}" ${acid ? '' : S()}/>`;
    if (d === 2) g += `<g clip-path="url(#${id}p)">${halftone(140, 140, 744, 430, 19, 45, (x, y) => Math.max(0, (x - 640) / 300) ** 1.6 * .8 + Math.max(0, (y - 430) / 170) ** 1.5 * .7, acid ? onP : P.dots)}</g>${acid ? '' : `<path d="${pillow}" fill="none" ${S()}/>`}`
      + `<path d="M204 222C226 242 244 252 268 256M210 494C230 474 246 462 268 458M820 222C800 242 782 252 758 256" fill="none" ${S(10, onP)}/>`;
  }
  // flexible cord, dashed like the family's limbs, ending in a pulled-out plug
  const cord = o.cord || 'M512 196C512 108 440 94 356 116C276 138 226 100 168 70', cw = d ? 40 : 60;
  if (d) {
    g += `<path d="${cord}" fill="none" ${S(cw + (acid ? 22 : 0), acid ? P.bg : P.line)}/><path d="${cord}" fill="none" ${S(cw)}/><path d="${cord}" fill="none" ${S(cw - 2 * Math.min(sw, 13), P.body)}/>`;
    if (d === 2) g += `<path d="${cord}" fill="none" stroke="${P.line}" stroke-width="7" stroke-dasharray="12 12"/>`;
    const plug = o.plug === undefined ? [160, 66, 207] : o.plug;
    if (plug) g += `<g transform="translate(${plug[0]} ${plug[1]}) rotate(${plug[2]})"><rect x="60" y="-23" width="54" height="46" rx="3" fill="${P.body}" ${S(sw - 1)}/><path d="M80 -7H96M80 9H96" ${S(8)}/><rect x="-14" y="-38" width="82" height="76" rx="10" fill="${P.body}" ${S()}/><path d="M12 -16V16M32 -16V16" ${S(8)}/></g>`;
  }
  // body
  g += `<path d="${body}" fill="${P.body}" ${acid && d ? S(sw * 2.6, P.bg) : S(d ? sw : sw)}/>`;
  if (d === 2) g += `<g clip-path="url(#${id}c)">${halftone(300, 190, 424, 460, 17, 45, (x, y) => Math.max(0, (y - 330) / 330) ** 1.3 * .55 + Math.max(0, (x - 600) / 130) * .3, P.dots, .5)}</g>`;
  g += `<path d="${body}" fill="none" ${S()}/>`;
  // button seam and wheel: the wheel is the accent
  g += `<path d="M512 196V244" fill="none" ${S()}/>`;
  if (d) g += `<rect x="468" y="244" width="88" height="138" rx="44" fill="${P.body}" ${S()}/><rect x="488" y="266" width="48" height="94" rx="24" fill="${P.accent}"/>` + (d === 2 ? `<path d="M494 292H530M494 313H530M494 334H530" ${S(7, P.body)}/>` : '');
  else g += `<rect x="462" y="250" width="100" height="150" rx="50" fill="${P.accent}"/>`;
  // ringed lens eyes with lids down, or open
  const open = o.eyes === 'open', lx = o.lookX ?? 0, ly = o.lookY ?? 0;
  const eye = (x, y, r, big) => {
    let e = `<circle cx="${x}" cy="${y}" r="${r}" fill="${P.body}" ${S()}/>`;
    if (big && d === 2 && open) e += `<circle cx="${x}" cy="${y}" r="${r - 20}" fill="${open && !acid ? P.light : P.body}" ${S(8)}/>`;
    if (open) return e + `<circle cx="${x + lx}" cy="${y + ly}" r="${r * .4}" fill="${P.line}"/><circle cx="${x + lx + r * .14}" cy="${y + ly - r * .14}" r="${r * .11}" fill="${P.body}"/>`;
    const k = r - 3;
    return e + `<path d="M${x - k} ${y + 2}Q${x} ${y + k * .9} ${x + k} ${y + 2}" fill="none" ${S(d === 2 ? 12 : sw)}/>` + (d === 2 && big ? `<path d="M${x - 26} ${y + 24}L${x - 31} ${y + 37}M${x} ${y + 30}V${y + 44}M${x + 26} ${y + 24}L${x + 31} ${y + 37}" ${S(7)}/>` : '');
  };
  if (d) g += eye(396, 402, 66, true) + eye(630, 402, 48, false);
  else if (o.eyes !== 'none') g += `<path d="M356 440Q402 500 448 440M576 440Q622 500 668 440" fill="none" ${S(36)}/>`;
  // speaker-grille mouth, rivets
  if (d === 2) g += `<path d="M468 466V494M490 466V494M512 466V494M534 466V494M556 466V494" ${S(8)}/><circle cx="350" cy="322" r="6" fill="${P.line}"/><circle cx="674" cy="322" r="6" fill="${P.line}"/>`;

  // quilt made of keys
  g += `<path d="${warpPath(rrPts(X0, top - 10, X1 - X0, bot - top + 80, 4), warp)}" fill="${P.base}"/>`;
  const letters = o.letters || ['DFJK', 'CVMN', 'XBGH'], y0 = top + (d ? 84 : 78), gap = d ? 20 : 34, kw = (X1 - X0 - gap * (cols + 1)) / cols, kh = o.keyH ?? (d ? kw * .82 : 200);
  for (let r = 0; r < rows; r++) for (let c = 0; c < cols; c++) {
    const x = X0 + gap + c * (kw + gap), y = y0 + r * (kh + gap); if (y > bot) continue;
    const ch = (letters[r % letters.length] || '')[c] || '', home = ch === 'F' || ch === 'J' || (!d && c === 1);
    const tone = home ? 2 : (c * 5 + r * 3) % 4;                       // 0 plain, 1 light dots, 2 accent, 3 solid light
    const face = home ? P.accent : acid ? (tone === 3 ? P.light : P.key) : tone === 3 ? '#E3A42B' : tone === 1 ? P.body : P.key;
    const txt = acid ? (home || tone === 3 ? P.onLight : P.line) : P.line, line = acid ? P.line : P.line;
    if (!d) { g += `<path d="${warpPath(rrPts(x, y, kw, kh, 24), warp)}" fill="${home ? P.accent : P.light}"/>`; continue; }
    const inner = warpPath(rrPts(x + 18, y + 10, kw - 36, kh - 44, 18), warp), cid = id + 'k' + r + '_' + c;
    g += `<path d="${warpPath(rrPts(x, y, kw, kh, 24), warp)}" fill="${acid ? P.key : home ? '#A63413' : P.keySide}" ${S(acid ? 10 : 12, line)}/><path d="${inner}" fill="${face}" ${S(acid ? 7 : 8, line)}/>`;
    if (d === 2 && acid && !home && tone === 1) g += `<clipPath id="${cid}"><path d="${inner}"/></clipPath><g clip-path="url(#${cid})">${halftone(x, y - 70, kw, kh + 80, 17, 45, (a, b) => Math.max(0, (b - y + 20) / kh) * .5, P.dots, .5)}</g>`;
    const q = warp(x + kw / 2, y + kh / 2 - 14);
    if (ch) g += `<text x="${q[0]}" y="${q[1] + (d === 2 ? 24 : 30)}" text-anchor="middle" font-family="Space Mono" font-weight="700" font-size="${d === 2 ? 88 : 108}" fill="${txt}" ${d === 2 && tone === 1 && acid ? `stroke="${P.key}" stroke-width="14" paint-order="stroke"` : ''}>${ch}</text>`;
    if (ch && home) { const b = warp(x + kw / 2, y + kh - 60); g += `<rect x="${b[0] - 30}" y="${b[1]}" width="60" height="12" rx="6" fill="${txt}"/>`; }
  }
  // turned-down sheet
  const fold = warpPath(rrPts(X0 - 10, top - 34, X1 - X0 + 20, d ? 82 : 78, 20), warp);
  g += `<path d="${fold}" fill="${P.light}" ${S(acid ? sw + 4 : sw, acid ? P.bg : P.line)}/>`;
  if (d === 2) { const n = 80, w = Array.from({ length: n + 1 }, (_, i) => warp(X0 + (X1 - X0) * i / n, top + 20)); g += `<path d="M${w.map(p => p.map(v => v.toFixed(1)).join(' ')).join('L')}" fill="none" stroke="${onP}" stroke-width="8" stroke-dasharray="24 17"/>`; }
  if (o.label) g += `<g transform="translate(${o.labelX ?? 736} ${o.labelY ?? 84}) rotate(${o.labelRot ?? 8}) scale(${o.labelScale || 7.4})">${hintSVG(o.label, { theme: o.theme || 'acid' })}</g>`;
  return g;
}

// 16 and 32 px: one light mouse, one accent wheel, one accent blanket with the homing bar. Redrawn, not shrunk.
function tinyMouse(o, P, acid) {
  const dark = acid ? '#060606' : P.line, face = o.eyes !== 'none';
  return `<rect x="-60" y="-60" width="1144" height="1144" fill="${P.bg}"/>`
    + `<path d="M512 150C690 150 772 270 778 430V760H246V430C252 270 334 150 512 150Z" fill="${P.light}"/>`
    + `<rect x="${face ? 452 : 436}" y="214" width="${face ? 120 : 152}" height="${face ? 190 : 230}" rx="60" fill="${P.accent}"/>`
    + (face ? `<path d="M300 440Q362 520 424 440M600 440Q662 520 724 440" fill="none" stroke="${dark}" stroke-width="44" stroke-linecap="round"/>` : '')
    + `<rect x="-60" y="590" width="1144" height="560" fill="${P.accent}"/><rect x="-60" y="560" width="1144" height="${face ? 40 : 60}" fill="${dark}"/>`
    + `<rect x="${face ? 392 : 372}" y="730" width="${face ? 240 : 280}" height="${face ? 64 : 84}" rx="32" fill="${dark}"/>`;
}

// Full-width bed: the quilt spans the canvas and the mouse sleeps at cx. k = scale of the 1024 art.
function bedSVG(W, H, { theme = 'acid', cx, foldY, k, label = 'ZZ', eyes, rows = 3, lookX, lookY }) {
  const tx = cx - 512 * k, ty = foldY - 620 * k, x0 = -tx / k - 30, x1 = (W - tx) / k + 30, n = Math.round((x1 - x0) / 268);
  const L = ["ASDFGHJKL;'\\", 'ZXCVBNM,./ZX', 'QWERTYUIOP[]'], mid = Math.round((512 - x0) / ((x1 - x0) / n)), off = (((4.5 - mid) % 12 + 12) % 12) | 0;
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" style="position:absolute;left:0;top:0"><g transform="translate(${tx} ${ty}) scale(${k})">`
    + mouseArt({ theme, bg: null, x0, x1, cols: n, rows, bottom: (H - ty) / k + 60, letters: L.map(s => Array.from({ length: n }, (_, i) => s[(i + off) % 12]).join('')), label, labelX: 742, labelY: 98, labelScale: 7, eyes, lookX, lookY }) + '</g></svg>';
}
