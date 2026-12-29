-- Servidor: experiencia, niveles, puntos de habilidad y nodos aprendidos por clase.
-- Persistido en ProfileService. Replica SubtypeId como atributo del jugador para
-- sincronizar el arma visual por rama en multijugador.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Progression = require(ReplicatedStorage.Shared.Progression)
local SkillTrees = require(ReplicatedStorage.Shared.SkillTrees)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ProfileService = require(script.Parent.ProfileService)
local ClassService = require(script.Parent.ClassService)
local RaceService = require(script.Parent.RaceService)

local ProgressionService = {}

local onChangedCallbacks: { (Player, string) -> () } = {}

function ProgressionService.onChanged(fn: (Player, string) -> ())
	table.insert(onChangedCallbacks, fn)
end

local function notifyChanged(player: Player, reason: string)
	for _, fn in ipairs(onChangedCallbacks) do
		fn(player, reason)
	end
end

local function getLearnedSet(profile: any, classId: string?): { [string]: boolean }
	if not classId then
		return {}
	end
	profile.learned = profile.learned or {}
	local set = profile.learned[classId]
	if not set then
		set = {}
		profile.learned[classId] = set
	end
	return set
end

local function getOrder(profile: any, classId: string): { string }
	profile.order = profile.order or {}
	local order = profile.order[classId]
	if not order then
		order = {}
		profile.order[classId] = order
	end
	return order
end

local function recomputeElement(profile: any, classId: string)
	local tree = SkillTrees.get(classId)
	profile.elements = profile.elements or {}
	if not tree or tree.Layout ~= "Elements" then
		profile.elements[classId] = nil
		return
	end
	local learned = getLearnedSet(profile, classId)
	local chosen: string? = nil
	for _, node in tree.Nodes do
		if learned[node.Id] and node.Element then
			chosen = node.Element
			break
		end
	end
	profile.elements[classId] = chosen
end

local function syncSubtypeAttribute(player: Player, profile: any, classId: string?)
	local elem = if classId and profile.elements then profile.elements[classId] else nil
	player:SetAttribute("SubtypeId", elem or "")
end

local function sendState(player: Player, event: string, extra: { [string]: any }?)
	if not player.Parent then
		return
	end
	local profile = ProfileService.get(player)
	local classId = ClassService.get(player)
	syncSubtypeAttribute(player, profile, classId)
	local payload: { [string]: any } = {
		event = event,
		level = profile.level,
		xp = profile.xp,
		xpToNext = Progression.xpToNext(profile.level),
		maxLevel = Progression.maxLevel(),
		skillPoints = profile.skillPoints,
		skillPointInterval = Config.Experience.SkillPointInterval,
		classId = classId,
		element = if classId and profile.elements then profile.elements[classId] else nil,
		learned = getLearnedSet(profile, classId),
		modifiers = ProgressionService.getModifiers(player),
	}
	if extra then
		for key, value in extra do
			payload[key] = value
		end
	end
	Remotes.get("ProgressState"):FireClient(player, payload)
end

function ProgressionService.getModifiers(player: Player): any
	local profile = ProfileService.get(player)
	local classId = ClassService.get(player)
	if not classId then
		return SkillTrees.computeModifiers(nil, nil)
	end
	return SkillTrees.computeModifiers(classId, getLearnedSet(profile, classId))
end

function ProgressionService.getElement(player: Player): string?
	local classId = ClassService.get(player)
	if not classId then
		return nil
	end
	local profile = ProfileService.get(player)
	return profile.elements and profile.elements[classId] or nil
end

function ProgressionService.chooseSubtype(player: Player, classId: any, subtypeId: any): (boolean, string?)
	if type(classId) ~= "string" or type(subtypeId) ~= "string" then
		return false, "invalid"
	end
	if ClassService.get(player) ~= classId then
		return false, "no_class"
	end
	local tree = SkillTrees.get(classId)
	if not tree or not SkillTrees.getElement(subtypeId) then
		return false, "invalid_subtype"
	end
	local valid = false
	for _, elementId in tree.Elements or {} do
		if elementId == subtypeId then
			valid = true
			break
		end
	end
	if not valid then
		return false, "invalid_subtype"
	end

	local profile = ProfileService.get(player)
	profile.elements = profile.elements or {}
	local current = profile.elements[classId]
	if current == subtypeId then
		sendState(player, "subtype_chosen")
		return true
	end
	local hasLearned = false
	for _ in getLearnedSet(profile, classId) do
		hasLearned = true
		break
	end
	if current ~= nil and hasLearned then
		sendState(player, "error", {
			message = string.format(
				"Ya tienes habilidades aprendidas en %s.",
				SkillTrees.elementDisplayName(current)
			),
		})
		return false, "locked"
	end

	profile.elements[classId] = subtypeId
	ProfileService.markDirty(player)
	sendState(player, "subtype_chosen")
	notifyChanged(player, "subtype_chosen")
	return true
end

function ProgressionService.hasNode(player: Player, nodeId: string): boolean
	local classId = ClassService.get(player)
	if not classId then
		return false
	end
	local profile = ProfileService.get(player)
	return getLearnedSet(profile, classId)[nodeId] == true
end

function ProgressionService.getLevel(player: Player): number
	return ProfileService.get(player).level or 1
end

function ProgressionService.getXp(player: Player): number
	return ProfileService.get(player).xp or 0
end

function ProgressionService.getSkillPoints(player: Player): number
	return ProfileService.get(player).skillPoints or 0
end

-- Mantenido por compatibilidad: StatsService aplica los stats completos.
function ProgressionService.syncCharacter(player: Player, _refill: boolean?)
	notifyChanged(player, "sync_character")
end

function ProgressionService.addXp(player: Player, amount: number)
	local profile = ProfileService.get(player)
	local gain = math.floor(math.max(0, amount))
	local maxLevel = Progression.maxLevel()
	local interval = math.max(1, Config.Experience.SkillPointInterval or 5)
	if gain <= 0 or profile.level >= maxLevel then
		return
	end
	profile.xp += gain
	local previousLevel = profile.level
	local leveledUp = 0
	local pointsGained = 0
	while profile.level < maxLevel do
		local needed = Progression.xpToNext(profile.level)
		if needed <= 0 or profile.xp < needed then
			break
		end
		profile.xp -= needed
		profile.level += 1
		leveledUp += 1
		if profile.level % interval == 0 then
			profile.skillPoints += 1
			pointsGained += 1
		end
	end
	if profile.level >= maxLevel then
		profile.xp = 0
	end
	ProfileService.markDirty(player)
	if leveledUp > 0 then
		sendState(player, "level_up", {
			leveledUp = leveledUp,
			pointsGained = pointsGained,
			previousLevel = previousLevel,
			gainedXp = gain,
		})
		RaceService.onLevelUp(player, leveledUp)
		notifyChanged(player, "level_up")
	else
		sendState(player, "xp", { gainedXp = gain })
	end
end

function ProgressionService.grantLevels(player: Player, count: number)
	local profile = ProfileService.get(player)
	local maxLevel = Progression.maxLevel()
	local interval = math.max(1, Config.Experience.SkillPointInterval or 5)
	local previousLevel = profile.level
	local pointsGained = 0
	local levels = math.max(1, math.floor(count))
	for _ = 1, levels do
		if profile.level >= maxLevel then
			break
		end
		profile.level += 1
		if profile.level % interval == 0 then
			profile.skillPoints += 1
			pointsGained += 1
		end
	end
	profile.xp = 0
	ProfileService.markDirty(player)
	if profile.level > previousLevel then
		local levelsGained = profile.level - previousLevel
		sendState(player, "level_up", {
			leveledUp = levelsGained,
			pointsGained = pointsGained,
			previousLevel = previousLevel,
		})
		RaceService.onLevelUp(player, levelsGained)
		notifyChanged(player, "level_up")
	end
end

function ProgressionService.grantSkillPoints(player: Player, amount: number)
	local profile = ProfileService.get(player)
	local granted = math.max(1, math.floor(amount))
	profile.skillPoints += granted
	ProfileService.markDirty(player)
	sendState(player, "points_granted", { granted = granted })
end

function ProgressionService.spendSkillPoint(player: Player, nodeId: string): (boolean, string?)
	local profile = ProfileService.get(player)
	local classId = ClassService.get(player)
	local tree = SkillTrees.get(classId)
	if not tree then
		sendState(player, "error", { message = "Elige una clase antes de gastar puntos de habilidad." })
		return false, "no_class"
	end
	local node = SkillTrees.getNode(classId, nodeId)
	if not node then
		return false, "invalid_node"
	end
	if node.Kind == "AutoAttack" then
		sendState(player, "error", { message = "El autoataque ya viene desbloqueado desde el inicio." })
		return false, "auto"
	end
	local learned = getLearnedSet(profile, classId)
	if learned[node.Id] then
		sendState(player, "error", { message = "Ya aprendiste esa mejora." })
		return false, "owned"
	end
	if node.Element then
		profile.elements = profile.elements or {}
		local chosen = profile.elements[classId]
		if chosen and chosen ~= node.Element then
			local noun = tree.ChoiceLower or "elemento"
			local chosenName = SkillTrees.elementDisplayName(chosen)
			sendState(player, "error", {
				message = string.format(
					"Tu %s ya es %s. Solo puedes aprender habilidades de %s.",
					noun,
					chosenName,
					chosenName
				),
			})
			return false, "element"
		end
	end
	if profile.level < node.RequiredLevel then
		sendState(player, "error", {
			message = string.format("Necesitas nivel %d para aprender %s.", node.RequiredLevel, node.Name),
		})
		return false, "level"
	end
	for _, reqId in node.Requires or {} do
		local reqNode = SkillTrees.getNode(classId, reqId)
		local autoRequirement = reqNode and reqNode.Kind == "AutoAttack"
		if not autoRequirement and not learned[reqId] then
			sendState(player, "error", {
				message = string.format("Primero aprende %s.", reqNode and reqNode.Name or reqId),
			})
			return false, "requires"
		end
	end
	local cost = node.Cost or 1
	if profile.skillPoints < cost then
		sendState(player, "error", { message = "No te quedan puntos de habilidad." })
		return false, "points"
	end

	profile.skillPoints -= cost
	profile.elements = profile.elements or {}
	if node.Element and not profile.elements[classId] then
		profile.elements[classId] = node.Element
	end
	learned[node.Id] = true
	table.insert(getOrder(profile, classId), node.Id)
	ProfileService.markDirty(player)
	sendState(player, "skill_learned", { nodeId = node.Id, spent = cost })
	notifyChanged(player, "skill_learned")
	return true
end

function ProgressionService.removeLastSkill(player: Player): boolean
	local profile = ProfileService.get(player)
	local classId = ClassService.get(player)
	local tree = SkillTrees.get(classId)
	if not tree then
		sendState(player, "error", { message = "Elige una clase antes de quitar habilidades." })
		return false
	end
	local order = getOrder(profile, classId)
	local nodeId = table.remove(order)
	if not nodeId then
		sendState(player, "error", { message = "No hay habilidades aprendidas para quitar." })
		return false
	end
	local learned = getLearnedSet(profile, classId)
	local node = SkillTrees.getNode(classId, nodeId)
	learned[nodeId] = nil
	local refund = node and (node.Cost or 1) or 1
	profile.skillPoints += refund
	recomputeElement(profile, classId)
	ProfileService.markDirty(player)
	sendState(player, "skill_removed", { nodeId = nodeId, refund = refund })
	notifyChanged(player, "skill_removed")
	return true
end

function ProgressionService.resetTree(player: Player): boolean
	local profile = ProfileService.get(player)
	local classId = ClassService.get(player)
	local tree = SkillTrees.get(classId)
	if not tree then
		sendState(player, "error", { message = "Elige una clase antes de resetear habilidades." })
		return false
	end
	local learned = getLearnedSet(profile, classId)
	local refund = 0
	for nodeId in learned do
		local node = SkillTrees.getNode(classId, nodeId)
		refund += node and (node.Cost or 0) or 0
	end
	profile.learned[classId] = {}
	profile.order[classId] = {}
	profile.elements[classId] = nil
	profile.skillPoints += refund
	ProfileService.markDirty(player)
	sendState(player, "skills_reset", { refund = refund })
	notifyChanged(player, "skills_reset")
	return true
end

function ProgressionService.onClassChanged(player: Player)
	sendState(player, "class_changed")
	notifyChanged(player, "class_changed")
end

function ProgressionService.setupPlayer(player: Player)
	sendState(player, "init")
end

function ProgressionService.start()
	local ok, message = SkillTrees.validate()
	if not ok then
		warn("[ProgressionService] Árbol de habilidades inválido:", message)
	end

	Remotes.get("SpendSkillPoint").OnServerEvent:Connect(function(player: Player, nodeId: any)
		if type(nodeId) ~= "string" then
			return
		end
		ProgressionService.spendSkillPoint(player, nodeId)
	end)

	Remotes.get("RequestProgress").OnServerEvent:Connect(function(player: Player)
		sendState(player, "sync")
	end)
end

return ProgressionService
