-- Arranque del servidor: remotes, persistencia (ProfileService), Torre y Lobby seguro,
-- IA de enemigos, combate, estadísticas, economía, misiones y sincronización.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local Config = require(ReplicatedStorage.Shared.Config)
local Classes = require(ReplicatedStorage.Shared.Classes)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

-- TAB se usa para abrir la ventana del juego: desactivar ShiftLock de Roblox.
StarterPlayer.EnableMouseLockOption = false

local ServerModules = script.Parent:WaitForChild("Server")
local ProfileService = require(ServerModules.ProfileService)
local WorldService = require(ServerModules.WorldService)
local EnemyService = require(ServerModules.EnemyService)
local CombatService = require(ServerModules.CombatService)
local RaceService = require(ServerModules.RaceService)
local ClassService = require(ServerModules.ClassService)
local AdminService = require(ServerModules.AdminService)
local AvatarService = require(ServerModules.AvatarService)
local ProgressionService = require(ServerModules.ProgressionService)
local ItemService = require(ServerModules.ItemService)
local EconomyService = require(ServerModules.EconomyService)
local QuestService = require(ServerModules.QuestService)
local TowerService = require(ServerModules.TowerService)
local StatsService = require(ServerModules.StatsService)

-- 1) Inicialización ordenada (sin carreras de remotes ni perfiles).
Remotes.init()
ProfileService.init()
WorldService.init()
EnemyService.start()
CombatService.start()
RaceService.start()
ClassService.start()
AdminService.start()
AvatarService.start()
ProgressionService.start()
ItemService.start()
QuestService.start()
TowerService.start()
StatsService.start()

-- 2) Conectar eventos cruzados sin dependencias circulares.
QuestService.setXpCallback(function(player: Player, amount: number)
	ProgressionService.addXp(player, amount)
end)

TowerService.setXpCallback(function(player: Player, amount: number)
	ProgressionService.addXp(player, amount)
end)

TowerService.setTravelCallback(function(player: Player, targetRoom: string): boolean
	return WorldService.teleportPlayerToRoom(player, targetRoom, false)
end)

RaceService.onRaceChanged(function(player: Player, _raceId: string, discoveredCount: number)
	StatsService.recompute(player, false)
	QuestService.record(player, "discover_races", 0, discoveredCount)
end)

ItemService.onChanged(function(player: Player, reason: string)
	StatsService.recompute(player, false)
	if reason == "upgraded" then
		QuestService.record(player, "upgrade_item", 1)
	end
end)

ProgressionService.onChanged(function(player: Player, reason: string)
	StatsService.recompute(player, false)
	if reason == "skill_learned" then
		QuestService.record(player, "learn_skill", 1)
	end
end)

ClassService.onChanged(function(player: Player)
	StatsService.recompute(player, false)
end)

-- Al elegir o cambiar de clase y su rama inicial: reiniciar enfriamientos y sincronizar.
Remotes.get("ChooseClass").OnServerEvent:Connect(function(player: Player, classId: any, subtypeId: any)
	if Classes.get(classId) then
		CombatService.resetCooldowns(player)
		task.defer(function()
			if player.Parent then
				if type(subtypeId) == "string" then
					ProgressionService.chooseSubtype(player, classId, subtypeId)
				end
				ProgressionService.onClassChanged(player)
			end
		end)
	end
end)

local function onCharacterAdded(player: Player, character: Model)
	CombatService.setupCharacter(player, character)
	RaceService.onCharacterAdded(player, character)
end

local function onPlayerAdded(player: Player)
	-- Cargar perfil persistido ANTES de hidratar los servicios.
	ProfileService.loadPlayer(player)
	print(string.format("%s entró a %s", player.DisplayName, Config.GameName))

	ClassService.setupPlayer(player)
	RaceService.setupPlayer(player)
	ProgressionService.setupPlayer(player)
	ItemService.setupPlayer(player)
	EconomyService.setupPlayer(player)
	QuestService.setupPlayer(player)
	TowerService.setupPlayer(player)
	TowerService.setPlayerZone(player, "Lobby", 0, "init")

	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	if player.Character then
		onCharacterAdded(player, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end

Players.PlayerRemoving:Connect(function(player)
	CombatService.removePlayer(player)
	RaceService.removePlayer(player)
	TowerService.removePlayer(player)
	StatsService.removePlayer(player)
	ProfileService.unloadPlayer(player)
end)
