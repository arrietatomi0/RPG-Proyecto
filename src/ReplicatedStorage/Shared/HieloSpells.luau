-- Habilidades del Mago de Hielo (rama Hielo del árbol de Mago).
-- El servidor valida daño/cooldowns/nodos aprendidos; el cliente usa los mismos
-- datos para cooldowns, nombres del HUD y animaciones.
local HieloSpells = {}

HieloSpells.ClassId = "Mago"
HieloSpells.ElementId = "Hielo"

-- Ataque principal (clic izquierdo): Dardo de Escarcha (proyectil).
HieloSpells.Basic = {
	Kind = "Projectile",
	Name = "Dardo de Escarcha",
	Damage = 12,
	Cooldown = 0.55,
	Range = 28,
	ProjectileSpeed = 60,
	HitRadius = 2.8,
}

HieloSpells.Spells = {
	Q = {
		Key = "Q",
		Action = "ability",
		NodeId = "mago_hielo_q",
		Name = "Lanzas de Escarcha",
		Kind = "LanceRain",
		Cooldown = 10,
		Range = 30,
		Radius = 9.5,
		-- Momentos de impacto de la lluvia de lanzas en la animación (segundos).
		Hits = {
			{ Time = 0.21, Damage = 7 },
			{ Time = 0.36, Damage = 7 },
			{ Time = 0.50, Damage = 8 },
			{ Time = 0.63, Damage = 8 },
			{ Time = 0.76, Damage = 8 },
			{ Time = 0.89, Damage = 10 },
			{ Time = 1.04, Damage = 20 },
		},
	},
	E = {
		Key = "E",
		Action = "e",
		NodeId = "mago_hielo_e",
		Name = "Rueda de Escarcha",
		Kind = "FrostWheel",
		Damage = 24,
		Cooldown = 8,
		Range = 17, -- Un poco más de rango que el Tornado de Filos (14).
		StartOffset = 2.0, -- Punto A: aparece delante del jugador.
		HitRadius = 3.0,
		TravelStart = 0.35, -- Cuadro 7: arranca el desplazamiento.
		TravelDuration = 0.95, -- Cuadros 7..26: viaja de A hacia el cursor.
	},
	R = {
		Key = "R",
		Action = "r",
		NodeId = "mago_hielo_r",
		Name = "Estallido de Escarcha",
		Kind = "IceShatter",
		Damage = 70,
		Cooldown = 25,
		Range = 30,
		Radius = 8.5,
		Delay = 0.69, -- Estallido de la animación (cuadro 14).
	},
}

return HieloSpells
