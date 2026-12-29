-- Servidor: gestor de Runs de la Torre por Pisos temáticos.
-- Controla qué piso está jugando cada jugador, qué pisos tiene desbloqueados en
-- su perfil (ProfileService), las recompensas al completar cada run y la sincronización
-- del HUD (TowerState). Sin mecánicas roguelike ni ciclos infinitos.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TowerFloors = require(ReplicatedStorage.Shared.TowerFloors)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ProfileService = require(script.Parent.ProfileService)
local EconomyService = require(script.Parent.EconomyService)
local RaceService = require(script.Parent.RaceService)
local QuestService = require(script.Parent.QuestService)

local TowerService = {}

-- playerState[Player] = { zone = "Lobby" | "Floor1" | ..., aliveInZone = number }
local playerState: { [Player]: any } = {}
-- Evita entregar dos veces la recompensa de run por la misma limpieza de un piso.
local clearedFloorInstance: { [string]: boolean } = {}

local xpCallback: ((Player, number) -> ())? = nil
local travelCallback: ((Player, string) -> boolean)? = nil

function TowerService.setXpCallback(fn: (Player, number) -> ())
	xpCallback = fn
end

function TowerService.setTravelCallback(fn: (Player, string) -> boolean)
	travelCallback = fn
end

local function ensureState(player: Player): any
	local st = playerState[player]
	if not st then
		st = {
			zone = "Lobby",
			aliveInZone = 0,
		}
		playerState[player] = st
	end
	return st
end

function TowerService.getHighestFloorCleared(player: Player): number
	local profile = ProfileService.get(player)
	return math.max(0, math.floor(profile.highestFloorCleared or 0))
end

function TowerService.isFloorUnlocked(player: Player, floorId: string): boolean
	return TowerFloors.isUnlocked(floorId, TowerService.getHighestFloorCleared(player))
end

function TowerService.unlockAllFloors(player: Player)
	local profile = ProfileService.get(player)
	profile.highestFloorCleared = TowerFloors.getTotalFloors()
	ProfileService.markDirty(player)
	TowerService.sendState(player, "unlocked_all")
end

function TowerService.sendState(player: Player, eventName: string?)
	if not player.Parent then
		return
	end
	local st = ensureState(player)
	local zoneDef = TowerFloors.get(st.zone) or TowerFloors.Lobby
	Remotes.get("TowerState"):FireClient(player, {
		zone = st.zone,
		floorNumber = zoneDef.FloorNumber or 0,
		floorName = zoneDef.Name or "Ciudadela",
		floorTheme = zoneDef.Theme or "Lobby Seguro",
		isSafeZone = zoneDef.IsSafeZone == true,
		aliveInZone = st.aliveInZone or 0,
		highestFloorCleared = TowerService.getHighestFloorCleared(player),
		totalFloors = TowerFloors.getTotalFloors(),
		event = eventName,
	})
end

function TowerService.setPlayerZone(player: Player, zone: string, aliveInZone: number?, eventName: string?)
	local st = ensureState(player)
	st.zone = zone
	if type(aliveInZone) == "number" then
		st.aliveInZone = aliveInZone
	end
	TowerService.sendState(player, eventName)
end

-- Llamado por WorldService cuando se regenera un piso para una nueva run.
function TowerService.markFloorActive(floorId: string)
	clearedFloorInstance[floorId] = nil
end

-- Llamado por WorldService cuando los enemigos de un piso llegan a 0.
function TowerService.onFloorCleared(playersInFloor: { Player }, floorId: string)
	local floor = TowerFloors.get(floorId)
	if not floor or floor.IsSafeZone then
		return
	end
	if clearedFloorInstance[floorId] then
		return
	end
	clearedFloorInstance[floorId] = true

	local rewards = floor.ClearRewards or {}
	local firstBonus = floor.FirstClearBonus or {}

	for _, player in ipairs(playersInFloor) do
		if player.Parent then
			local profile = ProfileService.get(player)
			local prevMax = math.max(0, math.floor(profile.highestFloorCleared or 0))
			local isFirstClear = (floor.FloorNumber or 0) > prevMax
			if isFirstClear then
				profile.highestFloorCleared = floor.FloorNumber
			end
			profile.stats.floorsCleared = (profile.stats.floorsCleared or 0) + 1
			ProfileService.markDirty(player)

			local totalGold = (rewards.Gold or 0) + (if isFirstClear then (firstBonus.Gold or 0) else 0)
			local totalXp = rewards.Xp or 0
			local totalSpins = (rewards.Spins or 0) + (if isFirstClear then (firstBonus.Spins or 0) else 0)

			if totalGold > 0 then
				EconomyService.addGold(player, totalGold, "floor_clear")
			end
			if totalXp > 0 and xpCallback then
				xpCallback(player, totalXp)
			end
			if totalSpins > 0 then
				RaceService.grantSpins(player, totalSpins, string.format("¡%s completado! +%d giro(s)", floor.Name, totalSpins))
			end

			QuestService.record(player, "clear_room", 1)
			TowerService.setPlayerZone(player, floorId, 0, "floor_cleared")

			local extra = if isFirstClear and floor.NextFloor
				then " · ¡Siguiente Piso desbloqueado!"
				elseif isFirstClear then " · ¡Torre conquistada!"
				else ""
			Remotes.get("CombatFeedback"):FireClient(player, {
				kind = "notice",
				message = string.format("★ ¡%s (%s) completado! +%d Oro +%d XP%s", floor.Name, floor.Theme, totalGold, totalXp, extra),
			})
		end
	end
end

function TowerService.onPlayerDied(player: Player)
	Remotes.get("CombatFeedback"):FireClient(player, {
		kind = "notice",
		message = "Has caído en la Torre. Regresando al Lobby seguro...",
	})
end

function TowerService.setupPlayer(player: Player)
	ensureState(player)
	TowerService.sendState(player, "init")
end

function TowerService.removePlayer(player: Player)
	playerState[player] = nil
end

function TowerService.start()
	Remotes.get("TowerAction").OnServerEvent:Connect(function(player: Player, action: any, payload: any)
		if action == "request" then
			TowerService.sendState(player, "sync")
		elseif action == "return_lobby" then
			if travelCallback then
				travelCallback(player, "Lobby")
			end
		elseif action == "start_run" then
			local floorId = if type(payload) == "string" then payload elseif type(payload) == "table" then tostring(payload.floorId or "") else ""
			local floor = TowerFloors.get(floorId)
			if not floor or floor.IsSafeZone then
				return
			end
			if not TowerService.isFloorUnlocked(player, floorId) then
				Remotes.get("CombatFeedback"):FireClient(player, {
					kind = "notice",
					message = string.format("🔒 Completa el Piso %d para desbloquear %s", (floor.FloorNumber or 2) - 1, floor.Name),
				})
				return
			end
			if travelCallback then
				travelCallback(player, floorId)
			end
		end
	end)
end

return TowerService
