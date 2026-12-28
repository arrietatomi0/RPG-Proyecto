-- Crea los RemoteEvents en ReplicatedStorage.Remotes y los entrega a quien los pida.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = {}

local FOLDER_NAME = "Remotes"
local EVENTS = {
	"Attack", -- cliente -> servidor: (aimPoint: Vector3)
	"Dash", -- cliente -> servidor: ()
	"Ability", -- cliente -> servidor: ()
	"CombatFeedback", -- servidor -> cliente: (feedback: { kind: string, ... })
	"RollRace", -- cliente -> servidor: (confirmReplace: boolean?)
	"RaceState", -- servidor -> cliente: (state: { ... })
	"ChooseClass", -- cliente -> servidor: (classId: string)
	"ClassState", -- servidor -> cliente: (state: { classId: string? })
	"AdminAction", -- cliente -> servidor: (action: string, payload: any)
}

function Remotes.init()
	if not RunService:IsServer() then
		return
	end
	local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if folder then
		folder:Destroy()
	end
	folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	for _, eventName in EVENTS do
		local remote = Instance.new("RemoteEvent")
		remote.Name = eventName
		remote.Parent = folder
	end
	(folder :: Folder).Parent = ReplicatedStorage
end

function Remotes.get(eventName: string): RemoteEvent
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
	local remote = folder:WaitForChild(eventName) :: RemoteEvent
	return remote
end

return Remotes
