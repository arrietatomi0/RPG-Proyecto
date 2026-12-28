# Trabajo en paralelo: rpg-gacha (2 personas)

Documento de solo lectura. No cambia código. Sirve para repartir el trabajo entre dos personas
sin que se pisen los cambios.

Proyecto: `Roblox/Juegos/rpg-gacha` (Luau; el lugar `rpg-gacha.rbxlx` se genera con
`tools/build_place.py`). La lógica importante corre en el servidor;
el cliente dibuja, controla la cámara y pide acciones.

## 1. Reglas para trabajar en paralelo

- No editen el mismo archivo al mismo tiempo. Si los dos necesitan un archivo compartido,
  uno hace el cambio y el otro lo integra después.
- Los módulos en `Shared/` son la interfaz entre servidor y cliente. Cambiarlos afecta a ambos:
  acordar el cambio antes de editarlo.
- Los archivos en `Shared/Assets/` son generados (pixel art en base64). No se editan a mano;
  se regeneran con los scripts de `assets/` y `assets2/`.
- Antes de integrar: `python tools/build_place.py` debe generar `rpg-gacha.rbxlx` sin errores.
- Cada persona trabaja en su rama y abre un PR corto. Revisar los archivos compartidos juntos.

## 2. Arquitectura en una línea

- `ServerScriptService/` decide todo: daño, recompensas, tiradas, zonas, clases.
- `StarterPlayerScripts/` solo dibuja, maneja entrada y pide acciones al servidor.
- `ReplicatedStorage/Shared/` guarda datos editables y los RemoteEvents.

## 3. Scripts del servidor (dueño: Persona A)

| Archivo | Rol | Lee | Modifica |
| --- | --- | --- | --- |
| `ServerScriptService/main.server.luau` | Arranque del servidor. Requiere servicios, inicia remotes, mundo, combate, razas, clases, admin y avatar. Conecta `ChooseClass` para resetear enfriamientos y `PlayerAdded/Removing`. | Config, Remotes, servicios | No crea instancias del mundo directamente. Conecta eventos. |
| `Server/WorldService.luau` | Construye lobby y dungeon: pisos, muros, portales, spawn y enemigos. | Config, RoomTiles, EnemyService | Workspace: modelos `Lobby`/`Dungeon`, partes, SpawnLocation, portales, atributos `TileFloor`, `TileWall`, `TileProp`. Estado `portalDebounce`. |
| `Server/EnemyService.luau` | Guarda enemigos, vida, respawn y consultas por arco/radio. | Config | Workspace: modelos `Enemy_*`, Torso invisible, BillboardGui de vida. Tabla `entities`. CollectionService tag `Enemy`. |
| `Server/CombatService.luau` | Valida ataque, dash y habilidad. Aplica daño. Simula proyectil. | Config, Classes, WorldService, EnemyService, RaceService, ClassService | Estado `states[player]` (enfriamientos, invulnerabilidad). Dispara `CombatFeedback` y `RaceService.onDummyDefeated`. |
| `Server/RaceService.luau` | Dueño de razas y giros. Sorteo, ruleta, cartel sobre la cabeza. | Config, Races, Remotes | `data[player]` (raza, giros). BillboardGui `RaceBillboard` en el personaje. Dispara `RaceState`. |
| `Server/ClassService.luau` | Guarda la clase elegida por jugador. | Classes, Remotes | `selected[player]`. Dispara `ClassState`. |
| `Server/AdminService.luau` | Acciones de admin (dar giros, forzar rareza). | Remotes, RaceService | No estado propio. Llama a `RaceService`. |
| `Server/AvatarService.luau` | Oculta el avatar de Roblox para mostrar el sprite 2D. | Ninguno | Transparencia de partes del personaje y de descendientes nuevos. |

## 4. Scripts del cliente (dueño: Persona B)

| Archivo | Rol | Lee | Modifica |
| --- | --- | --- | --- |
| `StarterPlayerScripts/main.client.luau` | Arranque del cliente. Requiere y llama a todos los módulos cliente. | Módulos cliente | No crea instancias del mundo. |
| `Client/CameraController.luau` | Cámara isométrica fija y zoom con ruedita. | Config | `workspace.CurrentCamera`. |
| `Client/SpriteRenderer.luau` | Dibuja sprites 2D en Frames y calcula dirección por cámara. | Ninguno | Frames dentro de BillboardGui. |
| `Client/SpriteController.luau` | Sprite 2D del jugador (dirección y animación al caminar). | Config, PlayerSprite, SpriteRenderer | BillboardGui `PlayerSpriteGui` en el root. |
| `Client/EnemySpriteController.luau` | Sprite 2D de enemigos (miran al jugador). | Config, MobSprites, SpriteRenderer | BillboardGui `EnemySpriteGui` en el Torso. |
| `Client/CombatController.luau` | Entrada (mouse/teclado), mira, dash local, cooldowns. | Config, Classes, Remotes, Effects, Hud, PixelFx, SpriteController | Movimiento del Humanoid (dash), cooldowns locales. Dispara `Attack`, `Dash`, `Ability`. |
| `Client/Effects.luau` | Estelas, bola arcana del Mago, números flotantes. | Config, PixelFx | Partes en `workspace.ClientFx`. |
| `Client/PixelFx.luau` | Efectos pixel art (Slash, Shockwave, AstralConvergence, FireVortex) en EditableImage. | Config, CombatFx, SpriteRenderer | Partes en `workspace.PixelFx`. |
| `Client/Hud.luau` | Vida, controles y enfriamientos. | Ninguno | ScreenGui `GameHud`. |
| `Client/ClassSelectGui.luau` | Selección de clase al entrar y cambio desde TAB. | Classes, Remotes | ScreenGui `ClassSelectGui`. Dispara `ChooseClass`. |
| `Client/RaceGui.luau` | Pestaña TAB de razas y ruleta de giro. | Races, Classes, Remotes, ClassSelectGui, AdminGui | ScreenGui `RaceGui`. Dispara `RollRace`. |
| `Client/AdminGui.luau` | Menú admin (F2). | Races, Remotes | ScreenGui `AdminGui`. Dispara `AdminAction`. |
| `Client/TilesetRenderer.luau` | Pinta pisos, muros y props con tilesets. | RoomTiles, TilesetArt | SurfaceGui en pisos/muros; BillboardGui `TilePropGui` en anclajes. |

## 5. Módulos compartidos (zona de integración)

| Archivo | Rol | Quién lo cambia | Notas |
| --- | --- | --- | --- |
| `Shared/Config.luau` | Balance: cámara, dash, giros, sprites, enemigos, efectos. | Acordado por ambos | Cambios afectan servidor y cliente. |
| `Shared/Classes.luau` | Clases Guerrero y Mago (ataques y habilidades). | Persona A (verdad del servidor) | El cliente solo las muestra. |
| `Shared/Races.luau` | Rarezas, razas, probabilidades y fichas. | Persona A | Incluye `validate()`. |
| `Shared/Remotes.luau` | Crea los RemoteEvents en `ReplicatedStorage.Remotes`. | Persona A (dueño del protocolo) | Si se agrega un evento, ambos deben actualizar su código. |
| `Shared/RoomTiles.luau` | Mapas de piso, filas de muros, props por sala. | Persona A (geometría) + Persona B (visual) | Coordinar: los nombres de atributos y presets los usan ambos. |
| `Shared/Assets/PlayerSprite.luau` | Píxeles del sprite del jugador. | Generado | No editar a mano. |
| `Shared/Assets/MobSprites.luau` | Píxeles de sprites de enemigos. | Generado | No editar a mano. |
| `Shared/Assets/CombatFx.luau` | Fotogramas RLE de efectos de ataque. | Generado | No editar a mano. |
| `Shared/Assets/TilesetArt.luau` | Pixel art de pisos, muros y props. | Generado | No editar a mano. |

## 6. Reparto sugerido para dos personas

### Persona A: "Verdad del juego" (servidor + datos)

Archivos propios:
- Todo `ServerScriptService/` (main.server y Server/*).
- `Shared/Config.luau` (valores de juego).
- `Shared/Classes.luau`, `Shared/Races.luau`.
- `Shared/Remotes.luau`.
- `Shared/RoomTiles.luau` (geometría y nombres de presets).

Tareas típicas:
- Agregar enemigos que ataquen, oleadas, pisos, jefes.
- Validar daño, zonas, clases, giros.
- Guardado con DataStore.
- Efectos de raza en combate.

### Persona B: "Presentación" (cliente + visual)

Archivos propios:
- Todo `StarterPlayer/` (main.client y Client/*).
- `Shared/Assets/*` solo si regenera pixel art (con scripts, no a mano).

Tareas típicas:
- UI (Hud, ClassSelectGui, RaceGui, AdminGui).
- Sprites y animaciones (SpriteController, EnemySpriteController, SpriteRenderer).
- Efectos visuales (Effects, PixelFx).
- Decoración de salas (TilesetRenderer, mapas en RoomTiles).

## 7. Archivos compartidos y cómo evitar conflictos

- `Shared/Config.luau`: si ambos cambian valores, coordinar por chat o PR. Preferir que Persona A cambie números de juego y Persona B cambie solo tamaños de UI/efectos.
- `Shared/RoomTiles.luau`: Persona A define la geometría (mapas, muros, posiciones en tiles). Persona B define qué tile se usa (letras de la leyenda). Acordar los nombres de presets (`Lobby`, `Dungeon`) antes.
- `Shared/Remotes.luau`: dueño Persona A. Si Persona B necesita un evento nuevo, lo pide y Persona A lo agrega.
- `Shared/Assets/*`: no editar a mano. Si se cambia el pixel art, regenerar con los scripts y avisar.

## 8. Checklist de integración

1. `python tools/build_place.py` sin errores (regenera `rpg-gacha.rbxlx`).
2. Compilación Luau de los archivos tocados con `luau-compile`.
3. Probar en Studio (Play Solo): caminar lobby/dungeon, clic y Q por clase, TAB y giros.
4. Revisar que los props no tapen al jugador ni a los enemigos.
5. Confirmar que no quedaron archivos temporales (`zz*`).

## 9. Notas

- La cámara es isométrica fija (Yaw 45°, Pitch -42°, Distance 44, TargetHeight 1,5).
- Tiles: 32 px = 3,2 studs (`RoomTiles.TileStuds`). Sprites: 64 px = 3,2 studs (20 px/stud).
- Lobby: 22×22 tiles, centro (0,0,0). Dungeon: 20×20 tiles, centro Z=300.
- El servidor valida; el cliente solo pide. No mover lógica al cliente.