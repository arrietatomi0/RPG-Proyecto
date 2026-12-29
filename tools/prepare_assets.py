#!/usr/bin/env python3
"""Prepara assets/items/*.png y assets/weapons/*.png a partir de las imagenes
generadas por Gemini (chroma-key verde puro #00FF00 sin halo) y sprites pixel art
16-bit para las armas restantes.
"""
from collections import deque
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
ARTIFACT_DIR = Path(r"C:\Users\Agustin\.gemini\antigravity\brain\5b4f5b3b-9c82-4777-9120-94f932754b67")
ITEMS_DIR = ROOT / "assets" / "items"
WEAPONS_DIR = ROOT / "assets" / "weapons"
ITEMS_DIR.mkdir(parents=True, exist_ok=True)
WEAPONS_DIR.mkdir(parents=True, exist_ok=True)


def is_chroma_green(r: int, g: int, b: int) -> bool:
    # Detecta verde neon #00FF00 incluso con ligera compresion JPEG.
    return g >= 115 and g > r * 1.28 + 18 and g > b * 1.28 + 18


def chroma_key_clean(im: Image.Image) -> Image.Image:
    """Quita el fondo verde #00FF00 mediante flood-fill desde los bordes,
    elimina cualquier halo verde en el borde y recorta al bounding box."""
    rgba = im.convert("RGBA")
    w, h = rgba.size
    px = rgba.load()

    visited = bytearray(w * h)
    q = deque()
    for x in range(w):
        for y in (0, h - 1):
            r, g, b, _ = px[x, y]
            if is_chroma_green(r, g, b):
                visited[y * w + x] = 1
                q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            idx = y * w + x
            if not visited[idx]:
                r, g, b, _ = px[x, y]
                if is_chroma_green(r, g, b):
                    visited[idx] = 1
                    q.append((x, y))

    while q:
        cx, cy = q.popleft()
        px[cx, cy] = (0, 0, 0, 0)
        for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
            if 0 <= nx < w and 0 <= ny < h:
                idx = ny * w + nx
                if not visited[idx]:
                    r, g, b, _ = px[nx, ny]
                    if is_chroma_green(r, g, b):
                        visited[idx] = 1
                        q.append((nx, ny))

    # Tambien limpiar huecos interiores de verde chroma-key (ej. entre piernas o corona).
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a > 0 and g >= 145 and g > r * 1.55 + 25 and g > b * 1.55 + 25:
                px[x, y] = (0, 0, 0, 0)

    # Pasada de des-contaminacion verde (de-spill) en pixeles de borde adyacentes a transparencia.
    to_clear = []
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            touches_trans = False
            for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                if 0 <= nx < w and 0 <= ny < h and px[nx, ny][3] == 0:
                    touches_trans = True
                    break
            if touches_trans:
                if g > max(r, b) + 32:
                    to_clear.append((x, y))
                elif g > max(r, b) + 12:
                    # Neutralizar tinte verdoso residual en contornos oscuros.
                    px[x, y] = (r, min(g, max(r, b)), b, 255)
    for x, y in to_clear:
        px[x, y] = (0, 0, 0, 0)

    bbox = rgba.getbbox()
    if bbox:
        rgba = rgba.crop(bbox)
    return rgba


GEMINI_ARMORS = {
    "pechera_cuero": "pechera_cuero_*.jpg",
    "pechera_hierro": "forged_iron_breastplate_sprite_*.jpg",
    "pechera_sombria": "pechera_sombria_*.jpg",
    "pechera_draconica": "coraza_draconica_sprite_*.jpg",
    "casco_hierro": "iron_helmet_sprite_*.jpg",
    "corona_arcana": "arcane_mage_diadem_crown_sprite_*.jpg",
    "pantalones_cuero": "pantalones_cuero_*.jpg",
    "pantalones_acero": "pantalones_acero_*.jpg",
    "guantes_cazador": "guantes_cazador_*.jpg",
    "guanteletes_titan": "guanteletes_titan_*.jpg",
    "botas_cuero": "botas_cuero_*.jpg",
    "botas_hierro": "botas_hierro_*.jpg",
    "botas_celestiales": "botas_celestiales_*.jpg",
}

GEMINI_WEAPONS = {
    "mandoble_solar": "golden_solar_greatsword_sprite_*.jpg",
}


def render_ascii_weapon(rows, palette):
    h = len(rows)
    w = max(len(r) for r in rows)
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = im.load()
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch != "." and ch in palette:
                px[x, y] = palette[ch] + (255,)
    return im


# 7 armas 16-bit de alta personalidad (verticales, punta arriba, 1px contorno oscuro,
# sombreado metalico/cristalino multi-tono para igualar la calidad de Mandoble Solar).
CRAFTED_WEAPONS = {
    "espada_hierro": (
        [
            ".....oo.....",
            "....oWWo....",
            "....oWSo....",
            "...oWWSSo...",
            "...oWMSSo...",
            "...oWMSSo...",
            "...oWMSSo...",
            "...oWMSSo...",
            "...oWMSSo...",
            "...oWMSSo...",
            "...oWMSSo...",
            "...oWMSSo...",
            "...oWMSSo...",
            "...oWMSSo...",
            "...oWMSSo...",
            "..oOWSSMOo..",
            ".oGGYGGYGG..",
            "oGYGGGGGGYo.",
            ".oOOGGGOOo..",
            "....oRRo....",
            "....oRro....",
            "....oRRo....",
            "....oRro....",
            "...oGYYGo...",
            "...oOGGOo...",
            "....oooo....",
        ],
        {
            "o": (18, 20, 28),
            "W": (245, 248, 255),
            "S": (188, 198, 218),
            "M": (132, 144, 168),
            "Y": (255, 232, 128),
            "G": (218, 168, 48),
            "O": (146, 102, 24),
            "R": (132, 42, 46),
            "r": (88, 26, 30),
        },
    ),
    "filo_vacio": (
        [
            "......oo....",
            ".....oWWo...",
            "....oWCBo...",
            "....oWCVo...",
            "...oWCCVo...",
            "...oWCVDo...",
            "...oWCVDo...",
            "...oWCVDo...",
            "...oWCVDo...",
            "...oWCVDo...",
            "...oWCVDo...",
            "...oWCVDo...",
            "...oWCVDo...",
            "...oWCVDo...",
            "...oWCVDo...",
            "....oWCVo...",
            "..ooOCWCOoo.",
            ".oVVCCWCCVVo",
            "..ooOVVVOoo.",
            "....oDDVo...",
            "....oDVo....",
            "....oDDVo...",
            "....oDVo....",
            "...oVCCVo...",
            "....oCCo....",
            ".....oo.....",
        ],
        {
            "o": (14, 14, 26),
            "W": (238, 252, 255),
            "C": (108, 224, 255),
            "B": (62, 162, 228),
            "V": (122, 84, 196),
            "D": (54, 40, 96),
            "O": (76, 62, 134),
        },
    ),
    "martillo_titanico": (
        [
            "..oooooooooo..",
            ".oWWSSSSSSMMo.",
            "oWSSBBCCBBSSMo",
            "oWSBCWWWWCBSDo",
            "oWSBCWCCWCBSDo",
            "oWSBBCCCCBBSDD",
            "oWSSBBMMBBSSDo",
            ".oMMDDDDDDMMo.",
            "..oooOSSOooo..",
            ".....oSSo.....",
            ".....oBBo.....",
            ".....oKKo.....",
            ".....oKko.....",
            ".....oBBo.....",
            ".....oKKo.....",
            ".....oKko.....",
            ".....oKKo.....",
            ".....oBBo.....",
            ".....oKKo.....",
            ".....oKko.....",
            ".....oKKo.....",
            "....oSSMMo....",
            "...oSCWWCSo...",
            "....oSMMo.....",
            ".....oooo.....",
        ],
        {
            "o": (16, 20, 32),
            "W": (235, 248, 255),
            "C": (98, 212, 255),
            "S": (168, 192, 222),
            "M": (112, 136, 170),
            "B": (74, 108, 156),
            "D": (56, 70, 98),
            "O": (132, 152, 184),
            "K": (108, 76, 52),
            "k": (72, 48, 34),
        },
    ),
    "baston_arcano": (
        [
            "....oooo....",
            "..ooSllSoo..",
            ".oSloWWolSo.",
            "oSlWPPPPVlo.",
            "oSoWPPPPVoSo",
            "oSoPPPPPDoSo",
            ".oSoVVVDoSo.",
            "..ooSSSSoo..",
            "...oSMMSo...",
            "....oKKo....",
            "...oSMMSo...",
            "....oKko....",
            "....oKKo....",
            "....oKko....",
            "...oSMMSo...",
            "....oKKo....",
            "....oKko....",
            "....oKKo....",
            "....oKko....",
            "....oKKo....",
            "....oKko....",
            "...oSMMSo...",
            "....oPPo....",
            ".....oo.....",
        ],
        {
            "o": (18, 14, 28),
            "W": (250, 236, 255),
            "P": (192, 118, 255),
            "V": (136, 68, 214),
            "D": (82, 38, 148),
            "S": (208, 214, 230),
            "M": (138, 146, 168),
            "l": (168, 176, 198),
            "K": (118, 80, 52),
            "k": (80, 52, 34),
        },
    ),
    "baculo_igneo": (
        [
            ".....oo.....",
            "....oYYo....",
            "..ooYWWYoo..",
            ".oBoYWWYoBo.",
            "oBboYFFYobBo",
            "oBoOFFRROoBo",
            ".oBoORROoBo.",
            "..oBGGGGbo..",
            "...oOGGOo...",
            "....oKKo....",
            "...oGYYGo...",
            "....oKko....",
            "....oKKo....",
            "....oKko....",
            "...oOGGOo...",
            "....oKKo....",
            "....oKko....",
            "....oKKo....",
            "....oKko....",
            "....oKKo....",
            "....oKko....",
            "...oOGGOo...",
            "....oFFo....",
            ".....oo.....",
        ],
        {
            "o": (26, 12, 10),
            "W": (255, 252, 218),
            "Y": (255, 216, 78),
            "F": (255, 124, 38),
            "R": (206, 48, 28),
            "G": (214, 158, 56),
            "O": (146, 92, 32),
            "B": (152, 92, 48),
            "b": (96, 54, 28),
            "K": (98, 56, 36),
            "k": (66, 36, 24),
        },
    ),
    "baculo_glacial": (
        [
            ".....oo.....",
            "....oWWo....",
            "...oWCCWo...",
            ".ooSWCCWSoo.",
            "oSSoCWWCoSSo",
            "oSMoCBBCooMo",
            ".oSooBBo.oSo",
            "..ooSSSSoo..",
            "...oSMMSo...",
            "....oAAo....",
            "...oSCCSo...",
            "....oAao....",
            "....oAAo....",
            "....oAao....",
            "...oSMMSo...",
            "....oAAo....",
            "....oAao....",
            "....oAAo....",
            "....oAao....",
            "....oAAo....",
            "....oAao....",
            "...oSCCSo...",
            "....oCCo....",
            ".....oo.....",
        ],
        {
            "o": (14, 24, 40),
            "W": (242, 254, 255),
            "C": (118, 228, 255),
            "B": (62, 162, 224),
            "S": (204, 226, 246),
            "M": (132, 164, 196),
            "A": (122, 146, 174),
            "a": (86, 108, 136),
        },
    ),
    "baculo_telurico": (
        [
            "....oooo....",
            "..ooGGGGoo..",
            ".oGoAYYAoGo.",
            "oGboAWWAobGo",
            "oGoOAYYAOoGo",
            "oGoODGGDOoGo",
            ".oGoODDOoGo.",
            "..ooBBBBoo..",
            "...oBYYBo...",
            "....oKKo....",
            "...oBGGBo...",
            "....oKko....",
            "....oKKo....",
            "....oKko....",
            "...oBBBBoo..",
            "....oKKo....",
            "....oKko....",
            "....oKKo....",
            "....oKko....",
            "....oKKo....",
            "....oKko....",
            "...oBYYBo...",
            "....oAAo....",
            ".....oo.....",
        ],
        {
            "o": (24, 16, 10),
            "W": (255, 246, 198),
            "Y": (252, 206, 86),
            "A": (222, 158, 62),
            "G": (182, 138, 86),
            "O": (136, 102, 62),
            "D": (96, 72, 46),
            "B": (162, 118, 56),
            "b": (108, 76, 36),
            "K": (112, 76, 44),
            "k": (76, 50, 28),
        },
    ),
}


def main():
    for name, pattern in GEMINI_ARMORS.items():
        matches = sorted(ARTIFACT_DIR.glob(pattern))
        if not matches:
            raise SystemExit(f"No se encontro imagen Gemini para {name} ({pattern})")
        im = Image.open(matches[-1])
        clean = chroma_key_clean(im)
        out = ITEMS_DIR / f"{name}.png"
        clean.save(out)
        print(f"[ARMOR] {name}.png <- {matches[-1].name} ({clean.size[0]}x{clean.size[1]})")

    for name, pattern in GEMINI_WEAPONS.items():
        matches = sorted(ARTIFACT_DIR.glob(pattern))
        if not matches:
            raise SystemExit(f"No se encontro imagen Gemini para {name} ({pattern})")
        im = Image.open(matches[-1])
        clean = chroma_key_clean(im)
        out = WEAPONS_DIR / f"{name}.png"
        clean.save(out)
        print(f"[WEAPON-GEMINI] {name}.png <- {matches[-1].name} ({clean.size[0]}x{clean.size[1]})")

    for name, (rows, pal) in CRAFTED_WEAPONS.items():
        im = render_ascii_weapon(rows, pal)
        out = WEAPONS_DIR / f"{name}.png"
        im.save(out)
        print(f"[WEAPON-PIXEL] {name}.png ({im.size[0]}x{im.size[1]})")


if __name__ == "__main__":
    main()
