"""Puts every frame of an animation into the rounded box drawn by frame-images.js.

Usage: frame-gif.py <box.png> <in.gif> <out.gif> <x> <y>
<box.png> is the box with its caption and a white hole where the animation goes; (x, y) is the
hole's top-left corner. Outside the box stays transparent.
"""
import sys
from PIL import Image, ImageDraw, ImageSequence

box_path, src_path, out_path, x, y = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4]), int(sys.argv[5])
box = Image.open(box_path).convert("RGBA")
src = Image.open(src_path)
w, h = src.size

# Rounded corners for the animation, matching the 8 px radius of the stills.
mask = Image.new("L", (w, h), 0)
ImageDraw.Draw(mask).rounded_rectangle([0, 0, w - 1, h - 1], radius=8, fill=255)

frames, durations = [], []
for frame in ImageSequence.Iterator(src):
    durations.append(frame.info.get("duration", 83))
    canvas = box.copy()
    canvas.paste(frame.convert("RGBA"), (x, y), mask)
    frames.append(canvas)

# One palette for every frame (taken from a sample of them), with index 255 kept for transparency.
sample = Image.new("RGB", (box.width, box.height * min(len(frames), 12)), "white")
for i, f in enumerate(frames[:: max(1, len(frames) // 12)][:12]):
    sample.paste(f.convert("RGB"), (0, box.height * i))
palette = sample.quantize(colors=255, method=Image.Quantize.MEDIANCUT)

out = []
for f in frames:
    q = f.convert("RGB").quantize(palette=palette, dither=Image.Dither.NONE)
    clear = f.getchannel("A").point(lambda a: 255 if a < 128 else 0)
    q.paste(255, (0, 0), clear)
    out.append(q)
out[0].save(out_path, save_all=True, append_images=out[1:], duration=durations, loop=0,
            transparency=255, disposal=1, optimize=True)
print(out_path, len(out), "frames")
