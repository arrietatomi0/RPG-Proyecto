-- Habilidades del Guerrero Espadachin (rama Espadachin del árbol de Guerrero).
-- El servidor valida daño/cooldowns/nodos aprendidos; el cliente usa los mismos
-- datos para cooldowns, nombres del HUD y animaciones.
local EspadachinSpells = {}

EspadachinSpells.ClassId = "Guerrero"
EspadachinSpells.ElementId = "Espadachin"

-- Ataque principal (clic izquierdo): Tajo Rift, corte diagonal con esquirlas
-- (8 hojas direccionales elegidas según el cursor).
EspadachinSpells.Basic = {
	Kind = "Melee",
	Name = "Tajo Rift",
	Damage = 12,
	Cooldown = 0.45,
	Range = 6,
	ArcDegrees = 120,
	HitDelay = 0.10, -- El corte y su destello aparecen en el cuadro 2 (0,10 s).
}

EspadachinSpells.Spells = {
	Q = {
		Key = "Q",
		Action = "ability",
		NodeId = "guerrero_espadachin_q",
		Name = "Tornado de Filos",
		Kind = "Tornado",
		Damage = 24,
		Cooldown = 7,
		Range = 14, -- Rango medio desde el jugador hasta el punto del cursor.
		StartOffset = 2.0, -- Punto A: el tornado nace delante del jugador.
		HitRadius = 2.8, -- Ancho con el que el tornado golpea a su paso.
		TravelStart = 0.25, -- Cuadro 5: arranca el desplazamiento.
		TravelDuration = 1.2, -- Cuadros 5..29: viaja de A hacia el cursor.
	},
	E = {
		Key = "E",
		Action = "e",
		NodeId = "guerrero_espadachin_e",
		Name = "Tajos Dimensionales",
		Kind = "Rend",
		Cooldown = 9,
		Range = 6.5, -- Casi el mismo alcance que el autoataque (6).
		Radius = 5.5,
		-- Momentos de impacto de la animación: primer tajo, X final y estallido.
		Hits = {
			{ Time = 0.15, Damage = 10 },
			{ Time = 0.50, Damage = 12 },
			{ Time = 0.95, Damage = 22 },
		},
	},
	R = {
		Key = "R",
		Action = "r",
		NodeId = "guerrero_espadachin_r",
		Name = "Último Suspiro",
		Kind = "LastBreath",
		Cooldown = 28,
		Range = 10, -- Punto del cursor donde se desata la definitiva.
		Radius = 8,
		-- Momentos de impacto: ráfaga de cortes y tajo vertical final (2.10 s).
		Hits = {
			{ Time = 0.20, Damage = 6, Radius = 6.5 },
			{ Time = 0.65, Damage = 6, Radius = 6.5 },
			{ Time = 1.05, Damage = 6, Radius = 6.5 },
			{ Time = 1.45, Damage = 6, Radius = 6.5 },
			{ Time = 1.80, Damage = 8, Radius = 6.5 },
			{ Time = 2.10, Damage = 32, Radius = 8 },
		},
	},
}

return EspadachinSpells
