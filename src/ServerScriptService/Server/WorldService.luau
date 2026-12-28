-- Construye el lobby (con portal) y la dungeon (con enemigos estáticos).
-- El piso, los muros y los puntos de decoración se arman con los datos de
-- Shared/RoomTiles.luau; el cliente dibuja el pixel art de los tilesets encima.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local RoomTiles = require(ReplicatedStorage.Shared.RoomTiles)
local EnemyService = require(script.Parent.EnemyService)

local WorldService = {}

local LOBBY_SPAWN = Vector3.new(0, 4, 10)
local DUNGEON_SPAWN = Vector3.new(0, 4, 312)
local DUNGEON_RETURN_PORTAL = Vector3.new(0, 0, 326)
local DUNGEON_Z = 300
local PORTAL_COOLDOWN = 1.8

local portalDebounce: { [Player]: number } = {}

local function makePart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(part :: any)[key] = value
	end
	return part
end

local TILE = RoomTiles.TileStuds
-- Con la cámara isométrica, un sprite de 1 stud de alto se ve más "bajo" que 1 stud
-- de piso: este factor ubica el centro del sprite para que su base toque el piso.
local SPRITE_LIFT = 1 / (2 * math.cos(math.rad(Config.Camera.PitchDegrees)))

local function buildRoom(name: string, center: Vector3, tiles: number, wallColor: Color3): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = workspace

	local layout = RoomTiles.Rooms[name]
	local size = tiles * TILE
	local half = size * 0.5
	local wallHeight = 3 * TILE
	local thickness = TILE

	-- Piso: el cliente lo pinta con el mapa de tiles de RoomTiles.Floors.
	local floor = makePart({
		Name = "Floor",
		Size = Vector3.new(size, 1, size),
		Position = center + Vector3.new(0, -0.5, 0),
		Color = Color3.fromRGB(26, 26, 34),
		Material = Enum.Material.Slate,
		Parent = model,
	})
	floor:SetAttribute("TileFloor", layout.Floor)

	-- Muros: rodean el piso por fuera. El cliente les pone la tira de tiles en las caras laterales.
	local function buildWall(wallName: string, wallSize: Vector3, position: Vector3)
		local wall = makePart({
			Name = wallName,
			Size = wallSize,
			Position = position,
			Color = wallColor,
			Material = Enum.Material.Slate,
			Parent = model,
		})
		wall:SetAttribute("TileWall", layout.Walls)
		return wall
	end
	local wallLength = size + 2 * thickness
	buildWall("WallNorth", Vector3.new(wallLength, wallHeight, thickness), center + Vector3.new(0, wallHeight * 0.5, -(half + thickness * 0.5)))
	buildWall("WallSouth", Vector3.new(wallLength, wallHeight, thickness), center + Vector3.new(0, wallHeight * 0.5, half + thickness * 0.5))
	buildWall("WallEast", Vector3.new(thickness, wallHeight, size), center + Vector3.new(half + thickness * 0.5, wallHeight * 0.5, 0))
	buildWall("WallWest", Vector3.new(thickness, wallHeight, size), center + Vector3.new(-(half + thickness * 0.5), wallHeight * 0.5, 0))

	-- Puntos de decoración: el cliente dibuja un sprite de tileset en cada uno.
	for index, prop in layout.Props do
		local def = RoomTiles.Props[prop.Kind]
		if def then
			local anchor = makePart({
				Name = string.format("Decor_%s_%d", prop.Kind, index),
				Size = Vector3.new(0.2, 0.2, 0.2),
				Position = Vector3.new(
					center.X - half + prop.X * TILE,
					center.Y + def.TilesH * TILE * SPRITE_LIFT,
					center.Z - half + prop.Z * TILE
				),
				Transparency = 1,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Transparency = 1,
				Material = Enum.Material.SmoothPlastic,
				Parent = model,
			})
			anchor:SetAttribute("TileProp", prop.Kind)
		end
	end

	return model
end

local function buildSpawn(parent: Instance, position: Vector3)
	local spawnLocation = Instance.new("SpawnLocation")
	spawnLocation.Name = "Spawn"
	spawnLocation.Anchored = true
	spawnLocation.Neutral = true
	spawnLocation.Duration = 0
	spawnLocation.Size = Vector3.new(8, 0.4, 8)
	spawnLocation.Position = position + Vector3.new(0, 0.2, 0)
	spawnLocation.Color = Color3.fromRGB(112, 128, 168)
	spawnLocation.Material = Enum.Material.Slate
	spawnLocation.Transparency = 0.2
	spawnLocation.TopSurface = Enum.SurfaceType.Smooth
	spawnLocation.Parent = parent
end

local function buildPortal(parent: Instance, name: string, position: Vector3, title: string, subtitle: string, color: Color3): Part
	local pad = makePart({
		Name = name,
		Size = Vector3.new(8, 0.6, 8),
		Position = position + Vector3.new(0, 0.3, 0),
		Color = color,
		Material = Enum.Material.Neon,
		Transparency = 0.25,
		CanCollide = false,
		Parent = parent,
	})

	-- Arco decorativo para que se distinga como portal.
	local pillarColor = Color3.fromRGB(60, 55, 82)
	makePart({
		Name = name .. "PillarL",
		Size = Vector3.new(1.2, 9, 1.2),
		Position = position + Vector3.new(-4.8, 4.5, 0),
		Color = pillarColor,
		Material = Enum.Material.Slate,
		Parent = parent,
	})
	makePart({
		Name = name .. "PillarR",
		Size = Vector3.new(1.2, 9, 1.2),
		Position = position + Vector3.new(4.8, 4.5, 0),
		Color = pillarColor,
		Material = Enum.Material.Slate,
		Parent = parent,
	})
	makePart({
		Name = name .. "Beam",
		Size = Vector3.new(11, 1.2, 1.2),
		Position = position + Vector3.new(0, 9.5, 0),
		Color = color,
		Material = Enum.Material.Neon,
		Parent = parent,
	})

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "PortalLabel"
	-- Tamaño fijo en studs: el cartel escala con el zoom igual que el portal.
	billboard.Size = UDim2.fromScale(16, 2.8)
	billboard.StudsOffset = Vector3.new(0, 5.5, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 160
	billboard.Adornee = pad
	billboard.Parent = pad

	local titleLabel = Instance.new("TextLabel")
	titleLabel.BackgroundTransparency = 1
	titleLabel.Size = UDim2.fromScale(1, 0.44)
	titleLabel.Font = Enum.Font.GothamBlack
	titleLabel.TextScaled = true
	titleLabel.TextColor3 = color
	titleLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	titleLabel.TextStrokeTransparency = 0.2
	titleLabel.Text = title
	titleLabel.Parent = billboard

	local subLabel = Instance.new("TextLabel")
	subLabel.BackgroundTransparency = 1
	subLabel.Position = UDim2.fromScale(0, 0.46)
	subLabel.Size = UDim2.fromScale(1, 0.3)
	subLabel.Font = Enum.Font.GothamMedium
	subLabel.TextScaled = true
	subLabel.TextColor3 = Color3.fromRGB(230, 232, 245)
	subLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	subLabel.TextStrokeTransparency = 0.4
	subLabel.Text = subtitle
	subLabel.Parent = billboard

	return pad
end

local function connectPortal(pad: Part, destination: Vector3, zoneName: string)
	pad.Touched:Connect(function(hit: BasePart)
		local character = hit.Parent
		if not character then
			return
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 then
			return
		end
		local player = Players:GetPlayerFromCharacter(character)
		if not player then
			return
		end
		local current = os.clock()
		if (portalDebounce[player] or 0) > current then
			return
		end
		portalDebounce[player] = current + PORTAL_COOLDOWN
		character:PivotTo(CFrame.new(destination))
		print(string.format("[%s] %s → %s", Config.GameName, player.Name, zoneName))
	end)
end

function WorldService.getZone(position: Vector3): string
	if position.Z >= 150 then
		return "Dungeon"
	end
	return "Lobby"
end

function WorldService.init()
	local lighting = game:GetService("Lighting")
	lighting.ClockTime = 14.5
	lighting.Brightness = 2.5

	-- LOBBY: lugar seguro con esqueletos (por ahora estáticos) y el portal a la dungeon.
	local lobby = buildRoom(
		"Lobby",
		Vector3.new(0, 0, 0),
		22,
		Color3.fromRGB(40, 40, 56)
	)
	buildSpawn(lobby, Vector3.new(0, 0, 10))
	EnemyService.createEnemy("Skeleton", Vector3.new(-9, 0, -6), "Lobby")
	EnemyService.createEnemy("Skeleton", Vector3.new(9, 0, -6), "Lobby")

	local toDungeon = buildPortal(
		lobby,
		"PortalToDungeon",
		Vector3.new(0, 0, -24),
		"PORTAL → DUNGEON",
		"Entra para enfrentar enemigos y ganar giros",
		Color3.fromRGB(175, 105, 255)
	)
	connectPortal(toDungeon, DUNGEON_SPAWN, "Dungeon")

	-- DUNGEON: arena separada con orcos (por ahora estáticos) y portal de regreso.
	local dungeon = buildRoom(
		"Dungeon",
		Vector3.new(0, 0, DUNGEON_Z),
		20,
		Color3.fromRGB(34, 34, 48)
	)
	EnemyService.createEnemy("Orc", Vector3.new(-10, 0, DUNGEON_Z - 4), "Dungeon")
	EnemyService.createEnemy("Orc", Vector3.new(0, 0, DUNGEON_Z - 8), "Dungeon")
	EnemyService.createEnemy("Orc", Vector3.new(10, 0, DUNGEON_Z - 4), "Dungeon")

	local toLobby = buildPortal(
		dungeon,
		"PortalToLobby",
		DUNGEON_RETURN_PORTAL,
		"PORTAL → LOBBY",
		"Vuelve al lobby para girar razas",
		Color3.fromRGB(95, 210, 255)
	)
	connectPortal(toLobby, LOBBY_SPAWN, "Lobby")

	Players.PlayerRemoving:Connect(function(player)
		portalDebounce[player] = nil
	end)

	print(string.format("[%s] Lobby y Dungeon listos.", Config.GameName))
end

return WorldService
