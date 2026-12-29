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
	"ChooseClass", -- cliente -> servidor: (classId: string, subtypeId: string?) elige clase y su tipo inicial
	"ClassState", -- servidor -> cliente: (state: { classId: string? })
	"AdminAction", -- cliente -> servidor: (action: string, payload: any)
	"RequestProgress", -- cliente -> servidor: () pide el estado de XP y habilidades
	"RequestRace", -- cliente -> servidor: () pide el estado actual de raza/giros
	"AbilityE", -- cliente -> servidor: (aimPoint: Vector3) habilidad E
	"AbilityR", -- cliente -> servidor: (aimPoint: Vector3) habilidad R
	"AdminState", -- servidor -> cliente: (state: { noCooldown = boolean })
	"ProgressState", -- servidor -> cliente: (state: { level, xp, xpToNext, skillPoints, classId, learned, modifiers, ... })
	"SpendSkillPoint", -- cliente -> servidor: (nodeId: string)
	"ItemAction", -- cliente -> servidor: (action: string, payload: any?) inventario/equipo/forja/venta
	"ItemState", -- servidor -> cliente: (state: { event, inventory, equipment })
	"StatsState", -- servidor -> cliente: (state: { maxHealth, defense, damagePct, critChance, critDamage, cdr, moveSpeed, shield, maxShield, statuses, racePassive })
	"EconomyState", -- servidor -> cliente: (state: { gold, spinCost, event, delta? })
	"BuySpin", -- cliente -> servidor: () compra 1 giro de raza con oro
	"TowerAction", -- cliente -> servidor: (action: "start_run" | "return_lobby" | "request", payload: any?)
	"TowerState", -- servidor -> cliente: (state: { zone, floorNumber, floorName, floorTheme, aliveInZone, highestFloorCleared, totalFloors, event? })
	"QuestAction", -- cliente -> servidor: (action: string, payload: any?)
	"QuestState", -- servidor -> cliente: (state: { quests = { ... } })
	"BossState", -- servidor -> cliente: (state: { active, name, health, maxHealth, enraged })
	"EnemyTelegraph", -- servidor -> cliente: (payload: { kind, position, direction?, radius?, duration, color? })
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
