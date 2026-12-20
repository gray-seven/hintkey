#!/usr/bin/env python3
"""Hero images, social preview, 10 s demo GIF and its storyboard. Needs Pillow and ffmpeg."""
import json, pathlib, shutil, subprocess, sys, tempfile
from PIL import Image, ImageDraw, ImageFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
FPS, SECONDS = 15, 10
TMP = pathlib.Path(tempfile.mkdtemp())


def render(jobs):
    (TMP / 'j.json').write_text(json.dumps(jobs))
    subprocess.run(['node', 'tools/render.mjs', str(TMP / 'j.json')], cwd=ROOT, check=True)


def stills():
    subprocess.run([sys.executable, 'tools/ss.py', json.dumps([
        dict(file='hero/hero.html?t=acid', out='hero/hero-dark.png', w=1600, h=900, ss=2),
        dict(file='hero/hero.html?t=poster', out='hero/hero-light.png', w=1600, h=900, ss=2),
        dict(file='hero/hero.html?t=acid&v=social', out='hero/social-preview.png', w=1280, h=640, ss=2),
    ])], cwd=ROOT, check=True)


def demo():
    frames = TMP / 'frames'
    render([dict(file='hero/demo.html', w=960, h=600, scale=1, frames=dict(n=FPS * SECONDS, fps=FPS, dir=str(frames)))])
    palette = 'split[a][b];[a]palettegen=max_colors=96:stats_mode=diff[p];[b][p]paletteuse=dither=none:diff_mode=rectangle'
    source = ['ffmpeg', '-y', '-loglevel', 'error', '-framerate', str(FPS), '-i', str(frames / '%04d.png')]
    subprocess.run(source + ['-filter_complex', palette, str(ROOT / 'hero/demo.gif')], check=True)
    shots = [0.5, 1.3, 2.5, 3.3, 5.0, 6.0, 7.5, 9.0]
    notes = ['0.0  Idle window', '1.0  ⌃⌥F: labels appear in 60 ms', '2.3  G: others vanish, bar moves on', '3.0  J: label presses, row opens',
             '4.7  Hold ⇧: corners fold', '5.6  HJ: context menu', '6.5  ⌃⌥/: search, then ↩', '8.5  End card, loop']
    sheet = Image.new('RGB', (4 * 480 + 100, 2 * 350 + 40), '#101011')
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.truetype('/System/Library/Fonts/Menlo.ttc', 16)
    for i, (second, note) in enumerate(zip(shots, notes)):
        x, y = 20 + i % 4 * 500, 20 + i // 4 * 350
        sheet.paste(Image.open(frames / f'{int(second * FPS):04d}.png').convert('RGB').resize((480, 300), Image.LANCZOS), (x, y))
        draw.text((x, y + 308), note, fill='#F3EFE6', font=font)
    sheet.save(ROOT / 'hero/storyboard.png', optimize=True)


if __name__ == '__main__':
    what = sys.argv[1:] or ['stills', 'demo']
    for name in what:
        dict(stills=stills, demo=demo)[name]()
    shutil.rmtree(TMP)
