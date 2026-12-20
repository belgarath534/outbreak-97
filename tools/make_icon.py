"""Draws the app icon: a boarded-up window at night with a hand pushing through, and a red 97."""
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import os, random
S = 1024
img = Image.new("RGB", (S, S), (8, 6, 8))
d = ImageDraw.Draw(img)
for y in range(S):
    t = y / S
    d.line([(0, y), (S, y)], fill=(int(10 + 30 * t), int(6 + 4 * t), int(10 + 6 * t)))
# Window frame and dark glass.
d.rectangle([170, 120, 854, 760], fill=(40, 30, 24))
d.rectangle([210, 160, 814, 720], fill=(14, 18, 26))
d.ellipse([560, 200, 700, 340], fill=(200, 200, 170))  # moon through the window
d.ellipse([590, 190, 720, 320], fill=(14, 18, 26))
# A pale hand reaching through a gap.
d.polygon([(420, 420), (470, 330), (500, 330), (490, 420), (520, 320), (550, 322), (530, 430),
           (565, 350), (592, 356), (565, 450), (600, 400), (620, 415), (580, 520), (430, 540)], fill=(150, 160, 140))
# Planks nailed across.
random.seed(4)
for y0, tilt in [(230, -40), (470, 30), (620, -25)]:
    plank = [(150, y0), (874, y0 + tilt), (874, y0 + tilt + 85), (150, y0 + 85)]
    d.polygon(plank, fill=(120, 82, 48))
    for _ in range(14):
        x = random.randint(160, 860)
        d.line([(x, y0 + 10 + tilt * (x - 150) / 724), (x + 60, y0 + 14 + tilt * (x - 150) / 724)], fill=(95, 62, 34), width=3)
    for x in (190, 834):
        yy = y0 + 42 + tilt * (x - 150) / 724
        d.ellipse([x - 9, yy - 9, x + 9, yy + 9], fill=(70, 70, 70))
# Blood smear.
d.polygon([(600, 520), (640, 520), (630, 700), (612, 700)], fill=(110, 10, 10))
font = None
for f in ["/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", "/usr/share/fonts/dejavu/DejaVuSans-Bold.ttf"]:
    if os.path.exists(f):
        font = ImageFont.truetype(f, 260)
text = "97"
glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
gd = ImageDraw.Draw(glow)
gd.text((S // 2, 880), text, font=font, fill=(255, 30, 20, 255), anchor="mm")
img.paste(glow.filter(ImageFilter.GaussianBlur(18)), (0, 0), glow.filter(ImageFilter.GaussianBlur(18)))
d = ImageDraw.Draw(img)
d.text((S // 2, 880), text, font=font, fill=(220, 25, 20), anchor="mm")
out = os.path.join(os.path.dirname(__file__), "..", "Outbreak97", "Resources", "Assets.xcassets", "AppIcon.appiconset", "icon-1024.png")
img.save(out)
print("wrote", out)
