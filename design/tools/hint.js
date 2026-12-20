// Reference renderer for the hint label. Mirrors tokens/HintLabelPainter.swift.
// hintSVG('FJ',{theme,size,typed,mode}) -> <g> whose origin is the body's top-left corner.
// mode: click (bar) | right (bar + folded corner) | double (two bars) | move (dot)
function hintSVG(text,o={}){
  const T=window.TOKENS,th=T.theme[o.theme||'acid'],L=T.label,s=L.size[o.size||'medium'],hc=o.theme==='contrast';
  const typed=o.typed||0,mode=o.mode||'click',k=L.keyline[hc?'contrast':'normal'],h=L.halo[hc?'contrast':'normal'];
  const w=s.padX*2+s.advance*text.length,H=s.height,r=s.radius,id='h'+(hintSVG.n=(hintSVG.n||0)+1);
  const rr=(d,f,x='')=>`<rect x="${-d}" y="${-d}" width="${w+2*d}" height="${H+2*d}" rx="${r+d}" fill="${f}" ${x}/>`;
  let g='';
  if(th.shadowAlpha)g+=`<filter id="${id}" x="-50%" y="-50%" width="200%" height="220%"><feGaussianBlur stdDeviation="${L.shadow.blur/2}"/></filter>`+rr(k+h,'#000000',`opacity="${th.shadowAlpha}" transform="translate(0 ${L.shadow.y})" filter="url(#${id})"`);
  g+=rr(k+h,th.halo)+rr(k,th.keyline)+rr(0,th.body);
  [...text].forEach((c,i)=>{const cx=s.padX+s.advance*(i+.5);
    g+=`<text x="${cx}" y="${s.baseline}" text-anchor="middle" font-family="Space Mono" font-weight="700" font-size="${s.font}" fill="${i<typed?th.typed:th.text}">${c}</text>`});
  const ax=s.padX+s.advance*(Math.min(typed,text.length-1)+.5),by=H-L.barBottomInset-s.barH;
  const bar=(x,y,W,Hh)=>`<rect x="${x}" y="${y}" width="${W}" height="${Hh}" rx="${Math.min(W,Hh)/2}" fill="${th.bar}"/>`;
  // right click: normal bar plus a folded corner, the context-menu corner
  if(mode==='right'){const f=s.barH*2.6+1;g+=`<path d="M${w} ${H-f}V${H-r}A${r} ${r} 0 0 1 ${w-r} ${H}H${w-f}Z" fill="${th.bar}"/>`+bar(ax-s.barW/2,by,s.barW,s.barH)}
  else if(mode==='double')g+=bar(ax-s.barW/2,by+.9,s.barW,s.barH*.72)+bar(ax-s.barW/2,by-s.barH*.72-.1,s.barW,s.barH*.72);
  else if(mode==='move')g+=`<circle cx="${ax}" cy="${by+s.barH/2}" r="${s.barH*.75}" fill="${th.bar}"/>`;
  else g+=bar(ax-s.barW/2,by,s.barW,s.barH);
  return g;
}
function hintSize(text,size='medium'){const s=window.TOKENS.label.size[size];return{w:s.padX*2+s.advance*text.length,h:s.height}}
// DOM helper: absolutely positioned label, body top-left at x,y.
function hintEl(text,x,y,o={}){const z=hintSize(text,o.size),m=8,e=document.createElement('div');e.className='hint';
  e.style.cssText=`position:absolute;left:${x-m}px;top:${y-m}px;width:${z.w+2*m}px;height:${z.h+2*m}px;pointer-events:none`;
  e.innerHTML=`<svg width="${z.w+2*m}" height="${z.h+2*m}" style="display:block;overflow:visible"><g transform="translate(${m} ${m})">${hintSVG(text,o)}</g></svg>`;return e}
