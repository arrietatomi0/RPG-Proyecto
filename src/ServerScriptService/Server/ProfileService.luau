-- Persistencia segura con DataStoreService (perfiles con versionado, migración,
-- reintentos, auto-guardado y cierre limpio con BindToClose).
-- Si el acceso a Studio API Services está desactivado en pruebas locales, degrada
-- automáticamente a perfil en memoria sin romper ninguna mecánica.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Races = require(ReplicatedStorage.Shared.Races)
local SkillTrees = require(ReplicatedStorage.Shared.SkillTrees)
local Items = require(ReplicatedStorage.Shared.Items)

local ProfileService = {}

local STORE_NAME = "RpgGacha_PlayerProfiles_v1"
local SCHEMA_VERSION = 1
local AUTOSAVE_INTERVAL = 90
local MAX_RETRIES = 3

local dataStore: DataStore? = nil
local storeAvailable = false
local profiles: { [Player]: any } = {}
local dirty: { [Player]: boolean } = {}
local loadedSignals: { [Player]: boolean } = {}

local function newPity(): { [string]: number }
	local pity: { [string]: number } = {}
	for _, rarity in Races.Rarities do
		pity[rarity.Id] = 0
	end
	return pity
end

local function createDefaultProfile(): any
	local learned: { [string]: { [string]: boolean } } = {}
	local order: { [string]: { string } } = {}
	for classId in SkillTrees.Trees do
		learned[classId] = {}
		order[classId] = {}
	end
	return {
		version = SCHEMA_VERSION,
		classId = nil,
		level = 1,
		xp = 0,
		skillPoints = Config.Experience.StartingSkillPoints,
		learned = learned,
		order = order,
		elements = {},
		raceId = "Humano",
		spins = Config.Race.StartingSpins,
		pity = newPity(),
		raceCollection = { Humano = true },
		rollHistory = {},
		totalRolls = 0,
		gold = Config.Economy.StartingGold,
		inventory = {},
		equipment = {},
		nextUid = 0,
		highestFloorCleared = 0,
		quests = {},
		stats = {
			kills = 0,
			bossKills = 0,
			eliteKills = 0,
			floorsCleared = 0,
		},
	}
end

-- Limpia y migra cualquier tabla cargada de DataStore para garantizar integridad
-- y evitar datos corruptos o claves obsoletas.
local function sanitizeProfile(raw: any): any
	local def = createDefaultProfile()
	if type(raw) ~= "table" then
		return def
	end

	-- Migraciones futuras: if (raw.version or 0) < 2 then ... end
	def.version = SCHEMA_VERSION

	if type(raw.classId) == "string" and SkillTrees.get(raw.classId) then
		def.classId = raw.classId
	end
	if type(raw.level) == "number" then
		def.level = math.clamp(math.floor(raw.level), 1, Config.Experience.MaxLevel)
	end
	if type(raw.xp) == "number" then
		def.xp = math.max(0, math.floor(raw.xp))
	end
	if type(raw.skillPoints) == "number" then
		def.skillPoints = math.max(0, math.floor(raw.skillPoints))
	end

	if type(raw.learned) == "table" then
		for classId in SkillTrees.Trees do
			local srcSet = raw.learned[classId]
			if type(srcSet) == "table" then
				for nodeId, val in pairs(srcSet) do
					if val == true and SkillTrees.getNode(classId, nodeId) then
						def.learned[classId][nodeId] = true
					end
				end
			end
		end
	end
	if type(raw.order) == "table" then
		for classId in SkillTrees.Trees do
			local srcOrder = raw.order[classId]
			if type(srcOrder) == "table" then
				for _, nodeId in ipairs(srcOrder) do
					if type(nodeId) == "string" and def.learned[classId][nodeId] then
						table.insert(def.order[classId], nodeId)
					end
				end
			end
		end
	end
	if type(raw.elements) == "table" then
		for classId, elem in pairs(raw.elements) do
			if SkillTrees.get(classId) and type(elem) == "string" and SkillTrees.getElement(elem) then
				def.elements[classId] = elem
			end
		end
	end

	if type(raw.raceId) == "string" and Races.get(raw.raceId) then
		def.raceId = raw.raceId
	end
	if type(raw.spins) == "number" then
		def.spins = math.max(0, math.floor(raw.spins))
	end
	if type(raw.pity) == "table" then
		for _, rarity in Races.Rarities do
			local v = raw.pity[rarity.Id]
			if type(v) == "number" then
				def.pity[rarity.Id] = math.max(0, math.floor(v))
			end
		end
	end
	if type(raw.raceCollection) == "table" then
		for raceId, unlocked in pairs(raw.raceCollection) do
			if unlocked == true and Races.get(raceId) then
				def.raceCollection[raceId] = true
			end
		end
	end
	def.raceCollection[def.raceId] = true
	if type(raw.rollHistory) == "table" then
		for i = 1, math.min(12, #raw.rollHistory) do
			local entry = raw.rollHistory[i]
			if type(entry) == "table" and type(entry.raceId) == "string" and Races.get(entry.raceId) then
				table.insert(def.rollHistory, {
					raceId = entry.raceId,
					rarityId = tostring(entry.rarityId or "Comun"),
				})
			end
		end
	end
	if type(raw.totalRolls) == "number" then
		def.totalRolls = math.max(0, math.floor(raw.totalRolls))
	end

	if type(raw.gold) == "number" then
		def.gold = math.max(0, math.floor(raw.gold))
	end

	local maxUid = 0
	if type(raw.inventory) == "table" then
		for _, item in ipairs(raw.inventory) do
			if #def.inventory >= Items.SlotCount then
				break
			end
			if type(item) == "table" and type(item.itemId) == "string" and Items.get(item.itemId) then
				local uid = math.max(1, math.floor(tonumber(item.uid) or (maxUid + 1)))
				maxUid = math.max(maxUid, uid)
				local lvl = math.clamp(math.floor(tonumber(item.level) or 0), 0, Config.Economy.MaxUpgradeLevel)
				table.insert(def.inventory, { uid = uid, itemId = item.itemId, level = lvl })
			end
		end
	end
	if type(raw.equipment) == "table" then
		local validSlots = { Helmet = true, Chest = true, Pants = true, Gloves = true, Boots = true, Weapon = true }
		for slot, item in pairs(raw.equipment) do
			if validSlots[slot] and type(item) == "table" and type(item.itemId) == "string" then
				local itemDef = Items.get(item.itemId)
				if itemDef and itemDef.Slot == slot then
					local uid = math.max(1, math.floor(tonumber(item.uid) or (maxUid + 1)))
					maxUid = math.max(maxUid, uid)
					local lvl = math.clamp(math.floor(tonumber(item.level) or 0), 0, Config.Economy.MaxUpgradeLevel)
					def.equipment[slot] = { uid = uid, itemId = item.itemId, level = lvl }
				end
			end
		end
	end
	def.nextUid = math.max(maxUid, math.floor(tonumber(raw.nextUid) or 0))
	if type(raw.highestFloorCleared) == "number" then
		def.highestFloorCleared = math.max(0, math.floor(raw.highestFloorCleared))
	end

	if type(raw.quests) == "table" then
		for questId, qState in pairs(raw.quests) do
			if type(questId) == "string" and type(qState) == "table" then
				def.quests[questId] = {
					progress = math.max(0, math.floor(tonumber(qState.progress) or 0)),
					claimed = qState.claimed == true,
					completions = math.max(0, math.floor(tonumber(qState.completions) or 0)),
				}
			end
		end
	end

	if type(raw.stats) == "table" then
		for key in pairs(def.stats) do
			if type(raw.stats[key]) == "number" then
				def.stats[key] = math.max(0, math.floor(raw.stats[key]))
			end
		end
	end

	return def
end

local function keyFor(player: Player): string
	return "player_" .. tostring(player.UserId)
end

function ProfileService.init()
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok and result then
		dataStore = result
		storeAvailable = true
	else
		storeAvailable = false
		warn("[ProfileService] DataStore no disponible (modo memoria local):", tostring(result))
	end

	-- Auto-guardado periódico de perfiles modificados.
	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_INTERVAL)
			for player, isDirty in pairs(dirty) do
				if isDirty and player.Parent and profiles[player] then
					ProfileService.savePlayer(player)
				end
			end
		end
	end)

	-- Guardado limpio al cerrar el servidor.
	game:BindToClose(function()
		for _, player in ipairs(Players:GetPlayers()) do
			if profiles[player] then
				ProfileService.savePlayer(player)
			end
		end
	end)
end

function ProfileService.loadPlayer(player: Player): any
	if profiles[player] then
		return profiles[player]
	end
	local loadedData: any = nil
	if storeAvailable and dataStore and player.UserId > 0 then
		for attempt = 1, MAX_RETRIES do
			local ok, result = pcall(function()
				return (dataStore :: DataStore):GetAsync(keyFor(player))
			end)
			if ok then
				loadedData = result
				break
			else
				if attempt == 1 and RunService:IsStudio() then
					-- En Studio sin "Enable Studio Access to API Services" falla al instante.
					storeAvailable = false
					warn("[ProfileService] DataStore deshabilitado en Studio; usando guardado en memoria.")
					break
				end
				warn(string.format("[ProfileService] Reintento %d al cargar %s: %s", attempt, player.Name, tostring(result)))
				task.wait(0.6 * attempt)
			end
		end
	end

	local profile = sanitizeProfile(loadedData)
	profiles[player] = profile
	dirty[player] = false
	loadedSignals[player] = true
	return profile
end

function ProfileService.get(player: Player): any
	if not profiles[player] then
		return ProfileService.loadPlayer(player)
	end
	return profiles[player]
end

function ProfileService.isLoaded(player: Player): boolean
	return loadedSignals[player] == true
end

function ProfileService.markDirty(player: Player)
	if profiles[player] then
		dirty[player] = true
	end
end

function ProfileService.savePlayer(player: Player): boolean
	local profile = profiles[player]
	if not profile or not storeAvailable or not dataStore or player.UserId <= 0 then
		dirty[player] = false
		return false
	end
	for attempt = 1, MAX_RETRIES do
		local ok, err = pcall(function()
			(dataStore :: DataStore):SetAsync(keyFor(player), profile)
		end)
		if ok then
			dirty[player] = false
			return true
		else
			warn(string.format("[ProfileService] Error guardando %s (intento %d): %s", player.Name, attempt, tostring(err)))
			task.wait(0.6 * attempt)
		end
	end
	return false
end

-- Admin: reinicia el perfil del jugador a valores nuevos (para probar desde cero).
function ProfileService.resetProfile(player: Player): any
	local fresh = createDefaultProfile()
	profiles[player] = fresh
	dirty[player] = true
	return fresh
end

function ProfileService.unloadPlayer(player: Player)
	if profiles[player] then
		ProfileService.savePlayer(player)
	end
	profiles[player] = nil
	dirty[player] = nil
	loadedSignals[player] = nil
end

return ProfileService
