-- Definiciones de estados alterados (debuffs en enemigos y buffs/escudos en jugadores).
-- El servidor aplica y procesa los ticks reales; el cliente usa estos datos para
-- colores, etiquetas y retroalimentación visual.
local StatusEffects = {}

StatusEffects.List = {
	Burn = {
		Id = "Burn",
		Name = "Quemadura",
		Kind = "Debuff",
		Color = Color3.fromRGB(255, 130, 55),
		DefaultDuration = 3.2,
		TickInterval = 0.8,
		DamagePerTick = 5,
		MaxStacks = 3,
	},
	Chill = {
		Id = "Chill",
		Name = "Escarcha",
		Kind = "Debuff",
		Color = Color3.fromRGB(120, 215, 255),
		DefaultDuration = 3.0,
		MoveSpeedMult = 0.62,
		AttackSpeedMult = 0.72,
		FreezeAtStacks = 3,
		MaxStacks = 3,
	},
	Freeze = {
		Id = "Freeze",
		Name = "Congelado",
		Kind = "Debuff",
		Color = Color3.fromRGB(170, 240, 255),
		DefaultDuration = 1.6,
		Immobilize = true,
		CancelAttack = true,
		DamageTakenBonus = 0.15,
	},
	Stun = {
		Id = "Stun",
		Name = "Aturdido",
		Kind = "Debuff",
		Color = Color3.fromRGB(255, 215, 85),
		DefaultDuration = 1.1,
		Immobilize = true,
		CancelAttack = true,
	},
	Bleed = {
		Id = "Bleed",
		Name = "Sangrado",
		Kind = "Debuff",
		Color = Color3.fromRGB(235, 72, 96),
		DefaultDuration = 3.6,
		TickInterval = 0.9,
		DamagePerTick = 4,
		MaxStacks = 5,
	},
	ArmorBreak = {
		Id = "ArmorBreak",
		Name = "Armadura Rota",
		Kind = "Debuff",
		Color = Color3.fromRGB(215, 165, 95),
		DefaultDuration = 4.5,
		DamageTakenBonus = 0.22,
		MaxStacks = 1,
	},
	Shield = {
		Id = "Shield",
		Name = "Escudo",
		Kind = "Buff",
		Color = Color3.fromRGB(110, 210, 255),
		DefaultDuration = 6.0,
	},
	Fury = {
		Id = "Fury",
		Name = "Furia",
		Kind = "Buff",
		Color = Color3.fromRGB(255, 95, 75),
		DefaultDuration = 4.0,
	},
}

function StatusEffects.get(id: string?): any
	if type(id) ~= "string" then
		return nil
	end
	return StatusEffects.List[id]
end

return StatusEffects
