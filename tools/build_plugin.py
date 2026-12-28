#!/usr/bin/env python3
"""Instala el plugin local "Editor de mapas RPG" en Roblox Studio.

Lee plugin/EditorMapasRPG.luau, le embebe el pixel art de
src/ReplicatedStorage/Shared/Assets/TilesetArt.luau (para la vista previa 3D en vivo),
lo empaqueta como .rbxmx (plugin local de Studio) y lo copia a
%LOCALAPPDATA%\\Roblox\\Plugins\\EditorMapasRPG.rbxmx.

Uso:
    python tools/build_plugin.py

Despues de instalarlo (o de cambiar el plugin) hay que reiniciar Roblox Studio una vez
para que lo cargue. Se usa desde la pestana Plugins -> "Editor de mapas".
"""

from __future__ import annotations

import os
import sys
from pathlib import Path
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "plugin" / "EditorMapasRPG.luau"
TILESET_ART = ROOT / "src" / "ReplicatedStorage" / "Shared" / "Assets" / "TilesetArt.luau"
PLUGIN_NAME = "EditorMapasRPG"
TARGET_DIR = Path(os.environ.get("LOCALAPPDATA", "")) / "Roblox" / "Plugins"
TARGET = TARGET_DIR / f"{PLUGIN_NAME}.rbxmx"

ART_MARKER = "local EMBEDDED_TILESET_ART = nil -- @@EMBED_TILESET_ART@@"


def clean_source(text: str) -> str:
    # XML 1.0 no admite caracteres de control salvo tab, nueva linea y retorno.
    return "".join(ch for ch in text if ch in "\t\n\r" or ord(ch) >= 0x20)


def embed_tileset_art(source_text: str) -> str:
    if ART_MARKER not in source_text:
        raise RuntimeError("No se encontro el marcador @@EMBED_TILESET_ART@@ en el plugin")
    art_text = TILESET_ART.read_text(encoding="utf-8")
    indented = "\n".join(("\t" + line) if line.strip() else line for line in art_text.splitlines())
    replacement = (
        "local EMBEDDED_TILESET_ART = (function()\n"
        + indented
        + "\nend)()"
    )
    return source_text.replace(ART_MARKER, replacement, 1)


def build_xml(source_text: str) -> str:
    return (
        '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
        'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
        'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">\n'
        "\t<External>null</External>\n"
        "\t<External>nil</External>\n"
        '\t<Item class="Script" referent="RBX0">\n'
        "\t\t<Properties>\n"
        f'\t\t\t<string name="Name">{PLUGIN_NAME}</string>\n'
        '\t\t\t<token name="RunContext">0</token>\n'
        f'\t\t\t<string name="Source">{escape(clean_source(source_text))}</string>\n'
        "\t\t</Properties>\n"
        "\t</Item>\n"
        "</roblox>\n"
    )


def main() -> int:
    if not SOURCE.exists():
        print(f"No se encontro {SOURCE}", file=sys.stderr)
        return 1
    if not TILESET_ART.exists():
        print(f"No se encontro {TILESET_ART}", file=sys.stderr)
        return 1
    if not TARGET_DIR.exists():
        print(f"No existe la carpeta de plugins de Roblox Studio: {TARGET_DIR}", file=sys.stderr)
        return 1
    source_text = embed_tileset_art(SOURCE.read_text(encoding="utf-8"))
    xml = build_xml(source_text)
    TARGET.write_text(xml, encoding="utf-8", newline="\n")
    print(f"Plugin instalado: {TARGET}")
    print(
        f"  fuente: {SOURCE.relative_to(ROOT)} ({len(source_text)} caracteres, con TilesetArt embebido)"
    )
    print("Reinicia Roblox Studio una vez para que lo cargue (pestana Plugins > Editor de mapas).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
