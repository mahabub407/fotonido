"""Draws the Keep My Photos icon at every size Android and iPhone need. Run from the repo root."""
import glob
import os
from PIL import Image, ImageDraw

GREEN = (15, 118, 110)


def icon(size, rounded):
    s = 1024
    im = Image.new("RGBA", (s, s), (0, 0, 0, 0) if rounded else GREEN + (255,))
    d = ImageDraw.Draw(im)
    if rounded:
        d.rounded_rectangle([0, 0, s - 1, s - 1], radius=220, fill=GREEN)
    # camera body
    d.rounded_rectangle([210, 330, 814, 770], radius=70, fill="white")
    d.polygon([(380, 330), (430, 250), (594, 250), (644, 330)], fill="white")
    # lens with a tick
    d.ellipse([382, 420, 642, 680], fill=GREEN)
    d.line([(450, 552), (500, 602), (586, 500)], fill="white", width=34, joint="curve")
    out = im.resize((size, size), Image.LANCZOS)
    if not rounded:
        out = out.convert("RGB")  # the App Store refuses icons with transparency
    return out


root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
res = os.path.join(root, "phone-app", "android", "app", "src", "main", "res")
for folder, px in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
    icon(px, True).save(os.path.join(res, f"mipmap-{folder}", "ic_launcher.png"))
for p in glob.glob(os.path.join(root, "phone-app", "ios", "Runner", "Assets.xcassets", "AppIcon.appiconset", "*.png")):
    w = Image.open(p).size[0]
    icon(w, False).save(p)
icon(512, True).save(os.path.join(root, "docs", "icon.png")) if os.path.isdir(os.path.join(root, "docs")) else None
print("icons written")
