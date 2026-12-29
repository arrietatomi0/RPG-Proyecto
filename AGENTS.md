# Instrucciones para el agente OpenCode — rpg-gacha

Estas instrucciones son obligatorias para el agente OpenCode que trabaje en esta carpeta
(OpenCode lee este archivo automáticamente al iniciar cada sesión).

## Regla principal: después de cada cambio, ejecutá `SINCRONIZAR.bat` vos mismo

Cada vez que hagas un cambio en el proyecto (código en `src/`, herramientas en `tools/`,
documentación, etc.), **al terminar y antes de responder al usuario**, ejecutá vos mismo
`SINCRONIZAR.bat` desde la raíz del proyecto. No esperes a que el usuario lo ejecute.

El `.bat` hace:

```
python tools/studio_mcp.py sync --save
```

- Sube a Roblox Studio (lugar compartido **Proyecto de RPG**, Team Create) los scripts de
  `src/` que cambiaron o son nuevos.
- Baja automáticamente a `src/` lo que haya cambiado el otro colaborador en Studio, si no
  choca con el mismo archivo.
- Guarda una versión nueva del lugar en la nube de Roblox.
- **No usa Git ni toca GitHub.** No hagas `git commit`/`git push` salvo que el usuario lo
  pida explícitamente.

### Cómo ejecutarlo (modo agente, sin quedar esperando una tecla)

Desde la carpeta del proyecto:

```
cmd /c "SINCRONIZAR.bat --no-pause"
```

(En PowerShell: `cmd /c "SINCRONIZAR.bat --no-pause"`. El flag `--no-pause` evita el
`pause` final que está pensado para cuando el usuario hace doble clic.)

Si el comando devuelve código de salida `0` y en la salida aparece
`Verificado: los scripts del lugar coinciden con src/.` y
`Guardar lugar: Saved ... "status":"Saved"`, la sincronización quedó hecha.

## Qué hacer según el resultado

| Resultado de `SINCRONIZAR.bat --no-pause` | Qué hacer |
| --- | --- |
| Sale bien (`exit 0`, `Verificado...` + `Guardado lugar ... Saved`) | Avisar al usuario que el cambio quedó sincronizado con Studio y la versión guardada. |
| `Bajando de Studio ...` | El `sync` trajo cambios que hizo el otro colaborador a `src/`; mencionar qué archivos vinieron de Studio. |
| `FRENADO` / `CONFLICTO` (no tocó nada) | El mismo script cambió en `src/` y en Studio. Correr `python tools/studio_mcp.py status`, explicarle al usuario el conflicto y resolver con él. **No usar `--force`** salvo pedido explícito. |
| `No hay estado base` | Correr `python tools/studio_mcp.py pull` una vez y volver a ejecutar `SINCRONIZAR.bat --no-pause`. |
| `No se pudo guardar una version nueva` / `A playtest is running` | Hay un Play o Team Test corriendo en Studio: los scripts pueden haberse aplicado en la sesión, pero Roblox no dejó guardar la versión. **No detengas el Play del usuario por tu cuenta** salvo que él lo pida: pedile que pare el test y volvé a ejecutar `SINCRONIZAR.bat --no-pause` (o reintentá cuando haya terminado). |
| `Ningun Studio conectado por MCP` / error de conexión | No afirmes que sincronizaste. Pedile al usuario que abra Roblox Studio con **Proyecto de RPG** en modo **Edit** (y que esté activo *Assistant → … → Manage MCP Servers → Enable Studio as MCP server*), y reintentá. |
| Otro error | Mostrar la salida relevante, explicar qué pasó y no dar la tarea por terminada hasta resolverlo. |

En la respuesta final al usuario, incluí siempre cómo terminó la ejecución de
`SINCRONIZAR.bat` (sincronizado / conflicto / Play en curso / Studio no conectado).

## Reglas del proyecto

- Los cambios de código se hacen **solo en `src/`** (archivos `.luau`); nunca editar
  scripts directamente en Studio.
- No usar Rojo (`rojo serve`, `rojo build`, `default.project.json`, `rokit.toml`) ni
  plugins externos. La sincronización es `tools/studio_mcp.py` (MCP integrado de Studio).
- No borrar ni modificar `.studio_sync_state.json`: es el estado base local que permite el
  merge por archivo entre las dos PCs (está en `.gitignore`).
- No editar a mano los archivos generados de `src/ReplicatedStorage/Shared/Assets/*.luau`.
- No usar `--force` en `pull` ni en `sync` salvo pedido explícito del usuario.
- No tocar `tools/studio_mcp.py` ni `tools/build_place.py` sin necesidad.
- Si el cambio es solo de documentación (`.md`), igual ejecutá
  `SINCRONIZAR.bat --no-pause` al terminar; si Studio no está disponible, aclaralo.

## Armaduras y sprites de objetos (regla obligatoria)

Estas reglas se aplican **SIEMPRE** que agreguemos una armadura u objeto equipable con capa visual (no hace falta que el usuario lo vuelva a aclarar):

- **Se adapta a TODOS los sprites jugables** (Humano, Orco, Tiefling, Dracónido y Deidad) sobre la misma grilla lógica **16×24** y en las **4 direcciones** (Down, Left, Right, Up). El sprite fuente en `assets/items/` se recorta y se ajusta a la zona exacta del cuerpo; nunca se escala al tamaño completo del personaje. **No se agregan masas de cuerpo ni píxeles extra fuera de la silueta del personaje**: se pintan los píxeles que ya existen.
- **Medidas finales de las pecheras**: textura de **8×6 píxeles** (zona del pecho, filas 11..16). Al equiparla se pinta sobre **todos los píxeles opacos del cuerpo en las filas 11..16** (incluidos hombros/brazos a esa altura) de cada cuadro y raza, tapando la piel de esa zona; no debe tapar cabeza (filas 0..10) ni piernas (filas 17+).
- **Medidas finales de las botas**: textura de **10×4 píxeles** (zona de los pies, filas 19..22). Se pinta sobre **todos los píxeles opacos del cuerpo en las filas 19..22** de cada cuadro y raza. Deben verse chicas, del tamaño de los pies del sprite.
- **Pantalones**: deshabilitados por ahora (no hay objeto de pantalón en el juego; la ranura queda vacía).
- **Pintado sobre el cuerpo (pecheras y botas)**: las piezas que cubren una zona llevan `Paint = { Y0 = ..., Y1 = ..., Textures = { Down = {filas}, ... } }` además de `Layers`. Las texturas de `Paint` salen del arte original de `assets/items/` (recortado a 8×6 o 10×4, cuantizado a la paleta del objeto y relleno sin huecos transparentes) y `enhance_paint_texture` en `tools/gen_armor_art.py` les agrega detalles suaves en píxeles sin cambiar la forma: un poco de contraste para leer pliegues/placas, cinturón oscuro con hebilla clara y remaches en pecheras, y suela oscura, brillo en la caña y hebilla en botas. `CharacterRig.applyArmorPaint` mapea la textura a la silueta real de los píxeles del cuerpo en esas filas para el cuadro actual (cualquier raza, dirección y cuadro de caminata, izquierda o derecha) y reemplaza esos píxeles por tonos del equipamiento. `Layers` queda solo para la vista previa quieta del inventario cuando no hay `Paint`.
- **Icono del inventario**: **16×16**.
- **Fuente del arte**: `assets/items/<id>.png` con las 4 vistas en orden **frente, izquierda, derecha, espalda** y fondo transparente.
- **Generación**: `src/ReplicatedStorage/Shared/Assets/ArmorSprites.luau` se genera únicamente con `python tools/gen_armor_art.py` (agregar el sprite nuevo a `SPRITES` en ese script con su colocación). No editar ese `.luau` a mano. Registrar el objeto en `src/ReplicatedStorage/Shared/Items.luau` (con el `Slot` que corresponda —`Chest`, `Pants`, `Helmet`, `Gloves`, `Boots`— (hoy `Pants` está deshabilitado), `Sprite = "<clave>"` y su entrada en `Items.DropPools` si corresponde).
- **Botín**: los enemigos sueltan UN objeto del pool de su tier con **50% de probabilidad** (`Items.DropChance = 0.5`): esqueletos → items de cuero; orcos → items de hierro.
- **Validación obligatoria**: componer la capa sobre las 5 razas en las 4 direcciones y probar en Play: matar enemigo → aparece en inventario → arrastrar a la ranura → se ve en la vista previa y en el personaje del mundo en las 4 direcciones, caminando y atacando.
- Para futuras piezas de otras ranuras (casco, botas, guantes) aplicar el mismo principio: medir la zona exacta del cuerpo sobre la grilla 16×24, que sirva para todas las razas, y dejar las medidas registradas acá.

## Contexto rápido

- Lugar compartido: **Proyecto de RPG** (Team Create) — placeId `119776753310162`.
- `tools/studio_mcp.py`: cliente MCP propio (sin Rojo). Comandos útiles:
  - `python tools/studio_mcp.py status` — diferencias entre `src/` y Studio.
  - `python tools/studio_mcp.py pull` — trae a `src/` lo que haya en Studio.
  - `python tools/studio_mcp.py sync --save` — lo mismo que hace `SINCRONIZAR.bat`.
- Guía completa y extendida: `GUIA_OPENCODE_COLABORADOR.md`.
- Descripción del juego y estructura: `README.md`.
