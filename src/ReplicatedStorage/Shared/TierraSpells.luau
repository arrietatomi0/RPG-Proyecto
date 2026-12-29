-- Habilidades del Mago de Tierra (rama Tierra del árbol de Mago).
-- Enfoque: control de masas, ruptura de armadura y protección con escudo de roca.
-- El servidor valida daño, cooldowns, estados y nodos; el cliente reproduce
-- los efectos visuales y animaciones de bastón telúrico.
local TierraSpells = {}

TierraSpells.ClassId = "Mago"
TierraSpells.ElementId = "Tierra"

-- Ataque principal (clic izquierdo): Roca Proyectil.
TierraSpells.Basic = {
	Kind = "Projectile",
	Name = "Roca Proyectil",
	Damage = 13,
	Cooldown = 0.58,
	Range = 26,
	ProjectileSpeed = 54,
	HitRadius = 2.8,
	StatusEffect = { Id = "ArmorBreak", Chance = 0.35, Duration = 4.0 },
	AnimProfile = "EarthCast",
}

TierraSpells.Spells = {
	Q = {
		Key = "Q",
		Action = "ability",
		NodeId = "mago_tierra_q",
		Name = "Lanza de Piedra",
		Kind = "EarthLance",
		Damage = 26,
		Cooldown = 6,
		Range = 18,
		StartOffset = 1.5,
		HitRadius = 2.8,
		TravelStart = 0.12,
		TravelDuration = 0.45,
		StatusEffect = { Id = "Stun", Chance = 1.0, Duration = 0.85 },
		AnimProfile = "EarthLanceCast",
	},
	E = {
		Key = "E",
		Action = "e",
		NodeId = "mago_tierra_e",
		Name = "Sismo",
		Kind = "EarthQuake",
		Cooldown = 10,
		Range = 24,
		Radius = 7.5,
		Hits = {
			{ Time = 0.18, Damage = 14, Radius = 6.5 },
			{ Time = 0.65, Damage = 16, Radius = 7.5 },
			{ Time = 1.15, Damage = 22, Radius = 8.2 },
		},
		StatusEffect = { Id = "ArmorBreak", Chance = 1.0, Duration = 5.0 },
		AnimProfile = "EarthQuakeSlam",
	},
	R = {
		Key = "R",
		Action = "r",
		NodeId = "mago_tierra_r",
		Name = "Titán de Roca",
		Kind = "EarthTitan",
		Damage = 72,
		Cooldown = 24,
		Range = 22,
		Radius = 10.0,
		Delay = 0.72,
		SelfShield = 55,
		SelfShieldDuration = 7.0,
		StatusEffect = { Id = "Stun", Chance = 1.0, Duration = 1.4 },
		AnimProfile = "EarthTitanChannel",
	},
}

return TierraSpells
