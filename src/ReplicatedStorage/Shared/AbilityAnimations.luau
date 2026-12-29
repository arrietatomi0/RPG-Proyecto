-- Coreografías de animación del sprite del personaje + arma para ataques básicos
-- y habilidades (Q/E/R). Todo es data-driven para que agregar una habilidad nueva
-- solo requiera elegir un perfil aquí o añadir uno nuevo sin tocar CharacterRig.
--
-- Cada perfil define fases con tiempos normalizados (0..1):
--   Duration: segundos totales de la pose en el personaje.
--   Kind: "Swing" | "Overhead" | "Spin" | "Thrust" | "Roar" | "StaffCast" | "StaffChannel" | "StaffSlam"
--   SmearColor: color opcional del arco de estela en la punta del arma durante el golpe.
--   TipGlowColor: color opcional del destello elemental en la punta del bastón/espada.
--   TipGlowPhase: { minT, maxT } ventana donde brilla la punta del arma.
--   MirrorAlternate: si true, alterna sentido en golpes consecutivos (combos en cruz).
--   SpinTurns: número de vueltas del arma alrededor del cuerpo (para Spin).
local AbilityAnimations = {}

AbilityAnimations.Profiles = {
	-- Ataques básicos
	SwordSlash = {
		Id = "SwordSlash",
		Kind = "Swing",
		Duration = 0.34,
		SmearColor = Color3.fromRGB(245, 240, 220),
		TipGlowPhase = { 0.22, 0.55 },
	},
	PaladinSlash = {
		Id = "PaladinSlash",
		Kind = "Swing",
		Duration = 0.36,
		SmearColor = Color3.fromRGB(255, 215, 95),
		TipGlowColor = Color3.fromRGB(255, 230, 130),
		TipGlowPhase = { 0.16, 0.58 },
	},
	RiftCrossSlash = {
		Id = "RiftCrossSlash",
		Kind = "Swing",
		Duration = 0.30,
		MirrorAlternate = true,
		SmearColor = Color3.fromRGB(135, 225, 255),
		TipGlowColor = Color3.fromRGB(190, 240, 255),
		TipGlowPhase = { 0.14, 0.52 },
	},
	HeavyCrush = {
		Id = "HeavyCrush",
		Kind = "Overhead",
		Duration = 0.42,
		SmearColor = Color3.fromRGB(135, 190, 255),
		TipGlowColor = Color3.fromRGB(165, 210, 255),
		TipGlowPhase = { 0.20, 0.62 },
	},
	ArcaneCast = {
		Id = "ArcaneCast",
		Kind = "StaffCast",
		Duration = 0.36,
		TipGlowColor = Color3.fromRGB(195, 145, 255),
		TipGlowPhase = { 0.08, 0.65 },
	},
	FireCast = {
		Id = "FireCast",
		Kind = "StaffCast",
		Duration = 0.36,
		TipGlowColor = Color3.fromRGB(255, 135, 65),
		TipGlowPhase = { 0.06, 0.68 },
	},
	IceCast = {
		Id = "IceCast",
		Kind = "StaffCast",
		Duration = 0.36,
		TipGlowColor = Color3.fromRGB(130, 225, 255),
		TipGlowPhase = { 0.06, 0.68 },
	},
	EarthCast = {
		Id = "EarthCast",
		Kind = "StaffCast",
		Duration = 0.40,
		TipGlowColor = Color3.fromRGB(218, 165, 95),
		TipGlowPhase = { 0.08, 0.68 },
	},

	-- Habilidades Q / E / R de Guerrero
	WhirlwindSpin = {
		Id = "WhirlwindSpin",
		Kind = "Spin",
		Duration = 0.68,
		SpinTurns = 2,
		SmearColor = Color3.fromRGB(240, 215, 150),
		TipGlowColor = Color3.fromRGB(255, 235, 165),
		TipGlowPhase = { 0.08, 0.85 },
	},
	PaladinSpin = {
		Id = "PaladinSpin",
		Kind = "Spin",
		Duration = 0.72,
		SpinTurns = 2,
		SmearColor = Color3.fromRGB(255, 210, 88),
		TipGlowColor = Color3.fromRGB(255, 240, 160),
		TipGlowPhase = { 0.05, 0.88 },
	},
	PaladinCharge = {
		Id = "PaladinCharge",
		Kind = "Thrust",
		Duration = 0.44,
		SmearColor = Color3.fromRGB(255, 215, 95),
		TipGlowColor = Color3.fromRGB(255, 245, 185),
		TipGlowPhase = { 0.05, 0.85 },
	},
	PaladinGiantSword = {
		Id = "PaladinGiantSword",
		Kind = "Overhead",
		Duration = 0.85,
		SmearColor = Color3.fromRGB(255, 215, 90),
		TipGlowColor = Color3.fromRGB(255, 240, 150),
		TipGlowPhase = { 0.05, 0.82 },
	},
	BladeTornadoCast = {
		Id = "BladeTornadoCast",
		Kind = "Spin",
		Duration = 0.56,
		SpinTurns = 1.5,
		SmearColor = Color3.fromRGB(145, 230, 255),
		TipGlowColor = Color3.fromRGB(210, 245, 255),
		TipGlowPhase = { 0.06, 0.80 },
	},
	DimensionalRendCast = {
		Id = "DimensionalRendCast",
		Kind = "Thrust",
		Duration = 0.60,
		SmearColor = Color3.fromRGB(130, 215, 255),
		TipGlowColor = Color3.fromRGB(205, 240, 255),
		TipGlowPhase = { 0.08, 0.85 },
	},
	LastBreathCast = {
		Id = "LastBreathCast",
		Kind = "Spin",
		Duration = 0.95,
		SpinTurns = 3,
		SmearColor = Color3.fromRGB(165, 235, 255),
		TipGlowColor = Color3.fromRGB(230, 250, 255),
		TipGlowPhase = { 0.04, 0.92 },
	},
	WarCryRoar = {
		Id = "WarCryRoar",
		Kind = "Roar",
		Duration = 0.64,
		TipGlowColor = Color3.fromRGB(135, 195, 255),
		TipGlowPhase = { 0.12, 0.80 },
	},
	TitanStompSlam = {
		Id = "TitanStompSlam",
		Kind = "Overhead",
		Duration = 0.68,
		SmearColor = Color3.fromRGB(120, 185, 255),
		TipGlowColor = Color3.fromRGB(185, 225, 255),
		TipGlowPhase = { 0.10, 0.80 },
	},
	TitanShieldChannel = {
		Id = "TitanShieldChannel",
		Kind = "Roar",
		Duration = 1.25,
		TipGlowColor = Color3.fromRGB(125, 205, 255),
		TipGlowPhase = { 0.05, 0.95 },
	},

	-- Habilidades Q / E / R de Mago
	FireExplosionCast = {
		Id = "FireExplosionCast",
		Kind = "StaffSlam",
		Duration = 0.52,
		TipGlowColor = Color3.fromRGB(255, 125, 50),
		TipGlowPhase = { 0.05, 0.82 },
	},
	FireVortexChannel = {
		Id = "FireVortexChannel",
		Kind = "StaffChannel",
		Duration = 0.72,
		TipGlowColor = Color3.fromRGB(255, 110, 45),
		TipGlowPhase = { 0.05, 0.90 },
	},
	FireCataclysmCast = {
		Id = "FireCataclysmCast",
		Kind = "StaffSlam",
		Duration = 0.95,
		TipGlowColor = Color3.fromRGB(255, 175, 70),
		TipGlowPhase = { 0.04, 0.95 },
	},
	IceLanceChannel = {
		Id = "IceLanceChannel",
		Kind = "StaffChannel",
		Duration = 0.78,
		TipGlowColor = Color3.fromRGB(125, 225, 255),
		TipGlowPhase = { 0.05, 0.90 },
	},
	IceWheelCast = {
		Id = "IceWheelCast",
		Kind = "StaffCast",
		Duration = 0.50,
		TipGlowColor = Color3.fromRGB(150, 235, 255),
		TipGlowPhase = { 0.06, 0.82 },
	},
	IceShatterSlam = {
		Id = "IceShatterSlam",
		Kind = "StaffSlam",
		Duration = 0.80,
		TipGlowColor = Color3.fromRGB(170, 245, 255),
		TipGlowPhase = { 0.04, 0.92 },
	},
	EarthLanceCast = {
		Id = "EarthLanceCast",
		Kind = "StaffCast",
		Duration = 0.52,
		TipGlowColor = Color3.fromRGB(215, 165, 92),
		TipGlowPhase = { 0.06, 0.82 },
	},
	EarthQuakeSlam = {
		Id = "EarthQuakeSlam",
		Kind = "StaffSlam",
		Duration = 0.78,
		TipGlowColor = Color3.fromRGB(228, 175, 95),
		TipGlowPhase = { 0.05, 0.90 },
	},
	EarthTitanChannel = {
		Id = "EarthTitanChannel",
		Kind = "StaffChannel",
		Duration = 1.05,
		TipGlowColor = Color3.fromRGB(240, 195, 108),
		TipGlowPhase = { 0.04, 0.95 },
	},
}

function AbilityAnimations.get(profileId: string?): any
	if type(profileId) ~= "string" then
		return AbilityAnimations.Profiles.SwordSlash
	end
	return AbilityAnimations.Profiles[profileId] or AbilityAnimations.Profiles.SwordSlash
end

return AbilityAnimations
