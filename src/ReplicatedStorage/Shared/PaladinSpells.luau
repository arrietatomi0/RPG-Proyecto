-- Habilidades del Guerrero Paladin (rama Paladin del árbol de Guerrero).
-- El servidor valida daño/cooldowns/nodos aprendidos; el cliente usa los mismos
-- datos para cooldowns, nombres del HUD y animaciones.
local PaladinSpells = {}

PaladinSpells.ClassId = "Guerrero"
PaladinSpells.ElementId = "Paladin"

-- Ataque principal (clic izquierdo): Tajo con espada (arco cuerpo a cuerpo).
PaladinSpells.Basic = {
	Kind = "Melee",
	Name = "Tajo",
	Damage = 12,
	Cooldown = 0.45,
	Range = 6,
	ArcDegrees = 120,
	HitDelay = 0.19, -- El golpe coincide con el filo de la media luna (cuadro 5).
}

PaladinSpells.Spells = {
	Q = {
		Key = "Q",
		Action = "ability",
		NodeId = "guerrero_paladin_q",
		Name = "Tajo Circular",
		Kind = "Circle",
		Damage = 24,
		Cooldown = 6,
		Radius = 7.5,
		Delay = 0.35, -- El golpe coincide con el contacto de la animación.
	},
	E = {
		Key = "E",
		Action = "e",
		NodeId = "guerrero_paladin_e",
		Name = "Embestida",
		Kind = "Charge",
		Damage = 20,
		Cooldown = 8,
		Distance = 10, -- Studs que recorre la carga hacia el cursor.
		Duration = 0.30, -- Segundos que dura el desplazamiento del personaje.
		HitDelay = 0.28, -- Golpe a todos los enemigos del recorrido.
		Width = 2.4, -- Radio del pasillo de daño alrededor de la trayectoria.
	},
	R = {
		Key = "R",
		Action = "r",
		NodeId = "guerrero_paladin_r",
		Name = "Espada Gigante",
		Kind = "GiantSword",
		Damage = 60,
		Cooldown = 25,
		Range = 4.5, -- Caída casi cuerpo a cuerpo, al frente según el cursor.
		Radius = 11, -- Gran explosión en área.
		Delay = 1.4, -- Momento de impacto de la animación (espada clavándose).
	},
}

return PaladinSpells
