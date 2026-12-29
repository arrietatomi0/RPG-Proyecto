#!/usr/bin/env python3
"""Generador unificado de Pixel Art Paperdoll Nativo (0 mixels):
  1) HeroHD32Sprite.luau  -> Personaje base HD 32x48 nativo (4 direcciones x 4 frames)
  2) ArmorSprites.luau    -> 13 armaduras con:
       - Icon 24x24 (mantenido desde assets/items/*.png para el inventario)
       - Paperdoll16 (16x24 nativo pixel-matched para las 5 razas, 4 dirs x 4 frames)
       - Paperdoll32 (32x48 nativo HD para el personaje grande, 4 dirs x 4 frames)
  3) WeaponSprites.luau   -> 8 armas con:
       - Icon 24x24 (mantenido desde assets/weapons/*.png para el inventario)
       - Sprite16 (1x nativo 5x11..7x13, contorno tintado, 0 mixels para 16x24)
       - Sprite32 (1x nativo 10x24..14x26, contorno tintado, 0 mixels para 32x48)

Uso: python tools/gen_paperdoll_art.py
"""
from pathlib import Path
from PIL import Image, ImageEnhance

ROOT = Path(__file__).resolve().parent.parent
ITEMS_DIR = ROOT / "assets" / "items"
WEAPONS_DIR = ROOT / "assets" / "weapons"
ASSETS_OUT = ROOT / "src" / "ReplicatedStorage" / "Shared" / "Assets"

DIRS = ("Down", "Left", "Right", "Up")
LETTERS = "abcdefghijklmnopqrstuvwx"


# =============================================================================
# UTILIDADES DE GRILLA Y DIBUJO PIXEL ART LIMPIO
# =============================================================================

def new_grid(w, h):
    return [["." for _ in range(w)] for _ in range(h)]


def put(g, x, y, ch):
    if ch == "." or ch is None:
        return
    h, w = len(g), len(g[0])
    if 0 <= x < w and 0 <= y < h:
        g[y][x] = ch


def rect(g, x0, y0, x1, y1, ch):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            put(g, x, y, ch)


def hline(g, x0, x1, y, ch):
    for x in range(min(x0, x1), max(x0, x1) + 1):
        put(g, x, y, ch)


def vline(g, x, y0, y1, ch):
    for y in range(min(y0, y1), max(y0, y1) + 1):
        put(g, x, y, ch)


def mirror_grid(g):
    return [list(reversed(row)) for row in g]


def shift_grid(g, dx, dy):
    h, w = len(g), len(g[0])
    out = new_grid(w, h)
    for y in range(h):
        for x in range(w):
            ch = g[y][x]
            if ch != ".":
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h:
                    out[ny][nx] = ch
    return out


def add_outline(g, outline_ch="a"):
    """Añade contorno 1px limpio alrededor de cualquier pixel no vacio (4-vecinos)."""
    h, w = len(g), len(g[0])
    out = [row[:] for row in g]
    for y in range(h):
        for x in range(w):
            if g[y][x] == ".":
                for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < w and 0 <= ny < h and g[ny][nx] != ".":
                        out[y][x] = outline_ch
                        break
    return out


def rows_of(g):
    return ["".join(r) for r in g]


def stamp_rows(g, ox, oy, rows):
    for dy, row in enumerate(rows):
        for dx, ch in enumerate(row):
            if ch != ".":
                put(g, ox + dx, oy + dy, ch)


# =============================================================================
# EXTRACCION DE ICONOS 24x24 DESDE assets/items y assets/weapons (INTACTOS)
# =============================================================================

def lum(c):
    return 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]


def build_icon_24(png_path: Path, colors=16):
    im = Image.open(png_path).convert("RGBA")
    w, h = im.size
    side = max(w, h)
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.paste(im, ((side - w) // 2, (side - h) // 2))
    r, g, b, a = sq.split()
    rgb = ImageEnhance.Contrast(Image.merge("RGB", (r, g, b))).enhance(1.12)
    rgb = ImageEnhance.Color(rgb).enhance(1.08)
    nr, ng, nb = rgb.split()
    sq = Image.merge("RGBA", (nr, ng, nb, a)).resize((24, 24), Image.Resampling.LANCZOS)

    pixels = [(c[0], c[1], c[2]) for c in sq.getdata() if c[3] >= 100]
    unique = sorted(set(pixels), key=lum)
    if not unique:
        pal = [(128, 128, 128)]
    elif len(unique) <= colors:
        pal = unique
    else:
        strip = Image.new("RGB", (len(pixels), 1))
        strip.putdata(pixels)
        q = strip.quantize(colors=colors, method=Image.Quantize.MEDIANCUT)
        raw = q.getpalette()
        n = min(colors, len(raw) // 3)
        pal = sorted({(raw[i * 3], raw[i * 3 + 1], raw[i * 3 + 2]) for i in range(n)}, key=lum)

    px = sq.load()
    rows = []
    for y in range(24):
        row = []
        for x in range(24):
            pr, pg, pb, pa = px[x, y]
            if pa < 100:
                row.append(".")
            else:
                best = min(range(len(pal)), key=lambda i: (pr - pal[i][0]) ** 2 + (pg - pal[i][1]) ** 2 + (pb - pal[i][2]) ** 2)
                row.append(LETTERS[best])
        rows.append("".join(row))
    return pal, rows


# =============================================================================
# 1. HERO HD 32x48 NATIVO (4 DIRECCIONES x 4 FRAMES DE CAMINATA)
# =============================================================================

HERO32_PALETTE = [
    (56, 32, 30),    # a: contorno calido oscuro (misma familia que Humano)
    (74, 42, 32),    # b: pelo sombra profunda
    (112, 66, 44),   # c: pelo medio
    (154, 98, 62),   # d: pelo brillo
    (216, 152, 114), # e: piel sombra
    (248, 200, 158), # f: piel base
    (255, 232, 198), # g: piel brillo
    (235, 118, 112), # h: rubor mejilla
    (255, 255, 255), # i: blanco ojo
    (44, 34, 46),    # j: pupila oscura
    (168, 168, 184), # k: tunica base sombra
    (212, 214, 228), # l: tunica base clara
    (240, 242, 252), # m: cuello/brillo tunica
    (96, 62, 44),    # n: cinturon/botas base
    (142, 94, 60),   # o: cinturon/botas brillo
    (76, 86, 110),   # p: pantalon base sombra
    (106, 118, 148), # q: pantalon base medio
]


def draw_hero32_down(frame: int):
    g = new_grid(32, 48)
    bob = 1 if (frame % 2 == 1) else 0
    # Piernas / botas base (siguen el paso en frames 1 y 3)
    ly_off = -1 if frame == 1 else (1 if frame == 3 else 0)
    ry_off = 1 if frame == 1 else (-1 if frame == 3 else 0)

    # Pierna izq (x=10..14) y der (x=17..21)
    for lx, yoff in ((10, ly_off), (17, ry_off)):
        rect(g, lx, 34 + yoff, lx + 4, 39 + yoff, "q")
        vline(g, lx, 34 + yoff, 39 + yoff, "p")
        vline(g, lx + 4, 34 + yoff, 39 + yoff, "p")
        # Bota simple
        rect(g, lx, 40 + yoff, lx + 4, 43 + yoff, "n")
        hline(g, lx + 1, lx + 3, 40 + yoff, "o")
        hline(g, lx, lx + 4, 44 + yoff, "a")
    # Separacion central oscura entre piernas
    vline(g, 15, 35, 43, "a")
    vline(g, 16, 35, 43, "a")

    # Torso (tunica aventurero limpia, y=22..34 + bob)
    ty = 22 + bob
    rect(g, 10, ty, 21, ty + 11, "l")
    vline(g, 10, ty, ty + 11, "k")
    vline(g, 21, ty, ty + 11, "k")
    hline(g, 11, 20, ty + 10, "k")
    # Cuello en V y cuello piel
    rect(g, 14, ty, 17, ty + 1, "e")
    put(g, 13, ty + 1, "m")
    put(g, 18, ty + 1, "m")
    hline(g, 12, 19, ty + 2, "m")
    # Cinturon base
    hline(g, 10, 21, ty + 9, "n")
    hline(g, 15, 16, ty + 9, "o")

    # Brazos y manos (oscilan suavemente al caminar)
    la_y = ty + 2 + (1 if frame == 1 else (-1 if frame == 3 else 0))
    ra_y = ty + 2 + (-1 if frame == 1 else (1 if frame == 3 else 0))
    # Brazo izq (x=6..8)
    rect(g, 6, la_y, 8, la_y + 4, "l")
    vline(g, 6, la_y, la_y + 4, "k")
    rect(g, 5, la_y + 5, 8, la_y + 7, "f")
    vline(g, 5, la_y + 5, la_y + 7, "e")
    put(g, 7, la_y + 5, "g")
    # Brazo der (x=23..25)
    rect(g, 23, ra_y, 25, ra_y + 4, "l")
    vline(g, 25, ra_y, ra_y + 4, "k")
    rect(g, 23, ra_y + 5, 26, ra_y + 7, "f")
    vline(g, 26, ra_y + 5, ra_y + 7, "e")
    put(g, 24, ra_y + 5, "g")

    # Cabeza (y=5..21 + bob, x=8..23)
    hy = 5 + bob
    # Cara piel
    rect(g, 9, hy + 5, 22, hy + 15, "f")
    hline(g, 10, 21, hy + 16, "e")
    vline(g, 9, hy + 7, hy + 14, "e")
    vline(g, 22, hy + 7, hy + 14, "e")
    rect(g, 11, hy + 8, 20, hy + 13, "g")
    # Ojos expresivos (y=hy+9..hy+12)
    rect(g, 11, hy + 9, 13, hy + 12, "j")
    put(g, 11, hy + 9, "i")
    put(g, 11, hy + 10, "i")
    rect(g, 18, hy + 9, 20, hy + 12, "j")
    put(g, 18, hy + 9, "i")
    put(g, 18, hy + 10, "i")
    # Mejillas ruborizadas
    hline(g, 10, 11, hy + 13, "h")
    hline(g, 20, 21, hy + 13, "h")
    # Pelo superior + flequillo con volumen y personalidad RPG
    rect(g, 9, hy, 22, hy + 6, "c")
    hline(g, 11, 20, hy - 1, "c")
    # Mechon superior sutil para silueta mas dinamica
    put(g, 14, hy - 2, "c")
    put(g, 15, hy - 2, "d")
    put(g, 16, hy - 2, "c")
    rect(g, 8, hy + 2, 23, hy + 7, "c")
    # Brillos del pelo
    hline(g, 10, 14, hy + 1, "d")
    hline(g, 17, 21, hy + 1, "d")
    hline(g, 10, 13, hy + 2, "d")
    hline(g, 18, 20, hy + 2, "d")
    # Sombra de flequillo y patillas enmarcando rostro
    hline(g, 9, 22, hy + 6, "b")
    rect(g, 8, hy + 6, 9, hy + 12, "b")
    rect(g, 22, hy + 6, 23, hy + 12, "b")
    # Mechones de flequillo sobre frente
    put(g, 10, hy + 7, "b")
    put(g, 13, hy + 7, "b")
    put(g, 15, hy + 7, "c")
    put(g, 16, hy + 8, "b")
    put(g, 19, hy + 7, "b")
    put(g, 21, hy + 7, "b")

    # Contorno exterior limpio 1px + lineas internas clave
    g = add_outline(g, "a")
    # Linea de separacion cuello / torso
    hline(g, 10, 21, ty - 1, "a")
    # Separacion interna brazos / torso
    vline(g, 9, ty + 2, ty + 10, "a")
    vline(g, 22, ty + 2, ty + 10, "a")
    return g


def draw_hero32_up(frame: int):
    g = new_grid(32, 48)
    bob = 1 if (frame % 2 == 1) else 0
    ly_off = -1 if frame == 1 else (1 if frame == 3 else 0)
    ry_off = 1 if frame == 1 else (-1 if frame == 3 else 0)

    for lx, yoff in ((10, ly_off), (17, ry_off)):
        rect(g, lx, 34 + yoff, lx + 4, 39 + yoff, "p")
        vline(g, lx + 2, 34 + yoff, 39 + yoff, "q")
        rect(g, lx, 40 + yoff, lx + 4, 43 + yoff, "n")
        hline(g, lx, lx + 4, 44 + yoff, "a")
    vline(g, 15, 35, 43, "a")
    vline(g, 16, 35, 43, "a")

    ty = 22 + bob
    rect(g, 10, ty, 21, ty + 11, "k")
    rect(g, 12, ty + 1, 19, ty + 8, "l")
    hline(g, 10, 21, ty + 9, "n")

    la_y = ty + 2 + (1 if frame == 1 else (-1 if frame == 3 else 0))
    ra_y = ty + 2 + (-1 if frame == 1 else (1 if frame == 3 else 0))
    rect(g, 6, la_y, 8, la_y + 4, "k")
    rect(g, 5, la_y + 5, 8, la_y + 7, "e")
    rect(g, 23, ra_y, 25, ra_y + 4, "k")
    rect(g, 23, ra_y + 5, 26, ra_y + 7, "e")

    # Espalda de la cabeza cubierta de pelo
    hy = 5 + bob
    rect(g, 8, hy + 1, 23, hy + 15, "c")
    hline(g, 11, 20, hy - 1, "c")
    hline(g, 9, 22, hy, "c")
    hline(g, 10, 21, hy + 16, "b")
    hline(g, 9, 22, hy + 14, "b")
    hline(g, 9, 22, hy + 15, "b")
    hline(g, 11, 20, hy + 2, "d")
    hline(g, 12, 19, hy + 3, "d")
    vline(g, 8, hy + 3, hy + 13, "b")
    vline(g, 23, hy + 3, hy + 13, "b")

    g = add_outline(g, "a")
    hline(g, 10, 21, ty - 1, "a")
    vline(g, 9, ty + 2, ty + 10, "a")
    vline(g, 22, ty + 2, ty + 10, "a")
    return g


def draw_hero32_left(frame: int):
    g = new_grid(32, 48)
    bob = 1 if (frame % 2 == 1) else 0
    stride = -3 if frame == 1 else (3 if frame == 3 else 0)

    # Pierna trasera + pierna delantera (paso lateral)
    for leg_x, col_p, col_b in ((13 - stride // 2, "p", "n"), (13 + stride // 2, "q", "o")):
        rect(g, leg_x, 34, leg_x + 5, 39, col_p)
        rect(g, leg_x - 1, 40, leg_x + 5, 43, "n")
        hline(g, leg_x, leg_x + 4, 40, col_b)
        hline(g, leg_x - 1, leg_x + 5, 44, "a")

    # Torso perfil izquierdo (x=11..20)
    ty = 22 + bob
    rect(g, 11, ty, 20, ty + 11, "l")
    vline(g, 11, ty, ty + 11, "m")
    vline(g, 20, ty, ty + 11, "k")
    hline(g, 11, 20, ty + 9, "n")
    put(g, 12, ty + 9, "o")

    # Brazo perfil (centrado en x=13..17, oscila al caminar)
    ax = 14 + (stride // 2)
    rect(g, ax, ty + 2, ax + 3, ty + 6, "l")
    vline(g, ax + 3, ty + 2, ty + 6, "k")
    rect(g, ax - 1, ty + 7, ax + 2, ty + 9, "f")
    put(g, ax, ty + 7, "g")

    # Cabeza perfil izquierdo (x=9..22)
    hy = 5 + bob
    rect(g, 9, hy + 5, 20, hy + 15, "f")
    hline(g, 10, 20, hy + 16, "e")
    rect(g, 10, hy + 8, 16, hy + 13, "g")
    # Ojo perfil
    rect(g, 10, hy + 9, 12, hy + 12, "j")
    put(g, 10, hy + 9, "i")
    put(g, 10, hy + 10, "i")
    put(g, 12, hy + 13, "h")
    # Pelo perfil (cubre nuca y frente)
    rect(g, 10, hy, 22, hy + 6, "c")
    hline(g, 12, 21, hy - 1, "c")
    rect(g, 16, hy + 5, 23, hy + 14, "c")
    rect(g, 19, hy + 7, 23, hy + 15, "b")
    hline(g, 12, 19, hy + 1, "d")
    hline(g, 11, 18, hy + 2, "d")
    hline(g, 9, 17, hy + 6, "b")
    put(g, 14, hy + 7, "b")
    put(g, 15, hy + 8, "b")

    g = add_outline(g, "a")
    hline(g, 11, 20, ty - 1, "a")
    # Separacion sutil del brazo
    vline(g, ax - 1, ty + 3, ty + 6, "a")
    vline(g, ax + 4, ty + 3, ty + 6, "a")
    return g


def build_hero32():
    frames = {}
    for d in DIRS:
        frames[d] = []
        for f in range(4):
            if d == "Down":
                g = draw_hero32_down(f)
            elif d == "Up":
                g = draw_hero32_up(f)
            elif d == "Left":
                g = draw_hero32_left(f)
            else:
                g = mirror_grid(draw_hero32_left(f))
            frames[d].append(rows_of(g))
    return frames


# =============================================================================
# 2. PALETAS DISCIPLINADAS DE ARMADURAS (5-6 COLORES LIMPIOS + CONTORNO TINTADO)
# =============================================================================
# Convencion de letras en Paperdoll16 y Paperdoll32:
#   a = contorno oscuro tintado (1px)
#   b = sombra del material
#   c = tono medio principal
#   d = brillo / luz especular
#   e = acento principal (hebilla, gema, runa, ribete)
#   f = acento brillo / correa secundaria

ARMOR_PALETTES = {
    "PecheraCuero": [
        (58, 30, 18),    # a contorno marron oscuro
        (114, 62, 34),   # b cuero sombra
        (162, 96, 52),   # c cuero medio
        (206, 138, 82),  # d cuero brillo
        (238, 194, 78),  # e hebilla laton
        (82, 44, 24),    # f correa oscura
    ],
    "PecheraHierro": [
        (34, 42, 58),    # a contorno acero oscuro
        (96, 112, 138),  # b acero sombra
        (154, 172, 198), # c acero medio
        (220, 232, 248), # d brillo metalico
        (232, 196, 98),  # e hebilla dorada
        (68, 46, 36),    # f cinturon cuero
    ],
    "PecheraSombria": [
        (26, 18, 44),    # a contorno obsidiana
        (58, 42, 92),    # b placa sombria
        (96, 72, 148),   # c placa media
        (152, 126, 206), # d ribete plata-lila
        (218, 112, 255), # e runa/gema violeta neon
        (250, 208, 255), # f destello central
    ],
    "PecheraDraconica": [
        (62, 28, 18),    # a contorno bronce oscuro
        (154, 92, 28),   # b oro sombra
        (218, 152, 46),  # c oro medio
        (255, 220, 116), # d oro brillo
        (228, 48, 56),   # e gema rubi / faja carmesi
        (255, 160, 140), # f brillo rubi
    ],
    "CascoHierro": [
        (34, 42, 58),    # a contorno acero oscuro
        (92, 108, 134),  # b acero sombra
        (156, 174, 200), # c acero medio
        (224, 236, 250), # d brillo cupula
        (20, 24, 34),    # e sombra visera
        (218, 184, 88),  # f remache/cresta dorada
    ],
    "CoronaArcana": [
        (58, 36, 24),    # a contorno oro oscuro
        (178, 122, 34),  # b oro sombra
        (238, 188, 64),  # c oro brillante
        (255, 240, 168), # d destello oro
        (168, 74, 245),  # e cristal arcano
        (236, 192, 255), # f brillo cristal
    ],
    "PantalonesCuero": [
        (54, 28, 18),
        (106, 58, 32),
        (148, 86, 48),
        (190, 124, 74),
        (218, 174, 74),
        (78, 44, 24),
    ],
    "PantalonesAcero": [
        (34, 42, 58),
        (88, 104, 130),
        (146, 164, 190),
        (210, 224, 242),
        (74, 52, 40),
        (182, 196, 218),
    ],
    "GuantesCazador": [
        (54, 28, 18),
        (110, 62, 34),
        (162, 96, 52),
        (206, 140, 84),
        (236, 194, 80),
        (76, 44, 26),
    ],
    "GuanteletesTitan": [
        (26, 38, 62),
        (72, 106, 158),
        (118, 162, 218),
        (192, 228, 255),
        (110, 228, 255),
        (236, 252, 255),
    ],
    "BotasCuero": [
        (48, 26, 16),
        (98, 54, 30),
        (148, 86, 46),
        (194, 128, 76),
        (228, 186, 76),
        (68, 38, 22),
    ],
    "BotasHierro": [
        (30, 38, 54),
        (86, 102, 128),
        (146, 164, 190),
        (214, 228, 246),
        (212, 178, 86),
        (56, 66, 84),
    ],
    "BotasCelestiales": [
        (68, 46, 24),
        (178, 132, 46),
        (236, 192, 84),
        (255, 242, 178),
        (246, 250, 255),
        (142, 96, 34),
    ],
}


# =============================================================================
# 3. PAPERDOLL 16x24 NATIVO (DISENADO PIXEL A PIXEL PARA LAS 5 RAZAS)
# =============================================================================

def draw_chest16(style: str, direction: str, frame: int):
    g = new_grid(16, 24)
    bob = 1 if (frame % 2 == 1) else 0
    y = 11 + bob

    if direction in ("Down", "Up"):
        is_up = (direction == "Up")
        # Borde cuello / hombros + peto en x=4..11, y=y..y+5
        # Hombreras compactas (solo estilos con hombreras)
        if style in ("PecheraHierro", "PecheraSombria", "PecheraDraconica"):
            # Hombrera izquierda (x=2..4) y derecha (x=11..13)
            rect(g, 2, y + 1, 4, y + 2, "c")
            rect(g, 11, y + 1, 13, y + 2, "c")
            put(g, 3, y + 1, "d")
            put(g, 12, y + 1, "d")
            hline(g, 2, 4, y, "a")
            hline(g, 11, 13, y, "a")
            put(g, 2, y + 2, "b")
            put(g, 13, y + 2, "b")
            if style == "PecheraSombria":
                put(g, 2, y, "d")
                put(g, 13, y, "d")
            elif style == "PecheraDraconica":
                put(g, 2, y + 1, "e")
                put(g, 13, y + 1, "e")
        else:
            # Cuero: hombros ligeros sin abultar
            hline(g, 3, 4, y + 1, "b")
            hline(g, 11, 12, y + 1, "b")
            put(g, 3, y, "a")
            put(g, 12, y, "a")

        # Cuerpo principal del peto (x=4..11, y+1..y+5)
        rect(g, 4, y + 1, 11, y + 5, "c")
        vline(g, 4, y + 1, y + 5, "a")
        vline(g, 11, y + 1, y + 5, "a")
        hline(g, 5, 10, y, "a")
        # Sombra lateral interna
        vline(g, 5, y + 1, y + 4, "b")
        vline(g, 10, y + 1, y + 4, "b")
        # Cinturon oscuro en y+5 (separa claramente pecho de pantalon!)
        hline(g, 5, 10, y + 5, "f")
        hline(g, 4, 11, y + 6, "a")

        if not is_up:
            if style == "PecheraCuero":
                # Escote V abierto arriba (deja respirar el cuello)
                put(g, 7, y + 1, "a")
                put(g, 8, y + 1, "a")
                # Correa diagonal + brillo cuero
                put(g, 6, y + 2, "f")
                put(g, 7, y + 3, "f")
                put(g, 8, y + 4, "f")
                put(g, 9, y + 2, "d")
                put(g, 6, y + 4, "d")
                # Hebilla laton
                hline(g, 7, 8, y + 5, "e")
            elif style == "PecheraHierro":
                # Brillo diagonal limpio de placas
                put(g, 6, y + 2, "d")
                put(g, 7, y + 2, "d")
                put(g, 6, y + 3, "d")
                hline(g, 6, 9, y + 4, "b")
                hline(g, 7, 8, y + 5, "e")
            elif style == "PecheraSombria":
                # Cuello alto + nucleo violeta luminoso
                hline(g, 6, 9, y + 1, "d")
                put(g, 7, y + 2, "e")
                put(g, 8, y + 2, "f")
                put(g, 7, y + 3, "f")
                put(g, 8, y + 3, "e")
                hline(g, 6, 9, y + 4, "b")
                hline(g, 7, 8, y + 5, "e")
            elif style == "PecheraDraconica":
                # Placas doradas en V + gema rubi central
                put(g, 6, y + 1, "d")
                put(g, 9, y + 1, "d")
                put(g, 6, y + 2, "d")
                put(g, 9, y + 2, "d")
                put(g, 7, y + 2, "e")
                put(g, 8, y + 2, "f")
                put(g, 7, y + 3, "e")
                put(g, 8, y + 3, "e")
                hline(g, 5, 10, y + 5, "e")
                hline(g, 7, 8, y + 5, "d")
        else:
            # Espalda limpia con costura central
            vline(g, 7, y + 1, y + 4, "b")
            put(g, 8, y + 2, "d")
            put(g, 8, y + 3, "d")
            if style == "PecheraDraconica":
                hline(g, 5, 10, y + 5, "e")
            elif style == "PecheraSombria":
                put(g, 7, y + 2, "e")
                put(g, 8, y + 2, "e")
    else:
        # Perfil Left (Right es espejo exacto)
        rect(g, 5, y + 1, 10, y + 5, "c")
        vline(g, 4, y + 1, y + 5, "a")
        vline(g, 11, y + 1, y + 5, "a")
        hline(g, 5, 10, y, "a")
        vline(g, 10, y + 1, y + 4, "b")
        vline(g, 5, y + 2, y + 3, "d")
        hline(g, 5, 10, y + 5, "f")
        put(g, 6, y + 5, "e")
        # Hombrera de perfil
        if style in ("PecheraHierro", "PecheraSombria", "PecheraDraconica"):
            rect(g, 6, y + 1, 9, y + 2, "c")
            hline(g, 6, 8, y + 1, "d")
            hline(g, 6, 9, y + 3, "a")
            if style == "PecheraDraconica":
                put(g, 7, y + 2, "e")
            elif style == "PecheraSombria":
                put(g, 7, y + 2, "e")
        if direction == "Right":
            g = mirror_grid(g)
    return g


def draw_helmet16(style: str, direction: str, frame: int):
    g = new_grid(16, 24)
    bob = 1 if (frame % 2 == 1) else 0
    y = 1 + bob

    if style == "CascoHierro":
        if direction == "Down":
            # Cupula redondeada limpia de caballero (y=1..6 + bob, x=3..12)
            hline(g, 5, 10, y, "a")
            hline(g, 4, 11, y + 1, "c")
            put(g, 3, y + 1, "a")
            put(g, 12, y + 1, "a")
            hline(g, 6, 9, y + 1, "d")
            # Cuerpo del yelmo
            rect(g, 3, y + 2, 12, y + 4, "c")
            vline(g, 2, y + 2, y + 5, "a")
            vline(g, 13, y + 2, y + 5, "a")
            # Brillo cupula y cresta central
            hline(g, 5, 7, y + 2, "d")
            put(g, 7, y + 1, "f")
            put(g, 8, y + 1, "f")
            put(g, 7, y + 2, "d")
            put(g, 8, y + 2, "d")
            vline(g, 3, y + 2, y + 4, "b")
            vline(g, 12, y + 2, y + 4, "b")
            # Visera frontal limpia justo sobre los ojos (y+5)
            hline(g, 3, 12, y + 5, "b")
            hline(g, 5, 10, y + 5, "e")
            put(g, 4, y + 4, "f")
            put(g, 11, y + 4, "f")
            # Guardamejillas laterales (enmarcan el rostro sin tapar ojos!)
            put(g, 3, y + 6, "a")
            put(g, 12, y + 6, "a")
        elif direction == "Up":
            hline(g, 5, 10, y, "a")
            hline(g, 4, 11, y + 1, "c")
            put(g, 3, y + 1, "a")
            put(g, 12, y + 1, "a")
            rect(g, 3, y + 2, 12, y + 7, "c")
            vline(g, 2, y + 2, y + 7, "a")
            vline(g, 13, y + 2, y + 7, "a")
            hline(g, 5, 9, y + 2, "d")
            vline(g, 7, y + 1, y + 6, "b")
            hline(g, 3, 12, y + 7, "b")
            hline(g, 3, 12, y + 8, "a")
        else:
            # Perfil Left
            hline(g, 5, 10, y, "a")
            hline(g, 4, 11, y + 1, "c")
            put(g, 3, y + 1, "a")
            put(g, 12, y + 1, "a")
            rect(g, 3, y + 2, 12, y + 4, "c")
            vline(g, 2, y + 2, y + 5, "a")
            vline(g, 13, y + 2, y + 6, "a")
            hline(g, 5, 8, y + 2, "d")
            rect(g, 9, y + 4, 12, y + 6, "b")
            hline(g, 3, 8, y + 5, "e")
            hline(g, 9, 12, y + 7, "a")
            if direction == "Right":
                g = mirror_grid(g)
    else:
        # CoronaArcana: diadema abierta dorada + gema violeta (NO oculta pelo!)
        cy = 4 + bob
        if direction == "Down":
            # Puntas de la corona
            put(g, 5, cy - 1, "c")
            put(g, 7, cy - 2, "d")
            put(g, 8, cy - 2, "d")
            put(g, 10, cy - 1, "c")
            # Banda dorada
            hline(g, 4, 11, cy, "c")
            hline(g, 4, 11, cy + 1, "b")
            put(g, 3, cy, "a")
            put(g, 12, cy, "a")
            # Gema arcana central
            put(g, 7, cy - 1, "e")
            put(g, 8, cy - 1, "f")
            put(g, 7, cy, "e")
            put(g, 8, cy, "e")
        elif direction == "Up":
            hline(g, 4, 11, cy, "c")
            hline(g, 5, 10, cy + 1, "b")
            put(g, 7, cy - 1, "d")
            put(g, 8, cy - 1, "d")
        else:
            hline(g, 4, 11, cy, "c")
            hline(g, 4, 11, cy + 1, "b")
            put(g, 4, cy - 1, "e")
            put(g, 5, cy - 1, "d")
            put(g, 8, cy - 1, "c")
            if direction == "Right":
                g = mirror_grid(g)
    return g


def draw_pants16(style: str, direction: str, frame: int):
    g = new_grid(16, 24)
    if direction in ("Down", "Up"):
        ly = 17 + (-1 if frame == 1 else 0)
        ry = 17 + (-1 if frame == 3 else 0)
        # Pierna izq (x=4..6) y der (x=9..11), separacion oscura en x=7..8
        for lx, yy in ((4, ly), (9, ry)):
            rect(g, lx, yy, lx + 2, yy + 2, "c")
            vline(g, lx, yy, yy + 2, "b")
            put(g, lx + 1, yy + 1, "d")
        vline(g, 3, 17, 19, "a")
        vline(g, 12, 17, 19, "a")
        vline(g, 7, 17, 19, "a")
        vline(g, 8, 17, 19, "a")
        if style == "PantalonesAcero":
            put(g, 5, ly + 2, "d")
            put(g, 10, ry + 2, "d")
    else:
        stride = -1 if frame == 1 else (1 if frame == 3 else 0)
        rect(g, 5 + stride, 17, 11 + stride, 19, "c")
        vline(g, 5 + stride, 17, 19, "d")
        vline(g, 11 + stride, 17, 19, "b")
        vline(g, 4 + stride, 17, 19, "a")
        vline(g, 12 + stride, 17, 19, "a")
        if direction == "Right":
            g = mirror_grid(g)
    return g


def draw_boots16(style: str, direction: str, frame: int):
    g = new_grid(16, 24)
    if direction in ("Down", "Up"):
        ly = 19 + (-1 if frame == 1 else 0)
        ry = 19 + (-1 if frame == 3 else 0)
        for lx, yy in ((3, ly), (9, ry)):
            # Bota 4x3 con puño superior, punta brillante y suela oscura
            hline(g, lx + 1, lx + 3, yy, "a")
            rect(g, lx, yy + 1, lx + 3, yy + 2, "c")
            put(g, lx, yy + 1, "b")
            put(g, lx + 1, yy + 1, "d")
            put(g, lx + 2, yy + 2, "d")
            hline(g, lx, lx + 3, yy + 3, "a")
            if style == "BotasCelestiales":
                put(g, lx, yy + 1, "e")
                put(g, lx + 3, yy + 1, "e")
            elif style == "BotasCuero":
                put(g, lx + 2, yy + 1, "e")
        # Separacion central oscura
        vline(g, 7, 19, 22, "a")
        vline(g, 8, 19, 22, "a")
    else:
        stride = -1 if frame == 1 else (1 if frame == 3 else 0)
        for bx, col_top in ((7 - stride, "b"), (5 + stride, "c")):
            rect(g, bx, 19, bx + 4, 21, col_top)
            put(g, bx, 20, "d")
            hline(g, bx, bx + 4, 22, "a")
            vline(g, bx - 1, 19, 21, "a")
            vline(g, bx + 5, 19, 21, "a")
            if style == "BotasCelestiales":
                put(g, bx + 4, 19, "e")
        if direction == "Right":
            g = mirror_grid(g)
    return g


def draw_gloves16(style: str, direction: str, frame: int):
    g = new_grid(16, 24)
    bob = 1 if (frame % 2 == 1) else 0
    if direction in ("Down", "Up"):
        ly = 14 + bob + (1 if frame == 1 else 0)
        ry = 14 + bob + (1 if frame == 3 else 0)
        for gx, yy in ((1, ly), (13, ry)):
            hline(g, gx, gx + 1, yy - 1, "a")
            rect(g, gx, yy, gx + 1, yy + 1, "c")
            put(g, gx, yy, "d")
            put(g, gx + 1, yy + 1, "b")
            hline(g, gx, gx + 1, yy + 2, "a")
            if style == "GuanteletesTitan":
                put(g, gx, yy + 1, "e")
    else:
        stride = -1 if frame == 1 else (1 if frame == 3 else 0)
        gx = 6 + stride
        yy = 14 + bob
        hline(g, gx, gx + 1, yy - 1, "a")
        rect(g, gx, yy, gx + 1, yy + 1, "c")
        put(g, gx, yy, "d")
        if style == "GuanteletesTitan":
            put(g, gx, yy + 1, "e")
        hline(g, gx, gx + 1, yy + 2, "a")
        if direction == "Right":
            g = mirror_grid(g)
    return g


# =============================================================================
# 4. PAPERDOLL 32x48 HD NATIVO (ESCULPIDO PIXEL A PIXEL PARA HERO32)
# =============================================================================

def draw_chest32(style: str, direction: str, frame: int):
    g = new_grid(32, 48)
    bob = 1 if (frame % 2 == 1) else 0
    ty = 22 + bob

    if direction in ("Down", "Up"):
        is_up = (direction == "Up")
        # Hombreras esculpidas (x=5..9 y x=22..26)
        if style == "PecheraCuero":
            for sx, flip in ((6, False), (22, True)):
                rect(g, sx, ty + 1, sx + 3, ty + 3, "c")
                hline(g, sx, sx + 3, ty, "a")
                hline(g, sx + 1, sx + 2, ty + 1, "d")
                hline(g, sx, sx + 3, ty + 3, "b")
                hline(g, sx, sx + 3, ty + 4, "a")
        elif style == "PecheraHierro":
            for sx in (5, 22):
                rect(g, sx, ty, sx + 4, ty + 4, "c")
                hline(g, sx + 1, sx + 3, ty - 1, "a")
                hline(g, sx + 1, sx + 3, ty + 1, "d")
                hline(g, sx, sx + 4, ty + 3, "b")
                hline(g, sx, sx + 4, ty + 5, "a")
                vline(g, sx - 1 if sx < 16 else sx + 5, ty + 1, ty + 4, "a")
                put(g, sx + 2, ty + 3, "e")
        elif style == "PecheraSombria":
            for sx, outer in ((4, 4), (22, 27)):
                rect(g, sx + 1, ty, sx + 4, ty + 4, "c")
                put(g, outer, ty, "d")
                put(g, outer, ty + 1, "c")
                hline(g, sx + 1, sx + 4, ty + 1, "d")
                hline(g, sx + 1, sx + 4, ty + 3, "b")
                put(g, sx + 2, ty + 2, "e")
                hline(g, sx + 1, sx + 4, ty + 5, "a")
        elif style == "PecheraDraconica":
            for sx, outer in ((4, 4), (22, 27)):
                rect(g, sx + 1, ty, sx + 4, ty + 4, "c")
                put(g, outer, ty - 1, "d")
                put(g, outer, ty, "d")
                put(g, outer, ty + 1, "c")
                hline(g, sx + 1, sx + 4, ty + 1, "d")
                hline(g, sx + 1, sx + 4, ty + 3, "b")
                hline(g, sx + 1, sx + 4, ty + 4, "e")
                hline(g, sx + 1, sx + 4, ty + 5, "a")

        # Peto principal (x=10..21, ty..ty+11)
        rect(g, 10, ty, 21, ty + 11, "c")
        vline(g, 9, ty, ty + 11, "a")
        vline(g, 22, ty, ty + 11, "a")
        hline(g, 10, 21, ty - 1, "a")
        vline(g, 10, ty, ty + 10, "b")
        vline(g, 21, ty, ty + 10, "b")
        hline(g, 10, 21, ty + 11, "a")

        # Cinturon esculpido en ty+9..ty+10
        rect(g, 10, ty + 9, 21, ty + 10, "f")
        hline(g, 10, 21, ty + 8, "a")

        if not is_up:
            if style == "PecheraCuero":
                # Escote V (deja ver cuello de piel!)
                rect(g, 14, ty, 17, ty + 1, ".")
                put(g, 13, ty, "a")
                put(g, 18, ty, "a")
                hline(g, 14, 17, ty + 2, "a")
                # Correa diagonal de aventurero + costuras
                for i in range(6):
                    put(g, 12 + i, ty + 2 + i, "f")
                    put(g, 13 + i, ty + 2 + i, "b")
                hline(g, 17, 19, ty + 3, "d")
                hline(g, 12, 13, ty + 6, "d")
                # Hebilla laton 4x2
                rect(g, 14, ty + 9, 17, ty + 10, "e")
                rect(g, 15, ty + 9, 16, ty + 9, "d")
            elif style == "PecheraHierro":
                # Placa pectoral con bisel y brillo diagonal limpio
                hline(g, 13, 18, ty, "b")
                hline(g, 12, 19, ty + 1, "d")
                rect(g, 12, ty + 2, 15, ty + 4, "d")
                vline(g, 15, ty + 2, ty + 7, "b")
                vline(g, 16, ty + 2, ty + 7, "b")
                hline(g, 12, 19, ty + 6, "b")
                hline(g, 13, 18, ty + 7, "c")
                rect(g, 14, ty + 9, 17, ty + 10, "e")
            elif style == "PecheraSombria":
                # Cuello oscuro alto + ribete plata + rombo rúnico brillante
                hline(g, 12, 19, ty, "d")
                hline(g, 11, 20, ty + 1, "b")
                # Rombo rúnico (x=14..17, ty+3..ty+6)
                hline(g, 15, 16, ty + 3, "e")
                hline(g, 14, 17, ty + 4, "e")
                hline(g, 15, 16, ty + 4, "f")
                hline(g, 14, 17, ty + 5, "e")
                hline(g, 15, 16, ty + 6, "e")
                vline(g, 12, ty + 2, ty + 7, "d")
                vline(g, 19, ty + 2, ty + 7, "d")
                rect(g, 14, ty + 9, 17, ty + 10, "e")
            elif style == "PecheraDraconica":
                # Escamas/placas doradas en V + gema rubi central + faja carmesi
                hline(g, 12, 19, ty + 1, "d")
                for i in range(4):
                    put(g, 11 + i, ty + 2 + i, "d")
                    put(g, 20 - i, ty + 2 + i, "d")
                rect(g, 14, ty + 3, 17, ty + 6, "e")
                put(g, 15, ty + 4, "f")
                put(g, 16, ty + 4, "f")
                rect(g, 10, ty + 9, 21, ty + 10, "e")
                rect(g, 14, ty + 9, 17, ty + 10, "d")
        else:
            # Espalda limpia con espina de placa
            vline(g, 15, ty + 1, ty + 7, "b")
            vline(g, 16, ty + 1, ty + 7, "d")
            hline(g, 12, 19, ty + 2, "d")
            if style == "PecheraDraconica":
                rect(g, 10, ty + 9, 21, ty + 10, "e")
            elif style == "PecheraSombria":
                rect(g, 15, ty + 3, 16, ty + 5, "e")
    else:
        # Perfil Left
        rect(g, 11, ty, 20, ty + 11, "c")
        vline(g, 10, ty, ty + 11, "a")
        vline(g, 21, ty, ty + 11, "a")
        hline(g, 11, 20, ty - 1, "a")
        vline(g, 11, ty + 1, ty + 8, "d")
        vline(g, 20, ty + 1, ty + 8, "b")
        rect(g, 11, ty + 9, 20, ty + 10, "f")
        hline(g, 11, 20, ty + 8, "a")
        hline(g, 11, 20, ty + 11, "a")
        rect(g, 11, ty + 9, 13, ty + 10, "e")
        # Hombrera perfil centrada
        rect(g, 13, ty + 1, 18, ty + 4, "c")
        hline(g, 14, 17, ty + 1, "d")
        hline(g, 13, 18, ty + 4, "b")
        hline(g, 13, 18, ty + 5, "a")
        if style in ("PecheraSombria", "PecheraDraconica"):
            hline(g, 15, 16, ty + 2, "e")
        if direction == "Right":
            g = mirror_grid(g)
    return g


def draw_helmet32(style: str, direction: str, frame: int):
    g = new_grid(32, 48)
    bob = 1 if (frame % 2 == 1) else 0
    hy = 4 + bob

    if style == "CascoHierro":
        if direction == "Down":
            # Cupula medieval redondeada limpia (y=3..14 + bob, x=7..24)
            hline(g, 12, 19, hy - 1, "a")
            hline(g, 10, 21, hy, "c")
            put(g, 9, hy, "a")
            put(g, 22, hy, "a")
            rect(g, 8, hy + 1, 23, hy + 8, "c")
            put(g, 8, hy + 1, "a")
            put(g, 23, hy + 1, "a")
            vline(g, 7, hy + 2, hy + 9, "a")
            vline(g, 24, hy + 2, hy + 9, "a")
            # Sombreado metalico en cupula + cresta central
            vline(g, 8, hy + 2, hy + 8, "b")
            vline(g, 9, hy + 2, hy + 8, "b")
            vline(g, 22, hy + 2, hy + 8, "b")
            vline(g, 23, hy + 2, hy + 8, "b")
            rect(g, 11, hy + 1, 14, hy + 4, "d")
            vline(g, 15, hy, hy + 6, "d")
            vline(g, 16, hy, hy + 6, "b")
            # Cresta dorada sutil en tope
            hline(g, 15, 16, hy - 1, "f")
            # Banda frontal con remaches + visera oscura sobre los ojos (hy+7..hy+9)
            hline(g, 8, 23, hy + 7, "b")
            put(g, 10, hy + 7, "f")
            put(g, 21, hy + 7, "f")
            hline(g, 10, 21, hy + 8, "e")
            hline(g, 8, 23, hy + 9, "a")
            # Guardamejillas laterales limpias (bajan por los costados del rostro)
            rect(g, 8, hy + 9, 9, hy + 13, "b")
            rect(g, 22, hy + 9, 23, hy + 13, "b")
            vline(g, 7, hy + 10, hy + 13, "a")
            vline(g, 24, hy + 10, hy + 13, "a")
            put(g, 8, hy + 14, "a")
            put(g, 23, hy + 14, "a")
        elif direction == "Up":
            hline(g, 12, 19, hy - 1, "a")
            hline(g, 10, 21, hy, "c")
            put(g, 9, hy, "a")
            put(g, 22, hy, "a")
            rect(g, 8, hy + 1, 23, hy + 12, "c")
            put(g, 8, hy + 1, "a")
            put(g, 23, hy + 1, "a")
            vline(g, 7, hy + 2, hy + 12, "a")
            vline(g, 24, hy + 2, hy + 12, "a")
            rect(g, 11, hy + 1, 18, hy + 4, "d")
            vline(g, 15, hy, hy + 11, "b")
            hline(g, 8, 23, hy + 11, "b")
            hline(g, 8, 23, hy + 12, "a")
            hline(g, 15, 16, hy - 1, "f")
        else:
            # Perfil Left (cupula redondeada)
            hline(g, 12, 19, hy - 1, "a")
            hline(g, 10, 21, hy, "c")
            put(g, 9, hy, "a")
            put(g, 22, hy, "a")
            rect(g, 8, hy + 1, 23, hy + 8, "c")
            put(g, 8, hy + 1, "a")
            put(g, 23, hy + 1, "a")
            rect(g, 16, hy + 8, 23, hy + 13, "b")
            vline(g, 7, hy + 2, hy + 9, "a")
            vline(g, 24, hy + 2, hy + 13, "a")
            rect(g, 10, hy + 1, 15, hy + 4, "d")
            hline(g, 8, 16, hy + 8, "e")
            hline(g, 8, 16, hy + 9, "a")
            hline(g, 16, 23, hy + 14, "a")
            put(g, 10, hy + 7, "f")
            if direction == "Right":
                g = mirror_grid(g)
    else:
        # CoronaArcana HD: diadema dorada de 3 puntas + cristal violeta facetado
        cy = 9 + bob
        if direction == "Down":
            # Banda dorada fina con contorno
            hline(g, 9, 22, cy, "c")
            hline(g, 9, 22, cy + 1, "b")
            hline(g, 9, 22, cy + 2, "a")
            put(g, 8, cy, "a")
            put(g, 23, cy, "a")
            # Puntas laterales y pico central
            rect(g, 10, cy - 2, 11, cy - 1, "c")
            put(g, 10, cy - 2, "d")
            rect(g, 20, cy - 2, 21, cy - 1, "c")
            put(g, 21, cy - 2, "d")
            rect(g, 14, cy - 3, 17, cy - 1, "c")
            hline(g, 15, 16, cy - 4, "d")
            # Gema violeta brillante
            rect(g, 15, cy - 2, 16, cy, "e")
            put(g, 15, cy - 2, "f")
        elif direction == "Up":
            hline(g, 9, 22, cy, "c")
            hline(g, 9, 22, cy + 1, "b")
            hline(g, 9, 22, cy + 2, "a")
            hline(g, 14, 17, cy - 1, "d")
        else:
            hline(g, 9, 22, cy, "c")
            hline(g, 9, 22, cy + 1, "b")
            hline(g, 9, 22, cy + 2, "a")
            rect(g, 9, cy - 3, 11, cy - 1, "c")
            put(g, 9, cy - 2, "e")
            put(g, 10, cy - 2, "f")
            put(g, 15, cy - 2, "d")
            if direction == "Right":
                g = mirror_grid(g)
    return g


def draw_pants32(style: str, direction: str, frame: int):
    g = new_grid(32, 48)
    if direction in ("Down", "Up"):
        ly_off = -1 if frame == 1 else (1 if frame == 3 else 0)
        ry_off = 1 if frame == 1 else (-1 if frame == 3 else 0)
        for lx, yoff in ((10, ly_off), (17, ry_off)):
            rect(g, lx, 34 + yoff, lx + 4, 39 + yoff, "c")
            vline(g, lx, 34 + yoff, 39 + yoff, "b")
            vline(g, lx + 4, 34 + yoff, 39 + yoff, "b")
            vline(g, lx + 2, 35 + yoff, 38 + yoff, "d")
            if style == "PantalonesAcero":
                # Rodillera articulada
                hline(g, lx + 1, lx + 3, 37 + yoff, "d")
                hline(g, lx + 1, lx + 3, 38 + yoff, "a")
            else:
                # Correa de muslo en cuero
                hline(g, lx, lx + 4, 36 + yoff, "f")
                put(g, lx + 2, 36 + yoff, "e")
        vline(g, 9, 34, 39, "a")
        vline(g, 22, 34, 39, "a")
        vline(g, 15, 34, 39, "a")
        vline(g, 16, 34, 39, "a")
    else:
        stride = -3 if frame == 1 else (3 if frame == 3 else 0)
        for lx, base_c in ((13 - stride // 2, "b"), (13 + stride // 2, "c")):
            rect(g, lx, 34, lx + 5, 39, base_c)
            vline(g, lx, 34, 39, "d" if base_c == "c" else "b")
            vline(g, lx - 1, 34, 39, "a")
            vline(g, lx + 6, 34, 39, "a")
            if style == "PantalonesAcero" and base_c == "c":
                hline(g, lx + 1, lx + 3, 37, "d")
        if direction == "Right":
            g = mirror_grid(g)
    return g


def draw_boots32(style: str, direction: str, frame: int):
    g = new_grid(32, 48)
    if direction in ("Down", "Up"):
        ly_off = -1 if frame == 1 else (1 if frame == 3 else 0)
        ry_off = 1 if frame == 1 else (-1 if frame == 3 else 0)
        for lx, yoff in ((9, ly_off), (17, ry_off)):
            # Bota 6x6 esculpida con puño, espinillera y suela
            hline(g, lx + 1, lx + 4, 38 + yoff, "a")
            rect(g, lx, 39 + yoff, lx + 5, 43 + yoff, "c")
            vline(g, lx, 39 + yoff, 43 + yoff, "b")
            vline(g, lx + 5, 39 + yoff, 43 + yoff, "b")
            vline(g, lx - 1, 39 + yoff, 43 + yoff, "a")
            vline(g, lx + 6, 39 + yoff, 43 + yoff, "a")
            # Brillo empeine
            hline(g, lx + 1, lx + 3, 41 + yoff, "d")
            hline(g, lx + 2, lx + 3, 42 + yoff, "d")
            # Suela oscura 1px
            hline(g, lx, lx + 5, 44 + yoff, "a")
            if style == "BotasCuero":
                hline(g, lx, lx + 5, 39 + yoff, "d")
                hline(g, lx, lx + 5, 40 + yoff, "f")
                put(g, lx + 3, 40 + yoff, "e")
            elif style == "BotasHierro":
                hline(g, lx + 1, lx + 4, 39 + yoff, "d")
                put(g, lx + 2, 40 + yoff, "e")
                hline(g, lx, lx + 5, 43 + yoff, "f")
            elif style == "BotasCelestiales":
                # Alita/ribete luminoso exterior
                outer = lx if lx < 16 else lx + 5
                put(g, outer, 39 + yoff, "e")
                put(g, outer, 40 + yoff, "e")
                hline(g, lx + 1, lx + 4, 39 + yoff, "d")
        vline(g, 15, 39, 44, "a")
        vline(g, 16, 39, 44, "a")
    else:
        stride = -3 if frame == 1 else (3 if frame == 3 else 0)
        for bx, col_c in ((12 - stride // 2, "b"), (12 + stride // 2, "c")):
            hline(g, bx, bx + 6, 38, "a")
            rect(g, bx, 39, bx + 6, 43, col_c)
            hline(g, bx, bx + 2, 41, "d")
            hline(g, bx, bx + 6, 44, "a")
            vline(g, bx - 1, 39, 43, "a")
            vline(g, bx + 7, 39, 43, "a")
            if style == "BotasCelestiales":
                put(g, bx + 6, 39, "e")
                put(g, bx + 6, 40, "e")
            elif style == "BotasCuero":
                hline(g, bx, bx + 6, 39, "d")
        if direction == "Right":
            g = mirror_grid(g)
    return g


def draw_gloves32(style: str, direction: str, frame: int):
    g = new_grid(32, 48)
    bob = 1 if (frame % 2 == 1) else 0
    ty = 22 + bob
    if direction in ("Down", "Up"):
        la_y = ty + 5 + (1 if frame == 1 else (-1 if frame == 3 else 0))
        ra_y = ty + 5 + (-1 if frame == 1 else (1 if frame == 3 else 0))
        for gx, yy in ((5, la_y), (23, ra_y)):
            hline(g, gx, gx + 3, yy - 1, "a")
            rect(g, gx, yy, gx + 3, yy + 3, "c")
            vline(g, gx - 1, yy, yy + 3, "a")
            vline(g, gx + 4, yy, yy + 3, "a")
            hline(g, gx, gx + 3, yy + 4, "a")
            hline(g, gx + 1, gx + 2, yy, "d")
            hline(g, gx, gx + 3, yy + 3, "b")
            if style == "GuanteletesTitan":
                hline(g, gx + 1, gx + 2, yy + 1, "e")
                put(g, gx + 1, yy + 1, "f")
            else:
                put(g, gx + 1, yy, "e")
    else:
        stride = -3 if frame == 1 else (3 if frame == 3 else 0)
        ax = 13 + (stride // 2)
        yy = ty + 6
        hline(g, ax, ax + 3, yy - 1, "a")
        rect(g, ax, yy, ax + 3, yy + 3, "c")
        vline(g, ax - 1, yy, yy + 3, "a")
        vline(g, ax + 4, yy, yy + 3, "a")
        hline(g, ax, ax + 3, yy + 4, "a")
        hline(g, ax, ax + 1, yy, "d")
        if style == "GuanteletesTitan":
            hline(g, ax + 1, ax + 2, yy + 1, "e")
        else:
            put(g, ax + 1, yy, "e")
        if direction == "Right":
            g = mirror_grid(g)
    return g


# =============================================================================
# 5. ARMAS PIXEL-ART NATIVAS: Sprite16 (1x) + Sprite32 (HD 1x) — CERO MIXELS!
# =============================================================================

WEAPONS_SPEC = {
    "Sword": {
        "file": "espada_hierro.png",
        "pal": [
            (34, 40, 56),    # a contorno acero oscuro (NO negro puro)
            (132, 146, 172), # b hoja sombra
            (196, 208, 228), # c hoja medio
            (242, 248, 255), # d filo brillo
            (198, 152, 46),  # e guarda dorada
            (248, 220, 114), # f brillo guarda
            (116, 46, 42),   # g empuñadura cuero
        ],
        "s16": {
            "px": 2.5, "py": 9.0, "tx": 2.5, "ty": 0.8,
            "rows": [
                "..a..",
                ".ada.",
                ".adc.",
                ".adc.",
                ".adb.",
                ".adc.",
                ".adb.",
                "afefa",
                "..g..",
                "..g..",
                ".aea.",
            ],
        },
        "s32": {
            "px": 5.0, "py": 19.0, "tx": 5.0, "ty": 1.5,
            "rows": [
                "....aa....",
                "...adda...",
                "...adca...",
                "..addcba..",
                "..addcba..",
                "..addcba..",
                "..addcba..",
                "..addcba..",
                "..addcba..",
                "..addcba..",
                "..addcba..",
                "..addcba..",
                "..addcba..",
                "..addcba..",
                "..aeffea..",
                "aaffffffaa",
                ".aaeeeeaa.",
                "...agga...",
                "...agga...",
                "...agga...",
                "...agga...",
                "..aaffa...",
                "...aeea...",
                "....aa....",
            ],
        },
    },
    "PaladinBlade": {
        "file": "mandoble_solar.png",
        "pal": [
            (58, 36, 20),    # a contorno bronce oscuro
            (184, 132, 36),  # b oro sombra
            (238, 192, 72),  # c oro medio
            (255, 246, 192), # d hoja solar brillante
            (246, 220, 120), # e hoja centro
            (226, 62, 54),   # f gema rubi
            (118, 62, 34),   # g empuñadura
        ],
        "s16": {
            "px": 2.5, "py": 10.0, "tx": 2.5, "ty": 0.8,
            "rows": [
                "..a..",
                ".ada.",
                ".ade.",
                ".ade.",
                ".adc.",
                ".ade.",
                ".adc.",
                ".ade.",
                "acfca",
                "..g..",
                "..g..",
                ".aca.",
            ],
        },
        "s32": {
            "px": 5.5, "py": 21.0, "tx": 5.5, "ty": 1.5,
            "rows": [
                ".....a.....",
                "....ada....",
                "...addea...",
                "...addea...",
                "..addceba..",
                "..addceba..",
                "..addceba..",
                "..addceba..",
                "..addceba..",
                "..addceba..",
                "..addceba..",
                "..addceba..",
                "..addceba..",
                "..addceba..",
                "..addceba..",
                ".aacfffcaa.",
                "aaccfffccaa",
                ".aabcfcbaa.",
                "....aga....",
                "....aga....",
                "....aga....",
                "....aga....",
                "...accca...",
                "...abbba...",
                "....aaa....",
            ],
        },
    },
    "RiftKatana": {
        "file": "filo_vacio.png",
        "pal": [
            (28, 22, 54),    # a contorno indigo oscuro
            (88, 72, 168),   # b lomo violeta
            (126, 212, 252), # c filo cian
            (236, 252, 255), # d brillo blanco-cian
            (184, 108, 255), # e tsuba neon
            (62, 48, 96),    # f mango oscuro
        ],
        "s16": {
            "px": 2.5, "py": 10.0, "tx": 2.5, "ty": 0.6,
            "rows": [
                "...a.",
                "..ada",
                "..dca",
                ".adca",
                ".adba",
                ".adca",
                ".adba",
                ".acba",
                ".aea.",
                "..f..",
                "..f..",
                "..e..",
            ],
        },
        "s32": {
            "px": 5.0, "py": 20.5, "tx": 5.5, "ty": 1.5,
            "rows": [
                "......aa..",
                ".....adda.",
                "....addca.",
                "....adcba.",
                "...addcba.",
                "...addcba.",
                "...addcba.",
                "...addcba.",
                "...addcba.",
                "...addcba.",
                "...addcba.",
                "...addcba.",
                "...addcba.",
                "...addcba.",
                "...addcba.",
                "...accba..",
                "..aaeeeaa.",
                "..aeeeeea.",
                "....affa..",
                "....affa..",
                "....affa..",
                "....affa..",
                "....affa..",
                "...aaeeaa.",
                "....aaaa..",
            ],
        },
    },
    "TitanHammer": {
        "file": "martillo_titanico.png",
        "pal": [
            (28, 36, 56),    # a contorno acero azul oscuro
            (88, 114, 152),  # b acero sombra
            (148, 178, 216), # c acero medio
            (218, 236, 255), # d brillo metal
            (94, 212, 255),  # e runa cian
            (96, 66, 44),    # f mango madera
            (142, 102, 66),  # g brillo mango
        ],
        "s16": {
            "px": 3.5, "py": 9.8, "tx": 3.5, "ty": 2.0,
            "rows": [
                ".aaaaa.",
                "addccba",
                "adceeba",
                "abbcbba",
                ".aaaaa.",
                "...f...",
                "...g...",
                "...f...",
                "...g...",
                "...f...",
                "...f...",
                "..aea..",
            ],
        },
        "s32": {
            "px": 7.0, "py": 19.5, "tx": 7.0, "ty": 4.0,
            "rows": [
                "..aaaaaaaaaa..",
                ".addddddccbaa.",
                "addcccccccbbaa",
                "addccceeeccbba",
                "adccceeeeeccba",
                "adccceeeeeccba",
                "abbccceeeccbba",
                ".abbbbbbbbbba.",
                "..aaaaaaaaaa..",
                ".....agga.....",
                ".....affa.....",
                ".....agga.....",
                ".....affa.....",
                ".....agga.....",
                ".....affa.....",
                ".....agga.....",
                ".....affa.....",
                ".....agga.....",
                ".....affa.....",
                ".....agga.....",
                "....aaeeaa....",
                "....aeeeea....",
                ".....aaaa.....",
            ],
        },
    },
    "Staff": {
        "file": "baston_arcano.png",
        "pal": [
            (44, 30, 56),    # a contorno ciruela oscuro
            (116, 78, 48),   # b madera sombra
            (164, 114, 70),  # c madera brillo
            (218, 178, 72),  # d engarce oro
            (162, 104, 248), # e orbe arcano
            (238, 208, 255), # f brillo orbe
        ],
        "s16": {
            "px": 2.5, "py": 8.5, "tx": 2.5, "ty": 2.0,
            "rows": [
                ".aaa.",
                "adfda",
                "aeefa",
                "adaea",
                ".ada.",
                "..c..",
                "..b..",
                "..c..",
                "..b..",
                "..c..",
                "..b..",
                "..a..",
            ],
        },
        "s32": {
            "px": 5.0, "py": 18.0, "tx": 5.0, "ty": 4.0,
            "rows": [
                "...aaaa...",
                "..adffda..",
                ".adffffda.",
                ".adeeeeda.",
                ".adeeeeda.",
                "..adffda..",
                "..adddda..",
                "...acca...",
                "...abba...",
                "...acca...",
                "...abba...",
                "...acca...",
                "...abba...",
                "...acca...",
                "...abba...",
                "...acca...",
                "...abba...",
                "...acca...",
                "...abba...",
                "...acca...",
                "...abba...",
                "...adda...",
                "...adda...",
                "....aa....",
            ],
        },
    },
    "FireStaff": {
        "file": "baculo_igneo.png",
        "pal": [
            (54, 24, 20),    # a contorno carbón cálido
            (112, 54, 34),   # b madera oscura
            (158, 82, 46),   # c madera brillo
            (214, 68, 36),   # d fuego rojo
            (255, 148, 42),  # e fuego naranja
            (255, 242, 148), # f nucleo amarillo
        ],
        "s16": {
            "px": 2.5, "py": 8.5, "tx": 2.5, "ty": 2.0,
            "rows": [
                "..a..",
                ".aea.",
                "adffa",
                "adeea",
                ".ada.",
                "..c..",
                "..b..",
                "..c..",
                "..b..",
                "..c..",
                "..b..",
                "..a..",
            ],
        },
        "s32": {
            "px": 5.0, "py": 18.0, "tx": 5.0, "ty": 4.0,
            "rows": [
                "....aa....",
                "...aeea...",
                "..aeffea..",
                ".adeffeda.",
                ".adeffeda.",
                ".addeeeda.",
                "..adddda..",
                "...acca...",
                "...abba...",
                "...acca...",
                "...abba...",
                "...acca...",
                "...abba...",
                "...acca...",
                "...abba...",
                "...acca...",
                "...abba...",
                "...acca...",
                "...abba...",
                "...acca...",
                "...abba...",
                "...adda...",
                "...aeea...",
                "....aa....",
            ],
        },
    },
    "FrostStaff": {
        "file": "baculo_glacial.png",
        "pal": [
            (26, 42, 66),    # a contorno azul profundo
            (92, 134, 178),  # b asta escarcha sombra
            (154, 198, 232), # c asta escarcha brillo
            (92, 202, 255),  # d cristal cian
            (226, 252, 255), # e cristal blanco
            (64, 128, 204),  # f engarce
        ],
        "s16": {
            "px": 2.5, "py": 8.5, "tx": 2.5, "ty": 2.0,
            "rows": [
                "..a..",
                ".aea.",
                "adeda",
                ".ada.",
                ".afa.",
                "..c..",
                "..b..",
                "..c..",
                "..b..",
                "..c..",
                "..b..",
                "..a..",
            ],
        },
        "s32": {
            "px": 5.0, "py": 18.0, "tx": 5.0, "ty": 4.0,
            "rows": [
                "....aa....",
                "...aeea...",
                "..aeedda..",
                ".aeeeedia.",
                ".aeddidda.",
                "..adddda..",
                "...affa...",
                "...acca...",
                "...abba...",
                "...acca...",
                "...abba...",
                "...acca...",
                "...abba...",
                "...acca...",
                "...abba...",
                "...acca...",
                "...abba...",
                "...acca...",
                "...abba...",
                "...acca...",
                "...abba...",
                "...affa...",
                "...adda...",
                "....aa....",
            ],
        },
    },
    "EarthStaff": {
        "file": "baculo_telurico.png",
        "pal": [
            (54, 36, 22),    # a contorno piedra oscura
            (108, 74, 44),   # b roble sombra
            (156, 112, 66),  # c roble medio
            (204, 148, 62),  # d ambar medio
            (252, 222, 118), # e ambar brillo
            (132, 118, 98),  # f piedra engarce
        ],
        "s16": {
            "px": 2.5, "py": 8.5, "tx": 2.5, "ty": 2.0,
            "rows": [
                ".aaa.",
                "adefa",
                "aeeda",
                "afdfa",
                ".afa.",
                "..c..",
                "..b..",
                "..c..",
                "..b..",
                "..c..",
                "..b..",
                "..a..",
            ],
        },
        "s32": {
            "px": 5.0, "py": 18.0, "tx": 5.0, "ty": 4.0,
            "rows": [
                "...aaaa...",
                "..aeeeaa..",
                ".afeeedfa.",
                ".afdeedfa.",
                ".afddddfa.",
                "..affffa..",
                "...affa...",
                "...acca...",
                "...abba...",
                "...acca...",
                "...abba...",
                "...acca...",
                "...abba...",
                "...acca...",
                "...abba...",
                "...acca...",
                "...abba...",
                "...acca...",
                "...abba...",
                "...acca...",
                "...abba...",
                "...affa...",
                "...adda...",
                "....aa....",
            ],
        },
    },
}

# Fix slight typo in FrostStaff s32 rows ("i" -> "d") cleanly before emitting
WEAPONS_SPEC["FrostStaff"]["s32"]["rows"] = [r.replace("i", "d") for r in WEAPONS_SPEC["FrostStaff"]["s32"]["rows"]]


# =============================================================================
# EMISION DE LOS 3 ARCHIVOS .luau
# =============================================================================

ARMOR_META = [
    ("PecheraCuero", "pechera_cuero.png", "Chest", False),
    ("PecheraHierro", "pechera_hierro.png", "Chest", False),
    ("PecheraSombria", "pechera_sombria.png", "Chest", False),
    ("PecheraDraconica", "pechera_draconica.png", "Chest", False),
    ("CascoHierro", "casco_hierro.png", "Helmet", True),
    ("CoronaArcana", "corona_arcana.png", "Helmet", False),
    ("PantalonesCuero", "pantalones_cuero.png", "Pants", False),
    ("PantalonesAcero", "pantalones_acero.png", "Pants", False),
    ("GuantesCazador", "guantes_cazador.png", "Gloves", False),
    ("GuanteletesTitan", "guanteletes_titan.png", "Gloves", False),
    ("BotasCuero", "botas_cuero.png", "Boots", False),
    ("BotasHierro", "botas_hierro.png", "Boots", False),
    ("BotasCelestiales", "botas_celestiales.png", "Boots", False),
]


def draw_armor_frame(sprite_id, slot, res, direction, frame):
    if res == 16:
        if slot == "Chest": return draw_chest16(sprite_id, direction, frame)
        if slot == "Helmet": return draw_helmet16(sprite_id, direction, frame)
        if slot == "Pants": return draw_pants16(sprite_id, direction, frame)
        if slot == "Boots": return draw_boots16(sprite_id, direction, frame)
        if slot == "Gloves": return draw_gloves16(sprite_id, direction, frame)
    else:
        if slot == "Chest": return draw_chest32(sprite_id, direction, frame)
        if slot == "Helmet": return draw_helmet32(sprite_id, direction, frame)
        if slot == "Pants": return draw_pants32(sprite_id, direction, frame)
        if slot == "Boots": return draw_boots32(sprite_id, direction, frame)
        if slot == "Gloves": return draw_gloves32(sprite_id, direction, frame)
    return new_grid(res, res + res // 2)


def emit_palette(lines, indent, pal):
    lines.append(f"{indent}Palette = {{")
    for r, g, b in pal:
        lines.append(f"{indent}\tColor3.fromRGB({r}, {g}, {b}),")
    lines.append(f"{indent}}},")


def generate_hero32_luau():
    frames = build_hero32()
    lines = [
        "-- Generado automaticamente por tools/gen_paperdoll_art.py (no editar a mano).",
        "-- Personaje base HD nativo 32x48 (4 direcciones x 4 frames de caminata, 0 mixels).",
        "local HeroHD32Sprite = {}",
        "",
        "HeroHD32Sprite.GridWidth = 32",
        "HeroHD32Sprite.GridHeight = 48",
        "HeroHD32Sprite.FrameCount = 4",
        "HeroHD32Sprite.IsNativeHD = true",
        'HeroHD32Sprite.Directions = { Down = "Down", Left = "Left", Right = "Right", Up = "Up" }',
        "",
    ]
    emit_palette(lines, "", HERO32_PALETTE)
    lines.append("")
    lines.append("HeroHD32Sprite.Frames = {")
    for d in DIRS:
        lines.append(f"\t{d} = {{")
        for f in range(4):
            lines.append("\t\t{")
            for row in frames[d][f]:
                lines.append(f'\t\t\t"{row}",')
            lines.append("\t\t},")
        lines.append("\t},")
    lines.append("}")
    lines.append("")
    lines.append("return HeroHD32Sprite")
    out = ASSETS_OUT / "HeroHD32Sprite.luau"
    out.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    print(f"[OK] {out.name}: {out.stat().st_size:,} bytes")


def pack_trimmed_layer(g):
    """Recorta filas/columnas vacias y empaqueta en 1 solo string compacto {x, y, w, h, d}.
    Reduce ArmorSprites.luau de 547 KB a ~60 KB (muy por debajo del limite de 200 KB de Roblox)."""
    h, w = len(g), len(g[0])
    min_x, max_x = w, -1
    min_y, max_y = h, -1
    for y in range(h):
        for x in range(w):
            if g[y][x] != ".":
                if x < min_x: min_x = x
                if x > max_x: max_x = x
                if y < min_y: min_y = y
                if y > max_y: max_y = y
    if max_x < min_x:
        return (0, 0, 0, 0, "")
    bw = max_x - min_x + 1
    bh = max_y - min_y + 1
    chars = []
    for y in range(min_y, max_y + 1):
        for x in range(min_x, max_x + 1):
            chars.append(g[y][x])
    return (min_x, min_y, bw, bh, "".join(chars))


def generate_armor_luau():
    lines = [
        "-- Generado automaticamente por tools/gen_paperdoll_art.py (no editar a mano).",
        "-- 13 armaduras con sistema Paperdoll 16x24 nativo (0 mixels, formato compacto):",
        "--   * Paperdoll16: 16x24 nativo (4 dirs x 4 frames) para las 5 razas.",
        "--   * Cada frame es {x, y, w, h, d} recortado al bounding box real (o indice de frame igual).",
        "--   * Icon: 24x24 desde assets/items/*.png para mochila y ranuras de equipo.",
        "local ArmorSprites = {}",
        "",
        "ArmorSprites.Sprites = {}",
        "",
    ]
    for sprite_id, fname, slot, hide_hair in ARMOR_META:
        icon_pal, icon_rows = build_icon_24(ITEMS_DIR / fname, colors=16)
        paper_pal = ARMOR_PALETTES[sprite_id]

        lines.append(f"ArmorSprites.Sprites.{sprite_id} = {{")
        lines.append(f'\tId = "{sprite_id}",')
        lines.append(f'\tSlot = "{slot}",')
        lines.append(f"\tHideHair = {'true' if hide_hair else 'false'},")
        lines.append("\tIconPalette = {")
        for r, g, b in icon_pal:
            lines.append(f"\t\tColor3.fromRGB({r}, {g}, {b}),")
        lines.append("\t},")
        emit_palette(lines, "\t", paper_pal)
        lines.append("\tIcon = {")
        lines.append("\t\tWidth = 24,")
        lines.append("\t\tHeight = 24,")
        lines.append(f'\t\tData = "{"".join(icon_rows)}",')
        lines.append("\t},")

        lines.append("\tPaperdoll16 = {")
        for d in DIRS:
            packed_frames = [pack_trimmed_layer(draw_armor_frame(sprite_id, slot, 16, d, f)) for f in range(4)]
            frame_strs = []
            for idx, pf in enumerate(packed_frames):
                dup_of = None
                for prev in range(idx):
                    if packed_frames[prev] == pf:
                        dup_of = prev + 1
                        break
                if dup_of is not None:
                    frame_strs.append(str(dup_of))
                else:
                    x0, y0, bw, bh, data = pf
                    frame_strs.append(f'{{{x0},{y0},{bw},{bh},"{data}"}}')
            lines.append(f"\t\t{d} = {{ {', '.join(frame_strs)} }},")
        lines.append("\t},")

        lines.append("}")
        lines.append("")

    lines.append("return ArmorSprites")
    out = ASSETS_OUT / "ArmorSprites.luau"
    out.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    size = out.stat().st_size
    assert size < 190_000, f"ArmorSprites.luau too large for Roblox Script.Source limit: {size} bytes"
    print(f"[OK] {out.name}: {size:,} bytes (< 200KB limit)")


def generate_weapon_luau():
    lines = [
        "-- Generado automaticamente por tools/gen_paperdoll_art.py (no editar a mano).",
        "-- 8 armas con sprites 100% pixel-matched 16x24 (0 mixels) e iconos 24x24.",
        "local WeaponSprites = {}",
        "",
        "WeaponSprites.Sprites = {}",
        "",
    ]
    for wid, spec in WEAPONS_SPEC.items():
        icon_pal, icon_rows = build_icon_24(WEAPONS_DIR / spec["file"], colors=16)
        s16 = spec["s16"]
        lines.append(f"WeaponSprites.Sprites.{wid} = {{")
        lines.append(f'\tId = "{wid}",')
        emit_palette(lines, "\t", spec["pal"])
        lines.append("\tIconPalette = {")
        for r, g, b in icon_pal:
            lines.append(f"\t\tColor3.fromRGB({r}, {g}, {b}),")
        lines.append("\t},")
        lines.append("\tSprite16 = {")
        lines.append(f"\t\tGridWidth = {len(s16['rows'][0])},")
        lines.append(f"\t\tGridHeight = {len(s16['rows'])},")
        lines.append(f"\t\tPivotX = {s16['px']},")
        lines.append(f"\t\tPivotY = {s16['py']},")
        lines.append(f"\t\tTipX = {s16['tx']},")
        lines.append(f"\t\tTipY = {s16['ty']},")
        lines.append("\t\tRows = {")
        for r in s16["rows"]:
            lines.append(f'\t\t\t"{r}",')
        lines.append("\t\t},")
        lines.append("\t},")
        lines.append("\tIcon = {")
        lines.append("\t\tWidth = 24,")
        lines.append("\t\tHeight = 24,")
        lines.append(f'\t\tData = "{"".join(icon_rows)}",')
        lines.append("\t},")
        lines.append("}")
        lines.append("")

    lines.append("return WeaponSprites")
    out = ASSETS_OUT / "WeaponSprites.luau"
    out.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    print(f"[OK] {out.name}: {out.stat().st_size:,} bytes")


def main():
    generate_armor_luau()
    generate_weapon_luau()
    print("[SUCCESS] Assets Paperdoll 16x24 generados con exito.")


if __name__ == "__main__":
    main()
