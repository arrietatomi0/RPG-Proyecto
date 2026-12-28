# Proyecto RPG (nombre provisorio)

RPG roguelike con gacha. La lógica importante corre en el servidor.
El cliente dibuja, maneja la cámara y pide acciones. Los scripts fuente viven en `src/`
y el lugar de Roblox (`rpg-gacha.rbxlx`) se genera con `tools/build_place.py`, sin Rojo.

- Repositorio GitHub (solo para descargar/backup): https://github.com/arrietatomi0/RPG-Proyecto
- Sincronización diaria con el Studio compartido: doble clic en `SINCRONIZAR.bat`
  (equivale a `python tools/studio_mcp.py sync --save`). No usa Git.

## Estado actual

- **Selección de clase al entrar**: **Guerrero** o **Mago** (se puede cambiar desde TAB).
  - **Guerrero**: Clic izquierdo cuerpo a cuerpo (12 de daño, arco de 120°, alcance 6) con un abanico de 3 tajos pixel art tomados de `assets/intersect/resources/animations/Slashing.png`, girados hacia el golpe: cubren el arco y la punta de cada tajo llega hasta el alcance real de 6 studs. Además el sprite del personaje se adelanta e inclina un poco (0,18 s) al golpear. Q **Golpe Giratorio** (24 de daño en radio 7,5, 6 s de espera) con la animación de onda de polvo **shockwave** de `assets2` (dura 1,85 s).
  - **Mago**: Clic izquierdo **Proyectil Arcano** a distancia (10 de daño, alcance 28, velocidad 70, 0,55 s de espera). La animación **astral-convergence** de `assets2` (bola de estrellas que se encoge y estalla en violeta) viaja del Mago al enemigo a la velocidad del proyectil, a mitad de tamaño; al impactar (o al llegar al alcance) estalla en el piso con sus últimos fotogramas. Q **Meteorito** sobre el punto del cursor (32 de daño en radio 6, alcance 32, 8 s de espera): sin caída, el vórtice **fire-vortex** de `assets2` aparece directo en el punto señalado y dura 3,3 s.
  - Las animaciones de `assets2` son pixel art en cuadrícula de 160×100, dibujadas con una imagen editable (`EditableImage`) por efecto. Su tamaño en pantalla, velocidad, el abanico de tajos y la bola del Mago se ajustan en `Config.CombatFx`.
- **Personaje jugable 2D**: sprite pixel art tomado de `assets/intersect/resources/entities/Base_Male_001.png` (hoja de 4 direcciones × 4 fotogramas: frente, izquierda, derecha y espalda), en lugar del avatar de Roblox. Mira hacia donde apunta el cursor (relativo a la pantalla) y se anima al caminar. Tamaño fijo en el mundo de 3,2 × 4,8 studs (1 tile de ancho × 1,5 de alto), ajustable en `Config.Sprite`. El avatar de Roblox se oculta; el movimiento, la vida y el combate siguen igual.
- **Cámara isométrica fija**, centrada en el jugador, mouse libre y **zoom con la ruedita** (entre 22 y 70 studs). Todo lo que está en el mundo (piso, muros, props, personajes, enemigos, efectos, textos flotantes y carteles) tiene tamaño fijo en studs y crece o se achica junto con el zoom; solo la interfaz de pantalla (HUD, menús) mantiene su tamaño en píxeles.
- **Salas decoradas con tilesets**: pisos compuestos en `EditableImage` sobre la cara superior del piso, muros con tira de tiles en las 4 caras laterales y cap superior, y props como `BillboardGui` sobre anclajes creados por el servidor. Todo editable en `Shared/RoomTiles.luau` (mapas ASCII, muros y lista de props por sala) y pixel art en `Shared/Assets/TilesetArt.luau`.
- **Movimiento** WASD relativo a la pantalla; el personaje apunta al cursor.
- **Shift**: dash con estela (1,6 s de espera, invulnerabilidad breve).
- **Enemigos 2D**: sprites pixel art tomados de `assets/intersect/resources/entities/` (`Mobs_Sm_Skeleton.png` y `Mobs_Sm_Orc.png`, hoja de 4 direcciones × 4 fotogramas). Por ahora son estáticos: no se mueven ni atacan, pero su sprite mira hacia el jugador más cercano. Tamaño en el mundo 3,2 × 4,8 studs, ajustable en `Config.EnemySprite`.
- **Lobby**: punto de aparición, 2 **esqueletos** y un **Portal → Dungeon**. Suelo de pasto y adoquín con plaza y sendero, muros de piedra cálida, árboles, banco, cubo, farol, pozo, maceta y arbustos (tilesets).
- **Dungeon**: zona separada con 3 **orcos** y un **Portal → Lobby**. Suelo de tierra, anillo de adoquín y arena de losas con sendero, muros de ladrillo azul-gris, columnas, estatuas, santuario, escalera, estalagmitas, cristales y rocas (tilesets).
- **TAB**: pestaña **Giros de raza** con vista limpia:
  - 5 tarjetas de rareza con su porcentaje; al tocar una se despliegan sus razas.
  - Las razas dentro de cada rareza están ordenadas de menor a mayor porcentaje.
  - Al tocar una raza se muestra su ficha (descripción, atributos, habilidad, ventajas y desventajas).
  - Raza actual y cartel de texto sobre la cabeza (sin cambiar la apariencia).
  - Botón **GIRAR** con ruleta tipo caja de CS:GO: una cinta de 45 cartas se desplaza de izquierda a derecha y se detiene con la **raza ganadora en el centro**, con 22 cartas a cada lado y un poco más grande que las demás. Cada carta muestra solo el nombre de la raza, identificada por el color de su rareza. Las razas Legendarias y Secretas hacen un salto de epicidad al aparecer y al ganar.
  - Compacto acceso para cambiar de clase.
- **Menú de admin (F2 o botón ADMIN en TAB)**: disponible en Studio (y para el creador al publicar). Permite dar giros gratis (+10, +50, +100) y forzar un giro garantizado de cualquier rareza para probar las animaciones.
- **Giros**: 10 al entrar y +1 por cada enemigo derrotado. El servidor hace las tiradas.
- El servidor valida enfriamientos, direcciones, daño, zonas, clases y giros. El cliente solo pide.

Todavía no hay enemigos que ataquen, salas con oleadas, pisos, jefes, niveles,
guardado con DataStore ni efectos de raza en combate (por ahora las razas son texto).

## Probabilidades de razas

| Rareza | Probabilidad | Razas (dentro de la rareza) |
| --- | --- | --- |
| COMÚN | 60 % | Humano 25 %, Elfo 25 %, Enano 25 %, Mediano 25 % |
| RARA | 25 % | Semielfo 40 %, Gnomo 30 %, Semiorco 30 % |
| ÉPICA | 10 % | Tiefling 50 %, Drow 50 % |
| LEGENDARIA | 4 % | Dracónido 60 %, Aetérico (original) 40 % |
| SECRETA | 1 % | Nephilim, Vampiro ancestral, Dragón ancestral humanoide, Demonio primordial, Ser del vacío — 20 % cada una |

Tirada en dos pasos: primero rareza (1–100) y luego raza (1–100) con los pesos internos.
Las probabilidades son constantes; cada raza secreta tiene un 0,2 % de aparecer.

## Estructura

```
rpg-gacha/
├─ .gitignore
├─ SINCRONIZAR.bat            -> doble clic: sync --save con Roblox Studio (no usa Git)
├─ GUIA_OPENCODE_COLABORADOR.md -> guía para el OpenCode que trabaja desde la otra PC en el lugar compartido
├─ rpg-gacha.rbxlx            -> lugar de Roblox generado desde src/ (no editar a mano)
├─ plugin/
│  └─ EditorMapasRPG.luau      -> plugin local de Studio: pintar piso y props (escribe Shared.RoomMaps)
├─ tools/
│  ├─ build_place.py          -> arma rpg-gacha.rbxlx a partir de src/ (Python, sin dependencias)
│  ├─ build_plugin.py         -> empaqueta e instala el plugin Editor de mapas RPG en Studio
│  └─ studio_mcp.py           -> sincroniza src/ con el lugar abierto en Studio (MCP integrado; sin Rojo)
└─ src/
   ├─ ReplicatedStorage/
   │  └─ Shared/
   │     ├─ Config.luau      -> balance general (cámara, dash, giros, sprites, enemigos, efectos de ataque)
   │     ├─ Classes.luau     -> Guerrero y Mago (ataques y habilidades)
   │     ├─ Races.luau       -> rarezas, razas, probabilidades y fichas
   │     ├─ Remotes.luau     -> crea los RemoteEvents
   │     └─ Assets/
   │        ├─ PlayerSprite.luau -> píxeles del sprite del jugador por dirección y fotograma
   │        ├─ MobSprites.luau   -> píxeles de los sprites de enemigos (Skeleton y Orc)
   │        ├─ CombatFx.luau     -> fotogramas RLE de Slash, Shockwave, AstralConvergence y FireVortex
   │        ├─ TilesetArt.luau   -> pixel art de pisos, muros y props (generado; no editar a mano)
   │        ├─ RoomTiles.luau    -> leyendas de tiles, filas de muros y definiciones de props
   │        └─ RoomMaps.luau     -> mapas de piso (filas de tiles) y props colocados; lo edita el plugin de Studio
   ├─ ServerScriptService/
   │  ├─ main.server.luau
   │  └─ Server/
   │     ├─ WorldService.luau    -> lobby, dungeon, portales y enemigos
   │     ├─ EnemyService.luau    -> enemigos estáticos, vida y cálculo de golpes por zona
   │     ├─ CombatService.luau   -> valida y ejecuta ataques según la clase
   │     ├─ RaceService.luau     -> tiradas, giros y cartel de raza
   │     └─ ClassService.luau    -> clase elegida por jugador
   └─ StarterPlayer/
      └─ StarterPlayerScripts/
         ├─ main.client.luau
         └─ Client/
            ├─ CameraController.luau  -> cámara isométrica
            ├─ CombatController.luau  -> entrada, mira, dash y esperas
            ├─ Effects.luau           -> estelas, bola arcana del Mago, números de daño
            ├─ PixelFx.luau           -> dibuja los efectos de ataque pixel art (EditableImage)
            ├─ Hud.luau               -> vida, controles y enfriamientos
            ├─ ClassSelectGui.luau    -> selección de clase
            ├─ RaceGui.luau           -> pestaña TAB de razas
            ├─ SpriteRenderer.luau    -> dibuja sprites 2D y calcula la dirección
            ├─ SpriteController.luau  -> sprite 2D del jugador (dirección y animación)
            ├─ EnemySpriteController.luau -> sprite 2D de enemigos (miran al jugador)
            └─ TilesetRenderer.luau   -> pinta pisos, muros y props de las salas (EditableImage + SurfaceGui + BillboardGui)
```

## Cómo generar el lugar y probar

El código fuente está en `src/`. Cada carpeta es un servicio (o Folder) y cada `.luau`
es un ModuleScript; `main.server.luau` es el Script del servidor y `main.client.luau` el
LocalScript del cliente.

En esta carpeta, después de cambiar algo en `src/`:

```
python tools/build_place.py
```

Eso regenera `rpg-gacha.rbxlx` (lugar en XML; no necesita Rojo ni plugins).

Abrí `rpg-gacha.rbxlx` en Roblox Studio y pulsá **Play** (F5). Si ya tenías el lugar
abierto, cerralo y volvé a abrirlo para ver los cambios.

Los cambios se hacen en `src/` y se pasan al lugar con el generador. Si tocás scripts
directo en Studio, `python tools/studio_mcp.py pull` (o `sync --save`) los trae de vuelta a `src/`.

### Editor de mapas en Studio (plugin local con vista 3D en vivo)

Los mapas de piso (Lobby 22×22, Dungeon 20×20) y la colocación de props se editan con el
plugin local **Editor de mapas RPG** (`plugin/EditorMapasRPG.luau`), que se instala en
**cada PC** en la carpeta de plugins de Studio (no viaja por Team Create):

```
python tools/build_plugin.py
```

`build_plugin.py` embebe el pixel art de `TilesetArt.luau` dentro del plugin. Después de
instalarlo (o de cambiar el plugin) hay que **reiniciar Roblox Studio una vez**. Se usa
desde **Plugins → Editor de mapas** (el panel se abre a la derecha y la cámara se centra
en la vista previa):

- Al abrirlo arma una **vista previa 3D en vivo** de la sala (en `Workspace.MapEditorPreview`,
  lejos del mapa real, `Archivable = false`, se borra al cerrar el panel): piso y muros con
  los tilesets reales (`EditableImage` + `Texture`) y props con sus sprites.
- **Lobby / Dungeon**: sala a editar.
- **Centrar vista**: vuelve a encuadrar la cámara en la vista previa.
- **Pincel de piso**: elegí un tile (Pasto, Pasto con flores, Adoquín / Tierra, Adoquín
  oscuro, Losas) y hacé clic o arrastrá **sobre la grilla 2D o directamente sobre el piso
  3D**. Cada tile se redibuja al instante. Clic derecho pinta el tile por defecto.
- **Props**: elegí un prop de la lista y hacé clic izquierdo en una celda (grilla o piso
  3D) para colocarlo; clic derecho en una celda quita el último prop que tenga. Se ve al
  instante en la vista 3D.
- **Autoguardado**: ~0,35 s después del último cambio se escribe solo
  `ReplicatedStorage.Shared.RoomMaps` en el lugar (Team Create lo replica al otro
  colaborador). El botón **Guardar** fuerza el guardado; **Recargar** relee desde Studio.
- Apretá **Play** para probar el juego: usa exactamente el mapa que pintaste.

El mapa editado queda en Studio; para bajarlo a `src/` y mantener el proyecto al día,
`python tools/studio_mcp.py pull` (o el próximo `sync --save` lo integra solo). El plugin
lee y guarda `Shared/RoomMaps`, así que `RoomTiles.luau` ya no tiene los mapas: solo
leyendas, muros y definiciones.

### Actualizar el proyecto compartido en Roblox Studio (Team Create)

Con el lugar compartido (por ejemplo **Proyecto de RPG**) abierto en Studio y, activado
una sola vez, **Assistant → … → Manage MCP Servers → Enable Studio as MCP server**:

```
python tools/studio_mcp.py sync --save
```

Rutina diaria (un solo comando después de editar):

1. La primera vez en cada PC (o si no existe `.studio_sync_state.json`):
   `python tools/studio_mcp.py pull` (trae el estado del lugar y crea el estado base).
2. Editar archivos en `src/`.
3. `python tools/studio_mcp.py sync --save`

Qué hace `sync --save`:

- Compara `src/` con los scripts del Studio abierto usando el último estado conocido
  (`.studio_sync_state.json`) y hace un merge por archivo:
  - si un script cambió solo en `src/`: lo **sube** a Studio (creando carpetas/scripts que
    falten);
  - si un script cambió solo en Studio (lo hizo el otro colaborador desde su PC): lo
    **baja** automáticamente a `src/`;
  - si el mismo script cambió en ambos lados: `CONFLICTO`, no toca nada y se frena.
- Lo que se sube se aplica en la sesión de Team Create: los demás lo ven **en tiempo real**.
- `--save` guarda además una versión nueva del lugar en la nube (sin `--save` no guarda).
- `python tools/studio_mcp.py status` muestra el estado y de dónde vino cada cambio.
- `python tools/studio_mcp.py pull` trae a `src/` lo del lugar sin pisar cambios locales sin
  subir (`--force` pisa; `sync --force` sobrescribe Studio; usar solo a sabiendas).
- En Windows, después de un cambio alcanza con doble clic en `SINCRONIZAR.bat`: hace
  exactamente `python tools/studio_mcp.py sync --save` con Studio (no usa Git ni toca GitHub).
- Guía completa para el otro OpenCode: `GUIA_OPENCODE_COLABORADOR.md`.

1. Elegí **GUERRERO** o **MAGO** en la pantalla inicial.
2. Mira cómo los esqueletos del lobby giran su sprite hacia ti y entrá al **Portal → Dungeon** caminando sobre el pad morado.
3. En la dungeon los orcos también te miran; probá **Clic** y **Q** según tu clase (Guerrero: abanico de tajos y onda de polvo; Mago: bola de estrellas que viaja y estalla, y vórtice de fuego en el cursor); en la dungeon ganás **+1 giro** por enemigo derrotado.
4. Pulsá **TAB**: tocá una rareza para ver sus razas y tocá una raza para ver su ficha; usá **GIRAR**.
5. Volvé al lobby por el **Portal → Lobby**. Desde TAB podés cambiar de clase.
6. **Shift** hace dash; **ruedita del mouse** acerca/aleja la cámara.
7. **F2** abre el menú de admin para dar giros o forzar rarezas.

## Reglas del proyecto

- La lógica importante va en `ServerScriptService`. Nunca en el cliente.
- El cliente pide, el servidor decide.
- Nombres claros y en inglés en el código; textos de interfaz en español.
- Datos editables (clases, razas, probabilidades, enemigos, pisos) en `ReplicatedStorage/Shared`.
