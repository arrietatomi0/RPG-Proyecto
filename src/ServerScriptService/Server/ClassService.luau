-- Servidor: guarda la clase elegida por cada jugador.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Classes = require(ReplicatedStorage.Shared.Classes)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local ClassService = {}

-- selected[Player] = "Guerrero" | "Mago" | nil (sin elegir todavía).
local selected: { [Player]: string } = {}

local function sendState(player: Player)
	if player.Parent then
		Remotes.get("ClassState"):FireClient(player, { classId = selected[player] })
	end
end

local function onChoose(player: Player, classId: any)
	local classData = Classes.get(classId)
	if not classData then
		return
	end
	selected[player] = classData.Id
	sendState(player)
	print(string.format("[Clase] %s eligió %s", player.Name, classData.Name))
end

function ClassService.get(player: Player): string?
	return selected[player]
end

function ClassService.getData(player: Player): any
	return Classes.get(selected[player])
end

function ClassService.isChosen(player: Player): boolean
	return selected[player] ~= nil
end

function ClassService.start()
	Remotes.get("ChooseClass").OnServerEvent:Connect(onChoose)

	Players.PlayerAdded:Connect(function(player)
		sendState(player)
	end)
	for _, player in Players:GetPlayers() do
		sendState(player)
	end

	Players.PlayerRemoving:Connect(function(player)
		selected[player] = nil
	end)
end

return ClassService
