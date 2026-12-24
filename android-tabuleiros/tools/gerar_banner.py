#!/usr/bin/env python3
"""Gera banner.png (320x180) e icon.png (192x192) para o Android TV
a partir da arte do app Roku (card_draughts.png / card_chess.png)."""
import os
from PIL import Image, ImageDraw, ImageFont

AQUI = os.path.dirname(os.path.abspath(__file__))
RAIZ = os.path.dirname(AQUI)
ROKU = os.path.expanduser("~/workspace/tv/roku-lidraughts/images")
FONTE = "/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf"
FUNDO = (0x26, 0x24, 0x21, 255)
SAIDA = os.path.join(RAIZ, "app", "res", "drawable-xhdpi")


def carta(nome, lado):
    im = Image.open(os.path.join(ROKU, nome)).convert("RGBA")
    im = im.resize((lado, lado), Image.LANCZOS)
    mask = Image.new("L", (lado, lado), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, lado - 1, lado - 1), radius=max(4, lado // 10), fill=255)
    out = Image.new("RGBA", (lado, lado), (0, 0, 0, 0))
    out.paste(im, (0, 0), mask)
    return out


def fonte_que_cabe(draw, texto, largura, tam):
    while tam > 8:
        f = ImageFont.truetype(FONTE, tam)
        if draw.textlength(texto, font=f) <= largura:
            return f
        tam -= 1
    return ImageFont.truetype(FONTE, 8)


def banner():
    W, H = 320, 180
    im = Image.new("RGBA", (W, H), FUNDO)
    d = ImageDraw.Draw(im)
    lado = 100
    gap = 16
    x0 = (W - (2 * lado + gap)) // 2
    y0 = 18
    im.alpha_composite(carta("card_draughts.png", lado), (x0, y0))
    im.alpha_composite(carta("card_chess.png", lado), (x0 + lado + gap, y0))
    texto = "Lidraughts & Lichess"
    f = fonte_que_cabe(d, texto, W - 24, 28)
    tw = d.textlength(texto, font=f)
    d.text(((W - tw) / 2, y0 + lado + 10), texto, font=f, fill=(255, 255, 255, 255))
    im.convert("RGB").save(os.path.join(SAIDA, "banner.png"))


def icone():
    S = 192
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((0, 0, S - 1, S - 1), radius=32, fill=FUNDO)
    lado = 76
    im.alpha_composite(carta("card_draughts.png", lado), (16, 22))
    im.alpha_composite(carta("card_chess.png", lado), (S - 16 - lado, 22))
    f = fonte_que_cabe(d, "Lidraughts", S - 24, 30)
    for i, t in enumerate(("Lidraughts", "& Lichess")):
        tw = d.textlength(t, font=f)
        d.text(((S - tw) / 2, 108 + i * (f.size + 4)), t, font=f, fill=(255, 255, 255, 255))
    im.save(os.path.join(SAIDA, "icon.png"))


if __name__ == "__main__":
    os.makedirs(SAIDA, exist_ok=True)
    banner()
    icone()
    print("ok:", os.path.join(SAIDA, "banner.png"), os.path.join(SAIDA, "icon.png"))
