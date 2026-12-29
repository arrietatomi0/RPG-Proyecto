-- Página "HABILIDADES" de la ventana de TAB.
-- Ambas clases tienen 3 ramas con la misma dinámica:
--   Mago: Fuego rojo, Hielo celeste, Tierra marrón (elementos).
--   Guerrero: Tanque azul acero, Paladin dorado, Espadachín verde (especialidades).
--   Cada sector arranca en su autoataque (desbloqueado de entrada) y tiene las
--   habilidades Q (nivel 5), E (nivel 10) y R (nivel 20). La primera habilidad
--   que se aprende elige la rama y bloquea las otras dos.
-- El árbol radial anterior queda como respaldo para futuras clases con Layout "Radial".
-- El servidor es el dueño de los puntos, de la rama elegida y de los nodos aprendidos;
-- esta página solo dibuja el estado que llega por ProgressState.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SkillTrees = require(ReplicatedStorage.Shared.SkillTrees)
local Classes = require(ReplicatedStorage.Shared.Classes)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Hud = require(script.Parent.Hud)

local SkillTreePage = {}

local SpendRemote = Remotes.get("SpendSkillPoint")
local StateRemote = Remotes.get("ProgressState")

-- Iconos propios de las habilidades del Tanque.
local TANQUE_NODE_ICONS = {
	guerrero_auto_tanque = "TanqueAuto",
	guerrero_tanque_q = "TanqueQ",
	guerrero_tanque_e = "TanqueE",
	guerrero_tanque_r = "TanqueR",
}

-- Iconos propios de las habilidades del Paladin (solo existen para esa rama).
local PALADIN_NODE_ICONS = {
	guerrero_auto_paladin = "PaladinAuto",
	guerrero_paladin_q = "PaladinQ",
	guerrero_paladin_e = "PaladinE",
	guerrero_paladin_r = "PaladinR",
}

-- Iconos propios de las habilidades del Espadachin.
local ESPADACHIN_NODE_ICONS = {
	guerrero_auto_espadachin = "EspadachinAuto",
	guerrero_espadachin_q = "EspadachinQ",
	guerrero_espadachin_e = "EspadachinE",
	guerrero_espadachin_r = "EspadachinR",
}

-- Iconos propios de las habilidades del Mago de Fuego.
local FUEGO_NODE_ICONS = {
	mago_auto_fuego = "FuegoAuto",
	mago_fuego_q = "FuegoQ",
	mago_fuego_e = "FuegoE",
	mago_fuego_r = "FuegoR",
}

-- Iconos propios de las habilidades del Mago de Hielo.
local HIELO_NODE_ICONS = {
	mago_auto_hielo = "HieloAuto",
	mago_hielo_q = "HieloQ",
	mago_hielo_e = "HieloE",
	mago_hielo_r = "HieloR",
}

local COLORS = {
	Card = Color3.fromRGB(26, 30, 46),
	CardBorder = Color3.fromRGB(58, 64, 92),
	Slot = Color3.fromRGB(18, 21, 33),
	SlotBorder = Color3.fromRGB(62, 70, 100),
	Text = Color3.fromRGB(235, 238, 250),
	Soft = Color3.fromRGB(175, 184, 206),
	Dim = Color3.fromRGB(120, 128, 152),
	Faint = Color3.fromRGB(72, 80, 106),
	Gold = Color3.fromRGB(255, 195, 70),
	Green = Color3.fromRGB(120, 225, 150),
	Red = Color3.fromRGB(255, 130, 126),
}

local HUB_POS = { X = 0.5, Y = 0.88 }

local state = {
	level = 1,
	xp = 0,
	xpToNext = 0,
	maxLevel = 100,
	skillPoints = 0,
	classId = nil :: string?,
	element = nil :: string?,
	learned = {} :: { [string]: boolean },
}

local page: Frame
local treeArea: Frame
local radialConnections: Frame
local radialNodes: Frame
local elementsContainer: Frame
local placeholder: TextLabel
local detailCard: Frame
local classBadge: TextLabel
local infoBadge: TextLabel
local detailName: TextLabel
local detailKind: TextLabel
local detailDesc: TextLabel
local detailReq: TextLabel
local detailStatus: TextLabel
local learnButton: TextButton

local builtClassId: string? = nil
local layoutMode: string? = nil
local selectedNodeId: string? = nil
local lastMessage: string? = nil
local nodeViews: { [string]: any } = {}
local connectionLines: { any } = {}
local positions: { [string]: any } = {}
local elementColumns: { [string]: any } = {}

local function addCorner(parent: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function addStroke(parent: Instance, color: Color3, thickness: number, transparency: number): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = transparency
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

local function newText(props: { [string]: any }): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.TextColor3 = COLORS.Text
	label.Font = Enum.Font.GothamMedium
	label.TextSize = 13
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	local parent = props.Parent
	for key, value in props do
		if key ~= "Parent" then
			(label :: any)[key] = value
		end
	end
	if parent then
		label.Parent = parent
	end
	return label
end

local function getClassData(): any
	return Classes.get(state.classId)
end

-- Texto de la elección de rama: elemento (Mago) o especialidad (Guerrero).
local function getChoiceInfo(): any
	local tree = SkillTrees.get(state.classId)
	return {
		title = if tree and tree.ChoiceTitle then tree.ChoiceTitle else "Elemento",
		upper = if tree and tree.ChoiceUpper then tree.ChoiceUpper else "ELEMENTO",
		lower = if tree and tree.ChoiceLower then tree.ChoiceLower else "elemento",
	}
end

local function elementName(elementId: string?): string
	if not elementId then
		return "—"
	end
	return SkillTrees.elementDisplayName(elementId)
end

local function elementUpper(elementId: string?): string
	if not elementId then
		return "—"
	end
	local def = SkillTrees.getElement(elementId)
	if def and def.Name then
		return def.Name
	end
	return string.upper(elementId)
end

local function getClassAccent(): Color3
	local classData = getClassData()
	return if classData then classData.Color else COLORS.Gold
end

local function getNodeColor(node: any): Color3
	if node and node.Element then
		local elementDef = SkillTrees.getElement(node.Element)
		if elementDef then
			return elementDef.Color
		end
	end
	return getClassAccent()
end

local function getNodeStatus(node: any): string
	if node.Kind == "AutoAttack" then
		if state.element and state.element ~= node.Element then
			return "auto_locked"
		end
		return "auto"
	end
	local learned = state.learned or {}
	if learned[node.Id] then
		return "owned"
	end
	-- Restricción de elemento: una vez elegido, solo esa columna se puede aprender.
	if node.Element and state.element and node.Element ~= state.element then
		return "element"
	end
	if state.level < node.RequiredLevel then
		return "level"
	end
	for _, reqId in node.Requires or {} do
		local reqNode = SkillTrees.getNode(state.classId, reqId)
		local autoRequirement = reqNode and reqNode.Kind == "AutoAttack"
		if not autoRequirement and not learned[reqId] then
			return "requires"
		end
	end
	if state.skillPoints < (node.Cost or 1) then
		return "points"
	end
	return "available"
end

local function missingRequirementName(node: any): string
	local learned = state.learned or {}
	for _, reqId in node.Requires or {} do
		local reqNode = SkillTrees.getNode(state.classId, reqId)
		if not (reqNode and reqNode.Kind == "AutoAttack") and not learned[reqId] then
			return reqNode and reqNode.Name or reqId
		end
	end
	return ""
end

local function updateConnections()
	if #connectionLines == 0 then
		return
	end
	local learned = state.learned or {}
	for _, entry in connectionLines do
		local area = entry.area
		local size = area and area.AbsoluteSize
		local p1 = positions[entry.from]
		local p2 = positions[entry.to]
		if size and size.X > 1 and size.Y > 1 and p1 and p2 then
			local x1 = p1.X * size.X
			local y1 = p1.Y * size.Y
			local x2 = p2.X * size.X
			local y2 = p2.Y * size.Y
			local dx = x2 - x1
			local dy = y2 - y1
			local length = math.sqrt(dx * dx + dy * dy)
			local line = entry.frame
			line.Position = UDim2.fromOffset((x1 + x2) * 0.5, (y1 + y2) * 0.5)
			line.Rotation = math.deg(math.atan2(dy, dx))

			if entry.kind == "radial" then
				local fromOwned = entry.from == "__hub" or learned[entry.from] == true
				local toOwned = learned[entry.to] == true
				local accent = entry.color or getClassAccent()
				if toOwned then
					line.BackgroundColor3 = accent
					line.BackgroundTransparency = 0.15
					line.Size = UDim2.fromOffset(length, 4)
				elseif fromOwned then
					line.BackgroundColor3 = accent
					line.BackgroundTransparency = 0.55
					line.Size = UDim2.fromOffset(length, 3)
				else
					line.BackgroundColor3 = COLORS.Faint
					line.BackgroundTransparency = 0.35
					line.Size = UDim2.fromOffset(length, 3)
				end
			else
				local lockedElement = state.element ~= nil and entry.element ~= state.element
				local fromOwned = entry.fromAuto or learned[entry.from] == true
				local toOwned = learned[entry.to] == true
				local color = entry.color or COLORS.Gold
				if lockedElement then
					line.BackgroundColor3 = COLORS.Faint
					line.BackgroundTransparency = 0.7
					line.Size = UDim2.fromOffset(length, 2)
				elseif toOwned then
					line.BackgroundColor3 = color
					line.BackgroundTransparency = 0.1
					line.Size = UDim2.fromOffset(length, 4)
				elseif fromOwned then
					line.BackgroundColor3 = color
					line.BackgroundTransparency = 0.45
					line.Size = UDim2.fromOffset(length, 3)
				else
					line.BackgroundColor3 = color
					line.BackgroundTransparency = 0.72
					line.Size = UDim2.fromOffset(length, 2)
				end
			end
		end
	end
end

local function updateHeader()
	local classData = getClassData()
	local tree = SkillTrees.get(state.classId)
	if classBadge then
		if classData then
			if tree and tree.Layout == "Elements" then
				local choice = getChoiceInfo()
				local elementDef = SkillTrees.getElement(state.element)
				if elementDef then
					classBadge.Text = classData.Name .. " · " .. elementDef.Name
					classBadge.TextColor3 = elementDef.Color
				else
					classBadge.Text = classData.Name .. " · SIN " .. choice.upper
					classBadge.TextColor3 = classData.Color
				end
			else
				classBadge.Text = classData.Name
				classBadge.TextColor3 = classData.Color
			end
		else
			classBadge.Text = "SIN CLASE"
			classBadge.TextColor3 = COLORS.Dim
		end
	end
	if infoBadge then
		infoBadge.Text = string.format(
			"NIVEL %d / %d   ·   PUNTOS: %d",
			state.level,
			state.maxLevel,
			state.skillPoints
		)
		infoBadge.TextColor3 = if state.skillPoints > 0 then COLORS.Gold else COLORS.Soft
	end
end

local function updateElementColumns()
	if layoutMode ~= "Elements" then
		return
	end
	local choice = getChoiceInfo()
	for elementId, column in elementColumns do
		local color = column.elementDef.Color
		local learnedCount = 0
		for _, nodeId in column.abilityIds do
			if state.learned[nodeId] then
				learnedCount += 1
			end
		end
		column.headerCount.Text = string.format("%d / %d", learnedCount, #column.abilityIds)
		local chosen = state.element == elementId
		local locked = state.element ~= nil and not chosen
		column.stroke.Color = if chosen then color elseif locked then COLORS.SlotBorder else color
		column.stroke.Thickness = if chosen then 3 else 1.5
		column.stroke.Transparency = if chosen then 0 elseif locked then 0.45 else 0.2
		column.statusBadge.Visible = state.element ~= nil
		if chosen then
			column.statusBadge.Text = "TU " .. choice.upper
			column.statusBadge.TextColor3 = color
		else
			column.statusBadge.Text = "BLOQUEADO"
			column.statusBadge.TextColor3 = COLORS.Dim
		end
	end
end

local function updateNodeStates()
	if not builtClassId then
		return
	end
	for nodeId, view in nodeViews do
		local node = view.node
		local status = getNodeStatus(node)
		local color = view.color or getNodeColor(node)
		view.ring.Visible = nodeId == selectedNodeId

		if node.Kind == "AutoAttack" then
			if status == "auto" then
				view.circle.BackgroundColor3 = color
				view.circle.TextColor3 = Color3.fromRGB(18, 20, 28)
				view.stroke.Color = Color3.fromRGB(255, 246, 225)
				view.stroke.Transparency = 0
				view.label.TextColor3 = color
			else
				view.circle.BackgroundColor3 = COLORS.Slot
				view.circle.TextColor3 = COLORS.Dim
				view.stroke.Color = COLORS.SlotBorder
				view.stroke.Transparency = 0.3
				view.label.TextColor3 = COLORS.Dim
			end
		elseif status == "owned" then
			view.circle.BackgroundColor3 = color
			view.circle.TextColor3 = Color3.fromRGB(18, 20, 28)
			view.stroke.Color = Color3.fromRGB(255, 246, 225)
			view.stroke.Transparency = 0
			view.label.TextColor3 = color
		elseif status == "available" then
			view.circle.BackgroundColor3 = COLORS.Card
			view.circle.TextColor3 = color
			view.stroke.Color = color
			view.stroke.Transparency = 0
			view.label.TextColor3 = COLORS.Text
		else
			view.circle.BackgroundColor3 = COLORS.Slot
			view.circle.TextColor3 = COLORS.Dim
			view.stroke.Color = COLORS.SlotBorder
			view.stroke.Transparency = 0.15
			view.label.TextColor3 = COLORS.Dim
		end

		-- Los nodos con icono propio se atenuan cuando estan bloqueados.
		if view.icon then
			if status == "owned" or status == "available" or status == "auto" then
				view.icon.ImageTransparency = 0
			else
				view.icon.ImageTransparency = 0.55
			end
		end
	end
end

local function updateDetail()
	if not detailCard then
		return
	end
	if not builtClassId or not selectedNodeId then
		detailCard.Visible = false
		return
	end
	local node = SkillTrees.getNode(builtClassId, selectedNodeId)
	if not node then
		detailCard.Visible = false
		return
	end
	detailCard.Visible = true
	local color = getNodeColor(node)
	local choice = getChoiceInfo()
	detailName.Text = node.Name
	detailName.TextColor3 = color
	if node.Kind == "AutoAttack" then
		detailKind.Text = "AUTOATAQUE · " .. elementUpper(node.Element)
	elseif node.Kind == "Ability" then
		if node.Slot and node.Element then
			detailKind.Text = string.format("HABILIDAD %s · %s", node.Slot, elementUpper(node.Element))
		else
			detailKind.Text = "HABILIDAD DE CLASE"
		end
	else
		detailKind.Text = "PASIVA"
	end
	detailKind.TextColor3 = color
	detailDesc.Text = node.Description or ""

	local lines = {}
	if node.Kind == "AutoAttack" then
		table.insert(lines, "Nivel requerido: 1")
		table.insert(lines, choice.title .. ": " .. elementName(node.Element))
		table.insert(lines, "Desbloqueado desde el inicio")
	else
		table.insert(lines, string.format("Nivel requerido: %d", node.RequiredLevel))
		if node.Element then
			table.insert(lines, choice.title .. ": " .. elementName(node.Element))
		end
		if node.Requires and #node.Requires > 0 then
			local names = {}
			for _, reqId in ipairs(node.Requires) do
				local reqNode = SkillTrees.getNode(builtClassId, reqId)
				if not (reqNode and reqNode.Kind == "AutoAttack") then
					table.insert(names, reqNode and reqNode.Name or reqId)
				end
			end
			table.insert(lines, "Requiere: " .. (#names > 0 and table.concat(names, ", ") or "—"))
		else
			table.insert(lines, "Requiere: —")
		end
		local cost = node.Cost or 1
		table.insert(lines, string.format("Coste: %d punto%s de habilidad", cost, if cost == 1 then "" else "s"))
	end
	detailReq.Text = table.concat(lines, "\n")

	local status = getNodeStatus(node)
	local statusText, statusColor, buttonText, buttonColor, buttonTextColor, canLearn
	if status == "auto" then
		if state.element == node.Element then
			statusText = string.format("Tu autoataque es de %s.", elementName(node.Element))
		else
			statusText = "Ya viene desbloqueado al empezar. Elige esta rama aprendiendo su primera habilidad."
		end
		statusColor = COLORS.Green
		buttonText = "YA DESBLOQUEADO"
		buttonColor = Color3.fromRGB(36, 42, 60)
		buttonTextColor = color
		canLearn = false
	elseif status == "auto_locked" then
		statusText = string.format(
			"Tu %s es %s: esta rama de %s está bloqueada.",
			choice.lower,
			elementName(state.element),
			elementName(node.Element)
		)
		statusColor = COLORS.Red
		buttonText = "BLOQUEADO"
		buttonColor = Color3.fromRGB(45, 48, 66)
		buttonTextColor = COLORS.Dim
		canLearn = false
	elseif status == "owned" then
		statusText = "Mejora aprendida."
		statusColor = COLORS.Green
		buttonText = "APRENDIDA"
		buttonColor = Color3.fromRGB(40, 78, 56)
		buttonTextColor = COLORS.Green
		canLearn = false
	elseif status == "available" then
		if node.Element and not state.element then
			statusText = string.format(
				"Lista para aprender. Al aprenderla eliges %s como tu %s.",
				elementName(node.Element),
				choice.lower
			)
		else
			statusText = "Lista para aprender."
		end
		statusColor = COLORS.Green
		buttonText = "APRENDER (1 PUNTO)"
		buttonColor = color
		buttonTextColor = Color3.fromRGB(18, 20, 28)
		canLearn = true
	elseif status == "element" then
		local chosenName = elementName(state.element)
		statusText = string.format(
			"Tu %s ya es %s. Solo puedes aprender habilidades de %s.",
			choice.lower,
			chosenName,
			chosenName
		)
		statusColor = COLORS.Red
		buttonText = "BLOQUEADO"
		buttonColor = Color3.fromRGB(45, 48, 66)
		buttonTextColor = COLORS.Dim
		canLearn = false
	elseif status == "level" then
		statusText = string.format("Necesitas nivel %d para aprenderla.", node.RequiredLevel)
		statusColor = COLORS.Red
		buttonText = string.format("NIVEL %d REQUERIDO", node.RequiredLevel)
		buttonColor = Color3.fromRGB(45, 48, 66)
		buttonTextColor = COLORS.Dim
		canLearn = false
	elseif status == "requires" then
		local missing = missingRequirementName(node)
		statusText = "Primero aprende " .. missing .. "."
		statusColor = COLORS.Red
		buttonText = "REQUIERE " .. string.upper(missing)
		buttonColor = Color3.fromRGB(45, 48, 66)
		buttonTextColor = COLORS.Dim
		canLearn = false
	else
		statusText = "No te quedan puntos de habilidad."
		statusColor = COLORS.Red
		buttonText = "SIN PUNTOS"
		buttonColor = Color3.fromRGB(45, 48, 66)
		buttonTextColor = COLORS.Dim
		canLearn = false
	end

	if lastMessage then
		statusText = lastMessage
		statusColor = COLORS.Red
		canLearn = false
	end

	detailStatus.Text = statusText
	detailStatus.TextColor3 = statusColor
	learnButton.Text = buttonText
	learnButton.BackgroundColor3 = buttonColor
	learnButton.TextColor3 = buttonTextColor
	learnButton.AutoButtonColor = canLearn
end

local function selectNode(nodeId: string)
	if selectedNodeId == nodeId then
		return
	end
	selectedNodeId = nodeId
	lastMessage = nil
	updateNodeStates()
	updateDetail()
end

local function addRadialNode(node: any, accent: Color3, isAbility: boolean)
	local diameter = if isAbility then 82 else 56
	local container = Instance.new("Frame")
	container.Name = "Node_" .. node.Id
	container.AnchorPoint = Vector2.new(0.5, 0.5)
	container.Position = UDim2.fromScale(node.Pos.X, node.Pos.Y)
	container.Size = UDim2.fromOffset(diameter, diameter)
	container.BackgroundTransparency = 1
	container.ZIndex = 4
	container.Parent = radialNodes

	local ring = Instance.new("Frame")
	ring.Name = "SelectionRing"
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.new(1, 14, 1, 14)
	ring.BackgroundTransparency = 1
	ring.BorderSizePixel = 0
	ring.Visible = false
	ring.ZIndex = 3
	ring.Parent = container
	addCorner(ring, 100)
	local ringStroke = Instance.new("UIStroke")
	ringStroke.Color = Color3.fromRGB(245, 245, 255)
	ringStroke.Thickness = 2.5
	ringStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	ringStroke.Parent = ring

	local circle = Instance.new("TextButton")
	circle.Name = "Button"
	circle.Size = UDim2.fromScale(1, 1)
	circle.BackgroundColor3 = COLORS.Card
	circle.BorderSizePixel = 0
	circle.AutoButtonColor = false
	circle.Text = node.Icon or "?"
	circle.Font = Enum.Font.GothamBlack
	circle.TextSize = if isAbility then 25 else 13
	circle.TextColor3 = COLORS.Dim
	circle.ZIndex = 4
	circle.Parent = container
	addCorner(circle, 100)
	local stroke = addStroke(circle, COLORS.SlotBorder, if isAbility then 3 else 2, 0.15)

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 1, 8)
	label.Size = UDim2.fromOffset(if isAbility then 160 else 118, 30)
	label.Font = Enum.Font.GothamBold
	label.TextSize = if isAbility then 13 else 11
	label.TextColor3 = COLORS.Dim
	label.TextWrapped = true
	label.Text = node.Short or node.Name
	label.ZIndex = 5
	label.Parent = container

	circle.Activated:Connect(function()
		selectNode(node.Id)
	end)

	nodeViews[node.Id] = {
		container = container,
		circle = circle,
		stroke = stroke,
		ring = ring,
		ringStroke = ringStroke,
		label = label,
		node = node,
		color = accent,
	}
end

local function buildRadialTree(classId: string, tree: any)
	radialConnections.Visible = true
	radialNodes.Visible = true
	elementsContainer.Visible = false
	local accent = getClassAccent()

	-- Centrito decorativo de la clase (raíz del árbol).
	local hub = Instance.new("Frame")
	hub.Name = "Hub"
	hub.AnchorPoint = Vector2.new(0.5, 0.5)
	hub.Position = UDim2.fromScale(HUB_POS.X, HUB_POS.Y)
	hub.Size = UDim2.fromOffset(44, 44)
	hub.BackgroundColor3 = COLORS.Card
	hub.BorderSizePixel = 0
	hub.ZIndex = 4
	hub.Parent = radialNodes
	addCorner(hub, 100)
	addStroke(hub, accent, 2.5, 0.1)
	local hubText = Instance.new("TextLabel")
	hubText.Name = "HubLetter"
	hubText.BackgroundTransparency = 1
	hubText.Size = UDim2.fromScale(1, 1)
	hubText.Font = Enum.Font.GothamBlack
	hubText.TextSize = 17
	hubText.TextColor3 = accent
	hubText.Text = string.sub(getClassData() and getClassData().Name or classId, 1, 1)
	hubText.ZIndex = 5
	hubText.Parent = hub
	positions["__hub"] = HUB_POS

	local function addConnection(fromId: string, toId: string)
		local line = Instance.new("Frame")
		line.Name = "Line_" .. fromId .. "_" .. toId
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.BackgroundColor3 = COLORS.Faint
		line.BackgroundTransparency = 0.35
		line.BorderSizePixel = 0
		line.Size = UDim2.fromOffset(10, 3)
		line.ZIndex = 1
		line.Parent = radialConnections
		table.insert(connectionLines, {
			kind = "radial",
			area = treeArea,
			from = fromId,
			to = toId,
			frame = line,
			color = accent,
		})
	end

	for _, node in tree.Nodes do
		positions[node.Id] = node.Pos
		addRadialNode(node, accent, node.Kind == "Ability")
	end

	for _, node in tree.Nodes do
		local requires = node.Requires or {}
		if #requires == 0 then
			addConnection("__hub", node.Id)
		else
			for _, reqId in ipairs(requires) do
				addConnection(reqId, node.Id)
			end
		end
	end
end

local function buildElementTree(classId: string, tree: any)
	radialConnections.Visible = false
	radialNodes.Visible = false
	elementsContainer.Visible = true

	for columnIndex, elementId in ipairs(tree.Elements or SkillTrees.ElementOrder) do
		local elementDef = SkillTrees.getElement(elementId)
		if elementDef then
			local color = elementDef.Color

			local column = Instance.new("Frame")
			column.Name = "Column_" .. elementId
			column.LayoutOrder = columnIndex
			column.Size = UDim2.new(1 / 3, -6, 1, 0)
			column.BackgroundColor3 = elementDef.BackgroundBottom
			column.BorderSizePixel = 0
			column.Parent = elementsContainer
			addCorner(column, 14)
			local gradient = Instance.new("UIGradient")
			gradient.Rotation = 90
			gradient.Color = ColorSequence.new(elementDef.BackgroundTop, elementDef.BackgroundBottom)
			gradient.Parent = column
			local columnStroke = addStroke(column, color, 1.5, 0.2)
			column.ZIndex = 1

			local connections = Instance.new("Frame")
			connections.Name = "Connections"
			connections.Size = UDim2.fromScale(1, 1)
			connections.BackgroundTransparency = 1
			connections.ZIndex = 1
			connections.Parent = column

			local nodes = Instance.new("Frame")
			nodes.Name = "Nodes"
			nodes.Size = UDim2.fromScale(1, 1)
			nodes.BackgroundTransparency = 1
			nodes.ZIndex = 2
			nodes.Parent = column

			-- Cabecera del sector: icono + nombre del elemento + contador.
			local headerIcon = Instance.new("Frame")
			headerIcon.Name = "ElementIcon"
			headerIcon.Position = UDim2.fromOffset(10, 8)
			headerIcon.Size = UDim2.fromOffset(22, 22)
			headerIcon.BackgroundColor3 = color
			headerIcon.BorderSizePixel = 0
			headerIcon.ZIndex = 4
			headerIcon.Parent = column
			addCorner(headerIcon, 6)
			local iconLabel = Instance.new("TextLabel")
			iconLabel.BackgroundTransparency = 1
			iconLabel.Size = UDim2.fromScale(1, 1)
			iconLabel.Font = Enum.Font.GothamBlack
			iconLabel.TextSize = 13
			iconLabel.TextColor3 = Color3.fromRGB(18, 20, 28)
			iconLabel.Text = elementDef.Icon or "?"
			iconLabel.ZIndex = 5
			iconLabel.Parent = headerIcon

			local nameLabel = Instance.new("TextLabel")
			nameLabel.Name = "ElementName"
			nameLabel.BackgroundTransparency = 1
			nameLabel.Position = UDim2.fromOffset(38, 8)
			nameLabel.Size = UDim2.new(1, -88, 0, 22)
			nameLabel.Font = Enum.Font.GothamBlack
			nameLabel.TextSize = 12
			nameLabel.TextScaled = true
			nameLabel.TextColor3 = COLORS.Text
			nameLabel.TextXAlignment = Enum.TextXAlignment.Left
			nameLabel.Text = elementDef.Name
			nameLabel.ZIndex = 4
			nameLabel.Parent = column

			local countLabel = newText({
				Name = "Count",
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -8, 0, 8),
				Size = UDim2.fromOffset(44, 22),
				Font = Enum.Font.GothamBold,
				TextSize = 11,
				TextColor3 = COLORS.Soft,
				TextXAlignment = Enum.TextXAlignment.Right,
				TextYAlignment = Enum.TextYAlignment.Center,
				TextWrapped = false,
				Text = "0 / 3",
				ZIndex = 4,
				Parent = column,
			})

			local statusBadge = newText({
				Name = "StatusBadge",
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 1, -20),
				Size = UDim2.fromOffset(130, 18),
				Font = Enum.Font.GothamBold,
				TextSize = 10,
				TextColor3 = COLORS.Dim,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextYAlignment = Enum.TextYAlignment.Center,
				TextWrapped = false,
				Text = "",
				Visible = false,
				ZIndex = 4,
				Parent = column,
			})

			elementColumns[elementId] = {
				column = column,
				stroke = columnStroke,
				headerCount = countLabel,
				statusBadge = statusBadge,
				elementDef = elementDef,
				abilityIds = {},
			}

			local autoNode: any = nil
			local qNode: any = nil
			local eNode: any = nil
			local rNode: any = nil

			local function addElementNode(node: any, isAuto: boolean)
				local sizePx = if isAuto then 58 else 46
				local container = Instance.new("Frame")
				container.Name = "Node_" .. node.Id
				container.AnchorPoint = Vector2.new(0.5, 0.5)
				container.Position = UDim2.fromScale(node.Pos.X, node.Pos.Y)
				container.Size = UDim2.fromOffset(sizePx, sizePx)
				container.BackgroundTransparency = 1
				container.ZIndex = 4
				container.Parent = nodes

				local ring = Instance.new("Frame")
				ring.Name = "SelectionRing"
				ring.AnchorPoint = Vector2.new(0.5, 0.5)
				ring.Position = UDim2.fromScale(0.5, 0.5)
				ring.Size = UDim2.new(1, if isAuto then 14 else 12, 1, if isAuto then 14 else 12)
				ring.BackgroundTransparency = 1
				ring.BorderSizePixel = 0
				ring.Visible = false
				ring.ZIndex = 3
				ring.Parent = container
				addCorner(ring, 100)
				local ringStroke = Instance.new("UIStroke")
				ringStroke.Color = Color3.fromRGB(245, 245, 255)
				ringStroke.Thickness = 2.5
				ringStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
				ringStroke.Parent = ring

				local circle = Instance.new("TextButton")
				circle.Name = "Button"
				circle.Size = UDim2.fromScale(1, 1)
				circle.BackgroundColor3 = COLORS.Slot
				circle.BorderSizePixel = 0
				circle.AutoButtonColor = false
				circle.Text = node.Icon or "?"
				circle.Font = Enum.Font.GothamBlack
				circle.TextSize = if isAuto then 24 else 19
				circle.TextColor3 = COLORS.Dim
				circle.ZIndex = 4
				circle.Parent = container
				addCorner(circle, if isAuto then 100 else 10)
				local stroke = addStroke(circle, COLORS.SlotBorder, if isAuto then 3 else 2, 0.15)

				-- Icono de la habilidad: nodos Auto/Q/E/R de las ramas con iconos propios.
				local iconLabel: ImageLabel? = nil
				local iconName: string? = nil
				if node.Kind == "Ability" or node.Kind == "AutoAttack" then
					local nodeIcons: any = nil
					if classId == "Guerrero" then
						nodeIcons = if elementId == "Tanque"
							then TANQUE_NODE_ICONS
							elseif elementId == "Paladin"
							then PALADIN_NODE_ICONS
							elseif elementId == "Espadachin" then ESPADACHIN_NODE_ICONS
							else nil
					elseif classId == "Mago" then
						nodeIcons = if elementId == "Fuego"
							then FUEGO_NODE_ICONS
							elseif elementId == "Hielo" then HIELO_NODE_ICONS
							else nil
					end
					if nodeIcons then
						iconName = nodeIcons[node.Id]
					end
				end
				if iconName then
					local editable = Hud.getAbilityIcon(iconName)
					if editable then
						circle.Text = ""
						local image = Instance.new("ImageLabel")
						image.Name = "SkillIcon"
						image.BackgroundTransparency = 1
						image.BorderSizePixel = 0
						image.Size = UDim2.fromScale(1, 1)
						image.ImageContent = Content.fromObject(editable)
						image.ResampleMode = Enum.ResamplerMode.Default
						image.ZIndex = 4
						image.Parent = circle
						addCorner(image, if isAuto then 100 else 10)
						iconLabel = image
					end
				end

				local label = Instance.new("TextLabel")
				label.Name = "Label"
				label.BackgroundTransparency = 1
				label.AnchorPoint = Vector2.new(0.5, 0)
				label.Position = UDim2.new(0.5, 0, 1, 6)
				label.Size = UDim2.fromOffset(if isAuto then 96 else 80, if isAuto then 14 else 24)
				label.Font = Enum.Font.GothamBold
				label.TextSize = if isAuto then 9 else 9
				label.TextColor3 = COLORS.Dim
				label.TextWrapped = true
				label.Text = node.Short or node.Name
				label.ZIndex = 5
				label.Parent = container

				circle.Activated:Connect(function()
					selectNode(node.Id)
				end)

				nodeViews[node.Id] = {
					container = container,
					circle = circle,
					stroke = stroke,
					ring = ring,
					ringStroke = ringStroke,
					label = label,
					icon = iconLabel,
					node = node,
					color = color,
				}
				positions[node.Id] = node.Pos
			end

			for _, node in tree.Nodes do
				if node.Element == elementId then
					if node.Kind == "AutoAttack" then
						autoNode = node
					elseif node.Slot == "Q" then
						qNode = node
					elseif node.Slot == "E" then
						eNode = node
					elseif node.Slot == "R" then
						rNode = node
					end
				end
			end

			local abilityNodes = { qNode, eNode, rNode }
			for _, node in abilityNodes do
				if node then
					table.insert(elementColumns[elementId].abilityIds, node.Id)
				end
			end
			if autoNode then
				addElementNode(autoNode, true)
			end
			for _, node in abilityNodes do
				if node then
					addElementNode(node, false)
				end
			end

			local function addLine(fromId: string, toId: string, fromAuto: boolean)
				local line = Instance.new("Frame")
				line.Name = "Line_" .. toId
				line.AnchorPoint = Vector2.new(0.5, 0.5)
				line.BackgroundColor3 = color
				line.BackgroundTransparency = 0.6
				line.BorderSizePixel = 0
				line.Size = UDim2.fromOffset(10, 2)
				line.ZIndex = 1
				line.Parent = connections
				table.insert(connectionLines, {
					kind = "element",
					area = column,
					from = fromId,
					to = toId,
					frame = line,
					color = color,
					element = elementId,
					fromAuto = fromAuto,
				})
			end

			if autoNode and qNode then
				addLine(autoNode.Id, qNode.Id, true)
			end
			if qNode and eNode then
				addLine(qNode.Id, eNode.Id, false)
			end
			if eNode and rNode then
				addLine(eNode.Id, rNode.Id, false)
			end

			column:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateConnections)
		end
	end
end

local function clearBuilt()
	radialConnections:ClearAllChildren()
	radialNodes:ClearAllChildren()
	-- elementsContainer conserva su UIListLayout: solo se quitan las columnas.
	for _, child in elementsContainer:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	nodeViews = {}
	connectionLines = {}
	positions = {}
	elementColumns = {}
end

local function refreshAll()
	if not page then
		return
	end
	local tree = SkillTrees.get(state.classId)
	if not tree then
		builtClassId = nil
		layoutMode = nil
		selectedNodeId = nil
		clearBuilt()
		radialConnections.Visible = false
		radialNodes.Visible = false
		elementsContainer.Visible = false
		placeholder.Visible = true
		detailCard.Visible = false
		updateHeader()
		return
	end

	placeholder.Visible = false
	if builtClassId ~= state.classId then
		builtClassId = state.classId
		layoutMode = tree.Layout or "Radial"
		selectedNodeId = nil
		clearBuilt()
		if layoutMode == "Elements" then
			buildElementTree(state.classId, tree)
		else
			buildRadialTree(state.classId, tree)
		end
	end
	if not selectedNodeId or not nodeViews[selectedNodeId] then
		selectedNodeId = tree.Nodes[1].Id
	end
	updateHeader()
	updateNodeStates()
	updateConnections()
	updateElementColumns()
	updateDetail()
end

local function onProgressState(payload: any)
	if type(payload) ~= "table" then
		return
	end
	if type(payload.level) == "number" then
		state.level = payload.level
	end
	if type(payload.xp) == "number" then
		state.xp = payload.xp
	end
	if type(payload.xpToNext) == "number" then
		state.xpToNext = payload.xpToNext
	end
	if type(payload.maxLevel) == "number" then
		state.maxLevel = payload.maxLevel
	end
	if type(payload.skillPoints) == "number" then
		state.skillPoints = payload.skillPoints
	end
	state.classId = if type(payload.classId) == "string" then payload.classId else nil
	state.element = if type(payload.element) == "string" then payload.element else nil
	state.learned = if type(payload.learned) == "table" then payload.learned else {}

	if payload.event == "error" and type(payload.message) == "string" then
		lastMessage = payload.message
	else
		lastMessage = nil
	end

	refreshAll()
end

function SkillTreePage.create(parent: Instance): Frame
	page = Instance.new("Frame")
	page.Name = "SkillPage"
	page.Size = UDim2.fromScale(1, 1)
	page.BackgroundTransparency = 1
	page.BorderSizePixel = 0
	page.Visible = false
	page.Parent = parent

	newText({
		Name = "Title",
		Position = UDim2.fromOffset(20, 58),
		Size = UDim2.fromOffset(280, 26),
		Font = Enum.Font.GothamBlack,
		TextSize = 20,
		TextColor3 = COLORS.Text,
		TextWrapped = false,
		Text = "ÁRBOL DE HABILIDADES",
		Parent = page,
	})

	classBadge = newText({
		Name = "ClassBadge",
		Position = UDim2.fromOffset(308, 60),
		Size = UDim2.fromOffset(190, 24),
		Font = Enum.Font.GothamBlack,
		TextSize = 15,
		TextScaled = true,
		TextColor3 = COLORS.Dim,
		TextWrapped = false,
		Text = "SIN CLASE",
		Parent = page,
	})

	infoBadge = newText({
		Name = "InfoBadge",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -20, 0, 60),
		Size = UDim2.fromOffset(220, 24),
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextColor3 = COLORS.Soft,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextWrapped = false,
		Text = "NIVEL 1 / 100   ·   PUNTOS: 0",
		Parent = page,
	})

	-- Área del árbol (izquierda).
	treeArea = Instance.new("Frame")
	treeArea.Name = "TreeArea"
	treeArea.Position = UDim2.fromOffset(20, 96)
	treeArea.Size = UDim2.new(1, -306, 1, -112)
	treeArea.BackgroundTransparency = 1
	treeArea.BorderSizePixel = 0
	treeArea.Parent = page

	local treeBackdrop = Instance.new("Frame")
	treeBackdrop.Name = "Backdrop"
	treeBackdrop.Size = UDim2.fromScale(1, 1)
	treeBackdrop.BackgroundColor3 = Color3.fromRGB(10, 12, 20)
	treeBackdrop.BackgroundTransparency = 0.35
	treeBackdrop.BorderSizePixel = 0
	treeBackdrop.ZIndex = 0
	treeBackdrop.Parent = treeArea
	addCorner(treeBackdrop, 14)
	addStroke(treeBackdrop, COLORS.CardBorder, 1.5, 0.5)

	radialConnections = Instance.new("Frame")
	radialConnections.Name = "Connections"
	radialConnections.Size = UDim2.fromScale(1, 1)
	radialConnections.BackgroundTransparency = 1
	radialConnections.ZIndex = 1
	radialConnections.Parent = treeArea

	radialNodes = Instance.new("Frame")
	radialNodes.Name = "Nodes"
	radialNodes.Size = UDim2.fromScale(1, 1)
	radialNodes.BackgroundTransparency = 1
	radialNodes.ZIndex = 2
	radialNodes.Parent = treeArea

	elementsContainer = Instance.new("Frame")
	elementsContainer.Name = "Elements"
	elementsContainer.Size = UDim2.fromScale(1, 1)
	elementsContainer.BackgroundTransparency = 1
	elementsContainer.Visible = false
	elementsContainer.ZIndex = 3
	elementsContainer.Parent = treeArea
	local columnsLayout = Instance.new("UIListLayout")
	columnsLayout.FillDirection = Enum.FillDirection.Horizontal
	columnsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	columnsLayout.Padding = UDim.new(0, 8)
	columnsLayout.Parent = elementsContainer

	placeholder = newText({
		Name = "Placeholder",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -48, 0, 96),
		Font = Enum.Font.GothamMedium,
		TextSize = 15,
		TextColor3 = COLORS.Soft,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextWrapped = true,
		Text = "Elige una clase para ver su árbol de habilidades.\nPuedes elegirla al entrar al juego o desde la pestaña RAZAS (CLASE).",
		ZIndex = 5,
		Parent = treeArea,
	})

	-- Ficha del nodo seleccionado (derecha).
	detailCard = Instance.new("Frame")
	detailCard.Name = "DetailCard"
	detailCard.AnchorPoint = Vector2.new(1, 0)
	detailCard.Position = UDim2.new(1, -20, 0, 96)
	detailCard.Size = UDim2.new(0, 250, 1, -112)
	detailCard.BackgroundColor3 = COLORS.Card
	detailCard.BackgroundTransparency = 0.2
	detailCard.BorderSizePixel = 0
	detailCard.Visible = false
	detailCard.Parent = page
	addCorner(detailCard, 14)
	addStroke(detailCard, COLORS.CardBorder, 1.5, 0.4)

	detailName = newText({
		Name = "NodeName",
		Position = UDim2.fromOffset(16, 16),
		Size = UDim2.new(1, -32, 0, 28),
		Font = Enum.Font.GothamBlack,
		TextSize = 18,
		TextColor3 = COLORS.Gold,
		TextWrapped = false,
		Text = "—",
		Parent = detailCard,
	})
	detailKind = newText({
		Name = "NodeKind",
		Position = UDim2.fromOffset(16, 46),
		Size = UDim2.new(1, -32, 0, 18),
		Font = Enum.Font.GothamBold,
		TextSize = 11,
		TextColor3 = COLORS.Gold,
		TextWrapped = false,
		Text = "PASIVA",
		Parent = detailCard,
	})
	detailDesc = newText({
		Name = "NodeDesc",
		Position = UDim2.fromOffset(16, 74),
		Size = UDim2.new(1, -32, 0, 76),
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		TextColor3 = COLORS.Text,
		TextWrapped = true,
		Text = "",
		Parent = detailCard,
	})
	detailReq = newText({
		Name = "NodeReq",
		Position = UDim2.fromOffset(16, 154),
		Size = UDim2.new(1, -32, 0, 86),
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		TextColor3 = COLORS.Soft,
		TextWrapped = true,
		Text = "",
		Parent = detailCard,
	})
	detailStatus = newText({
		Name = "NodeStatus",
		Position = UDim2.fromOffset(16, 244),
		Size = UDim2.new(1, -32, 0, 46),
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextColor3 = COLORS.Green,
		TextWrapped = true,
		Text = "",
		Parent = detailCard,
	})

	learnButton = Instance.new("TextButton")
	learnButton.Name = "LearnButton"
	learnButton.AnchorPoint = Vector2.new(0.5, 1)
	learnButton.Position = UDim2.new(0.5, 0, 1, -16)
	learnButton.Size = UDim2.new(1, -32, 0, 44)
	learnButton.BorderSizePixel = 0
	learnButton.Font = Enum.Font.GothamBold
	learnButton.TextScaled = true
	learnButton.TextColor3 = Color3.fromRGB(18, 20, 28)
	learnButton.BackgroundColor3 = COLORS.Gold
	learnButton.Text = "APRENDER (1 PUNTO)"
	learnButton.Parent = detailCard
	addCorner(learnButton, 10)

	learnButton.Activated:Connect(function()
		if not selectedNodeId then
			return
		end
		local view = nodeViews[selectedNodeId]
		if not view then
			return
		end
		local status = getNodeStatus(view.node)
		if status == "auto" or status == "auto_locked" then
			return
		end
		if status ~= "available" then
			if status == "level" then
				lastMessage = string.format("Necesitas nivel %d para esta mejora.", view.node.RequiredLevel)
			elseif status == "requires" then
				lastMessage = "Primero aprende " .. missingRequirementName(view.node) .. "."
			elseif status == "points" then
				lastMessage = "No te quedan puntos de habilidad."
			elseif status == "element" then
				local choice = getChoiceInfo()
				local chosenName = elementName(state.element)
				lastMessage = string.format(
					"Tu %s ya es %s. Solo puedes aprender habilidades de %s.",
					choice.lower,
					chosenName,
					chosenName
				)
			end
			updateDetail()
			return
		end
		lastMessage = nil
		SpendRemote:FireServer(selectedNodeId)
	end)

	treeArea:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateConnections)
	StateRemote.OnClientEvent:Connect(onProgressState)

	refreshAll()
	return page
end

-- Llamado por RaceGui al mostrar la pestaña HABILIDADES (para recalcular las líneas).
function SkillTreePage.onShown()
	updateConnections()
end

return SkillTreePage
