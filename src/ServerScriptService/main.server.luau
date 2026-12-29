-- Arranque del servidor: remotes, mundo y combate.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local StarterPlayer = game:GetService("StarterPlayer")
local Config = require(ReplicatedStorage.Shared.Config)
local Classes = require(ReplicatedStorage.Shared.Classes)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

-- TAB se usa para abrir la pestaña de razas: desactivar ShiftLock de Roblox.
StarterPlayer.EnableMouseLockOption = false
local ServerModules = script.Parent:WaitForChild("Server")
local WorldService = require(ServerModules.WorldService)
local CombatService = require(ServerModules.CombatService)
local RaceService = require(ServerModules.RaceService)
local ClassService = require(ServerModules.ClassService)
local AdminService = require(ServerModules.AdminService)
local AvatarService = require(ServerModules.AvatarService)
local ProgressionService = require(ServerModules.ProgressionService)
local ItemService = require(ServerModules.ItemService)

Remotes.init()
WorldService.init()
CombatService.start()
RaceService.start()
ClassService.start()
AdminService.start()
AvatarService.start()
ProgressionService.start()
ItemService.start()

-- Al elegir o cambiar de clase (y su tipo/elemento inicial): reiniciar enfriamientos
-- y actualizar el árbol de habilidades.
Remotes.get("ChooseClass").OnServerEvent:Connect(function(player: Player, classId: any, subtypeId: any)
	if Classes.get(classId) then
		CombatService.resetCooldowns(player)
		-- Diferido: asegura que ClassService ya guardó la clase antes de enviar el estado.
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
end

local function onPlayerAdded(player: Player)
	print(string.format("%s entró a %s", player.DisplayName, Config.GameName))
	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	if player.Character then
		onCharacterAdded(player, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	onPlayerAdded(player)
end

Players.PlayerRemoving:Connect(function(player)
	CombatService.removePlayer(player)
end)
