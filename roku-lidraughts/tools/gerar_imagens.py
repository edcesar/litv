"""Gera peças, ícone e tela de abertura do app (rodar: python3 tools/gerar_imagens.py)."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

OUT = Path(__file__).resolve().parent.parent / "images"
FONT_BOLD = "/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf"
FONT_REG = "/usr/share/fonts/truetype/noto/NotoSans-Regular.ttf"

BG = (38, 36, 33)          # 0x262421, mesmo fundo do app
LIGHT = (240, 220, 180)    # casas claras
DARK = (167, 120, 80)      # casas escuras
GOLD = (240, 198, 116)
PIECES = {
    "w": {"fill": (246, 242, 232), "edge": (150, 140, 125), "ring": (205, 196, 180)},
    "b": {"fill": (45, 42, 40), "edge": (10, 10, 10), "ring": (85, 80, 75)},
}
SS = 4  # desenha em 4x e reduz, para bordas suaves


def draw_piece(d, cx, cy, r, color, king):
    c = PIECES[color]
    d.ellipse([cx - r, cy - r + r * 0.08, cx + r, cy + r + r * 0.08], fill=(0, 0, 0, 90))  # sombra
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=c["fill"], outline=c["edge"], width=max(1, round(r * 0.07)))
    for k in (0.72, 0.45):
        rr = r * k
        d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], outline=c["ring"], width=max(1, round(r * 0.06)))
    if king:  # coroa
        w, h = r * 0.9, r * 0.55
        x0, y0 = cx - w / 2, cy - h / 2
        d.polygon([(x0, y0 + h), (x0, y0 + h * 0.25), (x0 + w * 0.25, y0 + h * 0.6),
                   (cx, y0), (x0 + w * 0.75, y0 + h * 0.6), (x0 + w, y0 + h * 0.25), (x0 + w, y0 + h)],
                  fill=GOLD, outline=(120, 90, 30), width=max(1, round(r * 0.04)))


def piece(color, king, size=100):
    img = Image.new("RGBA", (size * SS, size * SS), (0, 0, 0, 0))
    draw_piece(ImageDraw.Draw(img), size * SS / 2, size * SS / 2 - size * SS * 0.03, size * SS * 0.45, color, king)
    return img.resize((size, size), Image.LANCZOS)


def mini_board(d, x, y, cell, n=4):
    """Pedaço de tabuleiro com algumas peças."""
    layout = {(0, 1): ("b", False), (1, 2): ("b", True), (2, 1): ("w", False), (3, 0): ("w", False), (3, 2): ("w", True)}
    for row in range(n):
        for col in range(n):
            color = DARK if (row + col) % 2 else LIGHT
            d.rectangle([x + col * cell, y + row * cell, x + (col + 1) * cell, y + (row + 1) * cell], fill=color)
            if (row, col) in layout:
                c, k = layout[(row, col)]
                draw_piece(d, x + col * cell + cell / 2, y + row * cell + cell / 2, cell * 0.4, c, k)


def render(w, h, cell, board_y, texts):
    img = Image.new("RGB", (w * SS, h * SS), BG)
    d = ImageDraw.Draw(img, "RGBA")
    c = cell * SS
    mini_board(d, (w * SS - 4 * c) / 2, board_y * SS, c)
    for text, font_path, size, color, y in texts:
        d.text((w * SS / 2, y * SS), text, font=ImageFont.truetype(font_path, size * SS), fill=color, anchor="mm")
    return img.resize((w, h), Image.LANCZOS)


def icon(w, h):
    k = w / 540
    return render(w, h, 58 * k, 28 * k, [("Lidraughts & Lichess", FONT_BOLD, round(46 * k), (255, 255, 255), h * 0.86)])


def splash(w, h):
    k = w / 1920
    return render(w, h, 110 * k, 200 * k, [("Lidraughts & Lichess", FONT_BOLD, round(100 * k), (255, 255, 255), h * 0.71),
                                           ("Damas e xadrez ao vivo, problemas e estudos", FONT_REG, round(44 * k), (154, 149, 140), h * 0.80)])


def board(n, size=680):  # a TV desenha a interface em 1280x720
    """Tabuleiro vazio n x n (casa escura no canto inferior esquerdo, como no lidraughts)."""
    img = Image.new("RGB", (size, size), LIGHT)
    d = ImageDraw.Draw(img)
    cell = size / n
    for row in range(n):
        for col in range(n):
            if (row + col) % 2:
                d.rectangle([round(col * cell), round(row * cell), round((col + 1) * cell) - 1, round((row + 1) * cell) - 1], fill=DARK)
    return img


CHESS_LIGHT = (240, 217, 181)  # tabuleiro marrom do lichess
CHESS_DARK = (181, 136, 99)
CHESS = OUT / "chess"


def chess_board(size=680):
    img = Image.new("RGB", (size, size), CHESS_LIGHT)
    d = ImageDraw.Draw(img)
    cell = size / 8
    for row in range(8):
        for col in range(8):
            if (row + col) % 2:
                d.rectangle([round(col * cell), round(row * cell), round((col + 1) * cell) - 1, round((row + 1) * cell) - 1], fill=CHESS_DARK)
    return img


def card_draughts(size=360):
    img = Image.new("RGBA", (size * SS, size * SS), (0, 0, 0, 0))
    mini_board(ImageDraw.Draw(img, "RGBA"), 0, 0, size * SS / 4)
    return img.resize((size, size), Image.LANCZOS)


def card_chess(size=360):
    cell = size // 4
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    layout = {(0, 1): "bk", (1, 2): "bn", (2, 0): "wq", (2, 3): "wb", (3, 1): "wk"}
    for row in range(4):
        for col in range(4):
            d.rectangle([col * cell, row * cell, (col + 1) * cell - 1, (row + 1) * cell - 1],
                        fill=CHESS_DARK if (row + col) % 2 else CHESS_LIGHT)
            if (row, col) in layout:
                p = Image.open(CHESS / f"{layout[(row, col)]}.png").resize((cell, cell), Image.LANCZOS)
                img.alpha_composite(p, (col * cell, row * cell))
    return img


def shape(kind, size=128):
    """Formas brancas para colorir na TV (setas e círculos dos estudos, cursor dos problemas)."""
    img = Image.new("RGBA", (size * SS, size * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    s = size * SS
    if kind == "arrow_head":  # triângulo apontando para a direita
        d.polygon([(0, 0), (s, s / 2), (0, s)], fill=(255, 255, 255, 255))
    elif kind == "ring":
        w = s * 0.09
        d.ellipse([w / 2, w / 2, s - w / 2, s - w / 2], outline=(255, 255, 255, 255), width=round(w))
    elif kind == "dot":  # destino possível de um lance
        d.ellipse([s * 0.36, s * 0.36, s * 0.64, s * 0.64], fill=(255, 255, 255, 255))
    elif kind == "cursor":
        w = s * 0.1
        d.rectangle([w / 2, w / 2, s - w / 2, s - w / 2], outline=(255, 255, 255, 255), width=round(w))
    return img.resize((size, size), Image.LANCZOS)


OUT.mkdir(exist_ok=True)
chess_board().save(OUT / "chess_board.png")
card_draughts().save(OUT / "card_draughts.png")
card_chess().save(OUT / "card_chess.png")
for kind in ("arrow_head", "ring", "cursor", "dot"):
    shape(kind).save(OUT / f"{kind}.png")
for color in "wb":
    piece(color, False, 128).save(OUT / f"piece_{color}.png")
    piece(color, True, 128).save(OUT / f"piece_{color}k.png")
for n in (8, 10):
    board(n).save(OUT / f"board_{n}.png")
icon(540, 405).save(OUT / "icon_fhd.png")
icon(290, 218).save(OUT / "icon_hd.png")
splash(1920, 1080).save(OUT / "splash_fhd.png")
splash(1280, 720).save(OUT / "splash_hd.png")
print("imagens geradas em", OUT)
