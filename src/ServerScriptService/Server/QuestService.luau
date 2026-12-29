-- Servidor: misiones, logros y objetivos repetibles con recompensas reales.
-- El progreso se guarda en ProfileService.profile.quests.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Quests = require(ReplicatedStorage.Shared.Quests)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ProfileService = require(script.Parent.ProfileService)
local EconomyService = require(script.Parent.EconomyService)
local RaceService = require(script.Parent.RaceService)

local QuestService = {}

local xpRewardCallback: ((Player, number) -> ())? = nil

function QuestService.setXpCallback(fn: (Player, number) -> ())
	xpRewardCallback = fn
end

local function ensureQuestEntry(profile: any, questId: string): any
	profile.quests = profile.quests or {}
	local entry = profile.quests[questId]
	if not entry then
		entry = { progress = 0, claimed = false, completions = 0 }
		profile.quests[questId] = entry
	end
	return entry
end

function QuestService.sendState(player: Player, event: string?, message: string?)
	if not player.Parent then
		return
	end
	local profile = ProfileService.get(player)
	local list = {}
	for _, def in ipairs(Quests.List) do
		local entry = ensureQuestEntry(profile, def.Id)
		local ready = (not entry.claimed) and (entry.progress >= def.Target)
		table.insert(list, {
			id = def.Id,
			name = def.Name,
			description = def.Description,
			target = def.Target,
			progress = math.min(entry.progress, def.Target),
			claimed = entry.claimed == true,
			ready = ready,
			repeatable = def.Repeatable == true,
			completions = entry.completions or 0,
			rewards = def.Rewards,
		})
	end
	Remotes.get("QuestState"):FireClient(player, {
		event = event or "sync",
		message = message,
		quests = list,
	})
end

-- Registra avance en todas las misiones del tipo indicado.
-- Si `absoluteValue` viene dado (ej. cantidad de razas descubiertas), usa math.max.
function QuestService.record(player: Player, kind: string, amount: number?, absoluteValue: number?)
	if not player or not player.Parent then
		return
	end
	local profile = ProfileService.get(player)
	local changed = false
	local newlyCompleted: string? = nil
	local delta = math.max(1, math.floor(amount or 1))

	for _, def in ipairs(Quests.List) do
		if def.Kind == kind then
			local entry = ensureQuestEntry(profile, def.Id)
			if not entry.claimed then
				local before = entry.progress
				if absoluteValue ~= nil then
					entry.progress = math.max(entry.progress, math.min(def.Target, math.floor(absoluteValue)))
				else
					entry.progress = math.min(def.Target, entry.progress + delta)
				end
				if entry.progress ~= before then
					changed = true
					if before < def.Target and entry.progress >= def.Target then
						newlyCompleted = def.Name
					end
				end
			end
		end
	end

	if changed then
		ProfileService.markDirty(player)
		QuestService.sendState(player, if newlyCompleted then "ready" else "progress", newlyCompleted)
		if newlyCompleted then
			Remotes.get("CombatFeedback"):FireClient(player, {
				kind = "notice",
				message = "Misión completada: " .. newlyCompleted .. " (TAB → Misiones)",
			})
		end
	end
end

function QuestService.claim(player: Player, questId: any): boolean
	if type(questId) ~= "string" then
		return false
	end
	local def = Quests.get(questId)
	if not def then
		return false
	end
	local profile = ProfileService.get(player)
	local entry = ensureQuestEntry(profile, def.Id)
	if entry.claimed or entry.progress < def.Target then
		return false
	end

	entry.completions = (entry.completions or 0) + 1
	if def.Repeatable then
		entry.progress = 0
		entry.claimed = false
	else
		entry.claimed = true
	end
	ProfileService.markDirty(player)

	local rewards = def.Rewards or {}
	local parts = {}
	if (rewards.Gold or 0) > 0 then
		EconomyService.addGold(player, rewards.Gold, "quest")
		table.insert(parts, string.format("+%d Oro", rewards.Gold))
	end
	if (rewards.Xp or 0) > 0 and xpRewardCallback then
		xpRewardCallback(player, rewards.Xp)
		table.insert(parts, string.format("+%d XP", rewards.Xp))
	end
	if (rewards.Spins or 0) > 0 then
		RaceService.grantSpins(player, rewards.Spins, "Misión: " .. def.Name)
		table.insert(parts, string.format("+%d Giro%s", rewards.Spins, if rewards.Spins == 1 then "" else "s"))
	end

	local msg = string.format("Recompensa reclamada (%s): %s", def.Name, table.concat(parts, " · "))
	QuestService.sendState(player, "claimed", msg)
	Remotes.get("CombatFeedback"):FireClient(player, {
		kind = "notice",
		message = msg,
	})
	return true
end

function QuestService.setupPlayer(player: Player)
	-- Sincronizar cantidad de razas ya descubiertas en el perfil.
	local profile = ProfileService.get(player)
	local raceCount = 0
	for _, unlocked in pairs(profile.raceCollection or {}) do
		if unlocked then
			raceCount += 1
		end
	end
	QuestService.record(player, "discover_races", 0, raceCount)
	QuestService.sendState(player, "init")
end

function QuestService.start()
	Remotes.get("QuestAction").OnServerEvent:Connect(function(player: Player, action: any, payload: any)
		if action == "request" then
			QuestService.sendState(player, "sync")
		elseif action == "claim" and type(payload) == "table" then
			QuestService.claim(player, payload.questId)
		end
	end)
end

return QuestService
