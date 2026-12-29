-- Servidor: dueño del sistema de razas, giros, garantía (pity), colección,
-- historial de tiradas, compra de giros con oro y cartel sobre el personaje.
-- Todo el estado persistente vive en ProfileService.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Races = require(ReplicatedStorage.Shared.Races)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ProfileService = require(script.Parent.ProfileService)
local EconomyService = require(script.Parent.EconomyService)

local RaceService = {}

local rollingPlayers: { [Player]: boolean } = {}
local onRaceChangedCallbacks: { (Player, string, number) -> () } = {}

function RaceService.onRaceChanged(fn: (Player, string, number) -> ())
	table.insert(onRaceChangedCallbacks, fn)
end

local function countCollection(collection: { [string]: boolean }?): number
	local n = 0
	if type(collection) == "table" then
		for _, v in pairs(collection) do
			if v then
				n += 1
			end
		end
	end
	return n
end

local function pityRemaining(profile: any): { [string]: number }
	local remaining: { [string]: number } = {}
	local state = profile.pity or {}
	for _, rarity in Races.Rarities do
		local misses = state[rarity.Id] or 0
		remaining[rarity.Id] = math.max(1, rarity.GuaranteeRolls - misses)
	end
	return remaining
end

local function sendState(player: Player, event: string, extra: { [string]: any }?)
	if not player.Parent then
		return
	end
	local profile = ProfileService.get(player)
	player:SetAttribute("RaceId", profile.raceId or "Humano")

	local payload: { [string]: any } = {
		event = event,
		raceId = profile.raceId,
		spins = profile.spins,
		pity = pityRemaining(profile),
		collection = profile.raceCollection or { Humano = true },
		history = profile.rollHistory or {},
		totalRolls = profile.totalRolls or 0,
		spinCost = Config.Economy.SpinGoldCost,
	}
	local race = Races.get(profile.raceId)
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

local function pickRarity(profile: any): string
	local pity = profile.pity or {}
	local forcedRarity: string? = nil
	for _, rarity in Races.Rarities do
		local misses = pity[rarity.Id] or 0
		if misses >= rarity.GuaranteeRolls - 1 then
			forcedRarity = rarity.Id
		end
	end
	if forcedRarity then
		return forcedRarity
	end

	local rarityRoll = math.random() * 100
	local cumulative = 0
	for _, rarity in Races.Rarities do
		cumulative += rarity.Percent
		if rarityRoll < cumulative then
			return rarity.Id
		end
	end
	return "Comun"
end

local function pickRaceId(rarityId: string): string
	local pool = Races.byRarity(rarityId)
	local chosenId = if #pool > 0 then pool[#pool].Id else "Humano"
	local raceRoll = math.random() * 100
	local cumulative = 0
	for _, race in pool do
		cumulative += race.PercentInRarity
		if raceRoll < cumulative then
			chosenId = race.Id
			break
		end
	end
	return chosenId
end

local function applyPityResult(profile: any, rarityId: string)
	profile.pity = profile.pity or {}
	local wonRank = Races.rarityRank(rarityId)
	for _, rarity in Races.Rarities do
		if wonRank >= Races.rarityRank(rarity.Id) then
			profile.pity[rarity.Id] = 0
		else
			profile.pity[rarity.Id] = (profile.pity[rarity.Id] or 0) + 1
		end
	end
end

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

	local profile = ProfileService.get(player)
	local race = Races.get(profile.raceId)
	if not race then
		return
	end
	local rarity = Races.getRarity(race.Rarity)

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "RaceBillboard"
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

local function runRoll(player: Player, rolledId: string)
	local profile = ProfileService.get(player)
	local previousId = profile.raceId
	local duration = Config.Race.RollAnimationTime
	rollingPlayers[player] = true

	local rolledRace = Races.get(rolledId)
	local rarity = rolledRace and Races.getRarity(rolledRace.Rarity)
	sendState(player, "rolling", {
		duration = duration,
		rolledRaceId = rolledId,
		rolledRaceName = rolledRace and rolledRace.Name or rolledId,
		rolledRarityId = rolledRace and rolledRace.Rarity,
		rolledRarityName = rarity and rarity.Name,
	})

	task.delay(duration, function()
		if not player.Parent then
			rollingPlayers[player] = nil
			return
		end
		local liveProfile = ProfileService.get(player)
		liveProfile.raceId = rolledId
		liveProfile.totalRolls = (liveProfile.totalRolls or 0) + 1
		liveProfile.raceCollection = liveProfile.raceCollection or {}
		local isNewDiscovery = not liveProfile.raceCollection[rolledId]
		liveProfile.raceCollection[rolledId] = true

		liveProfile.rollHistory = liveProfile.rollHistory or {}
		table.insert(liveProfile.rollHistory, 1, {
			raceId = rolledId,
			rarityId = rolledRace and rolledRace.Rarity or "Comun",
		})
		while #liveProfile.rollHistory > 10 do
			table.remove(liveProfile.rollHistory)
		end

		if rolledRace then
			applyPityResult(liveProfile, rolledRace.Rarity)
		end
		ProfileService.markDirty(player)
		rollingPlayers[player] = nil
		updateRaceBillboard(player)

		local discoveredCount = countCollection(liveProfile.raceCollection)
		for _, fn in ipairs(onRaceChangedCallbacks) do
			fn(player, rolledId, discoveredCount)
		end

		sendState(player, "rolled", {
			previousRaceId = previousId,
			rolledRaceId = rolledId,
			rolledRaceName = rolledRace and rolledRace.Name or rolledId,
			rolledRarityId = rolledRace and rolledRace.Rarity,
			rolledRarityName = rarity and rarity.Name,
			isNewDiscovery = isNewDiscovery,
		})
	end)
end

local function onRollRequest(player: Player, confirmReplace: any)
	if rollingPlayers[player] then
		return
	end
	local profile = ProfileService.get(player)
	local currentRace = Races.get(profile.raceId)
	local currentRarity = currentRace and currentRace.Rarity or "Comun"
	local isHighRarity = currentRarity == "Legendaria" or currentRarity == "Secreta"

	if Config.Race.ConfirmHighRarity and isHighRarity and confirmReplace ~= true then
		sendState(player, "confirm_required", {
			currentRaceName = currentRace and currentRace.Name or profile.raceId,
			currentRarityName = (Races.getRarity(currentRarity) or {}).Name or currentRarity,
		})
		return
	end

	if (profile.spins or 0) < 1 then
		sendState(player, "error", { message = "No te quedan giros. Sube de nivel o compra con oro." })
		return
	end

	profile.spins -= 1
	ProfileService.markDirty(player)
	runRoll(player, pickRaceId(pickRarity(profile)))
end

local function onBuySpin(player: Player)
	if rollingPlayers[player] then
		return
	end
	local cost = Config.Economy.SpinGoldCost
	if not EconomyService.spendGold(player, cost, "buy_spin") then
		sendState(player, "error", {
			message = string.format("Necesitas %d de oro para comprar un giro.", cost),
		})
		return
	end
	local profile = ProfileService.get(player)
	profile.spins = (profile.spins or 0) + 1
	ProfileService.markDirty(player)
	sendState(player, "spin_earned", {
		message = string.format("+1 giro comprado por %d de oro", cost),
	})
end

function RaceService.getRaceId(player: Player): string
	local profile = ProfileService.get(player)
	return profile.raceId or "Humano"
end

function RaceService.grantSpins(player: Player, amount: number, sourceText: string?)
	local profile = ProfileService.get(player)
	local add = math.floor(amount)
	profile.spins = math.max(0, (profile.spins or 0) + add)
	ProfileService.markDirty(player)
	sendState(player, "spin_earned", {
		message = sourceText or string.format("+%d giro%s", add, if add == 1 then "" else "s"),
	})
end

function RaceService.forceRoll(player: Player, rarityId: string): boolean
	if rollingPlayers[player] or not Races.getRarity(rarityId) then
		return false
	end
	local pool = Races.byRarity(rarityId)
	if #pool == 0 then
		return false
	end
	runRoll(player, pickRaceId(rarityId))
	return true
end

function RaceService.setupPlayer(player: Player)
	rollingPlayers[player] = nil
	updateRaceBillboard(player)
	sendState(player, "init")
end

function RaceService.onCharacterAdded(player: Player, character: Model)
	updateRaceBillboard(player, character)
end

function RaceService.onDummyDefeated(player: Player)
	local reward = Config.Race.SpinRewardPerDummy or 0
	if reward <= 0 then
		return
	end
	RaceService.grantSpins(player, reward, string.format("+%d giro por derrotar un enemigo", reward))
end

function RaceService.onLevelUp(player: Player, levelsGained: number)
	local perLevel = Config.Race.SpinRewardPerLevel or 0
	local reward = perLevel * math.max(1, math.floor(levelsGained))
	if reward <= 0 then
		return
	end
	RaceService.grantSpins(
		player,
		reward,
		string.format("+%d giro%s por subir de nivel", reward, if reward == 1 then "" else "s")
	)
end

function RaceService.removePlayer(player: Player)
	rollingPlayers[player] = nil
end

function RaceService.start()
	local ok, message = Races.validate()
	if not ok then
		warn("[RaceService] Tabla de razas inválida:", message)
	end

	Remotes.get("RollRace").OnServerEvent:Connect(onRollRequest)
	Remotes.get("BuySpin").OnServerEvent:Connect(onBuySpin)

	Remotes.get("RequestRace").OnServerEvent:Connect(function(player: Player)
		sendState(player, "sync")
	end)
end

return RaceService
