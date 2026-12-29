-- Configuración central de la Torre y sus Pisos (dungeons temáticos de runs).
-- Para agregar un nuevo piso (Piso 4, Piso 5, etc.):
--   1) Añadir su definición a TowerFloors.Floors en orden.
--   2) Registrar su preset visual en Shared/RoomTiles.luau y Shared/RoomMaps.luau.
--   3) Definir sus enemigos/jefe en Shared/Enemies.luau y botín en Shared/Items.luau.
local TowerFloors = {}

-- Lobby seguro aparte (sin enemigos, regeneración rápida y portales a los pisos).
TowerFloors.Lobby = {
	Id = "Lobby",
	Name = "Ciudadela",
	Theme = "Lobby Seguro",
	Description = "Zona pacífica. Equípate, forja tus armas, elige raza y entra a la Torre.",
	Center = Vector3.new(0, 0, -280),
	WallColor = Color3.fromRGB(52, 56, 74),
	AccentColor = Color3.fromRGB(130, 215, 255),
	IsSafeZone = true,
}

-- Pisos de la Torre (cada dungeon = 1 piso con su propia temática, mapa, enemigos y jefe).
TowerFloors.Floors = {
	{
		Id = "Floor1",
		FloorNumber = 1,
		Name = "Piso 1",
		Theme = "Pradera de los Caídos",
		Description = "Antiguo patio exterior invadido por esqueletos errantes y el Capitán Osario.",
		Center = Vector3.new(0, 0, 0),
		WallColor = Color3.fromRGB(40, 44, 58),
		AccentColor = Color3.fromRGB(118, 226, 152),
		RecommendedLevel = 1,
		NextFloor = "Floor2",
		Encounter = {
			{ kind = "Skeleton" },
			{ kind = "Skeleton" },
			{ kind = "SkeletonArcher" },
			{ kind = "Skeleton", elite = true },
			{ kind = "SkeletonArcher" },
			{ kind = "SkeletonCaptain" },
		},
		ClearRewards = { Gold = 140, Xp = 90, Spins = 0 },
		FirstClearBonus = { Gold = 180, Spins = 1 },
	},
	{
		Id = "Floor2",
		FloorNumber = 2,
		Name = "Piso 2",
		Theme = "Cripta Musgosa",
		Description = "Galerías húmedas custodiadas por orcos, chamanes oscuros y el Señor de Huesos.",
		Center = Vector3.new(0, 0, 300),
		WallColor = Color3.fromRGB(22, 34, 44),
		AccentColor = Color3.fromRGB(185, 118, 255),
		RecommendedLevel = 4,
		NextFloor = "Floor3",
		Encounter = {
			{ kind = "SkeletonArcher" },
			{ kind = "Orc" },
			{ kind = "OrcShaman" },
			{ kind = "Orc", elite = true },
			{ kind = "OrcShaman" },
			{ kind = "BoneLord" },
		},
		ClearRewards = { Gold = 260, Xp = 180, Spins = 1 },
		FirstClearBonus = { Gold = 320, Spins = 1 },
	},
	{
		Id = "Floor3",
		FloorNumber = 3,
		Name = "Piso 3",
		Theme = "Caverna Abisal",
		Description = "Salón de piedra y cristales donde aguarda la guardia élite y el Caudillo Orco.",
		Center = Vector3.new(0, 0, 600),
		WallColor = Color3.fromRGB(30, 22, 44),
		AccentColor = Color3.fromRGB(115, 215, 255),
		RecommendedLevel = 8,
		NextFloor = nil,
		Encounter = {
			{ kind = "Orc" },
			{ kind = "OrcShaman" },
			{ kind = "Orc", elite = true },
			{ kind = "OrcShaman", elite = true },
			{ kind = "Orc", elite = true },
			{ kind = "OrcWarlord" },
		},
		ClearRewards = { Gold = 420, Xp = 310, Spins = 1 },
		FirstClearBonus = { Gold = 550, Spins = 2 },
	},
}

local byId: { [string]: any } = {
	Lobby = TowerFloors.Lobby,
}
for _, floor in ipairs(TowerFloors.Floors) do
	byId[floor.Id] = floor
end

function TowerFloors.get(zoneId: string?): any
	if type(zoneId) ~= "string" then
		return nil
	end
	return byId[zoneId]
end

function TowerFloors.getByNumber(floorNumber: number): any
	return TowerFloors.Floors[floorNumber]
end

function TowerFloors.getTotalFloors(): number
	return #TowerFloors.Floors
end

function TowerFloors.isUnlocked(floorId: string, highestFloorCleared: number): boolean
	if floorId == "Lobby" then
		return true
	end
	local floor = byId[floorId]
	if not floor or not floor.FloorNumber then
		return false
	end
	return floor.FloorNumber <= (highestFloorCleared or 0) + 1
end

return TowerFloors
