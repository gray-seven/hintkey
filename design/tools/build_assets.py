#!/usr/bin/env python3
"""App assets: onboarding and empty-state art (xcassets, light and dark) and static display fonts. Needs Pillow and fontTools."""
import json, pathlib, shutil, subprocess, tempfile
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
XC = ROOT / 'icon/Assets.xcassets'
INFO = {'author': 'xcode', 'version': 1}


def art():
    jobs = []
    for view, name, w, h in (('awake', 'MouseAwake', 240, 470), ('asleep', 'MouseAsleep', 240, 470), ('empty', 'MouseEmpty', 640, 160)):
        folder = XC / f'{name}.imageset'
        shutil.rmtree(folder, ignore_errors=True)
        folder.mkdir(parents=True)
        images = []
        for theme, dark in (('poster', False), ('acid', True)):
            for scale in (1, 2):
                file = f"{name}{'-dark' if dark else ''}{'@2x' if scale == 2 else ''}.png"
                jobs.append(dict(file=f'ui/art.html?v={view}&t={theme}', out=str(folder / file), w=w, h=h, scale=scale, transparent=view == 'empty'))
                image = dict(filename=file, idiom='mac', scale=f'{scale}x')
                if dark:
                    image['appearances'] = [dict(appearance='luminosity', value='dark')]
                images.append(image)
        (folder / 'Contents.json').write_text(json.dumps(dict(images=images, info=INFO), indent=2))
    with tempfile.TemporaryDirectory() as tmp:
        path = pathlib.Path(tmp) / 'jobs.json'
        path.write_text(json.dumps(jobs))
        subprocess.run(['node', 'tools/render.mjs', str(path)], cwd=ROOT, check=True)


def fonts():
    for source, axes, family in (('Archivo-VF', dict(wght=900, wdth=125), 'HK Display Dark'), ('Unbounded', dict(wght=800), 'HK Display Light')):
        font = instantiateVariableFont(TTFont(ROOT / f'system/fonts/{source}.ttf'), axes)
        postscript = family.replace(' ', '') + '-Regular'
        for name_id, value in ((1, family), (2, 'Regular'), (3, postscript), (4, family), (6, postscript)):
            font['name'].setName(value, name_id, 3, 1, 0x409)
        for name_id in (16, 17, 21, 22, 25):
            font['name'].removeNames(nameID=name_id)
        font.save(ROOT / f'system/fonts/{postscript}.ttf')
        print(postscript)


if __name__ == '__main__':
    art()
    fonts()
