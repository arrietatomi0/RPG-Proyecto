Actuá como desarrollador experto en Roblox y Luau. Quiero crear un RPG roguelike
inspirado en la jugabilidad de Hades, con un sistema gacha muy presente.
Todo el contenido (nombres, razas, personajes, mapas) debe ser original.

BUCLE DE JUEGO
1. El jugador empieza en un lobby: tira razas, mejora su personaje y entra a la mazmorra.
2. La mazmorra tiene varios pisos, y cada piso varias salas con enemigos.
3. Al limpiar una sala, elige 1 de 3 mejoras temporales y avanza.
4. La última sala de cada piso tiene un jefe con ataques que se puedan esquivar.
5. Al morir vuelve al lobby: pierde las mejoras temporales, pero conserva nivel,
   raza y monedas.

COMBATE
Acción en tiempo real: ataque básico, dash y habilidades con enfriamiento.
Cámara en vista isométrica.

PROGRESIÓN
Los monstruos dan experiencia y monedas. Se puede repetir pisos para farmear.
Cada piso es más difícil y da mejores recompensas.

GACHA DE RAZAS
Con giros se obtiene una raza, cada una con bonus y una habilidad propia.
Probabilidad por rareza (ajustable):
- Común: 55%
- Rara: 28%
- Épica: 12%
- Legendaria: 4,5%
- Mítica: 0,5%
Cada raza tiene además su propia probabilidad dentro de su rareza.
Incluir garantía: Legendaria o mejor asegurada cada 100 giros.
Pedir confirmación antes de reemplazar una raza Legendaria o Mítica.

REQUISITOS TÉCNICOS
- Los giros, el daño, las recompensas y el guardado se calculan en el servidor.
- Guardar el progreso con DataStoreService.
- Razas, probabilidades, enemigos y pisos en ModuleScripts fáciles de editar.
- Mostrar las probabilidades en pantalla antes de girar.
- Si los giros se compran con Robux (directa o indirectamente), cumplir las
  normas de Roblox sobre objetos aleatorios pagos, usando PolicyService.
- Proyecto organizado en carpetas claras (`src/` para scripts, `tools/build_place.py` para generar el lugar).

FORMA DE TRABAJO
No hagas todo de una vez. Primero proponé la estructura de carpetas y el plan.
Después avanzá por fases: (1) movimiento y combate, (2) una sala con enemigos,
(3) pisos y jefe, (4) niveles y guardado, (5) gacha, (6) interfaz y pulido.
Al terminar cada fase, explicame cómo probarla y esperá mi confirmación.