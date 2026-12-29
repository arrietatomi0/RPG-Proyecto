-- Selección de clase y tipo al entrar al juego (y botón para cambiarla desde TAB).
-- Paso 1: Guerrero o Mago.
-- Paso 2: según la clase, su elemento (Mago) o especialidad (Guerrero).
-- Al confirmar se elige también el autoataque (clic izquierdo) de ese tipo.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Classes = require(ReplicatedStorage.Shared.Classes)
local SkillTrees = require(ReplicatedStorage.Shared.SkillTrees)
local FireSpells = require(ReplicatedStorage.Shared.FireSpells)
local PaladinSpells = require(ReplicatedStorage.Shared.PaladinSpells)
local EspadachinSpells = require(ReplicatedStorage.Shared.EspadachinSpells)
local TanqueSpells = require(ReplicatedStorage.Shared.TanqueSpells)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local ClassSelectGui = {}

local player = Players.LocalPlayer
local ChooseRemote = Remotes.get("ChooseClass")
local StateRemote = Remotes.get("ClassState")
local ProgressRemote = Remotes.get("ProgressState")

local overlay: Frame
local titleLabel: TextLabel
local subtitleLabel: TextLabel
local cardsRow: Frame
local subtypeRow: Frame
local backButton: TextButton

local chosenClassId: string? = nil
local chosenSubtype: string? = nil
local currentClassId: string? = nil
local currentElement: string? = nil
local currentHasLearned = false
local pendingClassId: string? = nil
local pendingSubtype: string? = nil

local COLORS = {
	Panel = Color3.fromRGB(16, 18, 28),
	Card = Color3.fromRGB(28, 32, 48),
	Text = Color3.fromRGB(235, 238, 250),
	Soft = Color3.fromRGB(180, 188, 208),
	Locked = Color3.fromRGB(90, 96, 116),
}

local SUBTYPE_DESC = {
	Fuego = "Bola de fuego a distancia. Elige la rama de Fuego en el árbol.",
	Hielo = "Proyectil arcano a distancia. Rama de Hielo.",
	Tierra = "Proyectil arcano a distancia. Rama de Tierra.",
	Tanque = "Golpe aplastante cuerpo a cuerpo en arco. Elige la rama de Tanque.",
	Paladin = "Tajo con espada en arco. Elige la rama de Paladín.",
	Espadachin = "Golpe de arco cuerpo a cuerpo. Rama de Espadachín.",
}

local function getAutoattackInfo(classId: string, subtypeId: string): (string, string)
	local classData = Classes.get(classId)
	local autoName = if classData then classData.Basic.Name else "Ataque"
	local desc = SUBTYPE_DESC[subtypeId] or (if classData then classData.Description else "")
	if classId == "Mago" and subtypeId == FireSpells.ElementId then
		autoName = FireSpells.Basic.Name
	elseif classId == "Guerrero" and subtypeId == TanqueSpells.ElementId then
		autoName = TanqueSpells.Basic.Name
	elseif classId == "Guerrero" and subtypeId == PaladinSpells.ElementId then
		autoName = PaladinSpells.Basic.Name
	elseif classId == "Guerrero" and subtypeId == EspadachinSpells.ElementId then
		autoName = EspadachinSpells.Basic.Name
	end
	return autoName, desc
end

local function addCorner(parent: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function newText(props: { [string]: any }): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.TextColor3 = COLORS.Text
	label.Font = Enum.Font.Gotham
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	for key, value in props do
		(label :: any)[key] = value
	end
	return label
end

local function newButton(props: { [string]: any }): TextButton
	local button = Instance.new("TextButton")
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamBold
	button.TextScaled = true
	button.TextColor3 = Color3.fromRGB(14, 16, 24)
	for key, value in props do
		(button :: any)[key] = value
	end
	addCorner(button, 10)
	return button
end

local showClassStep: () -> ()
local showSubtypeStep: (any) -> ()

local function clearChildren(frame: Frame)
	for _, child in frame:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
end

local function makeClassCards()
	clearChildren(cardsRow)
	for _, classData in Classes.List do
		local card = Instance.new("Frame")
		card.Name = classData.Id .. "Card"
		card.Size = UDim2.fromOffset(305, 232)
		card.BackgroundColor3 = COLORS.Card
		card.BorderSizePixel = 0
		card.ZIndex = 23
		card.Parent = cardsRow
		addCorner(card, 14)

		local stroke = Instance.new("UIStroke")
		stroke.Color = classData.Color
		stroke.Thickness = 3
		stroke.Parent = card

		local accent = Instance.new("Frame")
		accent.Position = UDim2.fromOffset(0, 0)
		accent.Size = UDim2.new(1, 0, 0, 8)
		accent.BackgroundColor3 = classData.Color
		accent.BorderSizePixel = 0
		accent.Parent = card

		newText({
			Name = "Name",
			ZIndex = 24,
			Position = UDim2.fromOffset(20, 22),
			Size = UDim2.new(1, -40, 0, 34),
			Font = Enum.Font.GothamBlack,
			TextSize = 26,
			TextColor3 = classData.Color,
			Text = classData.Name,
			Parent = card,
		})
		newText({
			Name = "Tagline",
			ZIndex = 24,
			Position = UDim2.fromOffset(20, 58),
			Size = UDim2.new(1, -40, 0, 20),
			Font = Enum.Font.GothamMedium,
			TextSize = 14,
			TextColor3 = COLORS.Soft,
			Text = classData.Tagline,
			Parent = card,
		})
		newText({
			Name = "Desc",
			ZIndex = 24,
			Position = UDim2.fromOffset(20, 86),
			Size = UDim2.new(1, -40, 0, 62),
			TextSize = 13,
			Text = classData.Description,
			Parent = card,
		})
		newText({
			Name = "Skills",
			ZIndex = 24,
			Position = UDim2.fromOffset(20, 150),
			Size = UDim2.new(1, -40, 0, 34),
			TextSize = 13,
			TextColor3 = classData.Color,
			Font = Enum.Font.GothamBold,
			Text = string.format("Clic: %s  (%d dmg)\nQ: %s  (%d dmg)",
				classData.Basic.Name, classData.Basic.Damage,
				classData.Ability.Name, classData.Ability.Damage),
			Parent = card,
		})

		local button = newButton({
			Name = "Choose",
			ZIndex = 24,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -16),
			Size = UDim2.fromOffset(180, 40),
			BackgroundColor3 = classData.Color,
			Text = "ELEGIR " .. classData.Name,
			Parent = card,
		})
		button.MouseButton1Click:Connect(function()
			showSubtypeStep(classData)
		end)
	end
end

local function makeSubtypeCards(classData: any)
	clearChildren(subtypeRow)
	local tree = SkillTrees.get(classData.Id)
	local elements = if tree and tree.Elements then tree.Elements else {}
	for _, subtypeId in elements do
		local def = SkillTrees.getElement(subtypeId) or { Name = subtypeId, DisplayName = subtypeId, Color = classData.Color }
		local displayName = def.DisplayName or def.Name or subtypeId
		local color = def.Color or classData.Color
		local autoName, desc = getAutoattackInfo(classData.Id, subtypeId)
		local locked = classData.Id == currentClassId
			and currentHasLearned
			and currentElement ~= nil
			and currentElement ~= subtypeId

		local card = Instance.new("Frame")
		card.Name = classData.Id .. "_" .. subtypeId .. "Card"
		card.Size = UDim2.fromOffset(204, 286)
		card.BackgroundColor3 = COLORS.Card
		card.BorderSizePixel = 0
		card.ZIndex = 23
		card.Parent = subtypeRow
		addCorner(card, 14)

		local stroke = Instance.new("UIStroke")
		stroke.Color = color
		stroke.Thickness = 3
		stroke.Transparency = if locked then 0.6 else 0
		stroke.Parent = card

		local accent = Instance.new("Frame")
		accent.Position = UDim2.fromOffset(0, 0)
		accent.Size = UDim2.new(1, 0, 0, 8)
		accent.BackgroundColor3 = color
		accent.BorderSizePixel = 0
		accent.Parent = card

		newText({
			Name = "Name",
			ZIndex = 24,
			Position = UDim2.fromOffset(16, 20),
			Size = UDim2.new(1, -32, 0, 30),
			Font = Enum.Font.GothamBlack,
			TextSize = 20,
			TextColor3 = color,
			Text = string.upper(displayName),
			Parent = card,
		})
		newText({
			Name = "AutoLabel",
			ZIndex = 24,
			Position = UDim2.fromOffset(16, 56),
			Size = UDim2.new(1, -32, 0, 14),
			Font = Enum.Font.GothamBold,
			TextSize = 11,
			TextColor3 = COLORS.Soft,
			Text = "AUTOATAQUE (CLIC IZQUIERDO)",
			Parent = card,
		})
		newText({
			Name = "AutoName",
			ZIndex = 24,
			Position = UDim2.fromOffset(16, 72),
			Size = UDim2.new(1, -32, 0, 24),
			Font = Enum.Font.GothamBold,
			TextSize = 15,
			TextColor3 = COLORS.Text,
			Text = autoName,
			Parent = card,
		})
		newText({
			Name = "Desc",
			ZIndex = 24,
			Position = UDim2.fromOffset(16, 102),
			Size = UDim2.new(1, -32, 0, 92),
			TextSize = 12,
			TextColor3 = COLORS.Soft,
			Text = desc,
			Parent = card,
		})

		local button = newButton({
			Name = "Choose",
			ZIndex = 24,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -14),
			Size = UDim2.fromOffset(168, 38),
			BackgroundColor3 = if locked then COLORS.Locked else color,
			Text = if locked then "BLOQUEADO" else "ELEGIR " .. string.upper(displayName),
			TextColor3 = if locked then COLORS.Text else Color3.fromRGB(14, 16, 24),
			Parent = card,
		})
		button.MouseButton1Click:Connect(function()
			if locked then
				return
			end
			pendingClassId = classData.Id
			pendingSubtype = subtypeId
			ChooseRemote:FireServer(classData.Id, subtypeId)
		end)
	end
end

function ClassSelectGui.show()
	if overlay then
		pendingClassId = nil
		pendingSubtype = nil
		overlay.Visible = true
		showClassStep()
	end
end

function ClassSelectGui.hide()
	if overlay then
		overlay.Visible = false
	end
end

function ClassSelectGui.get(): string?
	return chosenClassId
end

showClassStep = function()
	if not overlay then
		return
	end
	pendingClassId = nil
	pendingSubtype = nil
	subtypeRow.Visible = false
	cardsRow.Visible = true
	backButton.Visible = false
	titleLabel.Text = "ELIGE TU CLASE"
	subtitleLabel.Text = "Primero elige cómo peleas; después eliges tu tipo o elemento."
end

showSubtypeStep = function(classData: any)
	cardsRow.Visible = false
	subtypeRow.Visible = true
	backButton.Visible = true
	local tree = SkillTrees.get(classData.Id)
	local choiceTitle = if tree and tree.ChoiceUpper then tree.ChoiceUpper else "TIPO"
	local choiceLower = if tree and tree.ChoiceLower then string.lower(tree.ChoiceLower) else "tipo"
	titleLabel.Text = "ELIGE TU " .. choiceTitle
	subtitleLabel.Text = string.format("%s · Elige tu %s para empezar con su autoataque.", classData.Name, choiceLower)
	makeSubtypeCards(classData)
end

function ClassSelectGui.start()
	local playerGui = player:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = "ClassSelectGui"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	overlay = Instance.new("Frame")
	overlay.Name = "Overlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.fromRGB(6, 8, 14)
	overlay.BackgroundTransparency = 0.35
	overlay.BorderSizePixel = 0
	overlay.ZIndex = 20
	overlay.Parent = gui

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(720, 440)
	panel.BackgroundColor3 = COLORS.Panel
	panel.BorderSizePixel = 0
	panel.ZIndex = 21
	panel.Parent = overlay
	addCorner(panel, 18)

	titleLabel = newText({
		Name = "Title",
		ZIndex = 22,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 14),
		Size = UDim2.new(1, -40, 0, 36),
		Font = Enum.Font.GothamBlack,
		TextSize = 26,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "ELIGE TU CLASE",
		Parent = panel,
	})
	subtitleLabel = newText({
		Name = "Subtitle",
		ZIndex = 22,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 52),
		Size = UDim2.new(1, -40, 0, 22),
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		TextColor3 = COLORS.Soft,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "Elige tu clase y tu tipo para empezar con su autoataque.",
		Parent = panel,
	})

	cardsRow = Instance.new("Frame")
	cardsRow.Name = "ClassCards"
	cardsRow.AnchorPoint = Vector2.new(0.5, 0)
	cardsRow.Position = UDim2.new(0.5, 0, 0, 84)
	cardsRow.Size = UDim2.fromOffset(660, 312)
	cardsRow.BackgroundTransparency = 1
	cardsRow.ZIndex = 22
	cardsRow.Parent = panel
	local classLayout = Instance.new("UIListLayout")
	classLayout.FillDirection = Enum.FillDirection.Horizontal
	classLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	classLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	classLayout.Padding = UDim.new(0, 18)
	classLayout.Parent = cardsRow

	subtypeRow = Instance.new("Frame")
	subtypeRow.Name = "SubtypeCards"
	subtypeRow.AnchorPoint = Vector2.new(0.5, 0)
	subtypeRow.Position = UDim2.new(0.5, 0, 0, 84)
	subtypeRow.Size = UDim2.fromOffset(660, 312)
	subtypeRow.BackgroundTransparency = 1
	subtypeRow.ZIndex = 22
	subtypeRow.Visible = false
	subtypeRow.Parent = panel
	local subtypeLayout = Instance.new("UIListLayout")
	subtypeLayout.FillDirection = Enum.FillDirection.Horizontal
	subtypeLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	subtypeLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	subtypeLayout.Padding = UDim.new(0, 12)
	subtypeLayout.Parent = subtypeRow

	backButton = newButton({
		Name = "Back",
		ZIndex = 24,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.fromOffset(200, 30),
		BackgroundColor3 = Color3.fromRGB(58, 64, 92),
		TextColor3 = COLORS.Text,
		Text = "← VOLVER A CLASE",
		Parent = panel,
	})
	backButton.MouseButton1Click:Connect(function()
		showClassStep()
	end)

	makeClassCards()
	showClassStep()

	StateRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		local classId = payload.classId
		if type(classId) == "string" and Classes.get(classId) then
			if chosenClassId ~= classId then
				chosenSubtype = nil
			end
			chosenClassId = classId
		else
			chosenClassId = nil
			chosenSubtype = nil
		end
		currentClassId = chosenClassId
	end)

	ProgressRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		if type(payload.classId) == "string" and Classes.get(payload.classId) then
			if chosenClassId ~= payload.classId then
				chosenClassId = payload.classId
			end
			currentClassId = payload.classId
		end
		chosenSubtype = if type(payload.element) == "string" then payload.element else nil
		currentElement = chosenSubtype
		currentHasLearned = false
		if type(payload.learned) == "table" then
			for _ in pairs(payload.learned) do
				currentHasLearned = true
				break
			end
		end
		if pendingClassId and pendingSubtype then
			if chosenClassId == pendingClassId and chosenSubtype == pendingSubtype then
				pendingClassId = nil
				pendingSubtype = nil
				overlay.Visible = false
			end
		end
	end)
end

return ClassSelectGui
