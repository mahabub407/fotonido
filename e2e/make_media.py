"""Makes test photos and videos for e2e.mjs. Needs Pillow and ffmpeg.
Usage: python3 make_media.py /tmp/kmp-e2e"""
import os
import random
import subprocess
import sys

from PIL import Image, ImageDraw

root = sys.argv[1] if len(sys.argv) > 1 else "/tmp/kmp-e2e"
media, media2 = os.path.join(root, "media"), os.path.join(root, "media2")
os.makedirs(media, exist_ok=True)
os.makedirs(media2, exist_ok=True)
random.seed(1)
for i in range(1, 13):
    im = Image.new("RGB", (2400, 1800), tuple(random.randint(0, 255) for _ in range(3)))
    d = ImageDraw.Draw(im)
    for _ in range(400):
        x, y = random.randint(0, 2400), random.randint(0, 1800)
        d.ellipse([x, y, x + random.randint(20, 300), y + random.randint(20, 300)],
                  fill=tuple(random.randint(0, 255) for _ in range(3)))
    im.save(os.path.join(media, f"IMG_{1000 + i}.jpg"), quality=92)
ff = ["ffmpeg", "-loglevel", "error", "-y"]
subprocess.run(ff + ["-f", "lavfi", "-i", "testsrc2=size=1920x1080:rate=30", "-f", "lavfi", "-i", "sine=frequency=440",
                     "-t", "25", "-c:v", "libx264", "-b:v", "8M", "-pix_fmt", "yuv420p", "-c:a", "aac",
                     os.path.join(media, "VID_2001.mp4")], check=True)
# A big, noisy video, so the test can stop the computer in the middle of it.
subprocess.run(ff + ["-f", "lavfi", "-i", "nullsrc=s=1280x720:r=30,geq=random(1)*255:128:128", "-t", "20",
                     "-c:v", "libx264", "-preset", "ultrafast", "-b:v", "40M", "-pix_fmt", "yuv420p",
                     os.path.join(media2, "VID_2002.mp4")], check=True)
print("test media in", root)
