# Guía de Sprites de Armaduras y Armas — Evaluación Técnica y Prompts de Generación

Este documento evalúa cómo se integran actualmente los sprites de armaduras y armas en el juego, qué limitaciones tienen los assets actuales, cuál es la arquitectura óptima para escalarlos y qué **prompts exactos** usar en un generador de imágenes para producir todos los sprites faltantes.

---

## 1. Diagnóstico del sistema actual

### 1.1 Reglas obligatorias del proyecto (`AGENTS.md`)
- Todos los personajes jugables (**Humano, Orco, Tiefling, Dracónido y Deidad**) comparten la grilla lógica **16×24** en **4 direcciones** (`Down`, `Left`, `Right`, `Up`) × 4 fotogramas de caminata.
- Las armaduras **nunca se escalan al tamaño completo del personaje** ni agregan píxeles fuera de la silueta del cuerpo.
- El sistema `Paint` (en `Client/CharacterRig.luau` + `tools/gen_armor_art.py`) **pinta exclusivamente los píxeles opacos ya existentes** del fotograma actual del cuerpo dentro de las filas asignadas a cada ranura. Eso garantiza:
  - 100% compatibilidad automática con las 5 razas (incluso con cuernos, alas o complexiones distintas).
  - Seguimiento perfecto de la animación de caminata (piernas, brazos, torso).
  - Cero artefactos de silueta o "bloques flotantes".

### 1.2 Estado actual de assets (Actualizado — Sistema 2× Sub-Pixel)

Todas las **13 armaduras** (las 5 ranuras: `Helmet`, `Chest`, `Pants`, `Gloves`, `Boots`) y las **8 armas** (`Sword`, `PaladinBlade`, `RiftKatana`, `TitanHammer`, `Staff`, `FireStaff`, `FrostStaff`, `EarthStaff`) ya cuentan con sus propios assets PNG dedicados en `assets/items/` y `assets/weapons/`, compilados a resolución **2× sub-pixel** (`32×48` para cuerpo/armaduras, `10×24`..`15×26` para armas en mano e iconos **24×24 de 16 colores** para el inventario):

| Ranura | Zona en grilla 32×48 (2×) | Sprites dedicados (`assets/items/` / `assets/weapons/`) | Motor de render |
| --- | --- | --- | --- |
| **Casco (`Helmet`)** | `Y0 = 2..12` (sobre los ojos) | `casco_hierro.png`, `corona_arcana.png` | `ArmorSprites.luau` (`Mode = "Helmet" \| "Crown"`), preserva contorno superior y deja libre el rostro. |
| **Pechera (`Chest`)** | `Y0 = 22..33` (hombreras + torso) | `pechera_cuero.png`, `pechera_hierro.png`, `pechera_sombria.png`, `pechera_draconica.png` | `ArmorSprites.luau` (`Mode = "Chest"`), recorte anatómico que cubre hombros arriba (`y <= y0+3`) y solo torso abajo (`x = 8..23`) preservando el pliegue oscuro de brazos. |
| **Pantalones (`Pants`)** | `Y0 = 33..39` | `pantalones_cuero.png`, `pantalones_acero.png` | `ArmorSprites.luau` (`Mode = "Pants"`), preserva separación central entre piernas (`x = 14..17`). |
| **Guantes (`Gloves`)** | `Y0 = 26..33` (manos/brazos) | `guantes_cazador.png`, `guanteletes_titan.png` | `ArmorSprites.luau` (`Mode = "Gloves"`), pinta cada mano por separado (`x <= 7` y `x >= 24`, espejada) sin invadir el torso. |
| **Botas (`Boots`)** | `Y0 = 38..45` | `botas_cuero.png`, `botas_hierro.png`, `botas_celestiales.png` | `ArmorSprites.luau` (`Mode = "Boots"`), preserva separación central entre pies y suela oscura. |
| **Armas (`Weapon`)** | Capa independiente `SubScale = 2` en `HAND_ANCHORS` | `espada_hierro.png`, `mandoble_solar.png`, `filo_vacio.png`, `martillo_titanico.png`, `baston_arcano.png`, `baculo_igneo.png`, `baculo_glacial.png`, `baculo_telurico.png` | `WeaponSprites.luau` + `Weapons.luau`, visible tanto en el mundo (lienzo `128×96`) como en la vista previa giratoria del Inventario TAB (`CharacterRig.renderPreview`). |

---

## 2. Arquitectura de integración 2× Sub-Pixel

### 2.1 Armaduras (5 ranuras)
Usar **dos capas complementarias**:
1. **Para el personaje en el mundo y en el Inventario (`32×48` 2× sub-pixel, `Paint`)**:
   - Cada armadura se genera en `assets/items/<nombre>.png` con fondo transparente limpio (`a = 0`).
   - `tools/gen_armor_art.py` cuantiza a **16 colores** de paleta, calcula `OutlineColor` automáticamente y genera:
     - `Paint.Textures` (`Down`, `Left`, `Right`, `Up`) en resolución 2× sub-pixel que `CharacterRig.applyArmorPaint2x` proyecta **estrictamente dentro de la máscara anatómica del cuerpo base** de las 5 razas (`Humano`, `Orco`, `Tiefling`, `Dracónido`, `Deidad`), preservando los contornos oscuros pixel-art sin añadir nunca un píxel fuera de la silueta.
     - `Icon` (`24×24`, 16 colores) para la mochila y las ranuras de equipo.
   - El orden de capas en `SpriteController` e `InventoryPage` es `Pants → Boots → Chest → Helmet → Gloves`.

### 2.2 Armas (capa separada 2× en mano + animación conectada)
- **Nunca dibujar el arma pegada al cuerpo** ni modificar los brazos de las 5 razas.
- Cada arma vive como PNG transparente vertical en `assets/weapons/<nombre>.png` (punta hacia ARRIBA, empuñadura hacia ABAJO) y se compila con `tools/gen_weapon_art.py` hacia `Shared/Assets/WeaponSprites.luau`:
  - `Rows` en resolución 2× sub-pixel (`10×24` a `15×28`) con `SubScale = 2`.
  - `Icon` (`24×24`, 16 colores) para el inventario.
  - `PivotX, PivotY`: punto exacto de la empuñadura (donde apoya en `HAND_ANCHORS * 2`).
  - `TipX, TipY`: punta de la hoja o gema del bastón (destello elemental y estela de tajo sincronizados con `Shared/AbilityAnimations.luau`).

---

## 3. Especificación técnica para los PNGs generados

Antes de pasar cualquier imagen generada a `assets/items/` y procesarla:
- **Formato**: PNG con canal alfa real (fondo transparente). Si el generador devuelve fondo sólido, usar fondo sólido plano `#FFFFFF` o `#00FF00` para recortar sin halo.
- **Estilo**: Pixel art 16-bit RPG top-down/isométrico, contorno oscuro nítido (`1 px`), **sin anti-aliasing**, **sin degradados suaves**, **sin desenfoque**, **sin texto**.
- **Layout obligatorio para Armaduras**: 4 vistas separadas en una sola fila horizontal con amplio espacio transparente entre ellas, en este orden exacto:
  `[1: Frente]   [2: Perfil Izquierdo]   [3: Perfil Derecho]   [4: Espalda]`
- **Layout obligatorio para Armas**: 1 solo objeto vertical centrado, punta hacia ARRIBA, empuñadura hacia ABAJO, sin mano sosteniéndola.

---

## 4. Prompts listos para copiar y pegar (Generadores de imágenes)

> **Consejo:** Estos prompts están redactados en inglés porque los modelos de generación de imágenes (Nano Banana / Imagen 3, Midjourney, DALL-E, PixelLab, Flux/SDXL) siguen mucho mejor las restricciones estrictas de pixel art y hojas de 4 vistas en inglés.

### Prompt negativo / reglas comunes (añadir siempre si el generador tiene campo negativo)
```text
blurry, anti-aliasing, smooth gradients, 3D render, realistic lighting, drop shadow, glow halo, mannequin, human body, hands holding weapon, text, watermark, labels, grid lines, background scenery
```

---

### A. Cascos (`Helmet`) — 4 vistas en fila

#### 1. Yelmo de Hierro (`casco-hierro.png`)
```text
2D 16-bit RPG pixel art sprite sheet of a medieval iron knight helmet ONLY (floating armor piece, no head or face inside), arranged in a single horizontal row of 4 separate orthographic views with generous empty space between each view in exact order: front view, left side profile, right side profile, back view. Crisp dark 1px outline, steel grey and light silver metallic pixel shading, visor slit, flat solid white background, pure pixel art, no anti-aliasing, no drop shadows, no text.
```

#### 2. Diadema / Capucha Arcana (`corona-arcana.png`)
```text
2D 16-bit RPG pixel art sprite sheet of a mystic purple mage hood and golden arcane circlet ONLY (floating headgear, no head or face), arranged in a single horizontal row of 4 separate orthographic views with wide spacing in exact order: front view, left profile, right profile, back view. Crisp dark 1px outline, deep royal purple cloth with bright gold rune trim, flat solid white background, pure pixel art, no anti-aliasing, no shadows, no text.
```

#### 3. Yelmo Dracónico Legendario (`casco-draconico.png`)
```text
2D 16-bit RPG pixel art sprite sheet of a legendary golden dragon-scale helm with small swept crest ONLY (no head or face), arranged in a single horizontal row of 4 separate orthographic views with wide spacing in exact order: front view, left profile, right profile, back view. Crisp dark 1px outline, rich gold, amber, and crimson accent pixels, flat solid white background, pure pixel art, no anti-aliasing, no shadows, no text.
```

---

### B. Pecheras avanzadas (`Chest`) — 4 vistas en fila

#### 4. Túnica Arcana de Mago (`pechera-mago.png`)
```text
2D 16-bit RPG pixel art sprite sheet of a fantasy mage chest robe tunic with ornate belt and glowing clasp ONLY (torso armor piece, no head, no arms, no legs), arranged in a single horizontal row of 4 separate orthographic views with wide spacing in exact order: front view, left profile, right profile, back view. Crisp dark 1px outline, deep indigo blue fabric with gold trim and leather sash, flat solid white background, pure pixel art, no anti-aliasing, no shadows.
```

#### 5. Coraza Dracónica Legendaria (`pechera-draconica.png`)
```text
2D 16-bit RPG pixel art sprite sheet of a legendary golden dragon-scale breastplate chest armor with dark leather waist belt and ruby buckle ONLY (torso piece only, no head, no arms, no legs), arranged in a single horizontal row of 4 separate orthographic views with wide spacing in exact order: front view, left profile, right profile, back view. Crisp dark 1px outline, metallic gold and bronze pixel shading with clean rivets, flat solid white background, pure pixel art, no anti-aliasing, no shadows.
```

---

### C. Pantalones / Grebas (`Pants`) — 4 vistas en fila

#### 6. Pantalones de Cuero (`pantalones-cuero.png`)
```text
2D 16-bit RPG pixel art sprite sheet of medieval reinforced leather leg trousers / greaves ONLY (waist to ankles, no torso, no feet), arranged in a single horizontal row of 4 separate orthographic views with wide spacing in exact order: front view, left side profile, right side profile, back view. Crisp dark 1px outline, warm brown stitched leather and dark belt straps, flat solid white background, pure pixel art, no anti-aliasing, no shadows.
```

#### 7. Quijotes de Acero (`pantalones-acero.png`)
```text
2D 16-bit RPG pixel art sprite sheet of medieval steel plate leg armor cuisses ONLY (waist to ankles, no torso, no boots), arranged in a single horizontal row of 4 separate orthographic views with wide spacing in exact order: front view, left side profile, right side profile, back view. Crisp dark 1px outline, polished slate steel plates with knee guards, flat solid white background, pure pixel art, no anti-aliasing, no shadows.
```

---

### D. Guantes (`Gloves`) — 4 vistas en fila

#### 8. Guantes de Cazador (`guantes-cazador.png`)
```text
2D 16-bit RPG pixel art sprite sheet of medieval brown leather fingerless hunter bracers and gloves ONLY (paired for front and back, single side view for left and right), arranged in 4 clean groups horizontally with wide spacing: front pair, left profile, right profile, back pair. Crisp dark 1px outline, tanned leather and brass buckles, flat solid white background, pure pixel art, no anti-aliasing, no shadows.
```

#### 9. Guanteletes del Titán (`guanteletes-titan.png`)
```text
2D 16-bit RPG pixel art sprite sheet of heavy steel-blue armored titan gauntlets with glowing ice-blue rune knuckles ONLY, arranged in 4 clean groups horizontally with wide spacing: front pair, left profile, right profile, back pair. Crisp dark 1px outline, heavy steel blue and bright cyan trim, flat solid white background, pure pixel art, no anti-aliasing, no shadows.
```

---

### E. Botas adicionales (`Boots`) — 4 vistas en fila

#### 10. Botas de Cuero (`botas-cuero.png`)
```text
2D 16-bit RPG pixel art sprite sheet of lightweight medieval brown leather adventurer boots ONLY, arranged in 4 clean groups horizontally with wide spacing: front pair of two boots, single boot left profile, single boot right profile, back pair of two boots. Crisp dark 1px outline, dark sole, folded cuff, brass buckle, flat solid white background, pure pixel art, no anti-aliasing, no shadows.
```

---

### F. Armas de Especialidad y Botín (`Weapon`) — Verticales, punta arriba

#### 11. Mandoble Solar — Paladín (`arma-mandoble-solar.png`)
```text
2D 16-bit RPG pixel art game icon of a radiant golden paladin greatsword, perfectly vertical orientation with blade tip pointing straight UP and pommel straight DOWN, centered on a flat solid white background. Crisp 1px dark outline, bright gold and ivory-white blade edge, ornate winged crossguard, leather-wrapped grip, compact pixel silhouette readable at 16x16 and 5x12 pixels, pure pixel art, no anti-aliasing, no glow aura, no hand.
```

#### 12. Filo del Vacío — Espadachín (`arma-filo-vacio.png`)
```text
2D 16-bit RPG pixel art game icon of a sleek dimensional rift katana blade, perfectly vertical orientation with sharp tip pointing straight UP and hilt straight DOWN, centered on a flat solid white background. Crisp 1px dark outline, luminous cyan-white razor edge with deep violet-blue spine and minimalist guard, readable at 16x16 pixels, pure pixel art, no anti-aliasing, no hand.
```

#### 13. Martillo Titánico — Tanque (`arma-martillo-titanico.png`)
```text
2D 16-bit RPG pixel art game icon of a massive steel-blue warhammer / titan maul, perfectly vertical orientation with heavy hammer head at TOP and long dark handle pointing straight DOWN, centered on a flat solid white background. Crisp 1px dark outline, cold steel plates with glowing sky-blue core rune, chunky readable silhouette at 16x16 pixels, pure pixel art, no anti-aliasing, no hand.
```

#### 14. Báculo Ígneo — Mago de Fuego (`arma-baculo-igneo.png`)
```text
2D 16-bit RPG pixel art game icon of a fire mage staff topped with a blazing amber-orange ember crystal caged in dark bronze prongs, perfectly vertical orientation with crystal head at TOP and wooden shaft pointing straight DOWN, centered on a flat solid white background. Crisp 1px dark outline, vivid orange-yellow flame gem, readable at 16x16 pixels, pure pixel art, no anti-aliasing, no hand.
```

#### 15. Báculo Glacial — Mago de Hielo (`arma-baculo-glacial.png`)
```text
2D 16-bit RPG pixel art game icon of a frost mage staff topped with a sharp crystalline ice diamond prism, perfectly vertical orientation with ice head at TOP and frosted silver-blue shaft pointing straight DOWN, centered on a flat solid white background. Crisp 1px dark outline, crisp cyan and pure white crystal highlights, readable at 16x16 pixels, pure pixel art, no anti-aliasing, no hand.
```

#### 16. Báculo Telúrico — Mago de Tierra (`arma-baculo-telurico.png`)
```text
2D 16-bit RPG pixel art game icon of an earth mage geomancer staff topped with a rough golden-amber stone monolith crystal bound in oak and bronze rings, perfectly vertical orientation with stone head at TOP and shaft straight DOWN, centered on a flat solid white background. Crisp 1px dark outline, warm earthy ochre, sandstone, and amber gold pixels, readable at 16x16 pixels, pure pixel art, no anti-aliasing, no hand.
```

---

## 5. Flujo de integración cuando se generen los PNGs nuevos

1. Quitar el fondo sólido para dejar alfa transparente limpio (`a = 0` fuera del objeto).
2. Guardar el archivo en `assets/items/<nombre>.png`.
3. Añadir la entrada correspondiente en `SPRITES` de `tools/gen_armor_art.py` usando la zona de filas de la tabla de la sección 2.1 (`Helmet: 1..6`, `Chest: 11..16`, `Gloves: 14..16`, `Pants: 16..19`, `Boots: 19..22`) y ejecutar `python tools/gen_armor_art.py` para regenerar `Shared/Assets/ArmorSprites.luau`.
4. En `Shared/Items.luau`, reemplazar `BandPaint = ...` por `Sprite = "<NuevoSpriteId>"` (manteniendo el mismo `Id` del objeto para no romper perfiles guardados en DataStore).
5. Verificar en Studio con **las 5 razas** (Humano, Orco, Tiefling, Dracónido, Deidad) y **las 4 direcciones** que no haya píxeles fuera de la silueta.
