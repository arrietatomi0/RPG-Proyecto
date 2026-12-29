-- Construye las salas en formato pasillo: Lobby, Piso 1 (Dungeon) y Piso 2 (Dungeon2).
-- Cada sala es un pasillo largo (mismo ancho que antes) con 5 enemigos repartidos
-- a lo largo y un portal al final (norte). El portal queda bloqueado hasta que
-- se eliminan todos los enemigos de esa sala.
-- El piso, los muros y los props salen de Shared/RoomTiles.luau; el cliente dibuja
-- el pixel art de los tilesets encima.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local RoomTiles = require(ReplicatedStorage.Shared.RoomTiles)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local EnemyService = require(script.Parent.EnemyService)

local WorldService = {}

local TILE = RoomTiles.TileStuds
local WALL_HEIGHT_TILES = 3
local PORTAL_COOLDOWN = 1.8
local PORTAL_NOTICE_COOLDOWN = 1.2
-- Las dos paredes que quedan entre la cámara y el personaje (sur y este) se
-- dibujan semitransparentes para no tapar al jugador.
local NEAR_WALL_TRANSPARENCY = 0.7

-- Con la cámara isométrica, un sprite de 1 stud de alto se ve más "bajo" que 1 stud
-- de piso: este factor ubica el centro del sprite para que su base toque el piso.
local SPRITE_LIFT = 1 / (2 * math.cos(math.rad(Config.Camera.PitchDegrees)))

-- Centros de las salas (la longitud va sobre el eje Z).
-- En cada pasillo se entra por el sur (Z mayor) y el portal está al norte (Z menor).
local ROOM_CENTERS = {
	Lobby = Vector3.new(0, 0, 0),
	Dungeon = Vector3.new(0, 0, 300),
	Dungeon2 = Vector3.new(0, 0, 600),
}

local portalDebounce: { [Player]: number } = {}
local portalNoticeDebounce: { [Player]: number } = {}
local portals: { any } = {}

local function roomDimensions(roomName: string): (number, number)
	local room = RoomTiles.Rooms[roomName]
	local widthTiles = if room and room.Width then room.Width else 20
	local lengthTiles = if room and room.Length then room.Length else widthTiles
	return widthTiles * TILE, lengthTiles * TILE
end

local function roomEntryPoint(roomName: string): Vector3
	local center = ROOM_CENTERS[roomName] or Vector3.new(0, 0, 0)
	local _, length = roomDimensions(roomName)
	return center + Vector3.new(0, 4, length * 0.5 - 8)
end

local function roomPortalPosition(roomName: string): Vector3
	local center = ROOM_CENTERS[roomName] or Vector3.new(0, 0, 0)
	local _, length = roomDimensions(roomName)
	return center + Vector3.new(0, 0, -(length * 0.5 - 6))
end

-- Límites en Z entre salas (punto medio entre el borde sur de una y el norte de la siguiente).
do
	local _, lobbyLength = roomDimensions("Lobby")
	local _, dungeonLength = roomDimensions("Dungeon")
	local _, dungeon2Length = roomDimensions("Dungeon2")
	local lobbySouth = ROOM_CENTERS.Lobby.Z + lobbyLength * 0.5
	local dungeonNorth = ROOM_CENTERS.Dungeon.Z - dungeonLength * 0.5
	local dungeonSouth = ROOM_CENTERS.Dungeon.Z + dungeonLength * 0.5
	local dungeon2North = ROOM_CENTERS.Dungeon2.Z - dungeon2Length * 0.5
	WorldService._zoneLobbyDungeon = (lobbySouth + dungeonNorth) * 0.5
	WorldService._zoneDungeonDungeon2 = (dungeonSouth + dungeon2North) * 0.5
end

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

local function buildRoom(name: string, wallColor: Color3): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = workspace

	local center = ROOM_CENTERS[name] or Vector3.new(0, 0, 0)
	local layout = RoomTiles.Rooms[name]
	local width, length = roomDimensions(name)
	local halfWidth = width * 0.5
	local halfLength = length * 0.5
	local wallHeight = WALL_HEIGHT_TILES * TILE
	local thickness = TILE

	-- Piso: el cliente lo pinta con el mapa de tiles de RoomTiles.Floors.
	-- Se divide en tramos de como maximo 20 filas de tiles (14 filas en las salas
	-- de 42) para no superar el limite de una EditableImage (1024 px por lado) y
	-- para que los cortes caigan en bordes de bloque de 64 px (2 tiles) del piso.
	local MAX_FLOOR_CHUNK_ROWS = 20
	local floorPreset = layout.Floor
	local floorLayout = RoomTiles.Floors[floorPreset]
	local totalRows = (floorLayout and floorLayout.Map and #floorLayout.Map) or lengthTiles
	local chunkCount = math.max(1, math.ceil(totalRows / MAX_FLOOR_CHUNK_ROWS))
	local baseRows = math.floor(totalRows / chunkCount)
	local extraRows = totalRows % chunkCount
	local rowStart = 1
	for chunkIndex = 1, chunkCount do
		local rowCount = baseRows + (if chunkIndex <= extraRows then 1 else 0)
		local sectionLength = rowCount * TILE
		local sectionCenterZ = center.Z - halfLength + (rowStart - 1 + rowCount * 0.5) * TILE
		local floor = makePart({
			Name = if chunkIndex == 1 then "Floor" else "Floor_" .. chunkIndex,
			Size = Vector3.new(width, 1, sectionLength),
			Position = Vector3.new(center.X, center.Y - 0.5, sectionCenterZ),
			Color = Color3.fromRGB(26, 26, 34),
			Material = Enum.Material.Slate,
			Parent = model,
		})
		floor:SetAttribute("TileFloor", floorPreset)
		floor:SetAttribute("TileFloorRowStart", rowStart)
		floor:SetAttribute("TileFloorRowCount", rowCount)
		rowStart += rowCount
	end

	-- Muros: rodean el pasillo por fuera. El cliente les pone la textura en las caras laterales.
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
	local wallLength = width + 2 * thickness
	-- Las paredes cercanas a la camara (Sur y Este) ya no se dibujan: obstruian
	-- la vista del jugador. Quedan solo como barreras invisibles para no salir del piso.
	buildWall("WallNorth", Vector3.new(wallLength, wallHeight, thickness), center + Vector3.new(0, wallHeight * 0.5, -(halfLength + thickness * 0.5)))
	local southBarrier = makePart({
		Name = "WallSouthBarrier",
		Size = Vector3.new(wallLength, wallHeight, thickness),
		Position = center + Vector3.new(0, wallHeight * 0.5, halfLength + thickness * 0.5),
		Color = wallColor,
		Material = Enum.Material.Slate,
		Transparency = 1,
		Parent = model,
	})
	southBarrier.CanCollide = true
	local eastBarrier = makePart({
		Name = "WallEastBarrier",
		Size = Vector3.new(thickness, wallHeight, length),
		Position = center + Vector3.new(halfWidth + thickness * 0.5, wallHeight * 0.5, 0),
		Color = wallColor,
		Material = Enum.Material.Slate,
		Transparency = 1,
		Parent = model,
	})
	eastBarrier.CanCollide = true
	buildWall("WallWest", Vector3.new(thickness, wallHeight, length), center + Vector3.new(-(halfWidth + thickness * 0.5), wallHeight * 0.5, 0))

	-- Puntos de decoración. Los props orientados (Oriented = true) se dibujan
	-- como planos verticales alineados con los ejes de la sala, asi que su base
	-- queda en el piso cuando el centro esta a media altura (TilesH * TILE / 2).
	for index, prop in (layout.Props or {}) do
		local def = RoomTiles.Props[prop.Kind]
		if def then
			local lift = if def.Oriented then 0.5 else SPRITE_LIFT
			local anchor = makePart({
				Name = string.format("Decor_%s_%d", prop.Kind, index),
				Size = Vector3.new(0.2, 0.2, 0.2),
				Position = Vector3.new(
					center.X - halfWidth + prop.X * TILE,
					center.Y + def.TilesH * TILE * lift,
					center.Z - halfLength + prop.Z * TILE
				),
				Transparency = 1,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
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

-- Crea un portal con su cartel. Devuelve una tabla que luego usa connectPortal.
local function buildPortal(parent: Instance, name: string, position: Vector3, title: string, subtitle: string, color: Color3): any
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
	local beam = makePart({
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
	billboard.Size = UDim2.fromScale(12, 3.2)
	billboard.StudsOffset = Vector3.new(0, 4.5, 0)
	-- AlwaysOnTop=true no se renderizaba en este Studio; con LightInfluence=0 queda legible.
	billboard.AlwaysOnTop = false
	billboard.LightInfluence = 0
	billboard.MaxDistance = 160
	billboard.Adornee = pad
	billboard.Parent = pad

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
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
	subLabel.Name = "Subtitle"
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

	return {
		pad = pad,
		beam = beam,
		titleLabel = titleLabel,
		subtitleLabel = subLabel,
		titleText = title,
		subtitle = subtitle,
		color = color,
		zone = nil,
		locked = true,
	}
end

-- Actualiza el cartel y el brillo del portal según los enemigos que queden en su sala.
local function updatePortal(portal: any)
	local remaining = EnemyService.getAliveCount(portal.zone)
	local locked = remaining > 0
	portal.locked = locked
	portal.titleLabel.Text = portal.titleText
	if locked then
		portal.titleLabel.TextColor3 = Color3.fromRGB(165, 172, 195)
		portal.subtitleLabel.Text = string.format("Faltan %d enemigos", remaining)
		portal.subtitleLabel.TextColor3 = Color3.fromRGB(255, 175, 155)
		portal.pad.Transparency = 0.55
		portal.beam.Transparency = 0.6
	else
		portal.titleLabel.TextColor3 = portal.color
		portal.subtitleLabel.Text = portal.subtitle
		portal.subtitleLabel.TextColor3 = Color3.fromRGB(220, 255, 230)
		portal.pad.Transparency = 0.2
		portal.beam.Transparency = 0.05
	end
end

local function refreshPortalsForZone(zone: string)
	for _, portal in portals do
		if portal.zone == zone then
			updatePortal(portal)
		end
	end
end

local function connectPortal(portal: any, destination: Vector3, targetName: string)
	local pad: Part = portal.pad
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

		-- Portal bloqueado hasta eliminar a todos los enemigos de la sala.
		local remaining = EnemyService.getAliveCount(portal.zone)
		if remaining > 0 then
			if (portalNoticeDebounce[player] or 0) <= current then
				portalNoticeDebounce[player] = current + PORTAL_NOTICE_COOLDOWN
				Remotes.get("CombatFeedback"):FireClient(player, {
					kind = "notice",
					message = string.format("Portal bloqueado: faltan %d enemigos", remaining),
				})
			end
			return
		end

		if (portalDebounce[player] or 0) > current then
			return
		end
		portalDebounce[player] = current + PORTAL_COOLDOWN
		character:PivotTo(CFrame.new(destination))
		print(string.format("[%s] %s → %s", Config.GameName, player.Name, targetName))
	end)
end

-- Reparte los enemigos a lo largo del pasillo, alternando lados.
local function spawnRoomEnemies(roomName: string, kinds: { string })
	local center = ROOM_CENTERS[roomName] or Vector3.new(0, 0, 0)
	local width, length = roomDimensions(roomName)
	local halfWidth = width * 0.5
	local halfLength = length * 0.5
	local fractions = { 0.20, 0.36, 0.52, 0.68, 0.83 }
	local xFactors = { -0.42, 0.42, -0.28, 0.28, 0 }
	for index, kind in kinds do
		local frac = fractions[index] or math.min(0.9, 0.2 + 0.15 * (index - 1))
		local xFactor = xFactors[index] or (if index % 2 == 0 then 0.3 else -0.3)
		local x = center.X + xFactor * halfWidth
		local z = center.Z + halfLength - frac * length
		EnemyService.createEnemy(kind, Vector3.new(x, 0, z), roomName, { Respawn = false })
	end
end

-- Viaje directo entre pisos desde el menu de admin (para pruebas).
function WorldService.teleportPlayerToRoom(player: Player, roomName: string): boolean
	if not ROOM_CENTERS[roomName] then
		return false
	end
	local character = player.Character
	if not character then
		return false
	end
	character:PivotTo(CFrame.new(roomEntryPoint(roomName)))
	print(string.format("[%s] %s → admin viaja a %s", Config.GameName, player.Name, roomName))
	return true
end

function WorldService.getZone(position: Vector3): string
	if position.Z >= WorldService._zoneDungeonDungeon2 then
		return "Dungeon2"
	end
	if position.Z >= WorldService._zoneLobbyDungeon then
		return "Dungeon"
	end
	return "Lobby"
end

-- Admin: reinicia la sala indicada (revive a todos sus enemigos y vuelve a bloquear el portal).
function WorldService.respawnRoom(roomName: string): number
	if not ROOM_CENTERS[roomName] then
		return 0
	end
	local count = EnemyService.respawnZone(roomName)
	refreshPortalsForZone(roomName)
	return count
end

function WorldService.init()
	local lighting = game:GetService("Lighting")
	lighting.ClockTime = 14.5
	lighting.Brightness = 2.5

	-- Cuando cae un enemigo se actualizan los carteles/estado de los portales de esa sala.
	EnemyService.onDefeated(function(entity: any)
		refreshPortalsForZone(entity.zone)
	end)

	-- LOBBY (pasillo inicial): 5 esqueletos y portal al Piso 1.
	local lobby = buildRoom("Lobby", Color3.fromRGB(40, 40, 56))
	local lobbyEntry = roomEntryPoint("Lobby")
	buildSpawn(lobby, Vector3.new(lobbyEntry.X, 0, lobbyEntry.Z))
	spawnRoomEnemies("Lobby", { "Skeleton", "Skeleton", "Skeleton", "Skeleton", "Skeleton" })
	local toDungeon = buildPortal(
		lobby,
		"PortalToDungeon",
		roomPortalPosition("Lobby"),
		"PORTAL → PISO 1",
		"Entra al Piso 1",
		Color3.fromRGB(175, 105, 255)
	)
	toDungeon.zone = "Lobby"
	connectPortal(toDungeon, roomEntryPoint("Dungeon"), "Piso 1")
	table.insert(portals, toDungeon)

	-- PISO 1 (Dungeon): tema Pixel Crawler dungeon, 5 orcos y portal al Piso 2.
	local dungeon = buildRoom("Dungeon", Color3.fromRGB(22, 34, 44))
	spawnRoomEnemies("Dungeon", { "Orc", "Orc", "Orc", "Orc", "Orc" })
	local toSecondFloor = buildPortal(
		dungeon,
		"PortalToSecondFloor",
		roomPortalPosition("Dungeon"),
		"PORTAL → PISO 2",
		"Entra al Piso 2",
		Color3.fromRGB(100, 220, 255)
	)
	toSecondFloor.zone = "Dungeon"
	connectPortal(toSecondFloor, roomEntryPoint("Dungeon2"), "Piso 2")
	table.insert(portals, toSecondFloor)

	-- PISO 2 (Dungeon2): por ahora usa el mismo tema que el Piso 1; 5 orcos.
	local dungeon2 = buildRoom("Dungeon2", Color3.fromRGB(22, 34, 44))
	spawnRoomEnemies("Dungeon2", { "Orc", "Orc", "Orc", "Orc", "Orc" })
	local toLobby = buildPortal(
		dungeon2,
		"PortalToLobby",
		roomPortalPosition("Dungeon2"),
		"PORTAL → LOBBY",
		"Vuelve al lobby",
		Color3.fromRGB(125, 230, 170)
	)
	toLobby.zone = "Dungeon2"
	connectPortal(toLobby, roomEntryPoint("Lobby"), "Lobby")
	table.insert(portals, toLobby)

	-- Estado inicial de los portales (todos bloqueados: hay enemigos en cada sala).
	for _, portal in portals do
		updatePortal(portal)
	end

	Players.PlayerRemoving:Connect(function(player)
		portalDebounce[player] = nil
		portalNoticeDebounce[player] = nil
	end)

	print(string.format("[%s] Lobby, Piso 1 y Piso 2 listos (5 enemigos por sala).", Config.GameName))
end

return WorldService
