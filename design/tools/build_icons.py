#!/usr/bin/env python3
"""Renders the app icon and menu bar icons. Each size is drawn at 4x (1024: 2x) then reduced, so edges stay clean."""
import json, subprocess, pathlib, shutil, tempfile
from PIL import Image
R=pathlib.Path(__file__).resolve().parent.parent; T=pathlib.Path(tempfile.mkdtemp())
sizes=[1024,512,256,128,64,32,16]; det=lambda p:2 if p>=256 else 1 if p>=64 else 0
jobs=[dict(file=f'icon/one.html?px={p}&d={det(p)}',out=f'{T}/{p}.png',w=p,h=p,scale=2 if p==1024 else 4,transparent=True) for p in sizes]
for k in ('idle','active','off'):
    for s in (1,2,3): jobs.append(dict(file=f'icon/one.html?px=18&mb={k}',out=f'{T}/mb-{k}-{s}.png',w=18,h=18,scale=s*8,transparent=True))
(T/'j.json').write_text(json.dumps(jobs)); subprocess.run(['node','tools/render.mjs',str(T/'j.json')],cwd=R,check=True)
out=R/'icon/png'; out.mkdir(exist_ok=True)
for p in sizes: Image.open(T/f'{p}.png').resize((p,p),Image.LANCZOS).save(out/f'icon-{p}.png')
xc=R/'icon/Assets.xcassets'; [shutil.rmtree(xc/d,ignore_errors=True) for d in ('AppIcon.appiconset','MenuBarIdle.imageset','MenuBarActive.imageset','MenuBarOff.imageset')]; (xc/'AppIcon.appiconset').mkdir(parents=True)
info={"info":{"author":"xcode","version":1}}; (xc/'Contents.json').write_text(json.dumps(info,indent=2))
iset=R/'icon/AppIcon.iconset'; shutil.rmtree(iset,ignore_errors=True); iset.mkdir(); im=[]
for p in (16,32,128,256,512):
    for s in (1,2):
        n=f"icon_{p}x{p}{'@2x' if s==2 else ''}.png"
        for d in (iset,xc/'AppIcon.appiconset'): shutil.copy(out/f'icon-{p*s}.png',d/n)
        im.append(dict(filename=n,idiom='mac',scale=f'{s}x',size=f'{p}x{p}'))
(xc/'AppIcon.appiconset/Contents.json').write_text(json.dumps({"images":im,**info},indent=2))
subprocess.run(['iconutil','-c','icns',str(iset),'-o',str(R/'icon/AppIcon.icns')],check=True); shutil.rmtree(iset)
for k,n in (('idle','MenuBarIdle'),('active','MenuBarActive'),('off','MenuBarOff')):
    d=xc/f'{n}.imageset'; d.mkdir(); ims=[]
    for s in (1,2,3):
        f=f"{n}{'' if s==1 else f'@{s}x'}.png"; Image.open(T/f'mb-{k}-{s}.png').resize((18*s,18*s),Image.LANCZOS).save(d/f); ims.append(dict(filename=f,idiom='universal',scale=f'{s}x'))
    (d/'Contents.json').write_text(json.dumps({"images":ims,**info,"properties":{"template-rendering-intent":"template"}},indent=2))
shutil.rmtree(T); print('icons ok')
