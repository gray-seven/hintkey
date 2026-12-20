// A fictional code-review app used as the backdrop for hints. Original UI, not a copy of a real product.
const APP_CSS=`
.app{--bg:#fff;--side:#EEF2F6;--line:#D9E0E8;--t:#1B2233;--t2:#5E6A80;--sel:#DCE8F7;--btn:#fff;--pri:#1F9D6B;--add:#E2F5EA;--del:#FDE7E4;
 width:980px;height:610px;border-radius:12px;background:var(--bg);color:var(--t);font:13px/1.35 system-ui,sans-serif;position:relative;overflow:hidden;display:grid;grid-template:46px 1fr/206px 268px 1fr;box-shadow:0 0 0 1px rgba(17,23,41,.25),0 18px 50px rgba(17,23,41,.28);text-align:left}
.app.dark{--bg:#1C1C1E;--side:#141415;--line:#343436;--t:#F1F1F2;--t2:#9C9CA3;--sel:#37373B;--btn:#2B2B2E;--pri:#1F8A60;--add:#1B3527;--del:#42242A;box-shadow:0 0 0 1px #4A4A4D,0 18px 50px rgba(0,0,0,.6)}
.app *{box-sizing:border-box}.app .side{grid-row:1/3;background:var(--side);border-right:1px solid var(--line);padding:14px 10px}
.app .tl{display:flex;gap:8px;padding:0 6px 18px}.app .tl i{width:12px;height:12px;border-radius:9px;background:#FF5F57}.app .tl i+i{background:#FEBC2E}.app .tl i+i+i{background:#28C840}
.app .nav{padding:6px 10px 6px 15px;border-radius:6px;display:flex;justify-content:space-between;margin-bottom:1px}.app .nav b{font-weight:500;color:var(--t2);font-size:12px}.app .nav.on{background:var(--sel);font-weight:600}
.app .cap{font-size:11px;font-weight:600;color:var(--t2);padding:14px 15px 5px}
.app .bar{grid-column:2/4;border-bottom:1px solid var(--line);display:flex;align-items:center;gap:8px;padding:0 14px}
.app .b{border:1px solid var(--line);background:var(--btn);border-radius:6px;padding:4px 11px;font-weight:500;white-space:nowrap}.app .b.p{background:var(--pri);border-color:var(--pri);color:#fff;font-weight:600}
.app .search{flex:1;border:1px solid var(--line);border-radius:6px;padding:4px 10px;color:var(--t2);background:var(--btn)}
.app .list{border-right:1px solid var(--line);overflow:hidden}.app .row{padding:11px 14px 11px 17px;border-bottom:1px solid var(--line)}.app .row.on{background:var(--sel)}.app .row strong{display:block;font-weight:600;margin-bottom:2px}.app .row span{color:var(--t2);font-size:12px}
.app .det{padding:18px 20px;overflow:hidden}.app h3{margin:0 0 6px;font-size:18px;letter-spacing:-.01em}.app .meta{color:var(--t2);margin-bottom:14px}.app .tabs{display:flex;gap:18px;border-bottom:1px solid var(--line);margin-bottom:14px}.app .tabs div{padding:6px 1px 8px}.app .tabs .on{font-weight:600;box-shadow:inset 0 -2px var(--t)}
.app .diff{border:1px solid var(--line);border-radius:8px;overflow:hidden;font:12px/21px ui-monospace,"SF Mono",Menlo,monospace;margin-bottom:14px}.app .diff header{padding:5px 12px;background:var(--side);border-bottom:1px solid var(--line);display:flex;justify-content:space-between}.app .diff p{margin:0;padding:0 12px;white-space:pre}.app .add{background:var(--add)}.app .del{background:var(--del)}
.app .acts{display:flex;gap:8px}`;
function appHTML(dark){const n=(t,c,on)=>`<div class="nav ${on?'on':''}" data-h="${t}"><span>${t}</span><b>${c}</b></div>`,r=(t,s,on)=>`<div class="row ${on?'on':''}" data-h="${t}"><strong>${t}</strong><span>${s}</span></div>`;
 return `<div class="app ${dark?'dark':''}"><div class="side"><div class="tl"><i data-h="Close"></i><i></i><i></i></div>${n('Inbox','12')}${n('Reviews','4',1)}${n('Mentions','2')}${n('Drafts','')}<div class="cap">Repositories</div>${n('kestrel','9')}${n('tidepool','3')}${n('lanternfish','1')}${n('plotter','')}<div class="cap">Saved</div>${n('Needs tests','6')}${n('Stale','14')}</div>
 <div class="bar"><div class="search" data-h="Search">Search reviews</div><div class="b" data-h="Filter">Filter</div><div class="b" data-h="Sort">Sort</div><div class="b" data-h="New review">New review</div></div>
 <div class="list">${r('Cache the glyph atlas','kestrel · 12 min ago',1)}${r('Drop the retry loop','tidepool · 1 h ago')}${r('Parse hotkeys once','kestrel · 3 h ago')}${r('Fix scroll on display 2','plotter · yesterday')}${r('Rename Walker to Crawler','kestrel · yesterday')}${r('Bump the deploy target','lanternfish · Mon')}${r('Trim launch time','tidepool · Mon')}${r('Docs: build from source','plotter · Sun')}</div>
 <div class="det"><h3>Cache the glyph atlas</h3><div class="meta">mira wants to merge 3 commits into main</div><div class="tabs"><div data-h="Conversation">Conversation</div><div data-h="Commits">Commits</div><div class="on" data-h="Files">Files</div></div>
 <div class="diff"><header><span data-h="Atlas.swift">Atlas.swift</span><span data-h="Viewed">Viewed</span></header><p>func glyph(_ c: Character) -&gt; CGImage {</p><p class="del">-   render(c, at: scale)</p><p class="add">+   if let hit = cache[c] { return hit }</p><p class="add">+   let g = render(c, at: scale)</p><p class="add">+   cache[c] = g</p><p class="add">+   return g</p><p>}</p></div>
 <div class="diff"><header><span data-h="Walker.swift">Walker.swift</span><span data-h="Viewed ">Viewed</span></header><p>let roles: Set = [.button, .link]</p><p class="add">+   .union([.checkBox, .popUpButton])</p></div>
 <div class="acts"><div class="b p" data-h="Merge">Merge</div><div class="b" data-h="Approve">Approve</div><div class="b" data-h="Request changes">Request changes</div></div></div></div>`}
// Two-letter, prefix-free codes over the home row first.
function hintCodes(n,chars='FJDKSLAGH'){const o=[];for(const a of chars)for(const b of chars)o.push(a+b);
  // spread first letters so one key removes most labels
  o.sort((x,y)=>(chars.indexOf(x[1])-chars.indexOf(y[1]))||(chars.indexOf(x[0])-chars.indexOf(y[0])));return o.slice(0,n)}
// Placement rule: centred on the target's leading edge. Bare text and controls under 30 pt tall get the
// top-leading corner instead, so the title stays readable. Nudged right on collision, clamped to the screen.
function placeHints(root,scale=1,size='medium'){const R=root.getBoundingClientRect(),els=[...root.querySelectorAll('[data-h]')],codes=hintCodes(els.length),done=[];
  return els.map((e,i)=>{const b=e.getBoundingClientRect(),z=hintSize(codes[i],size),box={x:(b.left-R.left)/scale,y:(b.top-R.top)/scale,w:b.width/scale,h:b.height/scale};
    const lead=e.matches('.nav,.row'),bare=e.matches('span');
    let x=box.x-z.w/2,y=lead?box.y+(Math.min(box.h,38)-z.h)/2:box.y-z.h*(bare?.72:.5);
    for(const d of done)if(Math.abs(d.x-x)<z.w+2&&Math.abs(d.y-y)<z.h+2)x=d.x+z.w+3;done.push({x,y});
    return{code:codes[i],name:e.dataset.h,x,y,w:z.w,h:z.h,el:e,box}})}
