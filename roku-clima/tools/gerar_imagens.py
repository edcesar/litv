"""Gera o ícone e a tela de abertura do app (rodar: python3 tools/gerar_imagens.py)."""
import math
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

OUT = Path(__file__).resolve().parent.parent / "images"
FONT_BOLD = "/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf"
FONT_REG = "/usr/share/fonts/truetype/noto/NotoSans-Regular.ttf"

TOP = (11, 30, 51)        # 0x0B1E33, mesmo fundo do app
BOTTOM = (22, 58, 95)
SUN = (255, 212, 121)     # 0xFFD479, mesmo amarelo do app
CLOUD = (255, 255, 255)
SUBTLE = (159, 180, 204)  # 0x9FB4CC

SS = 4  # desenha em 4x e reduz, para bordas suaves


def gradient(w, h):
    img = Image.new("RGB", (w, h))
    px = img.load()
    for y in range(h):
        t = y / (h - 1)
        c = tuple(round(a + (b - a) * t) for a, b in zip(TOP, BOTTOM))
        for x in range(w):
            px[x, y] = c
    return img


def draw_art(d, cx, cy, s):
    """Sol com raios atrás de uma nuvem; s = raio do sol."""
    sx, sy = cx + s * 0.55, cy - s * 0.45
    for i in range(8):
        a = math.radians(i * 45 + 22.5)
        r1, r2 = s * 1.3, s * 1.75
        d.line([(sx + r1 * math.cos(a), sy + r1 * math.sin(a)),
                (sx + r2 * math.cos(a), sy + r2 * math.sin(a))],
               fill=SUN, width=max(1, round(s * 0.2)))
    d.ellipse([sx - s, sy - s, sx + s, sy + s], fill=SUN)
    # nuvem: base arredondada + três bolhas
    w, h = s * 3.4, s * 1.1
    left, base = cx - w / 2 - s * 0.3, cy + s * 0.9
    d.rounded_rectangle([left, base - h, left + w, base], radius=h / 2, fill=CLOUD)
    for bx, by, br in [(0.30, 0.95, 0.62), (0.58, 1.25, 0.85), (0.82, 0.80, 0.50)]:
        x, y, r = left + w * bx, base - s * by, s * br
        d.ellipse([x - r, y - r, x + r, y + r], fill=CLOUD)


def render(w, h, art_cx, art_cy, sun_r, texts):
    img = gradient(w * SS, h * SS)
    d = ImageDraw.Draw(img)
    draw_art(d, art_cx * SS, art_cy * SS, sun_r * SS)
    for text, font_path, size, color, y in texts:
        font = ImageFont.truetype(font_path, size * SS)
        d.text((w * SS / 2, y * SS), text, font=font, fill=color, anchor="mm")
    return img.resize((w, h), Image.LANCZOS)


def icon(w, h):
    k = w / 540
    return render(w, h, w / 2, h * 0.40, 58 * k,
                  [("Clima SP", FONT_BOLD, round(64 * k), CLOUD, h * 0.80)])


def splash(w, h):
    k = w / 1920
    return render(w, h, w / 2, h * 0.40, 120 * k,
                  [("Clima SP", FONT_BOLD, round(110 * k), CLOUD, h * 0.68),
                   ("São Paulo", FONT_REG, round(48 * k), SUBTLE, h * 0.77)])


OUT.mkdir(exist_ok=True)
icon(540, 405).save(OUT / "icon_fhd.png")
icon(290, 218).save(OUT / "icon_hd.png")
splash(1920, 1080).save(OUT / "splash_fhd.png")
splash(1280, 720).save(OUT / "splash_hd.png")
print("imagens geradas em", OUT)
