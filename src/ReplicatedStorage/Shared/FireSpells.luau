-- Habilidades del Mago de Fuego (por ahora es el único elemento implementado).
-- El servidor valida daño/cooldowns/nodos aprendidos; el cliente usa los mismos
-- datos para cooldowns, nombres del HUD y animaciones.
local FireSpells = {}

FireSpells.ClassId = "Mago"
FireSpells.ElementId = "Fuego"

-- Ataque principal (clic izquierdo): Bola de Fuego.
FireSpells.Basic = {
	Kind = "Projectile",
	Name = "Bola de Fuego",
	Damage = 14,
	Cooldown = 0.55,
	Range = 28,
	ProjectileSpeed = 58,
	HitRadius = 2.8,
}

FireSpells.Spells = {
	Q = {
		Key = "Q",
		Action = "ability",
		NodeId = "mago_fuego_q",
		Name = "Explosión Ígnea",
		Kind = "Explosion",
		Damage = 28,
		Cooldown = 5,
		Range = 30,
		Radius = 6.5,
		Delay = 0,
	},
	E = {
		Key = "E",
		Action = "e",
		NodeId = "mago_fuego_e",
		Name = "Vórtice de Fuego",
		Kind = "Vortex",
		Damage = 6, -- daño por tick
		TickInterval = 0.6,
		Duration = 4.8,
		Cooldown = 10,
		Range = 30,
		Radius = 7,
	},
	R = {
		Key = "R",
		Action = "r",
		NodeId = "mago_fuego_r",
		Name = "Cataclismo Estelar",
		Kind = "Cataclysm",
		Cooldown = 25,
		Range = 30,
		Radius = 10, -- zona de daño (se marca en el suelo al lanzar la R)
		-- El daño sigue los momentos de impacto de la animación (3.6 s y 5.4 s).
		Hits = {
			{ Time = 3.6, Damage = 45 },
			{ Time = 5.4, Damage = 35 },
		},
	},
}

return FireSpells
