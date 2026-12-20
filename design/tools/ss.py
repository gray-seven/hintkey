#!/usr/bin/env python3
"""Supersampled stills: ss.py '[{file,out,w,h,scale(final),dark?}]' renders at 3x the final scale, then reduces."""
import json,sys,subprocess,pathlib,tempfile
from PIL import Image
R=pathlib.Path(__file__).resolve().parent.parent; a=json.loads(sys.argv[1]); T=pathlib.Path(tempfile.mkdtemp())
(T/'j.json').write_text(json.dumps([{**j,'out':f'{T}/{i}.png','scale':j.get('scale',1)*j.get('ss',3)} for i,j in enumerate(a)]))
subprocess.run(['node','tools/render.mjs',str(T/'j.json')],cwd=R,check=True)
for i,j in enumerate(a):
    s=j.get('scale',1); im=Image.open(T/f'{i}.png').convert('RGB').resize((int(j['w']*s),int(j['h']*s)),Image.LANCZOS)
    im.save(R/j['out'],**({'quality':92} if j['out'].endswith('jpg') else {'optimize':True}))
    (T/f'{i}.png').unlink()
