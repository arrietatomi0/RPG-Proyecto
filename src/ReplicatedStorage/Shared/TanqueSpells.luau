-- Habilidades del Guerrero Tanque (rama Tanque del árbol de Guerrero).
-- Todas nacen en el jugador y lo siguen mientras se reproducen; en las
-- direccionales la dirección la marca el cursor, no hacia dónde mira el personaje.
-- El servidor valida daño/cooldowns/nodos aprendidos; el cliente usa los mismos
-- datos para cooldowns, nombres del HUD y animaciones.
local TanqueSpells = {}

TanqueSpells.ClassId = "Guerrero"
TanqueSpells.ElementId = "Tanque"

-- Ataque principal (clic izquierdo): Golpe Aplastante (arco cuerpo a cuerpo de 150°).
TanqueSpells.Basic = {
	Kind = "Melee",
	Name = "Golpe Aplastante",
	Damage = 12,
	Cooldown = 0.45,
	Range = 6,
	ArcDegrees = 150,
	HitDelay = 0.23, -- El golpe cae en el cuadro 5 (0.23 s).
}

TanqueSpells.Spells = {
	Q = {
		Key = "Q",
		Action = "ability",
		NodeId = "guerrero_tanque_q",
		Name = "Grito de Guerra",
		Kind = "WarCry",
		Damage = 22,
		Cooldown = 8,
		Radius = 9.75, -- Onda de 360° centrada en el jugador (radio 7,5 + 30%).
		Delay = 0.24, -- Estalla en el cuadro 5 (0.22-0.25 s).
	},
	E = {
		Key = "E",
		Action = "e",
		NodeId = "guerrero_tanque_e",
		Name = "Pisotón Titánico",
		Kind = "TitanStomp",
		Damage = 34,
		Cooldown = 10,
		Range = 11.7, -- Abanico de 180° hacia el cursor (9,75 + 20%).
		ArcDegrees = 180,
		Delay = 0.34, -- Impacto en el cuadro 7 (~0.32-0.36 s).
	},
	R = {
		Key = "R",
		Action = "r",
		NodeId = "guerrero_tanque_r",
		Name = "Escudos Titánicos",
		Kind = "TitanShield",
		Damage = 65,
		Cooldown = 25,
		Radius = 17.01, -- Los tres escudos caen alrededor del jugador (12.15 + 40%).
		Delay = 1.37, -- Los escudos tocan el suelo en el cuadro 28.
	},
}

return TanqueSpells
