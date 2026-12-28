-- Selección de clase al entrar al juego (y botón para cambiarla desde TAB).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Classes = require(ReplicatedStorage.Shared.Classes)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local ClassSelectGui = {}

local player = Players.LocalPlayer
local ChooseRemote = Remotes.get("ChooseClass")
local StateRemote = Remotes.get("ClassState")

local overlay: Frame
local chosenClassId: string? = nil

local COLORS = {
	Panel = Color3.fromRGB(16, 18, 28),
	Card = Color3.fromRGB(28, 32, 48),
	Text = Color3.fromRGB(235, 238, 250),
	Soft = Color3.fromRGB(180, 188, 208),
}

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

function ClassSelectGui.show()
	if overlay then
		overlay.Visible = true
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
	panel.Size = UDim2.fromOffset(700, 380)
	panel.BackgroundColor3 = COLORS.Panel
	panel.BorderSizePixel = 0
	panel.ZIndex = 21
	panel.Parent = overlay
	addCorner(panel, 18)

	newText({
		Name = "Title",
		ZIndex = 22,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 22),
		Size = UDim2.new(1, -40, 0, 36),
		Font = Enum.Font.GothamBlack,
		TextSize = 28,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "ELIGE TU CLASE",
		Parent = panel,
	})
	newText({
		Name = "Subtitle",
		ZIndex = 22,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 60),
		Size = UDim2.new(1, -40, 0, 22),
		Font = Enum.Font.GothamMedium,
		TextSize = 14,
		TextColor3 = COLORS.Soft,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "Define cómo peleas. Puedes cambiarla más tarde desde TAB.",
		Parent = panel,
	})

	local cardsRow = Instance.new("Frame")
	cardsRow.Name = "Cards"
	cardsRow.AnchorPoint = Vector2.new(0.5, 0)
	cardsRow.Position = UDim2.new(0.5, 0, 0, 98)
	cardsRow.Size = UDim2.fromOffset(640, 240)
	cardsRow.BackgroundTransparency = 1
	cardsRow.ZIndex = 22
	cardsRow.Parent = panel

	local rowLayout = Instance.new("UIListLayout")
	rowLayout.FillDirection = Enum.FillDirection.Horizontal
	rowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	rowLayout.Padding = UDim.new(0, 20)
	rowLayout.Parent = cardsRow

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

		local button = Instance.new("TextButton")
		button.Name = "Choose"
		button.ZIndex = 24
		button.AnchorPoint = Vector2.new(0.5, 1)
		button.Position = UDim2.new(0.5, 0, 1, -16)
		button.Size = UDim2.fromOffset(180, 40)
		button.BackgroundColor3 = classData.Color
		button.BorderSizePixel = 0
		button.Font = Enum.Font.GothamBold
		button.TextColor3 = Color3.fromRGB(14, 16, 24)
		button.TextScaled = true
		button.Text = "ELEGIR " .. classData.Name
		button.Parent = card
		addCorner(button, 10)
		button.MouseButton1Click:Connect(function()
			ChooseRemote:FireServer(classData.Id)
		end)
	end

	StateRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		local classId = payload.classId
		if type(classId) == "string" and Classes.get(classId) then
			chosenClassId = classId
			ClassSelectGui.hide()
		else
			chosenClassId = nil
			ClassSelectGui.show()
		end
	end)
end

return ClassSelectGui
