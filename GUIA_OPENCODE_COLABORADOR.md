# Guía para el OpenCode del otro colaborador — Proyecto de RPG

Esta guía es para el agente OpenCode (o la persona) que trabaja en **la otra PC** del
proyecto compartido de Roblox Studio llamado **Proyecto de RPG**.

**Objetivo:** que todos los cambios que hagas se vean **en tiempo real** en el lugar
compartido de Studio (Team Create) para el otro colaborador y el dueño del proyecto,
sin usar Rojo, sin instalar plugins y sin tener que volver a compartir el proyecto
cada sesión.

- Lugar compartido: **Proyecto de RPG** — Team Create
- `placeId`: `119776753310162`
- `universeId`: `10795940492`
- Repositorio GitHub (solo para descargar el proyecto): https://github.com/arrietatomi0/RPG-Proyecto
- Carpeta del proyecto: la que contiene `src/`, `tools/studio_mcp.py`, `SINCRONIZAR.bat` y este archivo.

> En el repo de GitHub **no están** las carpetas `assets/` ni `assets2/` (assets originales de
> terceros, ~160 MB; el juego ya usa los `.luau` generados dentro de `src/`). Si necesitás
> regenerar pixel art, pedile esos archivos al dueño del proyecto.

---

## 1. Regla de oro

> **Nunca edites el código directamente en Studio.** Los cambios se hacen en `src/` y se
> suben al Studio abierto con `python tools/studio_mcp.py sync --save`.
>
> `sync` escribe en la sesión de Team Create: en cuanto termina, el otro colaborador ya
> ve el cambio en su Studio. `--save` además guarda una versión nueva en la nube.

No uses Rojo (`rojo serve`, `rojo build`, `default.project.json`, `rokit.toml`, plugin de
Rojo). No hace falta: la sincronización usa el **servidor MCP integrado de Roblox Studio**
(`StudioMCP.exe`) a través de `tools/studio_mcp.py`, que solo necesita Python 3 (sin
dependencias externas).

---

## 2. Requisitos en tu PC (una sola vez)

1. **Roblox Studio** instalado e iniciado sesión con tu cuenta.
2. **Roblox Studio abierto con el lugar compartido "Proyecto de RPG"** (se abre desde
   File → Open from Roblox → compartidos conmigo / Team Create). Debe quedar abierto en
   modo **Edit** mientras trabajás.
3. Activar el servidor MCP de Studio, **una única vez** (queda guardado):
   1. En Studio, abrí el panel **Assistant** (Asistente).
   2. Clic en **⋯** (tres puntos) → **Manage MCP Servers** / *Administrar servidores MCP*.
   3. Activá **Enable Studio as MCP server** / *Habilitar Studio como servidor MCP*.
4. **Python 3** disponible en la terminal (`python --version`).
5. Tener en tu carpeta del proyecto:
   - `src/` (los scripts `.luau`)
   - `tools/studio_mcp.py`

Para obtener el proyecto en tu PC:

```
git clone https://github.com/arrietatomi0/RPG-Proyecto.git
```

(o descargá el ZIP desde esa página de GitHub).

Si `tools/studio_mcp.py` no está en tu copia, pedíselo al dueño del proyecto y copialo a
`tools/`. No borres ni modifiques ese archivo.

### Plugin del editor de mapas (es local de cada PC)

El plugin **Editor de mapas RPG** (pintar piso y props en Studio) no viaja por Team Create:
cada PC lo instala una vez. Si en tu Studio no aparece en la pestaña **Plugins**, en tu
carpeta actualizada del proyecto ejecutá:

```
python tools/build_plugin.py
```

y **reiniciá Roblox Studio** (cerrar y volver a abrir el lugar). Después aparece
**Plugins → Editor de mapas**. Si cambiás el plugin, repetí esos dos pasos. Antes de
instalarlo, actualizá tu copia del proyecto (`git pull`) para tener `plugin/EditorMapasRPG.luau`
y `tools/build_plugin.py`.

Para comprobar que todo está conectado:

```
python tools/studio_mcp.py list-studios
```

Debe listar `Proyecto de RPG (placeId: 119776753310162)`. Si tarda unos segundos en
aparecer, es normal: el script espera hasta 20 segundos a que Studio se conecte.

---

## 3. Flujo para cada tarea (simple: editar y un solo comando)

### Paso 1 — Solo la primera vez en tu PC (o si no existe `.studio_sync_state.json`)

```
python tools/studio_mcp.py pull
```

`pull` descarga del Studio abierto los scripts que difieran de tu `src/` local y los
escribe en `src/`. Además crea `.studio_sync_state.json` (el "estado base" que permite
saber quién cambió cada archivo). Con `--dry-run` solo informa sin escribir.

`pull` **no pisa cambios locales sin subir**: si un archivo de `src/` cambió en tu PC y
Studio no lo cambió, lo conserva e informa `[se conserva cambio local sin subir]`. Si el
mismo script cambió en `src/` y en Studio, lo marca `[CONFLICTO]` y no toca ninguno de los
dos.

### Paso 2 — Hacer los cambios en `src/`

Editá únicamente archivos `.luau` dentro de `src/`. No hace falta `pull` antes de cada
edición: el `sync` del paso 3 baja automáticamente lo que el otro haya cambiado en Studio
si no choca con el mismo archivo. La estructura se mapea así al lugar:

| Archivo en `src/` | En Studio (Explorador) |
| --- | --- |
| `ReplicatedStorage/Shared/<Nombre>.luau` | `ReplicatedStorage.Shared.<Nombre>` (ModuleScript) |
| `ReplicatedStorage/Shared/Assets/<Nombre>.luau` | `ReplicatedStorage.Shared.Assets.<Nombre>` (ModuleScript) |
| `ServerScriptService/main.server.luau` | `ServerScriptService.main` (Script) |
| `ServerScriptService/Server/<Nombre>.luau` | `ServerScriptService.Server.<Nombre>` (ModuleScript) |
| `StarterPlayer/StarterPlayerScripts/main.client.luau` | `StarterPlayer.StarterPlayerScripts.main` (LocalScript) |
| `StarterPlayer/StarterPlayerScripts/Client/<Nombre>.luau` | `StarterPlayer.StarterPlayerScripts.Client.<Nombre>` (ModuleScript) |

Cada carpeta es una `Folder` en Studio. Los `.server.luau` son Script, los `.client.luau`
son LocalScript y el resto son ModuleScript.

Reglas de código del proyecto:

- La lógica importante va en `ServerScriptService`; el cliente solo dibuja y pide.
- Nombres en inglés en el código; textos de interfaz en español.
- Datos editables en `ReplicatedStorage/Shared` (`Config`, `Classes`, `Races`,
  `RoomTiles`).
- **No editar a mano** los archivos generados de `ReplicatedStorage/Shared/Assets/*.luau`
  (pixel art en base64); se regeneran con los scripts de `assets/` y `assets2/`.
- No toques `tools/studio_mcp.py` ni `tools/build_place.py`.

### Paso 3 — Sincronizar todo con un solo comando

```
python tools/studio_mcp.py sync --save
```

Qué hace, archivo por archivo (merge automático con el estado base):

1. Si un script cambió **solo en tu `src/`** (o es nuevo): lo sube a Studio, creando las
   carpetas/scripts que falten.
2. Si un script cambió **solo en Studio** (lo hizo el otro colaborador desde su PC, o se
   creó allá): lo **baja automáticamente** a tu `src/`.
3. Si el **mismo** script cambió en `src/` y en Studio: lo marca `CONFLICTO`, no toca
   nada y se frena (código de salida 2). Ahí hay que resolverlo a mano (ver Paso 4).
4. Aplica los cambios en el DataModel **Edit** de Team Create: el otro colaborador y el
   dueño los ven **en vivo** al instante.
5. Con `--save`, guarda una versión nueva del lugar en la nube de Roblox
   (`Saved to Roblox`). Sin `--save` no guarda la versión.
6. Actualiza `.studio_sync_state.json` y verifica que todo coincida con `src/`.

Si un script en Studio tiene una clase distinta a la esperada (por ejemplo un Script donde
debería ir un ModuleScript), avisa `[error]` y no lo toca: informalo al usuario en vez de
forzar el cambio. No uses `--force` salvo que el usuario lo pida: ignora la protección y
sobrescribe Studio con tu `src/`.

### Paso 4 — Verificar (opcional, recomendado)

```
python tools/studio_mcp.py status
```

Muestra el estado base, los scripts en sincronía y, por cada diferencia, si el cambio vino
de Studio (`cambio en Studio (otra PC/agente) -> usa 'pull'`), de tu `src/` (`cambio solo
en src/ -> usa 'sync'`) o si hay `CONFLICTO`. Tiene que terminar diciendo:

```
Todo en sincronia: src/ y el lugar abierto son identicos.
```

Ante un `CONFLICTO` (o si `status`/`pull` lo informan): revisalo con el usuario. Si hay que
quedarse con lo de Studio: `pull --force`. Si hay que subir lo local: `sync --force`.

### Paso 5 — Responder

Al terminar, contale al usuario:

- qué archivos de `src/` cambiaste (rutas);
- que `sync --save` terminó bien y la versión guardada;
- cómo probarlo en Studio (Play) o qué no pudiste verificar.

---

## 4. Lo que NO se debe hacer

- **No usar Rojo** ni herramientas de sincronización externas; solo `tools/studio_mcp.py`.
- **No uses `--force`** salvo pedido explícito del usuario: `sync` ya baja automáticamente
  lo que cambió el otro y solo se frena si el mismo archivo chocó (conflicto).
- **No editar scripts ni crear objetos en Studio a mano** mientras trabajás; si el otro
  colaborador edita algo en Studio, tu próximo `sync --save` lo baja solo a tu `src/`.
- **No usar herramientas MCP destructivas o globales** sobre Studio:
  no `open_place`, no `close_place`, no `publish`, no cambiar permisos, colaboradores,
  configuración del juego ni borrar instancias. Para el flujo normal alcanza con
  `tools/studio_mcp.py`.
- **No publicar la experiencia** (no hacer que vean el juego los jugadores): el objetivo
  es el lugar de Studio compartido. `--save` guarda versión, no publica.
- **No tocar `tools/`** ni los archivos de `assets/` y `assets2/`.
- **No dejar pruebas a medias**: si abrís un Play test (solo si es necesario), detenelo
  al terminar para devolver Studio a modo Edit.

---

## 5. Comandos disponibles (`tools/studio_mcp.py`)

| Comando | Qué hace |
| --- | --- |
| `python tools/studio_mcp.py list-studios` | Lista los Studio conectados por MCP (nombre, placeId, id). |
| `python tools/studio_mcp.py list-tools` | Lista las herramientas MCP que ofrece Studio. |
| `python tools/studio_mcp.py status` | Muestra diferencias entre `src/` local y el lugar abierto e indica si el cambio vino de Studio o de `src/`. |
| `python tools/studio_mcp.py pull` | Trae a `src/` lo que está en el lugar abierto. No pisa cambios locales sin subir. |
| `python tools/studio_mcp.py pull --dry-run` | Igual que `pull` pero sin escribir archivos. |
| `python tools/studio_mcp.py pull --force` | Trae todo de Studio pisando también cambios locales (solo a sabiendas). |
| `python tools/studio_mcp.py sync` | Sincroniza en los dos sentidos: sube lo tuyo y baja lo del otro si no choca (sin guardar versión). |
| `python tools/studio_mcp.py sync --save` | Igual que `sync` y además guarda versión nueva en la nube. **(El habitual: un solo comando.)** |
| `python tools/studio_mcp.py sync --force` | Ignora la protección: sube tu `src/` pisando lo de Studio aunque haya conflicto (solo a sabiendas). |
| `python tools/studio_mcp.py luau <archivo.luau>` | Ejecuta código Luau en el DataModel Edit de Studio y muestra el resultado. |
| `python tools/studio_mcp.py call <tool> '<json>'` | Llama a una herramienta MCP de Studio directamente (avanzado). |

`python tools/build_place.py` (si existe en `tools/`) solo genera un `rpg-gacha.rbxlx`
local a partir de `src/` para probar en tu PC; **no** toca el lugar compartido de Studio.

---

## 6. Cómo funciona por dentro (para diagnóstico)

1. `tools/studio_mcp.py` lanza `StudioMCP.exe` (viene con Roblox Studio) en
   `%LOCALAPPDATA%\Roblox\Versions\<version>\StudioMCP.exe`.
2. Ese proxy sirve MCP por stdio y levanta un WebSocket local en `127.0.0.1:13469`.
3. Studio, con *Enable Studio as MCP server* activado, se conecta a ese WebSocket; por eso
   el script reintenta `list_roblox_studios` hasta 20 s.
4. `sync` lee/establece `Source` de los scripts con `execute_luau` (DataModel `Edit`),
   creando antes las `Folder` que falten; `save_place` guarda la versión.
5. `pull` lee `Source` de los scripts de Studio y los escribe en `src/`.
6. La comparación usa el largo y un hash del contenido, así que no sube ni baja scripts
   que no cambiaron (el `CombatFx.luau` de ~750 KB, por ejemplo, no se reenvía si es igual).
7. Después de cada `pull` o `sync` exitoso se guarda en `.studio_sync_state.json` el último
   estado conocido del lugar. Con ese estado, `sync` hace un merge por archivo: sube lo
   que cambió en tu `src/`, baja lo que cambió en Studio (otra PC) y se frena si el mismo
   script cambió en ambos lados. `status` y `pull` usan el mismo estado.

---

## 7. Problemas frecuentes

| Síntoma | Solución |
| --- | --- |
| `Ningun Studio conectado por MCP` | Abrí Roblox Studio con **Proyecto de RPG**, verificá **Assistant → ⋯ → Manage MCP Servers → Enable Studio as MCP server** y volvé a probar. Studio reintenta conectarse cada ~5 s. |
| Studio está en modo **Play** | Pará el Play test (Shift+F5 o el botón detener) y quedate en **Edit** antes de sincronizar. |
| `status` muestra `Distintos` o `Solo en src/` | Ejecutá `sync --save`. El texto de cada línea indica de dónde vino el cambio (`cambio solo en src/ -> usa 'sync'`, `cambio en Studio (otra PC/agente) -> usa 'pull'`). |
| `sync` imprime `FRENADO` / `CONFLICTO` | El mismo script cambió en tu `src/` y en Studio. No se pisó ninguno: revisalo con el usuario. Si hay que quedarse con Studio, `pull --force`; si hay que subir lo local, `sync --force`. |
| `sync` dice `No hay estado base` | Primera vez en esa PC: ejecutá `python tools/studio_mcp.py pull` una vez y después repetí `sync --save`. |
| `sync --save` dice `No se pudo guardar una version nueva` / `A playtest is running` | En Studio hay un Play o Team Test corriendo: Roblox no deja guardar versión mientras se juega. Pará el test y ejecutá `sync --save` (o `SINCRONIZAR.bat`) de nuevo. Los cambios de código ya se habían aplicado en la sesión, pero falta guardar la versión. |
| `status` muestra `Solo en Studio` | Ejecutá `pull` para traerlos a `src/`, revisalos y avisá al usuario. |
| `sync` dice `[error] clase incorrecta` | No lo fuerces. Informá al usuario qué ruta tiene la clase equivocada. |
| Hay más de un Studio abierto | Cerrá los que no correspondan; el script toma el primer Studio conectado que devuelve `list_roblox_studios` (el nombre aparece en la salida). |
| Se cortó a mitad de un `sync` | Volvé a ejecutar `sync --save`: es idempotente, solo reenvía lo que difiera. |

---

## 8. Regla aprendida (incidente del 27/12)

El OpenCode del otro colaborador arregló un bug de render (sprites tapados por el piso)
editando `TilesetRenderer` directo en Studio vía MCP y guardó la versión 6. El `src/` de
la otra PC todavía tenía la versión vieja; si hubiera hecho `sync`, habría pisado el
arreglo.

Cómo se resolvió y qué hacer siempre:

- Primera vez en tu PC: `python tools/studio_mcp.py pull` (crea el estado base).
- Después de cada cambio: editar en `src/` y `python tools/studio_mcp.py sync --save`
  (sube lo tuyo, baja lo del otro si no choca y guarda versión).
- Si imprime `CONFLICTO`/`FRENADO`: `status`, revisar con el usuario y resolver.
- Si por una urgencia editás directo en Studio (sin `src/`), tu próximo `sync --save` lo
  baja igual a tu `src/`; avisá al otro colaborador para que él también lo reciba.

---

## 9. Resumen

```
# Solo la primera vez en tu PC:
python tools/studio_mcp.py pull

# Siempre: editar archivos dentro de src/ y después...
python tools/studio_mcp.py sync --save
```

En Windows, en vez del comando podés hacer doble clic en `SINCRONIZAR.bat` (hace
exactamente `sync --save`; no usa Git).

Con eso alcanza: sube lo tuyo, baja lo que haya cambiado el otro colaborador (si no choca
en el mismo archivo) y guarda una versión nueva en la nube. Si aparece `CONFLICTO`, correr
`status` y resolver con el usuario. Sin Rojo.
