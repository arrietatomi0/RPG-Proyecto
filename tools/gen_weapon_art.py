#!/usr/bin/env python3
"""Genera src/ReplicatedStorage/Shared/Assets/WeaponSprites.luau desde assets/weapons/*.png.

Cada arma genera:
  - Icon: 24x24 de 16 colores para el inventario (alta definicion y personalidad).
  - HandSprite: sprite vertical compacto en resolucion 2x sub-pixel (10..16 x 22..26)
    para dibujar en la mano del personaje dentro de CharacterRig (lienzo 128x96),
    con PivotX/PivotY (agarre) y TipX/TipY (punta para estelas y brillo elemental).

Uso: python tools/gen_weapon_art.py
"""
from pathlib import Path
from PIL import Image, ImageEnhance

ROOT = Path(__file__).resolve().parent.parent
SRC_DIR = ROOT / "assets" / "weapons"
OUT = ROOT / "src" / "ReplicatedStorage" / "Shared" / "Assets" / "WeaponSprites.luau"

LETTERS = "abcdefghijklmnop"
PALETTE_COLORS = 16
ICON_SIZE = 24


def luminance(c):
    return 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]


def make_palette(images, colors=PALETTE_COLORS):
    pixels = []
    for im in images:
        for c in im.getdata():
            if c[3] >= 110:
                pixels.append((c[0], c[1], c[2]))
    unique = sorted(set(pixels), key=luminance)
    if len(unique) <= colors:
        return unique
    strip = Image.new("RGB", (len(pixels), 1))
    strip.putdata(pixels)
    q = strip.quantize(colors=colors, method=Image.Quantize.MEDIANCUT)
    raw = q.getpalette()
    count = min(colors, len(raw) // 3)
    pal = [(raw[i * 3], raw[i * 3 + 1], raw[i * 3 + 2]) for i in range(count)]
    pal.sort(key=luminance)
    return pal


def quantize_rgba(im: Image.Image, palette, alpha_threshold=100) -> Image.Image:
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


def encode_rows(im: Image.Image, palette):
    idx_by_col = {tuple(c): i for i, c in enumerate(palette)}
    px = im.load()
    rows = []
    for y in range(im.size[1]):
        row = []
        for x in range(im.size[0]):
            r, g, b, a = px[x, y]
            if a < 100:
                row.append(".")
            else:
                row.append(LETTERS[idx_by_col[(r, g, b)]])
        rows.append("".join(row))
    return rows


# (weapon_id, file_name, hand_height, pivot_y_frac, tip_y_frac)
WEAPON_SPECS = [
    ("Sword", "espada_hierro.png", 24, 0.80, 0.08),
    ("PaladinBlade", "mandoble_solar.png", 28, 0.78, 0.08),
    ("RiftKatana", "filo_vacio.png", 26, 0.80, 0.07),
    ("TitanHammer", "martillo_titanico.png", 26, 0.76, 0.16),
    ("Staff", "baston_arcano.png", 26, 0.68, 0.18),
    ("FireStaff", "baculo_igneo.png", 26, 0.68, 0.16),
    ("FrostStaff", "baculo_glacial.png", 26, 0.68, 0.16),
    ("EarthStaff", "baculo_telurico.png", 26, 0.68, 0.18),
]


def build_weapon(spec):
    weapon_id, file_name, hand_h, pivot_y_frac, tip_y_frac = spec
    src = Image.open(SRC_DIR / file_name).convert("RGBA")
    bbox = src.getbbox()
    if bbox:
        src = src.crop(bbox)

    # Si es alta resolucion (Gemini), usar LANCZOS; si ya es pixel art compacto, mantener nitidez
    is_hires = max(src.size) > 48
    resample = Image.Resampling.LANCZOS if is_hires else Image.Resampling.NEAREST

    # Icono 24x24: ligeramente inclinado o centrado en cuadrado para llenar el hueco
    sq = pad_square(src)
    if is_hires:
        r, g, b, a = sq.split()
        rgb = ImageEnhance.Contrast(Image.merge("RGB", (r, g, b))).enhance(1.12)
        nr, ng, nb = rgb.split()
        sq = Image.merge("RGBA", (nr, ng, nb, a))
    icon_raw = sq.resize((ICON_SIZE, ICON_SIZE), resample)

    # Sprite en mano (2x sub-pixel, altura hand_h manteniendo proporcion)
    w, h = src.size
    hand_w = max(8, min(18, round(w * hand_h / max(1, h))))
    hand_raw = src.resize((hand_w, hand_h), resample)

    palette = make_palette([icon_raw, hand_raw], colors=PALETTE_COLORS)
    icon_q = quantize_rgba(icon_raw, palette, alpha_threshold=95)
    hand_q = quantize_rgba(hand_raw, palette, alpha_threshold=95)

    return {
        "id": weapon_id,
        "palette": palette,
        "hand": hand_q,
        "icon": icon_q,
        "pivotX": round(hand_w * 0.5, 2),
        "pivotY": round(hand_h * pivot_y_frac, 2),
        "tipX": round(hand_w * 0.5, 2),
        "tipY": round(hand_h * tip_y_frac, 2),
    }


def emit_weapon(lines, data):
    hand = data["hand"]
    icon = data["icon"]
    lines.append(f"WeaponSprites.Sprites.{data['id']} = {{")
    lines.append(f'\tId = "{data["id"]}",')
    lines.append(f"\tGridWidth = {hand.size[0]},")
    lines.append(f"\tGridHeight = {hand.size[1]},")
    lines.append("\tSubScale = 2,")
    lines.append(f"\tPivotX = {data['pivotX']},")
    lines.append(f"\tPivotY = {data['pivotY']},")
    lines.append(f"\tTipX = {data['tipX']},")
    lines.append(f"\tTipY = {data['tipY']},")
    lines.append("\tPalette = {")
    for (r, g, b) in data["palette"]:
        lines.append(f"\t\tColor3.fromRGB({r}, {g}, {b}),")
    lines.append("\t},")
    lines.append("\tRows = {")
    for row in encode_rows(hand, data["palette"]):
        lines.append(f'\t\t"{row}",')
    lines.append("\t},")
    lines.append("\tIcon = {")
    lines.append(f"\t\tWidth = {icon.size[0]},")
    lines.append(f"\t\tHeight = {icon.size[1]},")
    lines.append("\t\tRows = {")
    for row in encode_rows(icon, data["palette"]):
        lines.append(f'\t\t\t"{row}",')
    lines.append("\t\t},")
    lines.append("\t},")
    lines.append("}")
    lines.append("")


def main():
    lines = [
        "-- Generado automaticamente por tools/gen_weapon_art.py desde assets/weapons/*.png (no editar a mano).",
        "-- Sprites de armas en resolucion 2x sub-pixel para CharacterRig (128x96) e iconos 24x24 para inventario.",
        "local WeaponSprites = {}",
        "",
        "WeaponSprites.Sprites = {}",
        "",
    ]
    for spec in WEAPON_SPECS:
        data = build_weapon(spec)
        emit_weapon(lines, data)
        print(f"[WeaponSprites] {data['id']}: {len(data['palette'])} colores, hand {data['hand'].size}, icon {ICON_SIZE}x{ICON_SIZE}")
    lines.append("return WeaponSprites")
    OUT.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    print("escrito", OUT, OUT.stat().st_size, "bytes")


if __name__ == "__main__":
    main()
