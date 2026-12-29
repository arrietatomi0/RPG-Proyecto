# Proyecto RPG (nombre provisorio)

RPG roguelike con gacha. La lógica importante corre en el servidor.
El cliente dibuja, maneja la cámara y pide acciones. Los scripts fuente viven en `src/`
y el lugar de Roblox (`rpg-gacha.rbxlx`) se genera con `tools/build_place.py`, sin Rojo.

- Repositorio GitHub (solo para descargar/backup): https://github.com/arrietatomi0/RPG-Proyecto
- Sincronización diaria con el Studio compartido: doble clic en `SINCRONIZAR.bat`
  (equivale a `python tools/studio_mcp.py sync --save`). No usa Git.

## Estado actual

- **Selección de clase y tipo al entrar**: primero **Guerrero** o **Mago** y después su **especialidad** (Tanque, Paladin o Espadachín) o **elemento** (Fuego, Hielo o Tierra). Con esa elección arranca el gameplay ya con el autoataque (clic izquierdo) correspondiente: el Paladín usa el Tajo con espada, el Espadachín usa el Tajo Rift en cruz, el Tanque usa el Golpe Aplastante, Fuego usa la Bola de Fuego, Hielo usa el Dardo de Escarcha y las demás ramas usan el ataque básico de su clase. Se puede volver a abrir desde TAB.
  - **Guerrero**: Clic izquierdo cuerpo a cuerpo (12 de daño, arco de 120°, alcance 6) con un abanico de 3 tajos pixel art tomados de `assets/intersect/resources/animations/Slashing.png`, girados hacia el golpe: cubren el arco y la punta de cada tajo llega hasta el alcance real de 6 studs. Además el sprite del personaje se adelanta e inclina un poco (0,18 s) al golpear. Q **Golpe Giratorio** (24 de daño en radio 7,5, 6 s de espera) con la animación de onda de polvo **shockwave** de `assets2` (dura 1,85 s).
  - **Mago**: Clic izquierdo **Proyectil Arcano** a distancia (10 de daño, alcance 28, velocidad 70, 0,55 s de espera). La animación **astral-convergence** de `assets2` (bola de estrellas que se encoge y estalla en violeta) viaja del Mago al enemigo a la velocidad del proyectil, a mitad de tamaño; al impactar (o al llegar al alcance) estalla en el piso con sus últimos fotogramas. Q **Meteorito** sobre el punto del cursor (32 de daño en radio 6, alcance 32, 8 s de espera): sin caída, el vórtice **fire-vortex** de `assets2` aparece directo en el punto señalado y dura 3,3 s.
  - **Guerrero Paladin** (al elegir la especialidad Paladin en el árbol): Clic izquierdo **Tajo** (12 de daño, arco 120°, alcance 6, golpe a 0,19 s) con `sword-slash_d0..d7.png`: media luna dorada (recoloreada desde el rojo original) con 8 hojas direccionales pre-renderizadas que se eligen según el cursor, anclada a los pies del Paladín y siguiendo al personaje; hacia la cámara la media luna se dibuja por delante del personaje y hacia arriba el personaje queda por delante. Q **Tajo Circular** (24 de daño en radio 7,5, 6 s de espera) con `full-circle-slash.png`, misma área que el Golpe Giratorio. E **Embestida** (20 de daño, 8 s de espera) con `charge-slash.png`: el personaje carga hacia el cursor y atraviesa a todos los enemigos del recorrido. R **Espada Gigante** (60 de daño, 25 s de espera) con `giant-sword.png`: la espada cae a corta distancia al frente y explota en radio 11. Las animaciones salen de `assets compartidos/animaciones-espada` y se comprimen en `CombatFx`. El HUD muestra Q, E y R con su nombre y bloqueo por nivel (5, 10 y 20).
  - **Guerrero Espadachín** (al elegir la especialidad Espadachín en el árbol): Clic izquierdo **Tajo Rift** (12 de daño, arco 120°, alcance 6, golpe a 0,10 s) con `rift-slash_d0.png` y su espejo: dos cortes diagonales azul-blancos con esquirlas que alternan en cada clic formando siempre una cruz en cualquier dirección, centrados en el punto de golpe delante del Espadachín (4 studs hacia el cursor) y siguiendo al personaje. Hacia la cámara el tajo se dibuja por delante del personaje; hacia arriba el personaje queda por delante. Q **Tornado de Filos** (24 de daño, 7 s de espera) con `blade-tornado.png`: nace delante del jugador (2 studs) y viaja recto hacia el cursor con rango medio (14 studs), siempre erguido y viajando recto hacia el cursor, dejando una estela mínima de motas; golpea a cada enemigo cuando el tornado pasa por su posición. E **Tajos Dimensionales** (tres impactos de 10, 12 y 22 de daño en radio 5,5, 9 s de espera, rango 6,5 casi como el autoataque) con `dimensional-rend.png`, centrado en el punto del cursor. R **Último Suspiro** (seis impactos: 6, 6, 6, 6, 8 y 32 de daño, radio 6,5/8, 28 s de espera, rango 10) con `last-breath.png`: ráfaga de tajos y tajo vertical final en el punto del cursor. Las animaciones salen de `assets compartidos/animaciones-espadachin` y se comprimen en `CombatFx`; los impactos coinciden con los cuadros de cada animación.
  - **Guerrero Tanque** (al elegir la especialidad Tanque en el árbol): todas sus habilidades nacen en el jugador y lo siguen mientras se ejecutan (R lo sigue mientras caen los escudos y al impactar el suelo queda fija en ese punto) y la dirección la marca el cursor (no hacia dónde mira el personaje). Clic izquierdo **Golpe Aplastante** (12 de daño, arco 150°, alcance 6, golpe a 0,23 s) con `crushing-blow.png`: 8 hojas direccionales pre-renderizadas para que el arco apunte siempre hacia el cursor. Q **Grito de Guerra** (22 de daño en radio 9,75, 8 s de espera, golpe a 0,24 s) con `war-cry.png`: onda de choque de 360° centrada en el jugador. E **Pisotón Titánico** (34 de daño, abanico de 180° de 11,7 studs hacia el cursor, 10 s de espera, golpe a 0,34 s) con `titan-stomp.png` en 8 hojas direccionales: quiebra el suelo hacia donde se apunta. R **Escudos Titánicos** (65 de daño en radio 17,01, 25 s de espera, golpe a 1,37 s) con `titan-shield.png`: tres escudos caen alrededor del jugador y lo siguen mientras se canaliza la caída; al impactar el suelo quedan clavados en ese punto y dejan de seguirlo. Las animaciones salen de `assets compartidos/animaciones-tanque` y se comprimen en `CombatFx`; los impactos coinciden con los cuadros de cada animación.
  - **Mago de Fuego** (al elegir el elemento Fuego en el árbol): Clic izquierdo **Bola de Fuego** (14 de daño, proyectil con cola que viaja en línea recta y se orienta hacia el disparo; usa el ajuste exportado del codex en `assets compartidos/animaciones-mago/ajustes/`), Q **Explosión Ígnea** (28 de daño en radio 6,5, `fire-explosion.png`), E **Vórtice de Fuego** (daño por ticks en el área durante 4,8 s, `fire-vortex.png`) y R **Cataclismo Estelar** (dos impactos, 45 y 35 de daño en radio 10, `starblade-cataclysm.png`). Al lanzar la R se marca en el suelo un anillo naranja en el punto del cursor que indica la zona exacta de daño. Las animaciones salen de `assets compartidos/animaciones-mago` y están comprimidas en `Shared/Assets/CombatFx.luau` + `CombatFxFrames1..21.luau`. El HUD muestra ranuras Q, E y R con su nombre y bloqueo por nivel (5, 10 y 20). En el árbol, las habilidades van en columna: Autoataque → Q → E → R.
  - **Mago de Hielo** (al elegir el elemento Hielo en el árbol): Clic izquierdo **Dardo de Escarcha** (12 de daño, 0,55 s de espera, alcance 28, velocidad 60) con `ice-shard.png`: el dardo vuela orientado hacia el disparo y al tocar al enemigo estalla con `IceShardImpact` centrado en él. Q **Lanzas de Escarcha** (7 impactos de 7, 7, 8, 8, 8, 10 y 20 de daño en radio 9,5, 10 s de espera, rango 30) con `frost-lance-rain.png`: lluvia de lanzas sobre el área del cursor con los impactos sincronizados a la animación (sin círculo de área en el suelo). E **Rueda de Escarcha** (24 de daño, 8 s de espera) con `frost-wheel.png`: igual que el Tornado de Filos, nace delante del jugador y viaja hacia el cursor dañando a todo enemigo a su paso, con algo más de rango (17 studs), 8 animaciones direccionales para que la rueda se vea bien orientada en cualquier dirección y una estela mínima de motas heladas. R **Estallido de Escarcha** (70 de daño en radio 8,5, 25 s de espera, rango 30) con `ice-shatter.png`: invoca el estallido en el punto del cursor (con el límite de rango de la clase) y golpea cuando estalla la animación (0,69 s). Las animaciones salen de `assets compartidos/animaciones-mago` y se comprimen en `CombatFx`; los impactos coinciden con los cuadros de cada animación.
  - Las animaciones de `assets2` / `animaciones-mago` son pixel art en cuadrícula de 160×100 (20 fps), dibujadas con una imagen editable (`EditableImage`) por efecto. Su tamaño en pantalla, velocidad, el abanico de tajos y la bola del Mago se ajustan en `Config.CombatFx`.
- **Personaje jugable 2D**: sprite pixel art tomado de `assets/intersect/resources/entities/Base_Male_001.png` (hoja de 4 direcciones × 4 fotogramas: frente, izquierda, derecha y espalda), en lugar del avatar de Roblox. Mira hacia donde apunta el cursor (relativo a la pantalla) y se anima al caminar. Tamaño fijo en el mundo de 3,2 × 4,8 studs (1 tile de ancho × 1,5 de alto), ajustable en `Config.Sprite`. El avatar de Roblox se oculta; el movimiento, la vida y el combate siguen igual. El personaje local además dibuja su arma equipada (`Client/CharacterRig.luau` + `Shared/Weapons.luau`) como una capa aparte con sprites compactos (espada 5×11 y bastón 5×12, con la paleta y el diseño de `intersect/resources/items/Sword_04.png` y `Staff_07.png`), anclada en la mano que ya tiene cada sprite de raza/dirección (sin agregar brazos ni modificar el cuerpo): el **Guerrero/Paladín/Espadachín** lleva la **Espada** y hace un tajo al atacar; el **Mago** lleva el **Bastón** apuntando hacia adelante (horizontal en las vistas laterales y en diagonal hacia afuera de frente/espalda) y desde ahí hace su animación de ataque. En el ataque el cuerpo entero se inclina/avanza junto con el arma y se dibuja con muestreo inverso para que no queden huecos.
- **Cámara isométrica fija**, centrada en el jugador, mouse libre y **zoom con la ruedita** (entre 22 y 70 studs). Todo lo que está en el mundo (piso, muros, props, personajes, enemigos, efectos, textos flotantes y carteles) tiene tamaño fijo en studs y crece o se achica junto con el zoom; solo la interfaz de pantalla (HUD, menús) mantiene su tamaño en píxeles.
- **Salas en formato pasillo**: mismo ancho que antes y más largas, con 5 enemigos repartidos a lo largo y un portal al final que permanece bloqueado hasta eliminar a todos los enemigos de esa sala. El piso se pinta en tramos con `EditableImage` sobre la cara superior, los muros con textura en las caras laterales y cap, y los props como `BillboardGui` sobre anclajes del servidor. Todo editable en `Shared/RoomTiles.luau` y el pixel art en `Shared/Assets/TilesetArt.luau`.
- **Movimiento** WASD relativo a la pantalla; el personaje apunta al cursor.
- **Shift**: dash con estela (1,6 s de espera, invulnerabilidad breve).
- **Enemigos 2D**: sprites pixel art tomados de `assets/intersect/resources/entities/` (`Mobs_Sm_Skeleton.png` y `Mobs_Sm_Orc.png`, hoja de 4 direcciones × 4 fotogramas). Por ahora son estáticos: no se mueven ni atacan, pero su sprite mira hacia el jugador más cercano. Tamaño en el mundo 3,2 × 4,8 studs, ajustable en `Config.EnemySprite`. En las salas de pasillo no reaparecen: al derrotar a los 5 de una sala se desbloquea su portal.
- **Lobby (pasillo inicial)**: 22 × 34 tiles. Aparecés al sur, hay **5 esqueletos** a lo largo del camino de adoquín y al norte el **Portal → Piso 1** (bloqueado hasta limpiar la sala). Suelo de pasto con flores y sendero de adoquín, muros de piedra.
- **Piso 1 (Dungeon)**: pasillo de 20 × 42 tiles ambientado con el tileset **Mossy Dungeon** (`assets/Tilesets Dungeon/Mossy Dungeon.png`, recortado en `Shared/Assets/TilesetArt.luau`): piso de losas de piedra con musgo armado en el cliente con el bloque de 2×2 tiles del tileset que ya conecta consigo mismo (`MossyFloorTile`), repetido tal cual en toda la sala (todas las juntas de las losas coinciden: sin cortes, sin costuras y uniforme), paredes de ladrillo con musgo y zócalo inferior (`MossyDungeonWall`) con tope de muro de la misma textura de ladrillos con musgo del frente (`MossyDungeonTop`, una fila repetida a lo largo) y sin props por ahora. Se quitaron las paredes cercanas a la cámara (Sur y Este), que solo quedan como barreras invisibles. Tiene **5 orcos** (solo orcos) y al norte el **Portal → Piso 2** (bloqueado hasta limpiar la sala).
- **Piso 2 (Dungeon2)**: pasillo de 20 × 42 tiles. Por ahora usa el mismo tema, piso y props **Mossy Dungeon** que el Piso 1; tiene **5 orcos** (solo orcos) y al norte el **Portal → Lobby** (bloqueado hasta limpiar la sala).
- **TAB**: ventana con 3 pestañas (abre en **Inventario** por defecto):
  - **Inventario**: personaje con ranuras de Casco, Pechera, Pantalones, Botas y Guantes, y mochila de 20 huecos. Al derrotar enemigos hay un **50 %** de probabilidad de que suelten un objeto (del pool de su tier): los **esqueletos** (solo en el Lobby) sueltan items de **cuero** (Pechera de Cuero) y los **orcos** (Pisos 1 y 2) items de **hierro** (Pechera de Hierro o Botas de Hierro); aparecen en la mochila; se arrastra el objeto a su ranura para equiparlo (y de la ranura a la mochila para quitarlo). Lo equipado se superpone al sprite de la raza en el juego y en la vista previa del inventario (`ArmorSprites.luau`, generado con `tools/gen_armor_art.py` desde `assets/items/pechera-cuero.png`, `assets/items/pechera-hierro.png` y `assets/items/botas-hierro.png`). El estado del inventario y del equipo lo guarda el servidor (`ItemService.luau`).
  - **Razas**: 5 tarjetas de rareza con su porcentaje; hay **una sola raza por rareza**.
    - Al tocar una rareza se muestra su ficha: **título · rareza y %**, descripción y habilidad.
    - Raza actual, cartel sobre la cabeza y **sprite del personaje**: Humano (sprite base), Orco, Tiefling, Dracónido y Deidad cambian la apariencia del personaje al obtenerlos.
    - Botón **GIRAR** con ruleta tipo caja de CS:GO: una cinta de 51 cartas se desplaza claramente hacia la **derecha** (`GIRANDO → → →`), con arranque suave, giro veloz y un frenado largo y pausado (~5 s) hasta detenerse con la **raza ganadora en el centro**, con 25 cartas a cada lado y un poco más grande que las demás. Cada carta muestra solo el nombre de la raza, identificada por el color de su rareza. Las razas Legendarias y Secretas hacen un salto de epicidad al aparecer y al ganar.
    - Compacto acceso para cambiar de clase.
  - **Habilidades**: misma dinámica de 3 ramas para las dos clases. **Mago**: sectores de elemento Fuego (rojo), Hielo (celeste) y Tierra (marrón). **Guerrero**: especialidades Tanque (azul acero), Paladin (naranja) y Espadachín (verde). Cada sector tiene su autoataque inicial desbloqueado y las habilidades Q (nivel 5), E (nivel 10) y R (nivel 20). Ver *Experiencia y habilidades* abajo.
- **Experiencia y habilidades**:
  - Nivel máximo **100**. La XP para pasar del nivel L al L+1 es `round((12 + 0,7 · L²) × 1,5)` (ver `Config.Experience` y `Shared/Progression.luau`). Los primeros niveles caen en pocos enemigos y el costo crece de forma cuadrática: en total son ~346.500 XP (1,5× la curva anterior), ~45 h de farmeo al mismo ritmo (~7.700 XP/h, unos 550 enemigos/h de 14 XP promedio). El multiplicador `XpMultiplier` se ajusta en `Config.Experience`.
  - Cada esqueleto da 12 XP y cada orco 16 XP al ser derrotados. El HUD muestra nivel, barra de XP y puntos de habilidad; al subir de nivel aparece un cartel.
  - Se gana **1 punto de habilidad cada 5 niveles** (niveles 5, 10, 15, 20…), sin punto inicial. Al llegar a 100 se reparten 20 puntos.
  - **Mago**: el autoataque ya viene desbloqueado, y el elemento se elige junto con la clase al entrar al juego y queda fijado (el clic izquierdo ya usa el autoataque de ese elemento): después solo se pueden aprender habilidades de ese elemento. Los otros sectores quedan atenuados/bloqueados. Los elementos **Fuego** y **Hielo** ya tienen sus 4 habilidades implementadas (ver arriba); Tierra sigue siendo un nodo visual por ahora.
  - **Guerrero**: igual que el Mago pero con 3 especialidades: **Tanque**, **Paladin** (antes Mandobles) y **Espadachín**. La especialidad se elige junto con la clase al entrar al juego y queda fijada; con Paladin el clic izquierdo ya es el Tajo con espada desde el nivel 1, con Espadachín es el Tajo Rift en cruz y con Tanque es el Golpe Aplastante. Las otras dos quedan bloqueadas. Las especialidades **Tanque**, **Paladin** y **Espadachín** ya tienen sus 4 habilidades implementadas (ver arriba).
  - El botón del admin **QUITAR ULTIMA** devuelve el último punto y **RESET ARBOL** devuelve todos los puntos y libera la rama (elemento o especialidad) para probar las 3 ramas de cada clase.
  - El árbol es por clase y se conserva al cambiar de clase.
- **Menú de admin (F2 o botón ADMIN en TAB)**: disponible en Studio (y para el creador al publicar). Permite dar XP (+50, +500), subir 1 nivel, dar 1 punto de habilidad, quitar la última habilidad / resetear el árbol de la clase actual, dar giros gratis (+10, +50, +100), forzar un giro garantizado de cualquier rareza, activar **SIN ENFRIAMIENTO** para lanzar ataques y habilidades sin esperar cooldown durante las pruebas y **RESPAWN ENEMIGOS DE LA SALA** para revivir a todos los enemigos de la sala actual (y volver a bloquear su portal).
- **Giros**: 10 al entrar y +1 por cada subida de nivel. Derrotar enemigos ya no da giros (da experiencia). El servidor hace las tiradas.
- El servidor valida enfriamientos, direcciones, daño, zonas, clases, puntos de habilidad y giros. El cliente solo pide.

## Sistemas implementados en la evolución RPG Roguelike

Además del núcleo original de clases, razas, inventario y salas, el proyecto ahora incluye de punta a punta:

- **Persistencia real con DataStore (`Server/ProfileService.luau`)**: guarda y migra perfiles completos (clase, rama, nivel, XP, puntos, habilidades aprendidas, raza, giros, pity, colección de razas, historial, oro, inventario, equipo con nivel de forja, misiones y estadísticas históricas), con auto-guardado cada 90 s, `BindToClose` y degradación segura a memoria en pruebas locales de Studio sin API Services.
- **Motor de Estadísticas Reales y Pasivas Raciales (`Server/StatsService.luau`, `Shared/Races.luau`, `Shared/StatusEffects.luau`)**:
  - Todas las razas tienen efectos reales en combate (Humano: +XP/+Oro/-CDR; Orco: +Vida/+Daño + Furia bajo 45% HP; Tiefling: +Daño/+Crít + Quemadura al golpear; Dracónido: +Vida/+Defensa/+Daño + Aliento Dracónico cada 4º impacto; Deidad: +Vida/+Daño/+Crít/-CDR/+Vel + Regeneración + Gracia Celestial que salva de la muerte c/45s).
  - Estados alterados reales con ticks y control de masas: **Quemadura**, **Escarcha** (3 acumulaciones → **Congelado**), **Aturdido**, **Sangrado**, **Armadura Rota** y **Escudo** absorbente.
- **Mago de Tierra completo + Catálogo Modular (`Shared/TierraSpells.luau`, `Shared/SpellCatalog.luau`)**: las 6 ramas (Tanque, Paladín, Espadachín, Fuego, Hielo y Tierra) están 100% implementadas con Autoataque, Q, E y R.
- **Animaciones de personaje y armas conectadas a habilidades (`Shared/AbilityAnimations.luau`, `Client/CharacterRig.luau`, `Client/SpriteController.luau`)**:
  - Coreografías diferenciadas (`Swing`, `Overhead`, `Spin`, `Thrust`, `Roar`, `StaffCast`, `StaffChannel`, `StaffSlam`) con estelas pixel-art en la hoja, destello elemental en la punta del arma, 8 armas temáticas/equipables en `Shared/Weapons.luau` y sincronización multijugador completa de raza, armaduras, arma y casts.
- **IA de Enemigos, Élites y Jefes de Piso (`Shared/Enemies.luau`, `Server/EnemyService.luau`, `Client/EnemySpriteController.luau`)**:
  - Movimiento con separación y límites de sala, animación de caminata de 4 fotogramas, ataques cuerpo a cuerpo/distancia/área con **telegrafía visual en el suelo esquivable con Shift (Dash)**, enemigos **Élite** con afijos (*Veloz*, *Frenético*, *Blindado*, *Sombrío*) y **Jefes de Piso** (*Señor de Huesos* en Piso 1 y *Caudillo Orco* en Piso 2) con barra de jefe en el HUD, múltiples patrones y fase enfurecida al 50% de vida.
- **Bucle Roguelike estilo Hades (`Shared/Boons.luau`, `Server/RoguelikeService.luau`, `Client/BoonSelectGui.luau`)**:
  - Al limpiar una sala se ofrecen 1 de 3 mejoras temporales (15 boons en 3 rarezas), escalado infinito de Ciclos al completar Piso 2, y retorno al Vestíbulo al morir perdiendo solo los boons temporales mientras se conserva todo el progreso permanente.
- **Economía, Forja (+0..+5), Venta, Tienda de Giros y Misiones (`Server/EconomyService.luau`, `Server/QuestService.luau`, `Client/QuestPage.luau`, `Client/InventoryPage.luau`, `Client/RaceGui.luau`)**:
  - Moneda **Oro**, ranura de **Arma** + 5 ranuras de armadura con estadísticas reales, Forja hasta `+5`, venta de objetos sobrantes, compra de giros de raza con Oro (250 Oro), colección e historial en el Gacha, y pestaña **MISIONES** en TAB con recompensas reclamables.
- **Documentación para colaboradores y agentes**: ver `docs/ARQUITECTURA_Y_MODIFICACION.md` y `docs/SPRITES_ARMADURAS_Y_ARMAS.md` (con prompts de generación de sprites).

## Probabilidades de razas

| Rareza | Probabilidad | Raza (100 % dentro de su rareza) | Sprite |
| --- | --- | --- | --- |
| COMÚN | 64,49 % | Humano | `PlayerSprite` (base) |
| RARA | 30 % | Orco | `assets/Razas/Orco.png` → `RaceSprites.Orco` |
| ÉPICA | 5 % | Tiefling | `assets/Razas/Tiefling.png` → `RaceSprites.Tiefling` |
| LEGENDARIA | 0,5 % | Dracónido | `assets/Razas/Draconido .png` → `RaceSprites.Draconido` |
| SECRETA | 0,01 % | Deidad | `assets/Razas/Deidad.png` → `RaceSprites.Deidad` |

Tirada en dos pasos: primero rareza (número aleatorio continuo 0–100) y luego raza (0–100) dentro de la rareza.
Como hay una sola raza por rareza, la rareza define directamente la raza. Las probabilidades son constantes.

**Garantía (pity):** cada rareza se garantiza como máximo en `techo(100 / probabilidad)` tiradas sin obtener esa rareza o una mejor: **Rara 4**, **Épica 20**, **Legendaria 200** y **Secreta 10 000** (Común sería 2, pero no tiene efecto porque cualquier tirada la renueva). Si al llegar a la tirada límite ninguna rareza superior salió antes, esa tirada fuerza la rareza más rara que esté en su límite. El contador se reinicia al obtener esa rareza o una mejor; las tarjetas de rareza muestran `garantía en N` (o `¡garantizada!` cuando la próxima tirada la asegura). El contador vive en el servidor mientras el jugador está en la partida (aún no se guarda con DataStore).
Los sprites de raza están en `Shared/Assets/RaceSprites.luau` (16×24 por fotograma, 4 direcciones × 4 frames, generados desde `assets/Razas`).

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
   │     ├─ Config.luau      -> balance general (cámara, dash, giros, sprites, enemigos, XP, efectos de ataque)
   │     ├─ Classes.luau     -> Guerrero y Mago (ataques y habilidades)
   │     ├─ Races.luau       -> rarezas, razas, probabilidades y fichas
   │     ├─ Progression.luau -> curva de experiencia compartida (nivel 1-100)
   │     ├─ SkillTrees.luau  -> árboles por clase, elementos del Mago y modificadores
   │     ├─ Weapons.luau      -> armas visuales (espada y bastón) y arma según la clase
   │     ├─ Remotes.luau     -> crea los RemoteEvents
   │     └─ Assets/
   │        ├─ PlayerSprite.luau -> píxeles del sprite base del jugador (Humano) por dirección y fotograma
   │        ├─ RaceSprites.luau  -> sprites de las razas (Orco, Tiefling, Dracónido, Deidad) generados desde assets/Razas
   │        ├─ MobSprites.luau   -> píxeles de los sprites de enemigos (Skeleton y Orc)
   │        ├─ CombatFx.luau     -> fotogramas RLE de Slash, Shockwave, AstralConvergence y FireVortex
   │        ├─ TilesetArt.luau   -> pixel art de pisos, muros y props (generado; no editar a mano)
   │        ├─ RoomTiles.luau    -> leyendas de tiles, filas de muros y definiciones de props
   │        └─ RoomMaps.luau     -> mapas de piso (filas de tiles) y props colocados
   ├─ ServerScriptService/
   │  ├─ main.server.luau
   │  └─ Server/
   │     ├─ WorldService.luau    -> lobby, dungeon, portales y enemigos
   │     ├─ EnemyService.luau    -> enemigos estáticos, vida y cálculo de golpes por zona
   │     ├─ CombatService.luau   -> valida y ejecuta ataques según la clase
   │     ├─ RaceService.luau     -> tiradas, giros y cartel de raza
   │     ├─ ClassService.luau    -> clase elegida por jugador
   │     └─ ProgressionService.luau -> XP, niveles, puntos y nodos aprendidos
   └─ StarterPlayer/
      └─ StarterPlayerScripts/
         ├─ main.client.luau
         └─ Client/
            ├─ CameraController.luau  -> cámara isométrica
            ├─ CombatController.luau  -> entrada, mira, dash y esperas
            ├─ Effects.luau           -> estelas, bola arcana del Mago, números de daño
            ├─ PixelFx.luau           -> dibuja los efectos de ataque pixel art (EditableImage)
            ├─ Hud.luau               -> vida, experiencia, nivel, puntos y enfriamientos
            ├─ ClassSelectGui.luau    -> selección inicial de clase y tipo (elemento/especialidad) y su autoataque
            ├─ RaceGui.luau           -> ventana TAB (inventario, razas y habilidades)
            ├─ InventoryPage.luau     -> inventario: objetos, arrastrar/equipar y armadura en la vista previa
            ├─ SkillTreePage.luau     -> página del árbol (3 ramas por clase: elementos / especialidades)
            ├─ CharacterRig.luau      -> arma del jugador anclada a la mano del sprite y animación de ataque
            ├─ SpriteRenderer.luau    -> dibuja sprites 2D y calcula la dirección
            ├─ SpriteController.luau  -> sprite 2D del jugador (dirección, animación y arma por clase)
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
