-- Servidor: experiencia, niveles, puntos de habilidad y nodos aprendidos por clase.
-- La curva vive en Shared/Progression y los árboles en Shared/SkillTrees.
-- Por ahora el progreso es de la sesión (no hay DataStore todavía).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Progression = require(ReplicatedStorage.Shared.Progression)
local SkillTrees = require(ReplicatedStorage.Shared.SkillTrees)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ClassService = require(script.Parent.ClassService)
local RaceService = require(script.Parent.RaceService)

local ProgressionService = {}

-- data[Player] = {
--   level, xp, skillPoints,
--   learned = { Guerrero = { [nodeId] = true }, Mago = { [nodeId] = true } },
--   order = { Guerrero = { nodeId... }, Mago = { nodeId... } }, -- último aprendido al final
--   elements = { Mago = "Fuego" | "Hielo" | "Tierra" | nil },
--   lastHealthBonus = number,
-- }
local data: { [Player]: any } = {}

local function ensureEntry(player: Player): any
	local entry = data[player]
	if not entry then
		entry = {
			level = 1,
			xp = 0,
			skillPoints = Config.Experience.StartingSkillPoints,
			learned = {},
			order = {},
			elements = {},
			lastHealthBonus = 0,
		}
		for classId in SkillTrees.Trees do
			entry.learned[classId] = {}
			entry.order[classId] = {}
		end
		data[player] = entry
	end
	return entry
end

local function getLearnedSet(entry: any, classId: string?): { [string]: boolean }
	if not classId then
		return {}
	end
	local set = entry.learned[classId]
	if not set then
		set = {}
		entry.learned[classId] = set
	end
	return set
end

local function getOrder(entry: any, classId: string): { string }
	local order = entry.order[classId]
	if not order then
		order = {}
		entry.order[classId] = order
	end
	return order
end

-- Recalcula la rama elegida (elemento del Mago o especialidad del Guerrero)
-- a partir de los nodos que le quedan. Si no queda ninguno, vuelve a quedar libre.
local function recomputeElement(entry: any, classId: string)
	local tree = SkillTrees.get(classId)
	if not tree or tree.Layout ~= "Elements" then
		entry.elements[classId] = nil
		return
	end
	local learned = getLearnedSet(entry, classId)
	local chosen: string? = nil
	for _, node in tree.Nodes do
		if learned[node.Id] and node.Element then
			chosen = node.Element
			break
		end
	end
	entry.elements[classId] = chosen
end

local function sendState(player: Player, event: string, extra: { [string]: any }?)
	local entry = data[player]
	if not entry or not player.Parent then
		return
	end
	local classId = ClassService.get(player)
	local payload: { [string]: any } = {
		event = event,
		level = entry.level,
		xp = entry.xp,
		xpToNext = Progression.xpToNext(entry.level),
		maxLevel = Progression.maxLevel(),
		skillPoints = entry.skillPoints,
		skillPointInterval = Config.Experience.SkillPointInterval,
		classId = classId,
		element = if classId then entry.elements[classId] else nil,
		learned = getLearnedSet(entry, classId),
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
	local entry = data[player]
	local classId = ClassService.get(player)
	if not entry or not classId then
		return SkillTrees.computeModifiers(nil, nil)
	end
	return SkillTrees.computeModifiers(classId, getLearnedSet(entry, classId))
end

function ProgressionService.getElement(player: Player): string?
	local classId = ClassService.get(player)
	local entry = data[player]
	if not classId or not entry then
		return nil
	end
	return entry.elements[classId]
end

-- Elige el elemento (Mago) o la especialidad (Guerrero) al entrar al juego.
-- Queda fijado como el tipo de autoataque de esa clase; si ya se aprendieron
-- habilidades de otra rama de la misma clase no se permite cambiarlo.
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

	local entry = ensureEntry(player)
	local current = entry.elements[classId]
	if current == subtypeId then
		sendState(player, "subtype_chosen")
		return true
	end
	local hasLearned = false
	for _ in getLearnedSet(entry, classId) do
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

	entry.elements[classId] = subtypeId
	sendState(player, "subtype_chosen")
	return true
end

function ProgressionService.hasNode(player: Player, nodeId: string): boolean
	local classId = ClassService.get(player)
	if not classId then
		return false
	end
	local entry = data[player]
	if not entry then
		return false
	end
	return getLearnedSet(entry, classId)[nodeId] == true
end

function ProgressionService.getLevel(player: Player): number
	local entry = data[player]
	return if entry then entry.level else 1
end

function ProgressionService.getXp(player: Player): number
	local entry = data[player]
	return if entry then entry.xp else 0
end

function ProgressionService.getSkillPoints(player: Player): number
	local entry = data[player]
	return if entry then entry.skillPoints else 0
end

-- Ajusta la vida máxima del personaje según los modificadores actuales de la clase.
-- refill = true se usa al aparecer: deja la vida llena.
function ProgressionService.syncCharacter(player: Player, refill: boolean?)
	local entry = ensureEntry(player)
	local character = player.Character
	if not character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local bonus = ProgressionService.getModifiers(player).maxHealthBonus
	local previous = entry.lastHealthBonus or 0
	humanoid.MaxHealth = Config.Player.MaxHealth + bonus
	if refill then
		humanoid.Health = humanoid.MaxHealth
	else
		local delta = bonus - previous
		if delta > 0 then
			humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + delta)
		else
			humanoid.Health = math.min(humanoid.Health, humanoid.MaxHealth)
		end
	end
	entry.lastHealthBonus = bonus
end

-- Suma experiencia, sube de nivel y entrega 1 punto de habilidad cada 5 niveles.
function ProgressionService.addXp(player: Player, amount: number)
	local entry = ensureEntry(player)
	local gain = math.floor(math.max(0, amount))
	local maxLevel = Progression.maxLevel()
	local interval = math.max(1, Config.Experience.SkillPointInterval or 5)
	if gain <= 0 or entry.level >= maxLevel then
		return
	end
	entry.xp += gain
	local previousLevel = entry.level
	local leveledUp = 0
	local pointsGained = 0
	while entry.level < maxLevel do
		local needed = Progression.xpToNext(entry.level)
		if needed <= 0 or entry.xp < needed then
			break
		end
		entry.xp -= needed
		entry.level += 1
		leveledUp += 1
		if entry.level % interval == 0 then
			entry.skillPoints += 1
			pointsGained += 1
		end
	end
	if entry.level >= maxLevel then
		entry.xp = 0
	end
	if leveledUp > 0 then
		sendState(player, "level_up", {
			leveledUp = leveledUp,
			pointsGained = pointsGained,
			previousLevel = previousLevel,
			gainedXp = gain,
		})
		-- Giros: 1 por cada nivel subido (en vez de por enemigo derrotado).
		RaceService.onLevelUp(player, leveledUp)
	else
		sendState(player, "xp", { gainedXp = gain })
	end
end

-- Da niveles exactos sin tocar la XP restante (para admin / pruebas).
function ProgressionService.grantLevels(player: Player, count: number)
	local entry = ensureEntry(player)
	local maxLevel = Progression.maxLevel()
	local interval = math.max(1, Config.Experience.SkillPointInterval or 5)
	local previousLevel = entry.level
	local pointsGained = 0
	local levels = math.max(1, math.floor(count))
	for _ = 1, levels do
		if entry.level >= maxLevel then
			break
		end
		entry.level += 1
		if entry.level % interval == 0 then
			entry.skillPoints += 1
			pointsGained += 1
		end
	end
	entry.xp = 0
	if entry.level > previousLevel then
		local levelsGained = entry.level - previousLevel
		sendState(player, "level_up", {
			leveledUp = levelsGained,
			pointsGained = pointsGained,
			previousLevel = previousLevel,
		})
		RaceService.onLevelUp(player, levelsGained)
	end
end

function ProgressionService.grantSkillPoints(player: Player, amount: number)
	local entry = ensureEntry(player)
	local granted = math.max(1, math.floor(amount))
	entry.skillPoints += granted
	sendState(player, "points_granted", { granted = granted })
end

-- Intenta gastar 1 punto en un nodo del árbol de la clase actual.
function ProgressionService.spendSkillPoint(player: Player, nodeId: string): (boolean, string?)
	local entry = ensureEntry(player)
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
	local learned = getLearnedSet(entry, classId)
	if learned[node.Id] then
		sendState(player, "error", { message = "Ya aprendiste esa mejora." })
		return false, "owned"
	end
	if node.Element then
		local chosen = entry.elements[classId]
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
	if entry.level < node.RequiredLevel then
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
	if entry.skillPoints < cost then
		sendState(player, "error", { message = "No te quedan puntos de habilidad." })
		return false, "points"
	end

	entry.skillPoints -= cost
	if node.Element and not entry.elements[classId] then
		entry.elements[classId] = node.Element -- primera habilidad: decide la rama (elemento / especialidad)
	end
	learned[node.Id] = true
	table.insert(getOrder(entry, classId), node.Id)
	sendState(player, "skill_learned", { nodeId = node.Id, spent = cost })
	ProgressionService.syncCharacter(player, false)
	return true
end

-- Admin: quita la última habilidad aprendida de la clase actual y devuelve su punto.
-- Si era la única de la rama (elemento/especialidad), la rama vuelve a quedar libre.
function ProgressionService.removeLastSkill(player: Player): boolean
	local entry = ensureEntry(player)
	local classId = ClassService.get(player)
	local tree = SkillTrees.get(classId)
	if not tree then
		sendState(player, "error", { message = "Elige una clase antes de quitar habilidades." })
		return false
	end
	local order = getOrder(entry, classId)
	local nodeId = table.remove(order)
	if not nodeId then
		sendState(player, "error", { message = "No hay habilidades aprendidas para quitar." })
		return false
	end
	local learned = getLearnedSet(entry, classId)
	local node = SkillTrees.getNode(classId, nodeId)
	learned[nodeId] = nil
	local refund = node and (node.Cost or 1) or 1
	entry.skillPoints += refund
	recomputeElement(entry, classId)
	sendState(player, "skill_removed", { nodeId = nodeId, refund = refund })
	ProgressionService.syncCharacter(player, false)
	return true
end

-- Admin: borra todas las habilidades de la clase actual, devuelve todos los puntos
-- y libera la elección de rama (elemento / especialidad).
function ProgressionService.resetTree(player: Player): boolean
	local entry = ensureEntry(player)
	local classId = ClassService.get(player)
	local tree = SkillTrees.get(classId)
	if not tree then
		sendState(player, "error", { message = "Elige una clase antes de resetear habilidades." })
		return false
	end
	local learned = getLearnedSet(entry, classId)
	local refund = 0
	for nodeId in learned do
		local node = SkillTrees.getNode(classId, nodeId)
		refund += node and (node.Cost or 0) or 0
	end
	entry.learned[classId] = {}
	entry.order[classId] = {}
	entry.elements[classId] = nil
	entry.skillPoints += refund
	sendState(player, "skills_reset", { refund = refund })
	ProgressionService.syncCharacter(player, false)
	return true
end

-- Al elegir o cambiar de clase se reenvía el estado (árbol de la nueva clase)
-- y se ajusta la vida máxima a las pasivas aprendidas en esa clase.
function ProgressionService.onClassChanged(player: Player)
	ensureEntry(player)
	sendState(player, "class_changed")
	ProgressionService.syncCharacter(player, false)
end

function ProgressionService.setupPlayer(player: Player)
	ensureEntry(player)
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

	-- El cliente pide el estado al terminar de cargar sus módulos (evita perder el inicial).
	Remotes.get("RequestProgress").OnServerEvent:Connect(function(player: Player)
		ensureEntry(player)
		sendState(player, "sync")
	end)

	Players.PlayerAdded:Connect(function(player: Player)
		ProgressionService.setupPlayer(player)
	end)
	for _, player in Players:GetPlayers() do
		ProgressionService.setupPlayer(player)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		data[player] = nil
	end)
end

return ProgressionService
