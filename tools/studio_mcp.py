#!/usr/bin/env python3
"""Cliente minimo para el servidor MCP integrado de Roblox Studio (StudioMCP.exe).

Sirve para hablarle al Studio que tengas abierto (incluido un lugar compartido de
Team Create) sin Rojo y sin plugins externos. Requiere que en Studio este activado
una sola vez: Assistant > ... > Manage MCP Servers > Enable Studio as MCP server.

Uso:
    python tools/studio_mcp.py list-studios
    python tools/studio_mcp.py list-tools
    python tools/studio_mcp.py call <tool> '<json-args>'
    python tools/studio_mcp.py status       # que difiere entre src/ y el lugar abierto en Studio
    python tools/studio_mcp.py pull         # trae a src/ los scripts del lugar abierto (no usa Rojo)
    python tools/studio_mcp.py sync --save  # baja lo que cambio el otro y sube lo tuyo (en vivo) + guarda version
    python tools/studio_mcp.py sync         # igual pero sin guardar version nueva
    python tools/studio_mcp.py luau <archivo>  # ejecuta codigo Luau en Studio (Edit) y muestra el resultado

Sincronizacion entre dos PCs: se guarda el ultimo estado conocido del lugar en
.studio_sync_state.json. Con eso, 'sync' hace un merge por archivo:
  - si cambio solo tu src/ -> sube ese script a Studio;
  - si cambio solo en Studio (otra PC) -> lo baja a tu src/ automaticamente;
  - si el mismo script cambio en ambos lados -> CONFLICTO: se frena sin tocar nada;
  - scripts nuevos en cualquiera de los dos lados se crean en el otro.
La primera vez (sin estado base) hay que ejecutar 'pull' una vez. 'pull' nunca pisa
cambios locales sin subir. --force ignora la proteccion (usar solo a sabiendas).
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "src"
# Ultimo estado conocido del lugar compartido (para detectar cambios hechos desde otra PC).
STATE_FILE = ROOT / ".studio_sync_state.json"


def find_studio_mcp() -> Path:
    candidates: list[Path] = []
    launcher = Path(os.environ.get("LOCALAPPDATA", "")) / "Roblox" / "mcp.bat"
    if launcher.exists():
        # mcp.bat apunta al StudioMCP.exe de la version instalada.
        text = launcher.read_text(encoding="utf-8", errors="ignore")
        start = text.find('"') + 1
        end = text.find('StudioMCP.exe"')
        if start > 0 and end > start:
            candidates.append(Path(text[start:end] + "StudioMCP.exe"))
    versions = Path(os.environ.get("LOCALAPPDATA", "")) / "Roblox" / "Versions"
    if versions.is_dir():
        candidates += sorted(versions.glob("*/StudioMCP.exe"), key=lambda p: p.stat().st_mtime, reverse=True)
    for candidate in candidates:
        if candidate.exists():
            return candidate
    raise FileNotFoundError("No se encontro StudioMCP.exe (¿esta instalado Roblox Studio?)")


class StudioMCP:
    def __init__(self, timeout: float = 60.0) -> None:
        self.timeout = timeout
        self.exe = find_studio_mcp()
        self.proc = subprocess.Popen(
            [str(self.exe)],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
        )
        self._next_id = 0
        self._pending: dict[int, tuple[threading.Event, list]] = {}
        self._lock = threading.Lock()
        self._reader = threading.Thread(target=self._read_loop, daemon=True)
        self._reader.start()
        self._request("initialize", {
            "protocolVersion": "2024-11-05",
            "capabilities": {},
            "clientInfo": {"name": "rpg-gacha-studio", "version": "0.1"},
        })
        self._notify("notifications/initialized")

    def _read_loop(self) -> None:
        assert self.proc.stdout is not None
        for raw in iter(self.proc.stdout.readline, b""):
            line = raw.decode("utf-8", "replace").strip()
            if not line:
                continue
            try:
                msg = json.loads(line)
            except json.JSONDecodeError:
                continue
            if "id" in msg and isinstance(msg["id"], int):
                with self._lock:
                    slot = self._pending.get(msg["id"])
                if slot:
                    slot[1].append(msg)
                    slot[0].set()

    def _notify(self, method: str, params: dict | None = None) -> None:
        assert self.proc.stdin is not None
        msg = {"jsonrpc": "2.0", "method": method}
        if params is not None:
            msg["params"] = params
        self.proc.stdin.write((json.dumps(msg, separators=(",", ":")) + "\n").encode("utf-8"))
        self.proc.stdin.flush()

    def _request(self, method: str, params: dict | None = None, timeout: float | None = None) -> dict:
        with self._lock:
            self._next_id += 1
            req_id = self._next_id
            event = threading.Event()
            box: list = []
            self._pending[req_id] = (event, box)
        msg: dict = {"jsonrpc": "2.0", "id": req_id, "method": method}
        if params is not None:
            msg["params"] = params
        assert self.proc.stdin is not None
        self.proc.stdin.write((json.dumps(msg, separators=(",", ":")) + "\n").encode("utf-8"))
        self.proc.stdin.flush()
        if not event.wait(timeout or self.timeout):
            raise TimeoutError(f"Sin respuesta de Studio MCP para {method} (¿esta activado 'Enable Studio as MCP server' y hay un lugar abierto?)")
        reply = box[0]
        if "error" in reply:
            raise RuntimeError(reply["error"])
        return reply.get("result", {})

    def list_tools(self) -> list[dict]:
        return self._request("tools/list").get("tools", [])

    def call(self, name: str, arguments: dict | None = None, timeout: float | None = None) -> dict:
        return self._request("tools/call", {"name": name, "arguments": arguments or {}}, timeout=timeout)

    def close(self) -> None:
        try:
            self.proc.terminate()
            self.proc.wait(timeout=2)
        except Exception:
            try:
                self.proc.kill()
            except Exception:
                pass


def result_text(result: dict) -> str:
    parts: list[str] = []
    for item in result.get("content", []) or []:
        if item.get("type") == "text":
            parts.append(item.get("text", ""))
    return "\n".join(parts) + ("\nERROR: " + json.dumps(result["error"]) if result.get("isError") and not parts else "")


def pick_studio(mcp: StudioMCP, match: str = "", wait: float = 20.0) -> tuple[str, dict]:
    """Espera a que Studio se conecte al proxy y devuelve (studio_id, info)."""
    deadline = time.time() + wait
    last: list[dict] = []
    while time.time() < deadline:
        res = mcp.call("list_roblox_studios", {}, timeout=10)
        text = result_text(res)
        try:
            data = json.loads(text)
        except Exception:
            data = {}
        studios = data.get("studios", []) if isinstance(data, dict) else []
        last = studios
        for studio in studios:
            if not match or match.lower() in str(studio.get("name", "")).lower():
                return str(studio["id"]), studio
        time.sleep(1.0)
    raise RuntimeError(f"Ningun Studio conectado por MCP (vistos: {last}). ¿Esta activado 'Enable Studio as MCP server' y hay un lugar abierto?")


def run_luau(mcp: StudioMCP, studio_id: str, code: str, timeout: int = 60, datamodel_type: str = "Edit") -> str:
    res = mcp.call("execute_luau", {
        "code": code,
        "datamodel_type": datamodel_type,
        "studio_id": studio_id,
        "timeout": timeout,
    }, timeout=timeout + 30)
    return result_text(res)


def cli() -> int:
    args = sys.argv[1:]
    if not args or args[0] in ("-h", "--help"):
        print(__doc__)
        return 0
    mcp = StudioMCP()
    try:
        if args[0] == "list-studios":
            try:
                sid, info = pick_studio(mcp, wait=20)
                print(json.dumps({"studios": [info]}, ensure_ascii=False))
            except Exception:
                print(result_text(mcp.call("list_roblox_studios")))
        elif args[0] == "list-tools":
            for tool in mcp.list_tools():
                schema = tool.get("inputSchema", {})
                props = ", ".join(schema.get("properties", {}).keys())
                required = ", ".join(schema.get("required", []) or [])
                print(f"- {tool['name']} ({required}) [{props}]")
        elif args[0] == "call":
            payload = json.loads(args[2]) if len(args) > 2 else {}
            print(json.dumps(mcp.call(args[1], payload), ensure_ascii=False, indent=2))
        elif args[0] == "luau":
            studio_id, _ = pick_studio(mcp)
            code = Path(args[1]).read_text(encoding="utf-8")
            print(run_luau(mcp, studio_id, code))
        elif args[0] == "status":
            return status_place(mcp)
        elif args[0] == "pull":
            return pull_place(mcp, write=not ("--dry-run" in args), force="--force" in args)
        elif args[0] == "sync":
            return sync_place(mcp, save="--save" in args, force="--force" in args)
        else:
            print(f"Comando desconocido: {args[0]}", file=sys.stderr)
            return 2
    finally:
        mcp.close()
    return 0


HASH_LUAU = r"""
local out = {}
local MOD = 4294967291
local function hash(s)
	local h = 7
	for i = 1, #s do
		h = (h * 131 + string.byte(s, i)) % MOD
	end
	return string.format("%d", h)
end
local function walk(inst, path)
	for _, child in inst:GetChildren() do
		local p = path .. "." .. child.Name
		if child:IsA("LuaSourceContainer") then
			local ok, src = pcall(function()
				return child.Source
			end)
			if ok and type(src) == "string" then
				table.insert(out, string.format("%s\t%s\t%d\t%s", p, child.ClassName, #src, hash(src)))
			end
		end
		walk(child, p)
	end
end
walk(game:GetService("ReplicatedStorage"), "ReplicatedStorage")
walk(game:GetService("ServerScriptService"), "ServerScriptService")
walk(game:GetService("StarterPlayer"), "StarterPlayer")
walk(game:GetService("StarterGui"), "StarterGui")
walk(game:GetService("ReplicatedFirst"), "ReplicatedFirst")
return table.concat(out, "\n")
"""

HASH_MOD = 4294967291


def local_hash(text: str) -> str:
    value = 7
    for byte in text.encode("utf-8"):
        value = (value * 131 + byte) % HASH_MOD
    return str(value)


def local_scripts_map() -> dict[str, dict]:
    """Mapea cada .luau de src/ a su ruta en el Explorador (ej. ReplicatedStorage.Shared.Config)."""
    scripts: dict[str, dict] = {}
    for path in sorted(SRC.rglob("*.luau")):
        parts = list(path.relative_to(SRC).parts)
        filename = parts[-1]
        if filename.endswith(".server.luau"):
            name, class_name = filename[: -len(".server.luau")], "Script"
        elif filename.endswith(".client.luau"):
            name, class_name = filename[: -len(".client.luau")], "LocalScript"
        else:
            name, class_name = filename[: -len(".luau")], "ModuleScript"
        explorer_path = parts[:-1] + [name]
        text = path.read_text(encoding="utf-8")
        scripts[".".join(explorer_path)] = {
            "parts": explorer_path,
            "class": class_name,
            "file": path.relative_to(ROOT).as_posix(),
            "text": text,
            "len": len(text.encode("utf-8")),
            "hash": local_hash(text),
        }
    return scripts


def fetch_place_scripts(mcp: StudioMCP, studio_id: str) -> dict[str, dict]:
    text = run_luau(mcp, studio_id, HASH_LUAU)
    out: dict[str, dict] = {}
    for line in text.splitlines():
        parts = line.split("\t")
        if len(parts) == 4:
            path, class_name, length, digest = parts
            out[path] = {"class": class_name, "len": int(length), "hash": digest}
    return out


def lua_long_string(text: str) -> str:
    level = 2
    while ("]" + "=" * level + "]") in text:
        level += 1
    equals = "=" * level
    # El salto de linea justo despues de abrir se ignora en las cadenas largas de Luau.
    return f"[{equals}[\n{text}]{equals}]"


def lua_quote(text: str) -> str:
    return json.dumps(text)


def split_chunks(text: str, max_bytes: int = 100_000) -> list[str]:
    if len(text.encode("utf-8")) <= max_bytes:
        return [text]
    chunks: list[str] = []
    current: list[str] = []
    size = 0
    for line in text.splitlines(keepends=True):
        line_size = len(line.encode("utf-8"))
        if current and size + line_size > max_bytes:
            chunks.append("".join(current))
            current, size = [], 0
        current.append(line)
        size += line_size
    if current:
        chunks.append("".join(current))
    return chunks


def push_script(mcp: StudioMCP, studio_id: str, info: dict) -> str:
    parts_lua = ", ".join(lua_quote(part) for part in info["parts"])
    chunks = split_chunks(info["text"])
    result = ""
    for index, chunk in enumerate(chunks):
        literal = lua_long_string(chunk)
        if index == 0:
            assign = f"leaf.Source = {literal}"
        else:
            assign = f"leaf.Source = leaf.Source .. {literal}"
        code = f"""
local parts = {{ {parts_lua} }}
local node = game:GetService(parts[1])
for i = 2, #parts - 1 do
	local child = node:FindFirstChild(parts[i])
	if not child then
		child = Instance.new("Folder")
		child.Name = parts[i]
		child.Parent = node
	end
	node = child
end
local leaf = node:FindFirstChild(parts[#parts])
if not leaf then
	leaf = Instance.new({lua_quote(info["class"])})
	leaf.Name = parts[#parts]
	leaf.Parent = node
end
if not leaf:IsA("LuaSourceContainer") then
	return "ERR clase incorrecta: " .. leaf.ClassName .. " en " .. leaf:GetFullName()
end
{assign}
return string.format("OK %s (%d bytes)", leaf:GetFullName(), #leaf.Source)
"""
        result = run_luau(mcp, studio_id, code)
        if not result.startswith("OK"):
            raise RuntimeError(f"Studio rechazo {info['file']}: {result}")
    return result


def classify_differences(mcp: StudioMCP, studio_id: str) -> tuple[dict[str, dict], dict[str, dict], dict[str, dict], list[str], list[str], list[str]]:
    """Devuelve (local, place, distinto, soloLocal, soloStudio, enSincronia)."""
    local = local_scripts_map()
    place = fetch_place_scripts(mcp, studio_id)
    different: dict[str, dict] = {}
    only_local: list[str] = []
    only_studio: list[str] = []
    in_sync: list[str] = []
    for path, info in local.items():
        remote = place.get(path)
        if remote is None:
            only_local.append(path)
        elif remote["class"] != info["class"]:
            different[path] = info
        elif remote["len"] != info["len"] or remote["hash"] != info["hash"]:
            different[path] = info
        else:
            in_sync.append(path)
    for path in sorted(set(place) - set(local)):
        only_studio.append(path)
    return local, place, different, sorted(only_local), only_studio, in_sync


def load_state() -> dict | None:
    if not STATE_FILE.exists():
        return None
    try:
        data = json.loads(STATE_FILE.read_text(encoding="utf-8"))
    except Exception:
        return None
    return data if isinstance(data, dict) else None


def save_state(studio_id: str, studio: dict, place: dict[str, dict]) -> None:
    data = {
        "placeId": studio.get("placeId"),
        "studioId": studio_id,
        "updatedAt": time.strftime("%Y-%m-%d %H:%M:%S"),
        "scripts": place,
    }
    STATE_FILE.write_text(json.dumps(data, ensure_ascii=False, indent=1, sort_keys=True) + "\n", encoding="utf-8")


def baseline_for(studio: dict) -> dict[str, dict] | None:
    """Scripts tal como estaban en la ultima sincronizacion/pull (None si no hay estado)."""
    state = load_state()
    if not state or str(state.get("placeId")) != str(studio.get("placeId")):
        return None
    scripts = state.get("scripts")
    return scripts if isinstance(scripts, dict) else None


def same_script(a: dict | None, b: dict | None) -> bool:
    if not a or not b:
        return False
    return a.get("class") == b.get("class") and a.get("len") == b.get("len") and a.get("hash") == b.get("hash")


def status_place(mcp: StudioMCP) -> int:
    studio_id, studio = pick_studio(mcp)
    print(f"Studio: {studio.get('name') or '(sin nombre)'} (id {studio_id})")
    local, place, different, only_local, only_studio, in_sync = classify_differences(mcp, studio_id)
    base = baseline_for(studio)
    print(f"Scripts locales: {len(local)} | en Studio: {len(place)}")
    if base is None:
        print("Estado base: (ninguno todavia; ejecuta 'pull' para fijar el estado del lugar)")
    else:
        state = load_state() or {}
        print(f"Estado base: ultima sincronizacion/pull {state.get('updatedAt', '?')}")
    print(f"En sincronia: {len(in_sync)}")
    if different:
        print(f"Distintos (src/ local != Studio): {len(different)}")
        for path in sorted(different):
            info = different[path]
            remote = place[path]
            if base is None:
                who = "sin estado base"
            else:
                known = base.get(path)
                studio_changed = not same_script(remote, known)
                local_changed = not same_script(info, known)
                if studio_changed and local_changed:
                    who = "CONFLICTO: cambio en Studio y tambien en src/"
                elif studio_changed:
                    who = "cambio en Studio (otra PC/agente) -> usa 'pull'"
                else:
                    who = "cambio solo en src/ -> usa 'sync'"
            print(f"  - {path}  (local {info['len']} bytes, Studio {remote['len']} bytes)  [{walk_safe(info)}]  {who}")
    if only_local:
        print(f"Solo en src/ (sync los crea en Studio): {len(only_local)}")
        for path in only_local:
            print(f"  - {path}  [{local[path]['file']}]")
    if only_studio:
        print(f"Solo en Studio (no estan en src/; 'pull' los trae a src/): {len(only_studio)}")
        for path in only_studio:
            print(f"  - {path}  [{place[path]['class']}, {place[path]['len']} bytes]")
    if not different and not only_local and not only_studio:
        print("Todo en sincronia: src/ y el lugar abierto son identicos.")
    return 0


def walk_safe(info: dict) -> str:
    return info.get("file", "?")


def reverse_local_path(parts: list[str], class_name: str) -> Path:
    """Ruta en src/ para un script que existe en Studio (ej. ReplicatedStorage.Shared.Config)."""
    service = parts[0]
    directories = parts[1:-1]
    name = parts[-1]
    if class_name == "Script":
        filename = name + ".server.luau"
    elif class_name == "LocalScript":
        filename = name + ".client.luau"
    else:
        filename = name + ".luau"
    return SRC.joinpath(service, *directories, filename)


def fetch_script_text(mcp: StudioMCP, studio_id: str, parts: list[str], expected_len: int, timeout: int = 60) -> str:
    """Lee el Source de un script del Studio abierto por su ruta en el Explorador."""
    parts_lua = ", ".join(lua_quote(part) for part in parts)
    code = f"""
local parts = {{ {parts_lua} }}
local node = game:GetService(parts[1])
for i = 2, #parts do
	local child = node:FindFirstChild(parts[i])
	if not child then
		return "STUDIO_SYNC_ERR: no existe " .. table.concat(parts, ".", 1, i)
	end
	node = child
end
if not node:IsA("LuaSourceContainer") then
	return "STUDIO_SYNC_ERR: no es un script (" .. node.ClassName .. ")"
end
return node.Source
"""
    res = mcp.call("execute_luau", {
        "code": code, "datamodel_type": "Edit", "studio_id": studio_id, "timeout": timeout,
    }, timeout=timeout + 30)
    text = result_text(res)
    return text


def pull_place(mcp: StudioMCP, write: bool = True, force: bool = False) -> int:
    """Trae a src/ los scripts del lugar abierto en Studio, sin pisar cambios locales sin subir."""
    studio_id, studio = pick_studio(mcp)
    print(f"Studio: {studio.get('name') or '(sin nombre)'} (id {studio_id})")
    local = local_scripts_map()
    place = fetch_place_scripts(mcp, studio_id)
    base = baseline_for(studio)
    print(f"Scripts locales: {len(local)} | en Studio: {len(place)}")
    if base is None:
        print("Aviso: no hay estado base; se toma el lugar de Studio como referencia.")

    pending: list[tuple[str, dict, dict | None]] = []
    skipped_local: list[tuple[str, dict | None]] = []
    conflicts: list[tuple[str, dict | None, dict]] = []
    for path, remote in sorted(place.items()):
        loc = local.get(path)
        if loc and loc["class"] == remote["class"] and loc["len"] == remote["len"] and loc["hash"] == remote["hash"]:
            continue
        if base is None or force:
            pending.append((path, remote, loc))
            continue
        known = base.get(path)
        studio_changed = not same_script(remote, known)
        if loc is None:
            local_changed = known is not None  # estaba en la base y ya no esta en src/
        else:
            local_changed = not same_script(loc, known)
        if studio_changed and not local_changed:
            pending.append((path, remote, loc))
        elif not studio_changed and local_changed:
            skipped_local.append((path, loc))
        elif studio_changed and local_changed:
            conflicts.append((path, loc, remote))

    if not pending and not skipped_local and not conflicts:
        print("src/ ya tiene todo lo que hay en el lugar abierto.")
    for path, loc in skipped_local:
        name = loc["file"] if loc else path
        print(f"  [se conserva cambio local sin subir] {name}")
    for path, loc, _ in conflicts:
        name = loc["file"] if loc else path
        print(f"  [CONFLICTO] {path}: cambio en {name} y tambien en Studio; no se pisa (revisalo a mano, o 'pull --force' para traer Studio)")

    errors = False
    for path, remote, loc in pending:
        target = Path(ROOT / loc["file"]) if loc else reverse_local_path(path.split("."), remote["class"])
        text = fetch_script_text(mcp, studio_id, path.split("."), remote["len"])
        if text.startswith("STUDIO_SYNC_ERR:"):
            print(f"  [error] {path}: {text}")
            errors = True
            continue
        # Comprobar que lo recibido es exactamente el Source del script.
        size = len(text.encode("utf-8"))
        digest = local_hash(text)
        if size != remote["len"] or digest != remote["hash"]:
            # Algunos transportes agregan o quitan el salto de linea final; probar variantes.
            fixed = None
            for candidate in (text + "\n", text.rstrip("\n"), text.replace("\r\n", "\n")):
                if len(candidate.encode("utf-8")) == remote["len"] and local_hash(candidate) == remote["hash"]:
                    fixed = candidate
                    break
            if fixed is None:
                print(f"  [error] {path}: el texto recibido no coincide (local {size} bytes, Studio {remote['len']} bytes)")
                errors = True
                continue
            text = fixed
        action = "actualizado" if loc else "creado"
        if write:
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(text, encoding="utf-8", newline="\n")
            print(f"  {action}: {target.relative_to(ROOT).as_posix()}  (<- {path})")
        else:
            print(f"  [dry-run] {action}: {target.relative_to(ROOT).as_posix()}  (<- {path})")

    if pending and write:
        print("pull: src/ actualizado con lo que habia en Studio.")
    elif pending:
        print("pull --dry-run: no se escribio nada.")
    for path, info in local.items():
        if path not in place:
            print(f"  [aviso] solo en src/: {info['file']} (sync lo creara en Studio)")
    if write and not errors:
        save_state(studio_id, studio, place)
        print(f"Estado base actualizado ({STATE_FILE.name}).")
    return 1 if (conflicts or errors) else 0


def download_to_local(mcp: StudioMCP, studio_id: str, path: str, remote: dict, loc: dict | None) -> tuple[Path | None, str | None]:
    """Descarga un script de Studio a src/ (o devuelve (None, error))."""
    target = Path(ROOT / loc["file"]) if loc else reverse_local_path(path.split("."), remote["class"])
    text = fetch_script_text(mcp, studio_id, path.split("."), remote["len"])
    if text.startswith("STUDIO_SYNC_ERR:"):
        return None, text
    size = len(text.encode("utf-8"))
    if size != remote["len"] or local_hash(text) != remote["hash"]:
        fixed = None
        for candidate in (text + "\n", text.rstrip("\n"), text.replace("\r\n", "\n")):
            if len(candidate.encode("utf-8")) == remote["len"] and local_hash(candidate) == remote["hash"]:
                fixed = candidate
                break
        if fixed is None:
            return None, f"el texto recibido no coincide (local {size} bytes, Studio {remote['len']} bytes)"
        text = fixed
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(text, encoding="utf-8", newline="\n")
    return target, None


def sync_place(mcp: StudioMCP, save: bool = False, force: bool = False) -> int:
    """Sube lo cambiado en src/ al lugar abierto y baja automaticamente lo que haya cambiado el otro (si no choca)."""
    studio_id, studio = pick_studio(mcp)
    print(f"Studio: {studio.get('name') or '(sin nombre)'} (id {studio_id})")
    local = local_scripts_map()
    place = fetch_place_scripts(mcp, studio_id)
    base = baseline_for(studio)
    print(f"Scripts locales: {len(local)} | en Studio: {len(place)}")

    # Sin estado base no podemos distinguir quien cambio que: pedir un pull la primera vez.
    if base is None and not force:
        diffs = [
            path for path, info in local.items()
            if not (path in place and same_script(info, place[path]))
        ] + sorted(set(place) - set(local))
        if diffs:
            print("No hay estado base (.studio_sync_state.json) y src/ difiere del lugar compartido.")
            print("Ejecuta una vez: python tools/studio_mcp.py pull   (trae lo de Studio y fija el estado base)")
            print("(Si estas seguro de que tu src/ debe reemplazar lo de Studio: sync --force)")
            return 2
        save_state(studio_id, studio, place)
        print("Todo sincronizado: no hay cambios para subir. Estado base creado.")
        if save:
            return 0 if save_version(mcp, studio_id) else 1
        return 0

    uploads: list[dict] = []
    downloads: list[tuple[str, dict, dict | None]] = []
    blocked: list[tuple[str, str]] = []

    for path in sorted(set(local) | set(place)):
        loc = local.get(path)
        remote = place.get(path)
        if loc and remote and loc["class"] == remote["class"] and loc["len"] == remote["len"] and loc["hash"] == remote["hash"]:
            continue  # iguales
        if remote is None:
            uploads.append(loc)  # solo en src/ (nuevo) o borrado en Studio: se sube
            continue
        if loc is None:
            downloads.append((path, remote, None))  # solo en Studio: se baja
            continue
        if remote["class"] != loc["class"]:
            blocked.append((path, f"es {remote['class']} en Studio y deberia ser {loc['class']}"))
            continue
        if force:
            uploads.append(loc)
            continue
        known = base.get(path) if base else None
        studio_changed = not same_script(remote, known)
        local_changed = not same_script(loc, known)
        if studio_changed and local_changed:
            blocked.append((path, "CONFLICTO: el mismo script cambio en src/ y en Studio; revisalo a mano"))
        elif studio_changed:
            downloads.append((path, remote, loc))
        else:
            uploads.append(loc)

    if blocked:
        print("FRENADO: no se toco nada para no pisar cambios del lugar compartido:")
        for path, why in blocked:
            print(f"  - {path}: {why}")
        print("Ejecuta 'python tools/studio_mcp.py status' y 'pull' (o revisa el conflicto), y volve a intentar.")
        print("(Si estas seguro de que tu src/ debe reemplazar lo de Studio: sync --force)")
        return 2

    had_errors = False
    if downloads:
        print(f"Bajando de Studio {len(downloads)} script(s) que cambio el otro colaborador:")
        for path, remote, loc in downloads:
            target, error = download_to_local(mcp, studio_id, path, remote, loc)
            if error:
                print(f"  [error] {path}: {error}")
                had_errors = True
            else:
                print(f"  {target.relative_to(ROOT).as_posix()}  (<- {path})")

    if uploads:
        print(f"Subiendo a Studio {len(uploads)} script(s):")
        for info in uploads:
            result = push_script(mcp, studio_id, info)
            print(f"  {info['file']} -> {result}")

    if not downloads and not uploads:
        print("Todo sincronizado: no hay cambios para subir ni para bajar.")

    after = fetch_place_scripts(mcp, studio_id)
    local_after = local_scripts_map()
    remaining = [
        path for path, info in local_after.items()
        if path not in after or after[path]["hash"] != info["hash"] or after[path]["len"] != info["len"]
    ]
    extras = sorted(set(after) - set(local_after))
    if remaining or extras:
        print("Quedaron diferencias ->", ", ".join(remaining + extras))
        return 1
    print("Verificado: los scripts del lugar coinciden con src/.")
    save_state(studio_id, studio, after)
    print(f"Estado base actualizado ({STATE_FILE.name}).")

    exit_code = 0 if not had_errors else 1
    if save:
        if not save_version(mcp, studio_id):
            exit_code = 1
    return exit_code


def save_version(mcp: StudioMCP, studio_id: str) -> bool:
    res = mcp.call("save_place", {
        "studio_id": studio_id,
        "notes": "Sincronizacion rpg-gacha: cambios de src/ aplicados en vivo",
    }, timeout=60)
    text = result_text(res) or ""
    if '"status":"Saved"' in text or text.startswith("Saved"):
        print("Guardar lugar:", text[:400])
        return True
    print("No se pudo guardar una version nueva del lugar en la nube:")
    print(" ", text[:500].replace("\n", " "))
    print("Si hay un Play test / Team Test corriendo en Studio, paramelo y ejecuta de nuevo el sync.")
    return False


if __name__ == "__main__":
    raise SystemExit(cli())
