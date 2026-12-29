#!/usr/bin/env python3
"""Genera src/ReplicatedStorage/Shared/Assets/ArmorSprites.luau.

Todas las armaduras se adaptan a TODOS los sprites jugables en la grilla 16x24
y en las 4 direcciones (Down, Left, Right, Up); nunca se escala al cuerpo entero.
Medidas finales:
  - Pecheras: capa 8x6 solo en el pecho.
      Down/Up/Left: x=4..11, y=11..16 | Right: x=3..10, y=11..16.
  - Botas: capa 10x4 solo en los pies (filas 19..22).
      Todas las direcciones: x=3..12.
  - Icono del inventario: 16x16.

Uso: python tools/gen_armor_art.py
"""
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC_DIR = ROOT / "assets" / "items"
OUT = ROOT / "src" / "ReplicatedStorage" / "Shared" / "Assets" / "ArmorSprites.luau"

VIEW_ORDER = ["Down", "Left", "Right", "Up"]  # frente, izquierda, derecha, espalda
# (ancho, alto, offsetX, offsetY) dentro de la grilla 16x24
CHEST_PLACEMENT = {
    "Down": (8, 6, 4, 11),
    "Left": (8, 6, 4, 11),
    "Right": (8, 6, 3, 11),
    "Up": (8, 6, 4, 11),
}
BOOTS_PLACEMENT = {
    "Down": (10, 4, 3, 19),
    "Left": (10, 4, 3, 19),
    "Right": (10, 4, 3, 19),
    "Up": (10, 4, 3, 19),
}
LETTERS = "abcdefghij"
PALETTE_COLORS = 10


def make_palette(images, colors=PALETTE_COLORS):
    pixels = []
    for im in images:
        for c in im.getdata():
            if c[3] > 0:
                pixels.append((c[0], c[1], c[2]))
    strip = Image.new("RGB", (len(pixels), 1))
    strip.putdata(pixels)
    q = strip.quantize(colors=colors, method=Image.Quantize.MEDIANCUT)
    raw = q.getpalette()[: colors * 3]
    return [(raw[i * 3], raw[i * 3 + 1], raw[i * 3 + 2]) for i in range(colors)]


def quantize_to_palette(im, palette):
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    ip = im.load()
    op = out.load()
    for y in range(im.size[1]):
        for x in range(im.size[0]):
            r, g, b, a = ip[x, y]
            if a == 0:
                continue
            best = 0
            best_dist = 1 << 30
            for i, (pr, pg, pb) in enumerate(palette):
                d = (r - pr) ** 2 + (g - pg) ** 2 + (b - pb) ** 2
                if d < best_dist:
                    best_dist = d
                    best = i
            op[x, y] = palette[best] + (255,)
    return out


def clean_alpha(im, threshold=128):
    out = im.convert("RGBA").copy()
    p = out.load()
    for y in range(out.size[1]):
        for x in range(out.size[0]):
            r, g, b, a = p[x, y]
            p[x, y] = (r, g, b, 255) if a >= threshold else (0, 0, 0, 0)
    return out


def fill_texture(im):
    """Rellena los pixeles transparentes con el color opaco mas cercano.

    Las texturas de Paint se pintan sobre todos los pixeles del cuerpo en la
    zona (sin dejar ver la piel original a traves de huecos).
    """
    out = im.convert("RGBA").copy()
    px = out.load()
    w, h = out.size
    opaque = [(x, y, px[x, y]) for y in range(h) for x in range(w) if px[x, y][3] > 0]
    if not opaque:
        return out
    for y in range(h):
        for x in range(w):
            if px[x, y][3] == 0:
                best = None
                best_d = 1 << 30
                for ox, oy, color in opaque:
                    d = (ox - x) ** 2 + (oy - y) ** 2
                    if d < best_d:
                        best_d = d
                        best = color
                px[x, y] = best
    return out


def _luminance(color):
    return 0.299 * color[0] + 0.587 * color[1] + 0.114 * color[2]


def _palette_ranks(palette):
    order = sorted(range(len(palette)), key=lambda i: _luminance(palette[i]))
    return order, {idx: rank for rank, idx in enumerate(order)}


def enhance_paint_texture(im, palette, kind, direction, contrast=1.15):
    """Mantiene la forma del arte original y le suma detalles en pixeles.

    - Sube un poco el contraste para que se lean pliegues y placas.
    - Pecheras: cinturon oscuro con hebilla clara y remaches/brillos suaves.
    - Botas: suela oscura, cana con brillo y hebilla clara.
    Los pixeles siempre salen de la paleta del objeto.
    """
    order, rank_of = _palette_ranks(palette)
    color_to_index = {tuple(c): i for i, c in enumerate(palette)}
    w, h = im.size
    px = im.load()
    ranks = []
    for y in range(h):
        row = []
        for x in range(w):
            idx = color_to_index.get(tuple(px[x, y][:3]), order[0])
            t = rank_of[idx]
            v = round(4.5 + (t - 4.5) * contrast)
            row.append(max(0, min(9, v)))
        ranks.append(row)

    if kind == "chest":
        # cinturon: ultima fila un tono mas oscura
        for x in range(w):
            ranks[h - 1][x] = max(0, ranks[h - 1][x] - 1)
        cx = w // 2
        if direction in ("Down", "Up"):
            ranks[h - 1][cx - 1] = max(ranks[h - 1][cx - 1], 8)
            ranks[h - 1][cx] = max(ranks[h - 1][cx], 9)
            points = [(1, 1), (w - 2, 1)]
        elif direction == "Left":
            ranks[h - 1][cx] = max(ranks[h - 1][cx], 8)
            points = [(2, 1), (w - 3, 2)]
        else:
            ranks[h - 1][cx] = max(ranks[h - 1][cx], 8)
            points = [(1, 2), (w - 3, 1)]
        # remaches/brillos suaves en la parte superior
        for x, y in points:
            if 0 <= x < w and 0 <= y < h:
                ranks[y][x] = min(9, ranks[y][x] + 1)
    elif kind == "boots":
        # suela bien oscura
        for x in range(w):
            ranks[h - 1][x] = 0 if ranks[h - 1][x] <= 1 else min(ranks[h - 1][x], 2) - 1
        # cana: brillo en los pixeles claros de arriba
        for x in range(w):
            if ranks[0][x] >= 4:
                ranks[0][x] = min(9, ranks[0][x] + 1)
        # hebilla clara
        if direction in ("Down", "Up"):
            for x in (2, w - 3):
                ranks[1][x] = min(9, max(ranks[1][x], 8))
        elif direction == "Left":
            ranks[1][w - 4] = min(9, max(ranks[1][w - 4], 8))
        else:
            ranks[1][3] = min(9, max(ranks[1][3], 8))

    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    op = out.load()
    for y in range(h):
        for x in range(w):
            color = palette[order[ranks[y][x]]]
            op[x, y] = (color[0], color[1], color[2], 255)
    return out


def make_paint(layers, y0, y1, palette=None, detail_kind=None):
    textures = {}
    for d in VIEW_ORDER:
        layer = layers[d]
        bbox = layer.getbbox()
        crop = layer.crop(bbox) if bbox else layer
        tex = fill_texture(crop)
        if palette is not None and detail_kind:
            tex = enhance_paint_texture(tex, palette, detail_kind, d)
        textures[d] = tex
    return {"y0": y0, "y1": y1, "textures": textures}


def paste_layer(scaled):
    big = Image.new("RGBA", (16, 24), (0, 0, 0, 0))
    # scaled is 8x6; el offset se aplica al llamar
    return big, scaled


def encode_rows(im, palette):
    index_by_color = {tuple(color): i for i, color in enumerate(palette)}
    px = im.load()
    rows = []
    for y in range(im.size[1]):
        row = []
        for x in range(im.size[0]):
            r, g, b, a = px[x, y]
            if a == 0:
                row.append(".")
            else:
                row.append(LETTERS[index_by_color[(r, g, b)]])
        rows.append("".join(row))
    return rows


# ---------------------------------------------------------------------------
# Pechera de Cuero: la imagen original viene en bloques de 16 px por pixel
# logico; se muestrea la grilla nativa (16x16 / 14x16) y se cuantiza la paleta.
# ---------------------------------------------------------------------------
CUERO_BOXES = {
    "Down": (128, 144, 384, 400),
    "Left": (656, 144, 880, 400),
    "Right": (1168, 144, 1392, 400),
    "Up": (1664, 144, 1920, 400),
}


def build_cuero():
    src = Image.open(SRC_DIR / "pechera-cuero.png").convert("RGBA")
    sp = src.load()
    grids = {}
    for d, (x0, y0, x1, y1) in CUERO_BOXES.items():
        gw, gh = (x1 - x0) // 16, (y1 - y0) // 16
        im = Image.new("RGBA", (gw, gh), (0, 0, 0, 0))
        px = im.load()
        for gy in range(gh):
            for gx in range(gw):
                cx = x0 + gx * 16 + 8
                cy = y0 + gy * 16 + 8
                rs = gs = bs = al = 0
                for dy in (-3, 0, 3):
                    for dx in (-3, 0, 3):
                        r, g, b, a = sp[cx + dx, cy + dy]
                        rs += r * a
                        gs += g * a
                        bs += b * a
                        al += a
                a = al // 9
                if a < 80:
                    continue
                px[gx, gy] = (rs // al, gs // al, bs // al, 255)
        grids[d] = im

    palette = make_palette(list(grids.values()))
    qgrids = {d: quantize_to_palette(im, palette) for d, im in grids.items()}
    layers = {}
    for d in VIEW_ORDER:
        tw, th, ox, oy = CHEST_PLACEMENT[d]
        big = Image.new("RGBA", (16, 24), (0, 0, 0, 0))
        big.paste(qgrids[d].resize((tw, th), Image.NEAREST), (ox, oy))
        layers[d] = big
    icon = qgrids["Down"]  # 16x16
    paint = make_paint(layers, 11, 16, palette, "chest")
    return palette, layers, icon, paint


# ---------------------------------------------------------------------------
# Procesamiento generico (cualquier pechera nueva en assets/items):
# recorta cada una de las 4 vistas, la adapta a 8x6 (y el icono a 16x16) y
# cuantiza la paleta. Las 4 vistas deben estar en orden frente, izq, der, espalda.
# ---------------------------------------------------------------------------
def find_view_boxes(im, alpha_threshold=40):
    w, h = im.size
    px = im.load()
    cols = [any(px[x, y][3] > alpha_threshold for y in range(h)) for x in range(w)]
    runs = []
    start = None
    for x, has in enumerate(cols + [False]):
        if has and start is None:
            start = x
        elif not has and start is not None:
            if x - start > 20:
                runs.append((start, x))
            start = None
    boxes = []
    for x0, x1 in runs:
        ys = [y for y in range(h) if any(px[x, y][3] > alpha_threshold for x in range(x0, x1))]
        boxes.append((x0, min(ys), x1, max(ys) + 1))
    return boxes


def build_generic(file_name, placement, icon_size=16, run_groups=None, paint_rows=None,
                  paint_detail=None):
    im = Image.open(SRC_DIR / file_name).convert("RGBA")
    boxes = find_view_boxes(im)
    if run_groups:
        merged = []
        for group in run_groups:
            x0, y0, x1, y1 = boxes[group[0]]
            for index in group[1:]:
                bx0, by0, bx1, by1 = boxes[index]
                x0, y0, x1, y1 = min(x0, bx0), min(y0, by0), max(x1, bx1), max(y1, by1)
            merged.append((x0, y0, x1, y1))
        boxes = merged
    if len(boxes) != 4:
        raise SystemExit(f"{file_name}: se esperaban 4 vistas y se encontraron {len(boxes)}")
    by_dir = dict(zip(VIEW_ORDER, boxes))

    raw_layers = {}
    for d in VIEW_ORDER:
        tw, th, _, _ = placement[d]
        crop = im.crop(by_dir[d])
        raw_layers[d] = clean_alpha(crop.resize((tw, th), Image.Resampling.LANCZOS))

    # Icono: vista de frente encajada en un cuadrado transparente.
    front = im.crop(by_dir["Down"])
    w, h = front.size
    side = max(w, h)
    square = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    square.paste(front, ((side - w) // 2, (side - h) // 2))
    raw_icon = clean_alpha(square.resize((icon_size, icon_size), Image.Resampling.LANCZOS))

    palette = make_palette([raw_icon] + [raw_layers[d] for d in VIEW_ORDER])
    qlayers_scaled = {d: quantize_to_palette(raw_layers[d], palette) for d in VIEW_ORDER}
    layers = {}
    for d in VIEW_ORDER:
        _, _, ox, oy = placement[d]
        big = Image.new("RGBA", (16, 24), (0, 0, 0, 0))
        big.paste(qlayers_scaled[d], (ox, oy))
        layers[d] = big
    icon = quantize_to_palette(raw_icon, palette)
    paint = None
    if paint_rows:
        paint = make_paint(layers, paint_rows[0], paint_rows[1], palette, paint_detail)
    return palette, layers, icon, paint


# id de sprite, constructor
SPRITES = [
    ("PecheraCuero", lambda: build_cuero()),
    ("PecheraHierro", lambda: build_generic(
        "pechera-hierro.png", CHEST_PLACEMENT,
        paint_rows=(11, 16),
        paint_detail="chest",
    )),
    # Botas: la hoja trae 6 recortes (frente: 2 botas, izquierda, derecha, espalda: 2 botas).
    ("BotasHierro", lambda: build_generic(
        "botas-hierro.png", BOOTS_PLACEMENT,
        run_groups=[(0, 1), (2,), (3,), (4, 5)],
        paint_rows=(19, 22),
        paint_detail="boots",
    )),
]


def emit_sprite(lines, sprite_id, palette, layers, icon, paint=None):
    lines.append(f"ArmorSprites.Sprites.{sprite_id} = {{")
    lines.append(f'\tId = "{sprite_id}",')
    lines.append("\tWidth = 16,")
    lines.append("\tHeight = 24,")
    lines.append("\tPalette = {")
    for (r, g, b) in palette:
        lines.append(f"\t\tColor3.fromRGB({r}, {g}, {b}),")
    lines.append("\t},")
    lines.append("\tLayers = {")
    for d in VIEW_ORDER:
        lines.append(f"\t\t{d} = {{")
        for row in encode_rows(layers[d], palette):
            lines.append(f'\t\t\t"{row}",')
        lines.append("\t\t},")
    lines.append("\t},")
    if paint:
        lines.append("\tPaint = {")
        lines.append(f"\t\tY0 = {paint['y0']},")
        lines.append(f"\t\tY1 = {paint['y1']},")
        lines.append("\t\tTextures = {")
        for d in VIEW_ORDER:
            lines.append(f"\t\t\t{d} = {{")
            for row in encode_rows(paint["textures"][d], palette):
                lines.append(f'\t\t\t\t"{row}",')
            lines.append("\t\t\t},")
        lines.append("\t\t},")
        lines.append("\t},")
    lines.append("\tIcon = {")
    lines.append(f"\t\tWidth = {icon.size[0]},")
    lines.append(f"\t\tHeight = {icon.size[1]},")
    lines.append("\t\tRows = {")
    for row in encode_rows(icon, palette):
        lines.append(f'\t\t\t"{row}",')
    lines.append("\t\t},")
    lines.append("\t},")
    lines.append("}")
    lines.append("")


def main():
    lines = [
        "-- Generado automaticamente por tools/gen_armor_art.py desde assets/items (no editar a mano).",
        "-- Capas de armadura para superponer al sprite del personaje (grilla 16x24, 4 direcciones)",
        "-- e icono del objeto para el inventario. Cada letra de las filas es un color de Palette.",
        "-- Reglas: pecheras 8x6 (filas 11..16) y botas 10x4 (filas 19..22).",
        "-- Ambas llevan Paint (textura por direccion) y CharacterRig pinta los pixeles reales del cuerpo",
        "-- en esas filas para el cuadro actual (todas las razas y direcciones), sin agregar pixeles extra.",
        "local ArmorSprites = {}",
        "",
        "ArmorSprites.Sprites = {}",
        "",
    ]
    for sprite_id, builder in SPRITES:
        palette, layers, icon, paint = builder()
        emit_sprite(lines, sprite_id, palette, layers, icon, paint)
        print(f"{sprite_id}: paleta {len(palette)} colores, icono {icon.size[0]}x{icon.size[1]}")
    lines.append("return ArmorSprites")
    OUT.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    print("escrito", OUT, OUT.stat().st_size, "bytes")


if __name__ == "__main__":
    main()
