-- Definiciones de objetos del juego (armaduras de las 5 ranuras + armas equipables).
-- El servidor es el dueño del inventario, equipo, forja y estadísticas; el cliente
-- dibuja iconos, tooltips y capas visuales a partir del estado recibido por ItemState.
--
-- Regla de armaduras (AGENTS.md):
--   - Las 13 armaduras usan sus capas dedicadas 2x sub-pixel en Shared/Assets/ArmorSprites.luau
--     generadas desde assets/items/*.png (estrictamente enmascaradas dentro de la silueta 16x24
--     de las 5 razas en las 4 direcciones, sin agregar píxeles fuera).
--   - Las 8 armas usan `WeaponId` (clave en Shared/Weapons.luau + Shared/Assets/WeaponSprites.luau),
--     se muestran en la mano real del sprite y en la vista previa del inventario.
local Config = require(script.Parent.Config)

local Items = {}

Items.SlotCount = 20 -- Huecos de la mochila (debe coincidir con la grilla del inventario).

Items.Rarities = {
	Comun = { Id = "Comun", Name = "Común", Color = Color3.fromRGB(180, 190, 208), CostMult = 1.0, SellBase = 25 },
	Raro = { Id = "Raro", Name = "Raro", Color = Color3.fromRGB(95, 185, 255), CostMult = 1.4, SellBase = 55 },
	Epico = { Id = "Epico", Name = "Épico", Color = Color3.fromRGB(198, 122, 255), CostMult = 1.9, SellBase = 110 },
	Legendario = { Id = "Legendario", Name = "Legendario", Color = Color3.fromRGB(255, 198, 72), CostMult = 2.6, SellBase = 220 },
}

Items.List = {
	-- -------------------------------------------------------------------------
	-- ARMADURAS (13 piezas con sprites dedicados en ArmorSprites.luau)
	-- -------------------------------------------------------------------------
	pechera_cuero = {
		Id = "pechera_cuero",
		Name = "Pechera de Cuero",
		Description = "Armadura de cuero curtido. Protege el torso y aporta agilidad.",
		Slot = "Chest",
		Rarity = "Comun",
		Sprite = "PecheraCuero",
		Color = Color3.fromRGB(190, 120, 60),
		Stats = { MaxHealth = 18, Defense = 0.05, MoveSpeedPct = 0.03 },
	},
	pechera_hierro = {
		Id = "pechera_hierro",
		Name = "Pechera de Hierro",
		Description = "Armadura de placas de hierro forjado. Gran resistencia en combate.",
		Slot = "Chest",
		Rarity = "Raro",
		Sprite = "PecheraHierro",
		Color = Color3.fromRGB(150, 158, 170),
		Stats = { MaxHealth = 38, Defense = 0.10 },
	},
	pechera_sombria = {
		Id = "pechera_sombria",
		Name = "Coraza Sombría",
		Description = "Placas oscuras templadas en la mazmorra. Aumenta defensa y daño crítico.",
		Slot = "Chest",
		Rarity = "Epico",
		Sprite = "PecheraSombria",
		Color = Color3.fromRGB(165, 118, 225),
		Stats = { MaxHealth = 58, Defense = 0.14, CritChance = 0.05 },
	},
	pechera_draconica = {
		Id = "pechera_draconica",
		Name = "Coraza Dracónica",
		Description = "Forjada con escamas doradas. Otorga enorme vitalidad y poder ofensivo.",
		Slot = "Chest",
		Rarity = "Legendario",
		Sprite = "PecheraDraconica",
		Color = Color3.fromRGB(255, 196, 78),
		Stats = { MaxHealth = 90, Defense = 0.18, DamagePct = 0.10 },
	},
	botas_cuero = {
		Id = "botas_cuero",
		Name = "Botas de Cuero",
		Description = "Botas ligeras de explorador que aceleran el paso.",
		Slot = "Boots",
		Rarity = "Comun",
		Sprite = "BotasCuero",
		Color = Color3.fromRGB(185, 120, 68),
		Stats = { MaxHealth = 10, MoveSpeedPct = 0.10 },
	},
	botas_hierro = {
		Id = "botas_hierro",
		Name = "Botas de Hierro",
		Description = "Botas reforzadas con placas metálicas que afirman el paso.",
		Slot = "Boots",
		Rarity = "Raro",
		Sprite = "BotasHierro",
		Color = Color3.fromRGB(150, 158, 170),
		Stats = { MaxHealth = 16, Defense = 0.05, MoveSpeedPct = 0.08 },
	},
	botas_celestiales = {
		Id = "botas_celestiales",
		Name = "Grebas del Alba",
		Description = "Botas veloces imbuidas en luz dorada. Reducen enfriamientos.",
		Slot = "Boots",
		Rarity = "Epico",
		Sprite = "BotasCelestiales",
		Color = Color3.fromRGB(245, 205, 108),
		Stats = { MaxHealth = 24, Defense = 0.06, MoveSpeedPct = 0.14, CooldownReduction = 0.06 },
	},
	casco_hierro = {
		Id = "casco_hierro",
		Name = "Yelmo de Hierro",
		Description = "Yelmo sólido que protege la cabeza de golpes críticos.",
		Slot = "Helmet",
		Rarity = "Raro",
		Sprite = "CascoHierro",
		Color = Color3.fromRGB(155, 168, 186),
		Stats = { MaxHealth = 26, Defense = 0.07 },
	},
	corona_arcana = {
		Id = "corona_arcana",
		Name = "Diadema Arcana",
		Description = "Aro rúnico que potencia el daño y acelera la recarga de hechizos.",
		Slot = "Helmet",
		Rarity = "Epico",
		Sprite = "CoronaArcana",
		Color = Color3.fromRGB(185, 128, 255),
		Stats = { MaxHealth = 22, DamagePct = 0.09, CooldownReduction = 0.08 },
	},
	pantalones_cuero = {
		Id = "pantalones_cuero",
		Name = "Grebas de Cuero",
		Description = "Pantalones reforzados para largas incursiones.",
		Slot = "Pants",
		Rarity = "Comun",
		Sprite = "PantalonesCuero",
		Color = Color3.fromRGB(162, 105, 62),
		Stats = { MaxHealth = 15, Defense = 0.04, MoveSpeedPct = 0.04 },
	},
	pantalones_acero = {
		Id = "pantalones_acero",
		Name = "Quijotes de Acero",
		Description = "Placas articuladas en las piernas con excelente equilibrio defensivo.",
		Slot = "Pants",
		Rarity = "Raro",
		Sprite = "PantalonesAcero",
		Color = Color3.fromRGB(142, 154, 174),
		Stats = { MaxHealth = 30, Defense = 0.08 },
	},
	guantes_cazador = {
		Id = "guantes_cazador",
		Name = "Guantes de Cazador",
		Description = "Guantes de agarre firme que mejoran la precisión de cada golpe.",
		Slot = "Gloves",
		Rarity = "Comun",
		Sprite = "GuantesCazador",
		Color = Color3.fromRGB(168, 112, 66),
		Stats = { DamagePct = 0.06, CritChance = 0.04 },
	},
	guanteletes_titan = {
		Id = "guanteletes_titan",
		Name = "Guanteletes del Titán",
		Description = "Guanteletes pesados que amplifican la fuerza de impacto.",
		Slot = "Gloves",
		Rarity = "Epico",
		Sprite = "GuanteletesTitan",
		Color = Color3.fromRGB(120, 175, 245),
		Stats = { MaxHealth = 20, DamagePct = 0.11, CritChance = 0.06 },
	},

	-- -------------------------------------------------------------------------
	-- ARMAS EQUIPABLES (ranura Weapon: cambian el arma en mano + dan stats)
	-- -------------------------------------------------------------------------
	espada_hierro = {
		Id = "espada_hierro",
		Name = "Espada de Hierro",
		Description = "Hoja equilibrada para combatientes cuerpo a cuerpo.",
		Slot = "Weapon",
		Rarity = "Comun",
		WeaponId = "Sword",
		Color = Color3.fromRGB(190, 195, 212),
		Stats = { DamagePct = 0.10, CritChance = 0.03 },
	},
	mandoble_solar = {
		Id = "mandoble_solar",
		Name = "Mandoble Solar",
		Description = "Espada dorada bendita que irradia poder en cada tajo.",
		Slot = "Weapon",
		Rarity = "Epico",
		WeaponId = "PaladinBlade",
		Color = Color3.fromRGB(255, 208, 86),
		Stats = { DamagePct = 0.22, MaxHealth = 25, CritChance = 0.05 },
	},
	filo_vacio = {
		Id = "filo_vacio",
		Name = "Filo del Vacío",
		Description = "Katana ligera de energía dimensional con precisión letal.",
		Slot = "Weapon",
		Rarity = "Epico",
		WeaponId = "RiftKatana",
		Color = Color3.fromRGB(125, 222, 255),
		Stats = { DamagePct = 0.18, CritChance = 0.11, CooldownReduction = 0.05 },
	},
	martillo_titanico = {
		Id = "martillo_titanico",
		Name = "Martillo Titánico",
		Description = "Maza colosal capaz de quebrar el suelo y la armadura enemiga.",
		Slot = "Weapon",
		Rarity = "Legendario",
		WeaponId = "TitanHammer",
		Color = Color3.fromRGB(115, 178, 255),
		Stats = { DamagePct = 0.26, MaxHealth = 45, Defense = 0.08 },
	},
	baston_arcano = {
		Id = "baston_arcano",
		Name = "Bastón Arcano",
		Description = "Canalizador básico para conjuros a distancia.",
		Slot = "Weapon",
		Rarity = "Comun",
		WeaponId = "Staff",
		Color = Color3.fromRGB(165, 145, 230),
		Stats = { DamagePct = 0.10, CooldownReduction = 0.04 },
	},
	baculo_igneo = {
		Id = "baculo_igneo",
		Name = "Báculo Ígneo",
		Description = "Corona de brasas vivas que multiplica el daño de hechizos.",
		Slot = "Weapon",
		Rarity = "Epico",
		WeaponId = "FireStaff",
		Color = Color3.fromRGB(255, 122, 58),
		Stats = { DamagePct = 0.24, CritChance = 0.07 },
	},
	baculo_glacial = {
		Id = "baculo_glacial",
		Name = "Báculo Glacial",
		Description = "Cristal eterno que acelera conjuros y potencia impactos críticos.",
		Slot = "Weapon",
		Rarity = "Epico",
		WeaponId = "FrostStaff",
		Color = Color3.fromRGB(125, 220, 255),
		Stats = { DamagePct = 0.19, CooldownReduction = 0.10, CritChance = 0.05 },
	},
	baculo_telurico = {
		Id = "baculo_telurico",
		Name = "Báculo Telúrico",
		Description = "Núcleo de ámbar y piedra ancestral. Combina poder arcano con aguante.",
		Slot = "Weapon",
		Rarity = "Legendario",
		WeaponId = "EarthStaff",
		Color = Color3.fromRGB(228, 172, 92),
		Stats = { DamagePct = 0.25, MaxHealth = 40, Defense = 0.07, CooldownReduction = 0.06 },
	},
}

local byId: { [string]: any } = {}
for id, def in Items.List do
	byId[def.Id or id] = def
end

function Items.get(itemId: string?): any
	if type(itemId) ~= "string" then
		return nil
	end
	return byId[itemId]
end

function Items.getRarity(rarityId: string?): any
	if type(rarityId) ~= "string" then
		return Items.Rarities.Comun
	end
	return Items.Rarities[rarityId] or Items.Rarities.Comun
end

-- Calcula las estadísticas efectivas de un objeto teniendo en cuenta su nivel de forja (+0..+5).
function Items.computeStats(def: any, upgradeLevel: number?): { [string]: number }
	local out: { [string]: number } = {}
	if not def or type(def.Stats) ~= "table" then
		return out
	end
	local lvl = math.clamp(math.floor(upgradeLevel or 0), 0, Config.Economy.MaxUpgradeLevel)
	local mult = 1 + lvl * Config.Economy.UpgradeStatStep
	for statName, value in pairs(def.Stats) do
		if type(value) == "number" then
			if statName == "MaxHealth" then
				out[statName] = math.floor(value * mult + 0.5)
			else
				out[statName] = value * mult
			end
		end
	end
	return out
end

function Items.upgradeCost(def: any, currentLevel: number): number
	local rarity = Items.getRarity(def and def.Rarity)
	return math.floor(Config.Economy.UpgradeBaseCost * (currentLevel + 1) * rarity.CostMult + 0.5)
end

function Items.sellValue(def: any, currentLevel: number?): number
	local rarity = Items.getRarity(def and def.Rarity)
	local lvl = math.max(0, math.floor(currentLevel or 0))
	return math.floor(rarity.SellBase * (1 + lvl * 0.45) + 0.5)
end

-- Botín al derrotar enemigos: probabilidad base 50% (sube con Élite y garantizado en Jefes de Piso).
Items.DropChance = 0.5
Items.DropPools = {
	Skeleton = { "pechera_cuero", "botas_cuero", "pantalones_cuero", "guantes_cazador", "espada_hierro", "baston_arcano" },
	SkeletonArcher = { "pechera_cuero", "botas_cuero", "guantes_cazador", "baston_arcano", "casco_hierro" },
	SkeletonCaptain = { "pechera_hierro", "botas_hierro", "casco_hierro", "pantalones_acero", "espada_hierro", "baston_arcano" },
	Orc = { "pechera_hierro", "botas_hierro", "casco_hierro", "pantalones_acero", "espada_hierro", "baston_arcano" },
	OrcShaman = { "pechera_hierro", "botas_hierro", "corona_arcana", "guanteletes_titan", "baculo_igneo", "baculo_glacial" },
	BoneLord = { "pechera_sombria", "botas_celestiales", "corona_arcana", "guanteletes_titan", "mandoble_solar", "filo_vacio", "baculo_igneo", "baculo_glacial" },
	OrcWarlord = { "pechera_draconica", "martillo_titanico", "baculo_telurico", "mandoble_solar", "filo_vacio", "pechera_sombria", "botas_celestiales" },
}

-- Devuelve la definición del objeto que suelta un enemigo (o nil si no suelta nada).
function Items.rollDrop(enemyKind: string?, bonusChance: number?, guaranteed: boolean?): any
	if type(enemyKind) ~= "string" then
		return nil
	end
	local pool = Items.DropPools[enemyKind]
	if not pool or #pool == 0 then
		return nil
	end
	local chance = math.clamp(Items.DropChance + (bonusChance or 0), 0, 1)
	if not guaranteed and math.random() >= chance then
		return nil
	end
	local itemId = pool[math.random(1, #pool)]
	return Items.get(itemId)
end

return Items
