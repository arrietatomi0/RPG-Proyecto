#!/usr/bin/env python3
"""Genera el lugar de Roblox (rpg-gacha.rbxlx) a partir de la carpeta src/.

No usa Rojo ni ninguna herramienta externa: solo la biblioteca estandar de Python.

Que hace:
  - Cada carpeta dentro de src/ es un servicio (ReplicatedStorage, ServerScriptService,
    StarterPlayer, ...) o una Folder dentro de otro servicio.
  - main.server.luau -> Script "main" (servidor).
  - main.client.luau -> LocalScript "main" (cliente).
  - cualquier otro *.luau -> ModuleScript con el nombre del archivo.
  - Dentro de StarterPlayer, StarterPlayerScripts / StarterCharacterScripts se crean
    como contenedores reales (no como Folder).

Uso (desde cualquier carpeta):
    python tools/build_place.py

El resultado se escribe en rpg-gacha.rbxlx, en la raiz del proyecto.
Abrilo en Roblox Studio: File > Open from File... (o doble clic).
"""

from __future__ import annotations

import sys
from pathlib import Path
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "src"
OUTPUT = ROOT / "rpg-gacha.rbxlx"

# Propiedades fijas de algunos servicios (igual que tenia default.project.json).
SERVICE_PROPERTIES = {
    "Workspace": [
        ("bool", "FilteringEnabled", "true"),
        ("bool", "NeedsPivotMigration", "false"),
    ],
    "SoundService": [
        ("bool", "RespectFilteringEnabled", "true"),
    ],
}

# Servicios que no salen de una carpeta de src/ pero conviene incluir en el lugar.
EXTRA_SERVICES = ["SoundService", "Workspace"]

# Contenedores que, dentro de StarterPlayer, no son Folder sino su propia clase.
STARTER_PLAYER_CONTAINERS = {"StarterPlayerScripts", "StarterCharacterScripts"}

# Tipos de archivo que no son scripts (se ignoran sin avisar).
IGNORED_SUFFIXES = (".md", ".txt", ".json", ".png", ".jpg", ".jpeg", ".ogg", ".mp3")

SCRIPT_SUFFIXES = (
    (".server.luau", "Script"),
    (".client.luau", "LocalScript"),
    (".server.lua", "Script"),
    (".client.lua", "LocalScript"),
    (".luau", "ModuleScript"),
    (".lua", "ModuleScript"),
)


class Item:
    def __init__(self, class_name: str, name: str, source: str | None = None) -> None:
        self.class_name = class_name
        self.name = name
        self.source = source
        self.children: list[Item] = []
        self.referent = 0


def script_kind(filename: str) -> tuple[str, str] | None:
    """Devuelve (clase, nombre) segun el sufijo del archivo, o None si no es script."""
    lower = filename.lower()
    for suffix, class_name in SCRIPT_SUFFIXES:
        if lower.endswith(suffix):
            return class_name, filename[: -len(suffix)]
    return None


def read_source(path: Path) -> str:
    text = path.read_text(encoding="utf-8")
    # XML 1.0 no admite caracteres de control salvo tab, salto de linea y retorno.
    return "".join(ch for ch in text if ch in "\t\n\r" or ord(ch) >= 0x20)


def build_folder(path: Path, parent_class: str | None = None) -> list[Item]:
    items: list[Item] = []
    entries = sorted(path.iterdir(), key=lambda p: (p.is_file(), p.name.lower()))
    for entry in entries:
        if entry.name.startswith("."):
            continue
        if entry.is_dir():
            if parent_class == "StarterPlayer" and entry.name in STARTER_PLAYER_CONTAINERS:
                class_name = entry.name
            else:
                class_name = "Folder"
            item = Item(class_name, entry.name)
            item.children = build_folder(entry, class_name)
            items.append(item)
            continue
        if entry.name.lower().endswith(IGNORED_SUFFIXES):
            continue
        kind = script_kind(entry.name)
        if not kind:
            print(f"  [aviso] se ignora {entry.relative_to(ROOT)} (no es un script .luau)", file=sys.stderr)
            continue
        class_name, name = kind
        items.append(Item(class_name, name, read_source(entry)))
    return items


def build_tree() -> list[Item]:
    roots: list[Item] = []
    if SRC.is_dir():
        for folder in sorted(SRC.iterdir(), key=lambda p: p.name.lower()):
            if not folder.is_dir() or folder.name.startswith("."):
                continue
            service = Item(folder.name, folder.name)
            service.children = build_folder(folder, folder.name)
            roots.append(service)
    for service_name in EXTRA_SERVICES:
        if not any(item.class_name == service_name for item in roots):
            roots.append(Item(service_name, service_name))
    roots.sort(key=lambda item: item.class_name.lower())
    return roots


def assign_referents(items: list[Item], counter: list[int]) -> None:
    for item in items:
        item.referent = counter[0]
        counter[0] += 1
        assign_referents(item.children, counter)


def render_item(item: Item, indent: int, lines: list[str]) -> None:
    pad = " " * indent
    lines.append(f'{pad}<Item class="{item.class_name}" referent="{item.referent}">')
    lines.append(f"{pad}  <Properties>")
    lines.append(f'{pad}    <string name="Name">{escape(item.name)}</string>')
    for prop in SERVICE_PROPERTIES.get(item.class_name, []):
        kind, name, value = prop
        lines.append(f'{pad}    <{kind} name="{name}">{value}</{kind}>')
    if item.class_name == "Script":
        lines.append(f'{pad}    <token name="RunContext">0</token>')
    if item.source is not None:
        lines.append(f'{pad}    <string name="Source">{escape(item.source)}</string>')
    lines.append(f"{pad}  </Properties>")
    for child in item.children:
        render_item(child, indent + 2, lines)
    lines.append(f"{pad}</Item>")


def count_items(items: list[Item]) -> dict[str, int]:
    counts: dict[str, int] = {}
    for item in items:
        counts[item.class_name] = counts.get(item.class_name, 0) + 1
        for key, value in count_items(item.children).items():
            counts[key] = counts.get(key, 0) + value
    return counts


def main() -> int:
    if not SRC.is_dir():
        print(f"No se encontro la carpeta {SRC}", file=sys.stderr)
        return 1

    roots = build_tree()
    assign_referents(roots, [0])

    lines = ['<roblox version="4">']
    for item in roots:
        render_item(item, 2, lines)
    lines.append("</roblox>")

    OUTPUT.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")

    counts = count_items(roots)
    summary = ", ".join(f"{count} {name}" for name, count in sorted(counts.items()))
    print(f"Lugar generado: {OUTPUT.name} ({OUTPUT.stat().st_size} bytes)")
    print(f"  {summary}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
