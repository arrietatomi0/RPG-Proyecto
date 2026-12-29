-- Registro unificado de todas las ramas (especialidades y elementos) y sus hechizos.
-- Centraliza el mapeo (ClassId + SubtypeId) -> módulo de hechizos, arma visual
-- temática, perfil de animación, estados alterados por hechizo e íconos del HUD.
-- Así agregar una rama nueva solo requiere registrar su módulo acá.
local Classes = require(script.Parent.Classes)
local FireSpells = require(script.Parent.FireSpells)
local HieloSpells = require(script.Parent.HieloSpells)
local TierraSpells = require(script.Parent.TierraSpells)
local PaladinSpells = require(script.Parent.PaladinSpells)
local EspadachinSpells = require(script.Parent.EspadachinSpells)
local TanqueSpells = require(script.Parent.TanqueSpells)

local SpellCatalog = {}

-- Metadatos extra por rama (arma inicial, color temático, perfil de animación y
-- efectos de estado que enriquecen las sinergias de cada especialidad).
SpellCatalog.Branches = {
	Mago = {
		Fuego = {
			Module = FireSpells,
			IconSet = "Fuego",
			DefaultWeapon = "FireStaff",
			Color = Color3.fromRGB(255, 110, 65),
			BasicAnim = "FireCast",
			SpellAnims = { Q = "FireExplosionCast", E = "FireVortexChannel", R = "FireCataclysmCast" },
			BasicStatus = { Id = "Burn", Chance = 0.40, Duration = 3.2 },
			SpellStatus = {
				Q = { Id = "Burn", Chance = 1.0, Duration = 4.0 },
				E = { Id = "Burn", Chance = 0.55, Duration = 3.2 },
				R = { Id = "Burn", Chance = 1.0, Duration = 4.8 },
			},
			Description = "Bola de fuego a distancia que quema. Rama de Fuego con gran daño en área.",
		},
		Hielo = {
			Module = HieloSpells,
			IconSet = "Hielo",
			DefaultWeapon = "FrostStaff",
			Color = Color3.fromRGB(120, 210, 255),
			BasicAnim = "IceCast",
			SpellAnims = { Q = "IceLanceChannel", E = "IceWheelCast", R = "IceShatterSlam" },
			BasicStatus = { Id = "Chill", Chance = 0.55, Duration = 3.0 },
			SpellStatus = {
				Q = { Id = "Chill", Chance = 0.50, Duration = 3.0 },
				E = { Id = "Chill", Chance = 1.0, Duration = 3.5 },
				R = { Id = "Freeze", Chance = 1.0, Duration = 2.0 },
			},
			Description = "Dardo de escarcha a distancia que ralentiza y congela. Rama de Hielo.",
		},
		Tierra = {
			Module = TierraSpells,
			IconSet = nil,
			DefaultWeapon = "EarthStaff",
			Color = Color3.fromRGB(210, 155, 88),
			BasicAnim = "EarthCast",
			SpellAnims = { Q = "EarthLanceCast", E = "EarthQuakeSlam", R = "EarthTitanChannel" },
			BasicStatus = { Id = "ArmorBreak", Chance = 0.35, Duration = 4.0 },
			SpellStatus = {
				Q = { Id = "Stun", Chance = 1.0, Duration = 0.85 },
				E = { Id = "ArmorBreak", Chance = 1.0, Duration = 5.0 },
				R = { Id = "Stun", Chance = 1.0, Duration = 1.4 },
			},
			Description = "Roca proyectil que rompe armaduras, aturde con sismos y otorga escudo de piedra.",
		},
	},
	Guerrero = {
		Tanque = {
			Module = TanqueSpells,
			IconSet = "Tanque",
			DefaultWeapon = "TitanHammer",
			Color = Color3.fromRGB(110, 175, 255),
			BasicAnim = "HeavyCrush",
			SpellAnims = { Q = "WarCryRoar", E = "TitanStompSlam", R = "TitanShieldChannel" },
			BasicStatus = { Id = "ArmorBreak", Chance = 0.30, Duration = 4.0 },
			SpellStatus = {
				Q = { Id = "ArmorBreak", Chance = 1.0, Duration = 5.0 },
				E = { Id = "Stun", Chance = 1.0, Duration = 1.1 },
				R = { Id = "Stun", Chance = 1.0, Duration = 1.5 },
			},
			SpellShield = { Q = 22, R = 60 },
			Description = "Golpe aplastante en arco amplio, control de masas y escudos protectores.",
		},
		Paladin = {
			Module = PaladinSpells,
			IconSet = "Paladin",
			DefaultWeapon = "PaladinBlade",
			Color = Color3.fromRGB(255, 205, 88),
			BasicAnim = "PaladinSlash",
			SpellAnims = { Q = "PaladinSpin", E = "PaladinCharge", R = "PaladinGiantSword" },
			SpellStatus = {
				R = { Id = "Stun", Chance = 1.0, Duration = 1.2 },
			},
			SpellHeal = { Q = 10, E = 12 },
			SpellShield = { R = 35 },
			Description = "Tajo solar con espada, embestida curativa y espada gigante en área.",
		},
		Espadachin = {
			Module = EspadachinSpells,
			IconSet = "Espadachin",
			DefaultWeapon = "RiftKatana",
			Color = Color3.fromRGB(120, 232, 165),
			BasicAnim = "RiftCrossSlash",
			SpellAnims = { Q = "BladeTornadoCast", E = "DimensionalRendCast", R = "LastBreathCast" },
			BasicStatus = { Id = "Bleed", Chance = 0.45, Duration = 3.6 },
			SpellStatus = {
				Q = { Id = "Bleed", Chance = 0.80, Duration = 3.6 },
				E = { Id = "Bleed", Chance = 0.70, Duration = 3.6 },
				R = { Id = "Bleed", Chance = 1.0, Duration = 4.5 },
			},
			Description = "Tajo Rift en cruz veloz que provoca sangrado y combos dimensionales.",
		},
	},
}

function SpellCatalog.getBranch(classId: string?, subtypeId: string?): any
	if type(classId) ~= "string" or type(subtypeId) ~= "string" then
		return nil
	end
	local byClass = SpellCatalog.Branches[classId]
	return byClass and byClass[subtypeId] or nil
end

function SpellCatalog.getBasic(classId: string?, subtypeId: string?): any
	local branch = SpellCatalog.getBranch(classId, subtypeId)
	if branch and branch.Module and branch.Module.Basic then
		return branch.Module.Basic
	end
	local classData = Classes.get(classId)
	return classData and classData.Basic or nil
end

function SpellCatalog.getSpell(classId: string?, subtypeId: string?, spellKey: string): any
	local branch = SpellCatalog.getBranch(classId, subtypeId)
	if branch and branch.Module and branch.Module.Spells then
		return branch.Module.Spells[spellKey]
	end
	if spellKey == "Q" then
		local classData = Classes.get(classId)
		return classData and classData.Ability or nil
	end
	return nil
end

function SpellCatalog.getBasicAnim(classId: string?, subtypeId: string?): string
	local branch = SpellCatalog.getBranch(classId, subtypeId)
	if branch and branch.BasicAnim then
		return branch.BasicAnim
	end
	if classId == "Mago" then
		return "ArcaneCast"
	end
	return "SwordSlash"
end

function SpellCatalog.getSpellAnim(classId: string?, subtypeId: string?, spellKey: string): string
	local branch = SpellCatalog.getBranch(classId, subtypeId)
	if branch and branch.SpellAnims and branch.SpellAnims[spellKey] then
		return branch.SpellAnims[spellKey]
	end
	if classId == "Mago" then
		return "FireVortexChannel"
	end
	return "WhirlwindSpin"
end

function SpellCatalog.getDefaultWeapon(classId: string?, subtypeId: string?): string?
	local branch = SpellCatalog.getBranch(classId, subtypeId)
	if branch and branch.DefaultWeapon then
		return branch.DefaultWeapon
	end
	if classId == "Guerrero" then
		return "Sword"
	elseif classId == "Mago" then
		return "Staff"
	end
	return nil
end

return SpellCatalog
