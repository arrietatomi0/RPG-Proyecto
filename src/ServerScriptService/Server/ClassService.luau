-- Servidor: guarda la clase elegida por cada jugador (persistida en ProfileService)
-- y replica el atributo ClassId para que todos los clientes dibujen su sprite y arma.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Classes = require(ReplicatedStorage.Shared.Classes)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ProfileService = require(script.Parent.ProfileService)

local ClassService = {}

local onChangedCallbacks: { (Player, string) -> () } = {}

function ClassService.onChanged(fn: (Player, string) -> ())
	table.insert(onChangedCallbacks, fn)
end

local function syncAttribute(player: Player, classId: string?)
	player:SetAttribute("ClassId", classId or "")
end

local function sendState(player: Player)
	if not player.Parent then
		return
	end
	local profile = ProfileService.get(player)
	syncAttribute(player, profile.classId)
	Remotes.get("ClassState"):FireClient(player, { classId = profile.classId })
end

local function onChoose(player: Player, classId: any)
	local classData = Classes.get(classId)
	if not classData then
		return
	end
	local profile = ProfileService.get(player)
	profile.classId = classData.Id
	ProfileService.markDirty(player)
	sendState(player)
	for _, fn in ipairs(onChangedCallbacks) do
		fn(player, classData.Id)
	end
	print(string.format("[Clase] %s eligió %s", player.Name, classData.Name))
end

function ClassService.get(player: Player): string?
	local profile = ProfileService.get(player)
	return profile.classId
end

function ClassService.getData(player: Player): any
	return Classes.get(ClassService.get(player))
end

function ClassService.isChosen(player: Player): boolean
	return ClassService.get(player) ~= nil
end

function ClassService.setupPlayer(player: Player)
	sendState(player)
end

function ClassService.start()
	Remotes.get("ChooseClass").OnServerEvent:Connect(onChoose)
end

return ClassService
