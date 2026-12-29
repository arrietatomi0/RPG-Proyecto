# Arquitectura Modular y Guía de Modificación

Esta guía está pensada para cualquier desarrollador o agente que trabaje sobre el proyecto. Explica la arquitectura general, las dependencias entre módulos y las recetas exactas para añadir o modificar contenido complejo **sin introducir bugs, dependencias circulares ni romper las reglas del proyecto**.

---

## 1. Arquitectura general y grafo de dependencias

Toda la lógica autoritativa vive en `ServerScriptService/Server/`. Los datos editables y contratos viven en `ReplicatedStorage/Shared/`. El cliente (`StarterPlayerScripts/Client/`) solo renderiza, captura entrada y pide acciones.

```mermaid
flowchart TD
    PS[ProfileService - DataStore] --> ES[EconomyService]
    PS --> CS[ClassService]
    PS --> RS[RaceService]
    PS --> PR[ProgressionService]
    PS --> IS[ItemService]
    PS --> QS[QuestService]
    PS --> RL[RoguelikeService]
    ES --> RS
    ES --> IS
    ES --> QS
    RS --> PR
    RS --> QS
    CS --> PR
    PR --> SS[StatsService]
    RL --> SS
    PS --> SS
    EN[EnemyService - IA y Estados] --> WS[WorldService]
    RL --> WS
    SS --> WS
    QS --> WS
    SS --> CMB[CombatService]
    EN --> CMB
    WS --> CMB
    IS --> CMB
    ES --> CMB
    QS --> CMB
    RL --> CMB
```

> [!IMPORTANT]
> **Regla anti-ciclos:** Nunca hagas `require` de un servicio de nivel superior desde uno de nivel inferior (por ejemplo, `RaceService` o `ItemService` nunca deben requerir `StatsService` ni `CombatService`). Para reaccionar a cambios hacia arriba, registra callbacks en `ServerScriptService/main.server.luau` (`onChanged`, `onRaceChanged`, `onBoonsChanged`, `setPlayerHitHandler`).

---

## 2. Recetas para modificar o extender cada sistema

### 2.1 Agregar un hechizo o una rama completa (especialidad / elemento)
1. **Datos de hechizos**: Crea `src/ReplicatedStorage/Shared/<Rama>Spells.luau` siguiendo el formato de `TierraSpells.luau` (`ClassId`, `ElementId`, `Basic`, `Spells = { Q, E, R }`).
2. **Registrar en el catálogo**: Agrega la rama en `SpellCatalog.Branches[ClassId][SubtypeId]` dentro de `src/ReplicatedStorage/Shared/SpellCatalog.luau`:
   - `Module`: referencia al nuevo módulo de hechizos.
   - `DefaultWeapon`: clave de `Shared/Weapons.luau`.
   - `BasicAnim` y `SpellAnims = { Q, E, R }`: perfiles en `Shared/AbilityAnimations.luau`.
   - `BasicStatus` / `SpellStatus` / `SpellHeal` / `SpellShield`: sinergias automáticas en `CombatService`.
3. **Árbol de habilidades**: Agrega la rama y sus nodos (Auto, Q nv.5, E nv.10, R nv.20) en `src/ReplicatedStorage/Shared/SkillTrees.luau`.
4. **Animación del personaje**: Si la habilidad requiere una coreografía nueva en el sprite+arma, añade un perfil en `src/ReplicatedStorage/Shared/AbilityAnimations.luau` (`Kind`: `Swing`, `Overhead`, `Spin`, `Thrust`, `Roar`, `StaffCast`, `StaffChannel`, `StaffSlam`).
5. **Efecto visual**: Si `spell.Kind` es un tipo nuevo, agrega su bloque visual en `Client/CombatController.luau` (`trySpell`) y su lógica de impacto en `Server/CombatService.luau` (`castBranchSpell`).

### 2.2 Agregar una nueva Armadura o Arma
1. **Si es Arma**:
   - Define el sprite compacto vertical (`5..7 × 11..13`) en `src/ReplicatedStorage/Shared/Weapons.luau` indicando `PivotX`, `PivotY`, `TipX`, `TipY`, `GlowColor`, `Rows` y `Palette`.
   - Agrega el objeto equipable en `src/ReplicatedStorage/Shared/Items.luau` con `Slot = "Weapon"`, `WeaponId = "<TuArma>"`, `Rarity` y `Stats`.
2. **Si es Armadura**:
   - **Nunca edites a mano** `src/ReplicatedStorage/Shared/Assets/ArmorSprites.luau`.
   - Opción A (reutilizar sprite existente con otro tier): usa `Sprite = "PecheraHierro"` + `TintColor = Color3.fromRGB(...)` en `Shared/Items.luau`.
   - Opción B (sprite nuevo desde PNG): sigue `docs/SPRITES_ARMADURAS_Y_ARMAS.md` y ejecuta `tools/gen_armor_art.py`.
   - Opción C (ranura sin PNG aún): usa `BandPaint = { Y0, Y1, Base, Accent }` — pinta exclusivamente píxeles existentes de la silueta 16×24 en las 5 razas.
3. **Drop Table**: Añade el `itemId` a uno o más pools en `Items.DropPools` (`Skeleton`, `SkeletonArcher`, `Orc`, `OrcShaman`, `BoneLord`, `OrcWarlord`).

### 2.3 Agregar un nuevo Enemigo, Afijo Élite o Jefe de Piso
1. Agrega el arquetipo en `Enemies.Archetypes` dentro de `src/ReplicatedStorage/Shared/Enemies.luau`:
   - Define `SpriteKind` (`"Skeleton"` u `"Orc"` hasta que existan más hojas en `MobSprites.luau`), `Tint`, `Scale`, `Health`, `MoveSpeed`, `AggroRange`, `AttackRange`, `AttackDamage`, `WindupTime`, `AttackStyle` (`MeleeCircle`, `RangedBolt`, `GroundZone` o `BossPatterns`), `XpReward`, `GoldMin`, `GoldMax`.
   - Si es Jefe: pon `IsBoss = true`, `BossTitle`, `Patterns`, y `SpinReward`.
2. Añade el enemigo en el encuentro de la sala deseada dentro de `WorldService.init()` (`spawnRoomEncounter`).
3. Añade su tabla de botín en `Items.DropPools[kind]`.

### 2.4 Agregar una nueva Raza o modificar pasivas raciales
1. Edita `src/ReplicatedStorage/Shared/Races.luau`:
   - Verifica que `Races.validate()` siga pasando (las rarezas deben sumar 100%, y cada rareza internamente 100%).
   - Los bonos planos (`MaxHealth`, `Defense`, `DamagePct`, `CritChance`, `CooldownReduction`, `MoveSpeedPct`, `XpBonus`, `GoldBonus`, `RegenPerSec`) en `race.Stats` los aplica automáticamente `StatsService.recompute()`.
   - Si agregas una pasiva condicional nueva (`race.Passive`), prográmala en `StatsService.luau` (para stats/escudos/salvación) o en `CombatService.luau` (para procs al golpear).

### 2.5 Agregar una Mejora Roguelike (Boon)
- Solo edita `src/ReplicatedStorage/Shared/Boons.luau` agregando una entrada en `Boons.List` con `Id`, `Name`, `Rarity`, `Icon`, `Description`, `Stats`, y opcionalmente `Proc.OnHitStatus`, `InstantHeal` o `InstantShield`.
- `RoguelikeService`, `StatsService` y `BoonSelectGui` lo recogen automáticamente sin cambiar nada más.

### 2.6 Agregar una Misión o Logro
- Agrega una entrada en `Quests.List` dentro de `src/ReplicatedStorage/Shared/Quests.luau` usando uno de los `Kind` existentes (`kill_any`, `kill_skeleton`, `kill_orc`, `kill_elite`, `kill_boss`, `clear_room`, `upgrade_item`, `learn_skill`, `discover_races`) o disparando `QuestService.record(player, "<nuevo_kind>", 1)` desde el servicio servidor correspondiente.

### 2.7 Modificar el esquema de persistencia (DataStore)
- Todo el perfil persistente vive en `src/ServerScriptService/Server/ProfileService.luau`.
- Al agregar un campo nuevo:
  1. Añade su valor por defecto en `createDefaultProfile()`.
  2. Añade su validación/sanitización en `sanitizeProfile()`.
  3. Si cambia el formato de un campo viejo, incrementa `SCHEMA_VERSION` y escribe la conversión en `sanitizeProfile()` antes de leerlo.
  4. Llama a `ProfileService.markDirty(player)` cada vez que un servicio modifique el perfil.

---

## 3. Lista de verificación de calidad (obligatoria antes de terminar cualquier cambio)

- [ ] Toda validación de daño, oro, forja, giros, boons, equipo y misiones ocurre en el servidor.
- [ ] Ningún archivo generado en `src/ReplicatedStorage/Shared/Assets/*.luau` fue editado a mano.
- [ ] Toda armadura respeta la grilla 16×24 en las 4 direcciones y las 5 razas sin agregar píxeles fuera de la silueta.
- [ ] Todos los textos visibles para el jugador están en español; los identificadores de código en inglés.
- [ ] `python tools/build_place.py` genera el `.rbxlx` sin errores ni advertencias de scripts ignorados.
- [ ] No se dejaron TODOs, maquetas ni handlers vacíos.
