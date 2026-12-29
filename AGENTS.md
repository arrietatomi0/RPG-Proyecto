# Instrucciones para el agente OpenCode — rpg-gacha

Estas instrucciones son obligatorias para el agente OpenCode que trabaje en esta carpeta
(OpenCode lee este archivo automáticamente al iniciar cada sesión).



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

## Armaduras y sprites de objetos (regla obligatoria)

Estas reglas se aplican **SIEMPRE** que agreguemos una armadura u objeto equipable con capa visual (no hace falta que el usuario lo vuelva a aclarar):

- **Se adapta a TODOS los sprites jugables** (Humano, Orco, Tiefling, Dracónido y Deidad) en las **4 direcciones** (Down, Left, Right, Up) y **4 fotogramas de caminata**, respetando **estrictamente la densidad de píxel nativa `16×24` (0 mixels)**.
- **Sistema Paperdoll nativo (Opción A aprobada)**:
  - Pechera, pantalones, botas y guantes se integran mediante capas pixel-art limpias (4–6 colores + contorno oscuro tintado de 1 px) alineadas al cuerpo y al movimiento de brazos/piernas sin agregar masas desproporcionadas.
  - **Excepción de cascos cerrados (`Helmet`)**: un yelmo completo puede **ocultar los píxeles de cabello sobrantes** y dibujar una silueta redondeada limpia de yelmo; las coronas/diademas se dibujan sobre el cabello sin taparlo.
  - Las armas se dibujan en la misma resolución nativa que el personaje, detrás del cuerpo al mirar hacia `Up` y con los píxeles de la mano/guante por encima de la empuñadura.

## Documentación de arquitectura y assets

- Guía de arquitectura modular y cómo extender cada sistema: `docs/ARQUITECTURA_Y_MODIFICACION.md`.
- Evaluación de sprites de armaduras/armas y prompts para generadores de imágenes: `docs/SPRITES_ARMADURAS_Y_ARMAS.md`.
- Nunca crear dependencias circulares entre servicios de `ServerScriptService/Server/` (usar callbacks registrados en `main.server.luau`).
- Al agregar hechizos o ramas nuevas, registrarlos en `Shared/SpellCatalog.luau` y conectar su pose en `Shared/AbilityAnimations.luau`.

## Contexto rápido

- Lugar compartido: **Proyecto de RPG** (Team Create) — placeId `119776753310162`.
- `tools/studio_mcp.py`: cliente MCP propio (sin Rojo). Comandos útiles:
  - `python tools/studio_mcp.py status` — diferencias entre `src/` y Studio.
  - `python tools/studio_mcp.py pull` — trae a `src/` lo que haya en Studio.
  - `python tools/studio_mcp.py sync --save`
- Guía completa y extendida: `GUIA_OPENCODE_COLABORADOR.md`.
- Descripción del juego y estructura: `README.md`.
