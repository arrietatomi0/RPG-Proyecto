#!/usr/bin/env python3
"""Genera src/ReplicatedStorage/Shared/Assets/ArmorSprites.luau desde assets/items/*.png.

Arquitectura v2 (sub-grilla 2x = 32x48 sobre la silueta exacta 16x24 de todas las razas):
  - Icono de inventario: 24x24 con paleta de hasta 16 colores (a..p), nítido y con personalidad.
  - Texturas Paint en 4 direcciones (Down, Left, Right, Up) con alta definicion 2x:
      * Chest:  24x12 (sub-filas 22..33, hombreras + peto + cinturon; deja brazos libres)
      * Helmet: 20x11 (sub-filas 2..12, casco/corona sobre frente; deja ojos/rostro libres)
      * Pants:  20x7  (sub-filas 33..39, grebas/quijotes conservando separacion de piernas)
      * Boots:  20x8  (sub-filas 38..45, par de botas separadas con suela y brillo)
      * Gloves: 8x8   (sub-filas 26..33, solo antebrazos/manos)
  - NUNCA agrega pixeles fuera de la silueta 16x24 del personaje (cumple AGENTS.md).
  - Preserva contornos oscuros (OutlineColor) para que la armadura nunca se vea como un bloque plano.

Uso: python tools/gen_armor_art.py
"""
from pathlib import Path
from PIL import Image, ImageEnhance, ImageOps

ROOT = Path(__file__).resolve().parent.parent
SRC_DIR = ROOT / "assets" / "items"
OUT = ROOT / "src" / "ReplicatedStorage" / "Shared" / "Assets" / "ArmorSprites.luau"

VIEW_ORDER = ["Down", "Left", "Right", "Up"]
LETTERS = "abcdefghijklmnop"
PALETTE_COLORS = 16
ICON_SIZE = 24


def luminance(c):
    return 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]


def make_palette(images, colors=PALETTE_COLORS):
    pixels = []
    for im in images:
        for c in im.getdata():
            if c[3] >= 120:
                pixels.append((c[0], c[1], c[2]))
    if not pixels:
        return [(128, 128, 128)]
    strip = Image.new("RGB", (len(pixels), 1))
    strip.putdata(pixels)
    q = strip.quantize(colors=colors, method=Image.Quantize.MEDIANCUT)
    raw = q.getpalette()[: colors * 3]
    pal = [(raw[i * 3], raw[i * 3 + 1], raw[i * 3 + 2]) for i in range(colors)]
    # Ordenar paleta de mas oscuro a mas claro (indice 1 = contorno oscuro).
    pal.sort(key=luminance)
    return pal


def quantize_rgba(im: Image.Image, palette, alpha_threshold=110) -> Image.Image:
    im = im.convert("RGBA")
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    ip = im.load()
    op = out.load()
    for y in range(im.size[1]):
        for x in range(im.size[0]):
            r, g, b, a = ip[x, y]
            if a < alpha_threshold:
                continue
            best = 0
            best_d = 1 << 30
            for i, (pr, pg, pb) in enumerate(palette):
                d = (r - pr) ** 2 + (g - pg) ** 2 + (b - pb) ** 2
                if d < best_d:
                    best_d = d
                    best = i
            op[x, y] = palette[best] + (255,)
    return out


def pad_square(im: Image.Image) -> Image.Image:
    w, h = im.size
    side = max(w, h)
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.paste(im, ((side - w) // 2, (side - h) // 2))
    return sq


def fill_opaque(im: Image.Image) -> Image.Image:
    """Rellena pixeles transparentes con el color opaco mas cercano para texturas Paint."""
    out = im.convert("RGBA").copy()
    px = out.load()
    w, h = out.size
    opaque = [(x, y, px[x, y]) for y in range(h) for x in range(w) if px[x, y][3] >= 120]
    if not opaque:
        return out
    for y in range(h):
        for x in range(w):
            if px[x, y][3] < 120:
                best = None
                best_d = 1 << 30
                for ox, oy, col in opaque:
                    d = (ox - x) ** 2 + (oy - y) ** 2
                    if d < best_d:
                        best_d = d
                        best = col
                px[x, y] = best
    return out


def boost_clarity(im: Image.Image, contrast=1.18, sat=1.12) -> Image.Image:
    rgba = im.convert("RGBA")
    r, g, b, a = rgba.split()
    rgb = Image.merge("RGB", (r, g, b))
    rgb = ImageEnhance.Contrast(rgb).enhance(contrast)
    rgb = ImageEnhance.Color(rgb).enhance(sat)
    nr, ng, nb = rgb.split()
    return Image.merge("RGBA", (nr, ng, nb, a))


def derive_four_views(src: Image.Image, slot: str, target_size, crop_box=None, keep_alpha=False):
    """Genera las 4 vistas (Down, Left, Right, Up) adaptadas a la anatomia de cada ranura."""
    im = src.convert("RGBA")
    if crop_box:
        w, h = im.size
        x0, y0, x1, y1 = crop_box
        im = im.crop((int(w * x0), int(h * y0), int(w * x1), int(h * y1)))
        bbox = im.getbbox()
        if bbox:
            im = im.crop(bbox)

    tw, th = target_size
    front_raw = boost_clarity(im).resize((tw, th), Image.Resampling.LANCZOS)

    # Vista de espalda (Up): suaviza el centro frontal (sin gema delantera/hebilla frontal)
    # y refuerza una costura/espina sutil en el centro + oscurece un toque la parte superior.
    up_raw = front_raw.copy()
    upx = up_raw.load()
    if slot == "Chest":
        # Copiar lados de la placa hacia el centro superior para espalda limpia de placa
        cx = tw // 2
        for y in range(1, max(2, th - 3)):
            for dx in range(-3, 4):
                sx = cx + (5 if dx >= 0 else -5)
                if 0 <= sx < tw and 0 <= cx + dx < tw:
                    r, g, b, a = upx[sx, y]
                    if a >= 100:
                        if dx == 0:
                            upx[cx + dx, y] = (int(r * 0.72), int(g * 0.72), int(b * 0.72), a)
                        else:
                            upx[cx + dx, y] = (int(r * 0.92), int(g * 0.92), int(b * 0.92), a)
    elif slot == "Helmet":
        # Espalda del casco: oscurece ligeramente para profundidad
        for y in range(th):
            for x in range(tw):
                r, g, b, a = upx[x, y]
                if a >= 100:
                    upx[x, y] = (int(r * 0.88), int(g * 0.88), int(b * 0.88), a)

    # Vistas laterales (Left y Right): recorte de mitad izquierda/derecha reescalado
    w, h = im.size
    if slot == "Gloves":
        # Guantes: la imagen trae un par; usar el guante izquierdo para Left y derecho para Right
        left_crop = im.crop((0, 0, w // 2, h))
        right_crop = im.crop((w // 2, 0, w, h))
        lb = left_crop.getbbox()
        rb = right_crop.getbbox()
        if lb:
            left_crop = left_crop.crop(lb)
        if rb:
            right_crop = right_crop.crop(rb)
        front_raw = boost_clarity(left_crop).resize((tw, th), Image.Resampling.LANCZOS)
        up_raw = ImageOps.mirror(front_raw)
        left_raw = boost_clarity(left_crop).resize((tw, th), Image.Resampling.LANCZOS)
        right_raw = boost_clarity(right_crop).resize((tw, th), Image.Resampling.LANCZOS)
    elif slot == "Boots":
        # Botas: frente muestra el par; perfil muestra una sola bota limpia
        one_boot = im.crop((0, 0, w // 2, h))
        bb = one_boot.getbbox()
        if bb:
            one_boot = one_boot.crop(bb)
        side_raw = boost_clarity(one_boot).resize((tw, th), Image.Resampling.LANCZOS)
        left_raw = side_raw
        right_raw = ImageOps.mirror(side_raw)
    else:
        # Chest, Helmet, Pants: mitad lateral + leve desplazamiento para perfil coherente
        left_crop = im.crop((0, 0, int(w * 0.62), h))
        right_crop = im.crop((int(w * 0.38), 0, w, h))
        left_raw = boost_clarity(left_crop).resize((tw, th), Image.Resampling.LANCZOS)
        right_raw = boost_clarity(right_crop).resize((tw, th), Image.Resampling.LANCZOS)

    views = {"Down": front_raw, "Left": left_raw, "Right": right_raw, "Up": up_raw}
    if not keep_alpha:
        views = {d: fill_opaque(v) for d, v in views.items()}
    return views


def encode_rows(im: Image.Image, palette):
    idx_by_col = {tuple(c): i for i, c in enumerate(palette)}
    px = im.load()
    rows = []
    for y in range(im.size[1]):
        row = []
        for x in range(im.size[0]):
            r, g, b, a = px[x, y]
            if a < 110:
                row.append(".")
            else:
                row.append(LETTERS[idx_by_col[(r, g, b)]])
        rows.append("".join(row))
    return rows


# Especificacion completa de las 13 armaduras (todas generadas con Gemini).
#   sprite_id, file_name, slot, mode, (y0, y1) en sub-grilla 32x48, (tw, th), crop_box, keep_alpha
ARMOR_SPECS = [
    ("PecheraCuero", "pechera_cuero.png", "Chest", "Chest", (22, 33), (24, 12), None, False),
    ("PecheraHierro", "pechera_hierro.png", "Chest", "Chest", (22, 33), (24, 12), None, False),
    ("PecheraSombria", "pechera_sombria.png", "Chest", "Chest", (22, 33), (24, 12), None, False),
    ("PecheraDraconica", "pechera_draconica.png", "Chest", "Chest", (22, 33), (24, 12), None, False),
    # Yelmo de Hierro: se toma el 58% superior (cupula + cresta + banda frontal con remaches)
    # para cubrir la cabeza/frente SIN tapar los ojos ni la cara del personaje.
    ("CascoHierro", "casco_hierro.png", "Helmet", "Helmet", (2, 13), (20, 12), (0.0, 0.0, 1.0, 0.58), False),
    # Corona Arcana: corona abierta con gema central sobre la frente; respeta transparencia.
    ("CoronaArcana", "corona_arcana.png", "Helmet", "Crown", (3, 13), (22, 11), None, True),
    ("PantalonesCuero", "pantalones_cuero.png", "Pants", "Pants", (33, 39), (20, 7), (0.0, 0.0, 1.0, 0.65), False),
    ("PantalonesAcero", "pantalones_acero.png", "Pants", "Pants", (33, 39), (20, 7), (0.0, 0.0, 1.0, 0.72), False),
    ("GuantesCazador", "guantes_cazador.png", "Gloves", "Gloves", (26, 33), (8, 8), None, False),
    ("GuanteletesTitan", "guanteletes_titan.png", "Gloves", "Gloves", (26, 33), (8, 8), None, False),
    ("BotasCuero", "botas_cuero.png", "Boots", "Boots", (38, 45), (20, 8), None, False),
    ("BotasHierro", "botas_hierro.png", "Boots", "Boots", (38, 45), (20, 8), None, False),
    ("BotasCelestiales", "botas_celestiales.png", "Boots", "Boots", (38, 45), (20, 8), None, False),
]


def build_armor(spec):
    sprite_id, file_name, slot, mode, (y0, y1), tex_size, crop_box, keep_alpha = spec
    src = Image.open(SRC_DIR / file_name).convert("RGBA")

    # Icono 24x24 de alta claridad para el inventario
    icon_raw = boost_clarity(pad_square(src), contrast=1.12, sat=1.08).resize(
        (ICON_SIZE, ICON_SIZE), Image.Resampling.LANCZOS
    )
    views_raw = derive_four_views(src, slot, tex_size, crop_box=crop_box, keep_alpha=keep_alpha)

    palette = make_palette([icon_raw] + list(views_raw.values()), colors=PALETTE_COLORS)
    icon_q = quantize_rgba(icon_raw, palette, alpha_threshold=100)
    views_q = {
        d: quantize_rgba(v, palette, alpha_threshold=95 if keep_alpha else 10)
        for d, v in views_raw.items()
    }
    # OutlineColor: color mas oscuro de la paleta (se usa para preservar contornos 1px del personaje)
    outline = palette[0]
    return {
        "id": sprite_id,
        "slot": slot,
        "mode": mode,
        "y0": y0,
        "y1": y1,
        "palette": palette,
        "outline": outline,
        "textures": views_q,
        "icon": icon_q,
    }


def emit_armor(lines, data):
    lines.append(f"ArmorSprites.Sprites.{data['id']} = {{")
    lines.append(f'\tId = "{data["id"]}",')
    lines.append(f'\tSlot = "{data["slot"]}",')
    lines.append("\tWidth = 32,")
    lines.append("\tHeight = 48,")
    lines.append("\tSubScale = 2,")
    r, g, b = data["outline"]
    lines.append(f"\tOutlineColor = Color3.fromRGB({r}, {g}, {b}),")
    lines.append("\tPalette = {")
    for (pr, pg, pb) in data["palette"]:
        lines.append(f"\t\tColor3.fromRGB({pr}, {pg}, {pb}),")
    lines.append("\t},")
    lines.append("\tPaint = {")
    lines.append("\t\tScale = 2,")
    lines.append(f'\t\tMode = "{data["mode"]}",')
    lines.append(f"\t\tY0 = {data['y0']},")
    lines.append(f"\t\tY1 = {data['y1']},")
    lines.append("\t\tTextures = {")
    for d in VIEW_ORDER:
        lines.append(f"\t\t\t{d} = {{")
        for row in encode_rows(data["textures"][d], data["palette"]):
            lines.append(f'\t\t\t\t"{row}",')
        lines.append("\t\t\t},")
    lines.append("\t\t},")
    lines.append("\t},")
    lines.append("\tIcon = {")
    lines.append(f"\t\tWidth = {data['icon'].size[0]},")
    lines.append(f"\t\tHeight = {data['icon'].size[1]},")
    lines.append("\t\tRows = {")
    for row in encode_rows(data["icon"], data["palette"]):
        lines.append(f'\t\t\t"{row}",')
    lines.append("\t\t},")
    lines.append("\t},")
    lines.append("}")
    lines.append("")


def main():
    lines = [
        "-- Generado automaticamente por tools/gen_armor_art.py desde assets/items/*.png (no editar a mano).",
        "-- Capas de armadura 2x sub-pixel (grilla 32x48 estrictamente enmascarada a la silueta 16x24",
        "-- de las 5 razas en 4 direcciones) + iconos 24x24 de 16 colores para el inventario.",
        "local ArmorSprites = {}",
        "",
        "ArmorSprites.Sprites = {}",
        "",
    ]
    for spec in ARMOR_SPECS:
        data = build_armor(spec)
        emit_armor(lines, data)
        print(f"[ArmorSprites] {data['id']}: {len(data['palette'])} colores, icono {ICON_SIZE}x{ICON_SIZE}, tex {data['textures']['Down'].size}")
    lines.append("return ArmorSprites")
    OUT.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    print("escrito", OUT, OUT.stat().st_size, "bytes")


if __name__ == "__main__":
    main()
