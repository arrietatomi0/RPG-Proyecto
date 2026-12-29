-- Construye el mundo de la Torre:
--   * Lobby Seguro ("Ciudadela", sin enemigos, SpawnLocation y 3 portales a los pisos).
--   * Pisos temáticos de la Torre definidos en Shared/TowerFloors.luau:
--       - Piso 1 (Floor1): Pradera de los Caídos (el mapa que antes era la Lobby)
--       - Piso 2 (Floor2): Cripta Musgosa
--       - Piso 3 (Floor3): Caverna Abisal
-- Cada piso representa una dungeon independiente con su propia temática, enemigos,
-- jefe de piso, portal de retirada al Lobby y portal de victoria al completar la run.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local RoomTiles = require(ReplicatedStorage.Shared.RoomTiles)
local TowerFloors = require(ReplicatedStorage.Shared.TowerFloors)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local EnemyService = require(script.Parent.EnemyService)
local TowerService = require(script.Parent.TowerService)
local StatsService = require(script.Parent.StatsService)

local WorldService = {}

local TILE = RoomTiles.TileStuds
local WALL_HEIGHT_TILES = 3
local PORTAL_COOLDOWN = 1.6
local PORTAL_NOTICE_COOLDOWN = 1.2
local SPRITE_LIFT = 1 / (2 * math.cos(math.rad(Config.Camera.PitchDegrees)))

local ROOM_CENTERS: { [string]: Vector3 } = {
	Lobby = TowerFloors.Lobby.Center,
}
for _, floor in ipairs(TowerFloors.Floors) do
	ROOM_CENTERS[floor.Id] = floor.Center
end

local portalDebounce: { [Player]: number } = {}
local portalNoticeDebounce: { [Player]: number } = {}
local floorExitPortals: { any } = {}
local roomBounds: { [string]: any } = {}

local function roomTileCounts(roomName: string): (number, number)
	local room = RoomTiles.Rooms[roomName]
	local widthTiles = if room and room.Width then room.Width else 20
	local lengthTiles = if room and room.Length then room.Length else widthTiles
	return widthTiles, lengthTiles
end

local function roomDimensions(roomName: string): (number, number)
	local widthTiles, lengthTiles = roomTileCounts(roomName)
	return widthTiles * TILE, lengthTiles * TILE
end

local function computeBounds(roomName: string): any
	local center = ROOM_CENTERS[roomName] or Vector3.new(0, 0, 0)
	local width, length = roomDimensions(roomName)
	local pad = 3.2
	return {
		minX = center.X - width * 0.5 + pad,
		maxX = center.X + width * 0.5 - pad,
		minZ = center.Z - length * 0.5 + pad,
		maxZ = center.Z + length * 0.5 - pad,
	}
end

local function roomEntryPoint(roomName: string): Vector3
	local center = ROOM_CENTERS[roomName] or Vector3.new(0, 0, 0)
	local _, length = roomDimensions(roomName)
	local offsetFromSouth = if roomName == "Lobby" then 14 else 8
	return center + Vector3.new(0, 4, length * 0.5 - offsetFromSouth)
end

local function roomNorthPortalPosition(roomName: string, offsetX: number?): Vector3
	local center = ROOM_CENTERS[roomName] or Vector3.new(0, 0, 0)
	local _, length = roomDimensions(roomName)
	return center + Vector3.new(offsetX or 0, 0, -(length * 0.5 - 6.5))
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
	local _, lengthTiles = roomTileCounts(name)
	local width, length = roomDimensions(name)
	local halfWidth = width * 0.5
	local halfLength = length * 0.5
	local wallHeight = WALL_HEIGHT_TILES * TILE
	local thickness = TILE
	roomBounds[name] = computeBounds(name)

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

local function buildPortal(parent: Instance, name: string, position: Vector3, title: string, subtitle: string, color: Color3, compact: boolean?): any
	local padW = if compact then 5.5 else 8
	local pillarOffset = if compact then 3.4 else 4.8
	local pillarH = if compact then 7.2 else 9
	local pad = makePart({
		Name = name,
		Size = Vector3.new(padW, 0.6, padW),
		Position = position + Vector3.new(0, 0.3, 0),
		Color = color,
		Material = Enum.Material.Neon,
		Transparency = 0.25,
		CanCollide = false,
		Parent = parent,
	})

	local pillarColor = Color3.fromRGB(60, 55, 82)
	makePart({
		Name = name .. "PillarL",
		Size = Vector3.new(1.1, pillarH, 1.1),
		Position = position + Vector3.new(-pillarOffset, pillarH * 0.5, 0),
		Color = pillarColor,
		Material = Enum.Material.Slate,
		Parent = parent,
	})
	makePart({
		Name = name .. "PillarR",
		Size = Vector3.new(1.1, pillarH, 1.1),
		Position = position + Vector3.new(pillarOffset, pillarH * 0.5, 0),
		Color = pillarColor,
		Material = Enum.Material.Slate,
		Parent = parent,
	})
	local beam = makePart({
		Name = name .. "Beam",
		Size = Vector3.new(pillarOffset * 2 + 1.4, 1.1, 1.1),
		Position = position + Vector3.new(0, pillarH + 0.4, 0),
		Color = color,
		Material = Enum.Material.Neon,
		Parent = parent,
	})

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "PortalLabel"
	billboard.Size = if compact then UDim2.fromScale(10, 2.8) else UDim2.fromScale(12.5, 3.2)
	billboard.StudsOffset = Vector3.new(0, if compact then 3.8 else 4.5, 0)
	billboard.AlwaysOnTop = false
	billboard.LightInfluence = 0
	billboard.MaxDistance = 160
	billboard.Adornee = pad
	billboard.Parent = pad

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.BackgroundTransparency = 1
	titleLabel.Size = UDim2.fromScale(1, 0.46)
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
	subLabel.Position = UDim2.fromScale(0, 0.48)
	subLabel.Size = UDim2.fromScale(1, 0.34)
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
		locked = false,
	}
end

local function updateExitPortal(portal: any)
	local remaining = EnemyService.getAliveCount(portal.zone)
	local locked = remaining > 0
	portal.locked = locked
	portal.titleLabel.Text = portal.titleText
	if locked then
		portal.titleLabel.TextColor3 = Color3.fromRGB(165, 172, 195)
		portal.subtitleLabel.Text = string.format("Faltan %d enemigos", remaining)
		portal.subtitleLabel.TextColor3 = Color3.fromRGB(255, 175, 155)
		portal.pad.Transparency = 0.58
		portal.beam.Transparency = 0.62
	else
		portal.titleLabel.TextColor3 = portal.color
		portal.subtitleLabel.Text = portal.subtitle
		portal.subtitleLabel.TextColor3 = Color3.fromRGB(220, 255, 230)
		portal.pad.Transparency = 0.2
		portal.beam.Transparency = 0.05
	end
end

local function getPlayersInZone(zone: string): { Player }
	local list = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") and WorldService.getZone(root.Position) == zone then
			table.insert(list, player)
		end
	end
	return list
end

local function syncBossBarForPlayer(player: Player, targetZone: string)
	local boss = EnemyService.getBossInZone(targetZone)
	Remotes.get("BossState"):FireClient(player, {
		active = boss ~= nil,
		name = if boss then (boss.bossTitle or boss.displayName) else "",
		health = if boss then math.floor(boss.health + 0.5) else 0,
		maxHealth = if boss then math.floor(boss.maxHealth + 0.5) else 1,
		enraged = if boss then boss.enraged == true else false,
		zone = targetZone,
	})
end

local function refreshPortalsForZone(zone: string)
	local remaining = EnemyService.getAliveCount(zone)
	for _, portal in ipairs(floorExitPortals) do
		if portal.zone == zone then
			updateExitPortal(portal)
		end
	end
	local playersHere = getPlayersInZone(zone)
	for _, player in ipairs(playersHere) do
		TowerService.setPlayerZone(player, zone, remaining)
	end
	if remaining == 0 and #playersHere > 0 then
		TowerService.onFloorCleared(playersHere, zone)
	end
end

-- Reparte los enemigos temáticos y el Jefe de un Piso a lo largo del pasillo.
local function spawnRoomEncounter(roomName: string, encounter: { { kind: string, elite: boolean? } })
	local center = ROOM_CENTERS[roomName] or Vector3.new(0, 0, 0)
	local width, length = roomDimensions(roomName)
	local halfWidth = width * 0.5
	local halfLength = length * 0.5
	local bounds = roomBounds[roomName]
	local count = #encounter
	local xFactors = { -0.40, 0.40, -0.26, 0.26, -0.32, 0.0 }
	for index, spec in ipairs(encounter) do
		local frac = 0.20 + ((index - 1) / math.max(1, count - 1)) * 0.64
		local isBossKind = spec.kind == "SkeletonCaptain" or spec.kind == "BoneLord" or spec.kind == "OrcWarlord"
		local xFactor = if isBossKind then 0 else (xFactors[index] or (if index % 2 == 0 then 0.3 else -0.3))
		local x = center.X + xFactor * halfWidth
		local z = center.Z + halfLength - frac * length
		EnemyService.createEnemy(spec.kind, Vector3.new(x, 0, z), roomName, {
			Respawn = false,
			Elite = spec.elite == true,
			Bounds = bounds,
		})
	end
end

function WorldService.getZone(position: Vector3): string
	local bestZone = "Lobby"
	local bestDist = math.huge
	for zoneName, center in pairs(ROOM_CENTERS) do
		local dist = math.abs(position.Z - center.Z)
		if dist < bestDist then
			bestDist = dist
			bestZone = zoneName
		end
	end
	return bestZone
end

function WorldService.respawnRoom(roomName: string): number
	if not ROOM_CENTERS[roomName] or roomName == "Lobby" then
		return 0
	end
	TowerService.markFloorActive(roomName)
	local count = EnemyService.respawnZone(roomName)
	refreshPortalsForZone(roomName)
	return count
end

-- Inicia una Run en un piso (o regresa al Lobby seguro).
-- Si el piso está vacío de jugadores y tenía enemigos muertos, se reinicia fresco para la nueva Run.
function WorldService.teleportPlayerToRoom(player: Player, roomName: string, skipUnlockCheck: boolean?): boolean
	if not ROOM_CENTERS[roomName] then
		return false
	end
	local floorDef = TowerFloors.get(roomName)
	if floorDef and not floorDef.IsSafeZone and not skipUnlockCheck then
		if not TowerService.isFloorUnlocked(player, roomName) then
			Remotes.get("CombatFeedback"):FireClient(player, {
				kind = "notice",
				message = string.format("🔒 Completa el Piso %d para desbloquear %s", (floorDef.FloorNumber or 2) - 1, floorDef.Name),
			})
			return false
		end
	end

	local character = player.Character
	if not character then
		return false
	end

	if floorDef and not floorDef.IsSafeZone then
		local existingPlayers = getPlayersInZone(roomName)
		local otherPlayersHere = false
		for _, p in ipairs(existingPlayers) do
			if p ~= player then
				otherPlayersHere = true
				break
			end
		end
		-- Nueva Run limpia si no hay otro jugador combatiendo en el piso (o si ya estaba limpio).
		local totalExpected = #(floorDef.Encounter or {})
		if (not otherPlayersHere and EnemyService.getAliveCount(roomName) < totalExpected) or EnemyService.getAliveCount(roomName) == 0 then
			WorldService.respawnRoom(roomName)
		end
		-- Curar al 100% al comenzar una nueva Run de piso.
		StatsService.recompute(player, true)
	end

	character:PivotTo(CFrame.new(roomEntryPoint(roomName)))
	local alive = EnemyService.getAliveCount(roomName)
	TowerService.setPlayerZone(player, roomName, alive, if roomName == "Lobby" then "entered_lobby" else "started_run")
	syncBossBarForPlayer(player, roomName)

	if floorDef and not floorDef.IsSafeZone then
		Remotes.get("CombatFeedback"):FireClient(player, {
			kind = "notice",
			message = string.format("⚔ RUN INICIADA · %s: %s", floorDef.Name, floorDef.Theme),
		})
	end
	return true
end

function WorldService.sendPlayerToLobby(player: Player)
	WorldService.teleportPlayerToRoom(player, "Lobby", true)
end

-- Conecta un portal del Lobby hacia un Piso de la Torre.
local function connectLobbyFloorPortal(portal: any, floorDef: any)
	portal.pad.Touched:Connect(function(hit: BasePart)
		local character = hit.Parent
		if not character then return end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 then return end
		local player = Players:GetPlayerFromCharacter(character)
		if not player then return end

		local now = os.clock()
		if not TowerService.isFloorUnlocked(player, floorDef.Id) then
			if (portalNoticeDebounce[player] or 0) <= now then
				portalNoticeDebounce[player] = now + PORTAL_NOTICE_COOLDOWN
				Remotes.get("CombatFeedback"):FireClient(player, {
					kind = "notice",
					message = string.format("🔒 Completa el Piso %d para entrar a %s (%s)", (floorDef.FloorNumber or 2) - 1, floorDef.Name, floorDef.Theme),
				})
			end
			return
		end
		if (portalDebounce[player] or 0) > now then return end
		portalDebounce[player] = now + PORTAL_COOLDOWN

		WorldService.teleportPlayerToRoom(player, floorDef.Id, true)
		print(string.format("[%s] %s inició Run -> %s (%s)", Config.GameName, player.Name, floorDef.Name, floorDef.Theme))
	end)
end

-- Conecta el portal de salida al final de un Piso (se abre al limpiar todos los enemigos).
local function connectFloorExitPortal(portal: any, targetRoom: string, targetLabel: string)
	portal.pad.Touched:Connect(function(hit: BasePart)
		local character = hit.Parent
		if not character then return end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 then return end
		local player = Players:GetPlayerFromCharacter(character)
		if not player then return end

		local now = os.clock()
		local remaining = EnemyService.getAliveCount(portal.zone)
		if remaining > 0 then
			if (portalNoticeDebounce[player] or 0) <= now then
				portalNoticeDebounce[player] = now + PORTAL_NOTICE_COOLDOWN
				Remotes.get("CombatFeedback"):FireClient(player, {
					kind = "notice",
					message = string.format("Portal sellado: faltan %d enemigos en el piso", remaining),
				})
			end
			return
		end
		if (portalDebounce[player] or 0) > now then return end
		portalDebounce[player] = now + PORTAL_COOLDOWN

		WorldService.teleportPlayerToRoom(player, targetRoom, true)
		print(string.format("[%s] %s → %s", Config.GameName, player.Name, targetLabel))
	end)
end

-- Conecta un portal de retirada siempre abierto hacia el Lobby seguro.
local function connectReturnPortal(portal: any)
	portal.pad.Touched:Connect(function(hit: BasePart)
		local character = hit.Parent
		if not character then return end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 then return end
		local player = Players:GetPlayerFromCharacter(character)
		if not player then return end

		local now = os.clock()
		if (portalDebounce[player] or 0) > now then return end
		portalDebounce[player] = now + PORTAL_COOLDOWN
		WorldService.sendPlayerToLobby(player)
	end)
end

function WorldService.init()
	local lighting = game:GetService("Lighting")
	lighting.ClockTime = 14.5
	lighting.Brightness = 2.5

	EnemyService.onDefeated(function(entity: any)
		refreshPortalsForZone(entity.zone)
	end)

	-- 1) NUEVO LOBBY SEGURO APARTE (sin enemigos, con 3 portales hacia los Pisos de la Torre).
	local lobby = buildRoom("Lobby", TowerFloors.Lobby.WallColor)
	local lobbyEntry = roomEntryPoint("Lobby")
	buildSpawn(lobby, Vector3.new(lobbyEntry.X, 0, lobbyEntry.Z))

	local portalOffsets = { -19.2, 0, 19.2 }
	for idx, floor in ipairs(TowerFloors.Floors) do
		local xOff = portalOffsets[idx] or ((idx - 2) * 19.2)
		local sub = if floor.FloorNumber == 1
			then floor.Theme .. " (Abierto)"
			else floor.Theme .. string.format(" (Desbloquea en Piso %d)", floor.FloorNumber - 1)
		local p = buildPortal(
			lobby,
			"PortalTo" .. floor.Id,
			roomNorthPortalPosition("Lobby", xOff),
			string.upper(floor.Name),
			sub,
			floor.AccentColor,
			true
		)
		connectLobbyFloorPortal(p, floor)
	end

	-- 2) CONSTRUIR TODOS LOS PISOS DE LA TORRE (Floor1 = antigua Lobby, Floor2, Floor3).
	for _, floor in ipairs(TowerFloors.Floors) do
		local roomModel = buildRoom(floor.Id, floor.WallColor)
		spawnRoomEncounter(floor.Id, floor.Encounter)

		-- Portal de retirada en la entrada sur (lateral oeste) para regresar al Lobby en cualquier momento.
		local entry = roomEntryPoint(floor.Id)
		local retreat = buildPortal(
			roomModel,
			"ReturnToLobby_" .. floor.Id,
			Vector3.new(entry.X - 18, 0, entry.Z + 1),
			"⌂ LOBBY",
			"Volver a la Ciudadela",
			Color3.fromRGB(120, 200, 255),
			true
		)
		connectReturnPortal(retreat)

		-- Portal de victoria al final norte del pasillo.
		local nextId = floor.NextFloor or "Lobby"
		local nextFloorDef = TowerFloors.get(nextId)
		local title = if floor.NextFloor and nextFloorDef
			then "PORTAL → " .. string.upper(nextFloorDef.Name)
			else "★ VOLVER AL LOBBY"
		local subtitle = if floor.NextFloor and nextFloorDef
			then "Avanzar a " .. nextFloorDef.Theme
			else "¡Torre completada! Regresar"
		local color = if floor.NextFloor and nextFloorDef
			then nextFloorDef.AccentColor
			else Color3.fromRGB(255, 210, 95)

		local exitPortal = buildPortal(
			roomModel,
			"ExitPortal_" .. floor.Id,
			roomNorthPortalPosition(floor.Id, 0),
			title,
			subtitle,
			color,
			false
		)
		exitPortal.zone = floor.Id
		connectFloorExitPortal(exitPortal, nextId, if nextFloorDef then nextFloorDef.Name else "Lobby")
		table.insert(floorExitPortals, exitPortal)
	end

	for _, portal in ipairs(floorExitPortals) do
		updateExitPortal(portal)
	end

	Players.PlayerRemoving:Connect(function(player)
		portalDebounce[player] = nil
		portalNoticeDebounce[player] = nil
	end)

	print(string.format("[%s] Lobby seguro + Torre de %d Pisos temáticos listos.", Config.GameName, #TowerFloors.Floors))
end

return WorldService
