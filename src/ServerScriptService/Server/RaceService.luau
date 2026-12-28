-- Servidor: dueño del sistema de razas, giros y del cartel de raza sobre el personaje.
-- Las probabilidades y los datos de cada raza viven en ReplicatedStorage.Shared.Races.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Races = require(ReplicatedStorage.Shared.Races)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local RaceService = {}

-- data[Player] = { raceId = string, spins = number, lastRollRollback? }
local data: { [Player]: any } = {}

local function sendState(player: Player, event: string, extra: { [string]: any }?)
	local entry = data[player]
	if not entry or not player.Parent then
		return
	end
	local payload: { [string]: any } = {
		event = event,
		raceId = entry.raceId,
		spins = entry.spins,
	}
	local race = Races.get(entry.raceId)
	if race then
		payload.rarityId = race.Rarity
	end
	if extra then
		for key, value in extra do
			payload[key] = value
		end
	end
	Remotes.get("RaceState"):FireClient(player, payload)
end

-- Sorteo de dos pasos: primero rareza (1..100), luego raza dentro de la rareza (1..100).
local function rollRaceId(): string
	local rarityRoll = math.random(1, 100)
	local cumulative = 0
	local rarityId = "Comun"
	for _, rarity in Races.Rarities do
		cumulative += rarity.Percent
		if rarityRoll <= cumulative then
			rarityId = rarity.Id
			break
		end
	end

	local raceRoll = math.random(1, 100)
	cumulative = 0
	local chosenId = "Humano"
	for _, race in Races.byRarity(rarityId) do
		cumulative += race.PercentInRarity
		if raceRoll <= cumulative then
			chosenId = race.Id
			break
		end
	end
	return chosenId
end

-- Muestra el nombre de la raza actual arriba de la cabeza, sin cambiar la apariencia.
local function updateRaceBillboard(player: Player, character: Model?)
	local char = character or player.Character
	if not char then
		return
	end
	local attachPart = char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Head")
	if not attachPart or not attachPart:IsA("BasePart") then
		attachPart = char:WaitForChild("HumanoidRootPart", 3) :: BasePart?
	end
	if not attachPart or not attachPart:IsA("BasePart") then
		return
	end

	local old = attachPart:FindFirstChild("RaceBillboard")
	if old then
		old:Destroy()
	end

	local entry = data[player]
	local race = entry and Races.get(entry.raceId)
	if not race then
		return
	end
	local rarity = Races.getRarity(race.Rarity)

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "RaceBillboard"
	-- Tamaño fijo en studs: el cartel escala con el zoom igual que el personaje.
	billboard.Size = UDim2.fromScale(13, 2.4)
	billboard.StudsOffset = Vector3.new(0, 3.8, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 150
	billboard.Adornee = attachPart
	billboard.Parent = attachPart

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "RaceName"
	nameLabel.BackgroundTransparency = 1
	nameLabel.Size = UDim2.fromScale(1, 0.42)
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextScaled = true
	nameLabel.TextColor3 = rarity and rarity.Color or Color3.fromRGB(255, 255, 255)
	nameLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	nameLabel.TextStrokeTransparency = 0.2
	nameLabel.Text = race.Name
	nameLabel.Parent = billboard

	local rarityLabel = Instance.new("TextLabel")
	rarityLabel.Name = "RarityName"
	rarityLabel.BackgroundTransparency = 1
	rarityLabel.Position = UDim2.fromScale(0, 0.46)
	rarityLabel.Size = UDim2.fromScale(1, 0.3)
	rarityLabel.Font = Enum.Font.GothamMedium
	rarityLabel.TextScaled = true
	rarityLabel.TextColor3 = Color3.fromRGB(230, 232, 240)
	rarityLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	rarityLabel.TextStrokeTransparency = 0.4
	rarityLabel.Text = rarity and rarity.Name or ""
	rarityLabel.Parent = billboard
end

-- Ejecuta la ruleta con un resultado ya decidido (normal o forzado por admin).
local function runRoll(player: Player, entry: any, rolledId: string)
	local previousId = entry.raceId
	local duration = Config.Race.RollAnimationTime
	entry.rolling = true

	local rolledRace = Races.get(rolledId)
	local rarity = rolledRace and Races.getRarity(rolledRace.Rarity)
	-- Enviar el resultado ya decidido para que la cinta centre exactamente esa raza.
	sendState(player, "rolling", {
		duration = duration,
		rolledRaceId = rolledId,
		rolledRaceName = rolledRace and rolledRace.Name or rolledId,
		rolledRarityId = rolledRace and rolledRace.Rarity,
		rolledRarityName = rarity and rarity.Name,
	})

	task.delay(duration, function()
		if not player.Parent or data[player] ~= entry then
			return
		end
		entry.raceId = rolledId
		entry.rolling = false

		local rolledRace = Races.get(rolledId)
		local rarity = rolledRace and Races.getRarity(rolledRace.Rarity)
		updateRaceBillboard(player)

		sendState(player, "rolled", {
			previousRaceId = previousId,
			rolledRaceId = rolledId,
			rolledRaceName = rolledRace and rolledRace.Name or rolledId,
			rolledRarityId = rolledRace and rolledRace.Rarity,
			rolledRarityName = rarity and rarity.Name,
		})
	end)
end

local function onRollRequest(player: Player, confirmReplace: any)
	local entry = data[player]
	if not entry then
		return
	end

	if entry.rolling then
		return
	end

	local currentRace = Races.get(entry.raceId)
	local currentRarity = currentRace and currentRace.Rarity or "Comun"
	local isHighRarity = currentRarity == "Legendaria" or currentRarity == "Secreta"

	if Config.Race.ConfirmHighRarity and isHighRarity and confirmReplace ~= true then
		sendState(player, "confirm_required", {
			currentRaceName = currentRace and currentRace.Name or entry.raceId,
			currentRarityName = (Races.getRarity(currentRarity) or {}).Name or currentRarity,
		})
		return
	end

	if entry.spins < 1 then
		sendState(player, "error", { message = "No te quedan giros. Derrota muñecos de práctica para ganar más." })
		return
	end

	entry.spins -= 1
	runRoll(player, entry, rollRaceId())
end

-- Funciones para el menú de admin (solo acceso autorizado en AdminService).
function RaceService.grantSpins(player: Player, amount: number)
	local entry = data[player]
	if not entry then
		return
	end
	entry.spins = math.max(0, entry.spins + math.floor(amount))
	sendState(player, "spin_earned", {
		message = string.format("ADMIN: +%d giros", math.floor(amount)),
	})
end

function RaceService.forceRoll(player: Player, rarityId: string): boolean
	local entry = data[player]
	if not entry or entry.rolling or not Races.getRarity(rarityId) then
		return false
	end
	local pool = Races.byRarity(rarityId)
	if #pool == 0 then
		return false
	end

	-- Tirada interna dentro de la rareza elegida (1..100 con sus pesos).
	local raceRoll = math.random(1, 100)
	local cumulative = 0
	local chosen = pool[#pool]
	for _, race in pool do
		cumulative += race.PercentInRarity
		if raceRoll <= cumulative then
			chosen = race
			break
		end
	end

	runRoll(player, entry, chosen.Id)
	return true
end

function RaceService.setupPlayer(player: Player)
	data[player] = {
		raceId = "Humano", -- Raza inicial por defecto; texto visible sobre el personaje.
		spins = Config.Race.StartingSpins,
		rolling = false,
	}
	updateRaceBillboard(player)
	sendState(player, "init")
end

function RaceService.onCharacterAdded(player: Player, character: Model)
	updateRaceBillboard(player, character)
end

function RaceService.onDummyDefeated(player: Player)
	local entry = data[player]
	if not entry then
		return
	end
	entry.spins += Config.Race.SpinRewardPerDummy
	sendState(player, "spin_earned", {
		message = "+1 giro por derrotar un muñeco de práctica",
	})
end

function RaceService.removePlayer(player: Player)
	data[player] = nil
end

function RaceService.start()
	local ok, message = Races.validate()
	if not ok then
		warn("[RaceService] Tabla de razas inválida:", message)
	end

	Remotes.get("RollRace").OnServerEvent:Connect(onRollRequest)

	Players.PlayerAdded:Connect(function(player)
		RaceService.setupPlayer(player)
		player.CharacterAdded:Connect(function(character)
			RaceService.onCharacterAdded(player, character)
		end)
	end)
	for _, player in Players:GetPlayers() do
		RaceService.setupPlayer(player)
		player.CharacterAdded:Connect(function(character)
			RaceService.onCharacterAdded(player, character)
		end)
	end

	Players.PlayerRemoving:Connect(function(player)
		RaceService.removePlayer(player)
	end)
end

return RaceService
