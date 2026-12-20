// Deterministic model of the overlay. Used by the prototype (live keys) and the GIF (scripted keys).
// State in, DOM out: demo.set({on,typed,mode,query,sel,menu,merged,press,t}) where t = ms since hints appeared.
class Demo{
  constructor(root,o={}){this.root=root;this.o=o;root.innerHTML=appHTML(o.dark);this.hints=placeHints(root,o.scale||1,o.size);this.layer=document.createElement('div');this.layer.style.cssText='position:absolute;inset:0;z-index:5';root.append(this.layer);
    this.menu=document.createElement('div');this.menu.className='ctx';this.menu.innerHTML=['Mark as read','Copy link','Assign to me','Close review'].map((x,i)=>`<div class="${i==1?'on':''}">${x}</div>`).join('');root.append(this.menu);
    this.bar=document.createElement('div');this.bar.className='sbar';root.append(this.bar)}
  matches(s){const q=(s.query||'').toLowerCase();return this.hints.filter(h=>q?h.name.toLowerCase().includes(q):h.code.startsWith(s.typed||''))}
  set(s){const R=this.root,q=n=>[...R.querySelectorAll('[data-h]')].find(e=>e.dataset.h===n);
    R.querySelectorAll('.row').forEach(e=>e.classList.toggle('on',e.dataset.h===(s.sel||'Cache the glyph atlas')));
    R.querySelector('h3').textContent=s.sel||'Cache the glyph atlas';
    const m=q('Merge');m.textContent=s.merged?'Merged':'Merge';
    this.menu.style.display=s.menu?'block':'none';if(s.menu){const h=this.hints.find(h=>h.name===s.menu);this.menu.style.left=h.box.x+70+'px';this.menu.style.top=h.box.y+26+'px'}
    this.bar.style.display=s.query!==undefined?'flex':'none';this.bar.innerHTML=`<span>${s.query||''}<i></i></span><b>${s.query?this.matches(s).length?'1 of '+this.matches(s).length:'No match':''}</b>`;
    this.layer.innerHTML='';if(!s.on)return;
    const A=window.TOKENS.motion.appear,p=Math.min(1,(s.t??1e3)/A.ms),e=1-(1-p)**3;this.layer.style.opacity=(s.fade??1)*e;
    const hit=this.matches(s);for(const h of hit){const el=hintEl(h.code,h.x,h.y+A.fromOffsetY*(1-e)+(s.press===h.name?1.5:0),{theme:this.o.theme||'acid',size:this.o.size,typed:(s.typed||'').length,mode:s.mode});
      if(s.query){const b=document.createElement('div');b.style.cssText=`position:absolute;left:${h.box.x-3}px;top:${h.box.y-3}px;width:${h.box.w+6}px;height:${h.box.h+6}px;border:2.5px solid #FF2D8A;outline:1.5px solid #060606;border-radius:5px;box-shadow:inset 0 0 0 1.5px #060606`;this.layer.append(b)}
      this.layer.append(el)}}
}
const DEMO_CSS=`.ctx{position:absolute;z-index:7;background:#fff;border-radius:8px;padding:5px;box-shadow:0 0 0 .5px rgba(0,0,0,.3),0 8px 26px rgba(17,23,41,.3);font:13px system-ui;width:160px;color:#1B2233}.ctx div{padding:4px 10px;border-radius:5px}.ctx .on{background:#2B5FD0;color:#fff}
.sbar{position:absolute;z-index:8;left:50%;bottom:40px;width:440px;margin-left:-220px;height:48px;border-radius:4px;background:#060606;color:#fff;align-items:center;justify-content:space-between;padding:0 16px;box-sizing:border-box;font:700 18px "Space Mono";box-shadow:0 0 0 1px #F3EFE6,0 0 0 1.5px #060606,0 12px 30px rgba(0,0,0,.35)}.sbar i{display:inline-block;width:11px;height:3px;border-radius:2px;background:#FF2D8A;margin-left:3px;vertical-align:-3px}.sbar b{font:400 13px "Space Mono";color:#B5B0A7}`;
