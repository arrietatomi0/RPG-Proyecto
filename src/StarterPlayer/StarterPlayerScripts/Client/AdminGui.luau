-- Menú de admin (F2) para dar giros y forzar rarezas en pruebas.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Races = require(ReplicatedStorage.Shared.Races)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local AdminGui = {}

local player = Players.LocalPlayer
local AdminRemote = Remotes.get("AdminAction")
local panel: Frame? = nil
local onForceRoll: (() -> ())? = nil

local COLORS = {
	Panel = Color3.fromRGB(18, 20, 32),
	Card = Color3.fromRGB(30, 34, 52),
	Text = Color3.fromRGB(235, 238, 250),
	Soft = Color3.fromRGB(175, 184, 206),
}

local function canUse(): boolean
	return RunService:IsStudio() or (game.CreatorId ~= 0 and game.CreatorId == player.UserId)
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
	button.TextColor3 = Color3.fromRGB(255, 255, 255)
	button.TextScaled = true
	for key, value in props do
		(button :: any)[key] = value
	end
	addCorner(button, 10)
	return button
end

function AdminGui.show()
	if panel then
		panel.Visible = true
	end
end

function AdminGui.hide()
	if panel then
		panel.Visible = false
	end
end

function AdminGui.toggle()
	if panel then
		panel.Visible = not panel.Visible
	end
end

function AdminGui.setCallback(fn: () -> ())
	onForceRoll = fn
end

function AdminGui.start()
	if not canUse() then
		return
	end

	local playerGui = player:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = "AdminGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 3
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	panel = Instance.new("Frame")
	panel.Name = "AdminPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(420, 470)
	panel.BackgroundColor3 = COLORS.Panel
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.ZIndex = 30
	panel.Parent = gui
	addCorner(panel, 16)

	newText({
		Name = "Title",
		ZIndex = 31,
		Position = UDim2.fromOffset(20, 16),
		Size = UDim2.new(1, -80, 0, 32),
		Font = Enum.Font.GothamBlack,
		TextSize = 24,
		Text = "MENÚ ADMIN",
		Parent = panel,
	})
	local closeBtn = newButton({
		Name = "Close",
		ZIndex = 31,
		Position = UDim2.new(1, -50, 0, 14),
		Size = UDim2.fromOffset(34, 32),
		BackgroundColor3 = Color3.fromRGB(100, 60, 70),
		Text = "X",
		Parent = panel,
	})
	closeBtn.MouseButton1Click:Connect(function()
		AdminGui.hide()
	end)

	newText({
		Name = "SpinsTitle",
		ZIndex = 31,
		Position = UDim2.fromOffset(20, 62),
		Size = UDim2.new(1, -40, 0, 22),
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = COLORS.Soft,
		Text = "GIROS GRATUITOS",
		Parent = panel,
	})

	local spinRow = Instance.new("Frame")
	spinRow.Name = "SpinButtons"
	spinRow.Position = UDim2.fromOffset(20, 90)
	spinRow.Size = UDim2.new(1, -40, 0, 48)
	spinRow.BackgroundTransparency = 1
	spinRow.ZIndex = 31
	spinRow.Parent = panel
	local spinLayout = Instance.new("UIListLayout")
	spinLayout.FillDirection = Enum.FillDirection.Horizontal
	spinLayout.Padding = UDim.new(0, 12)
	spinLayout.Parent = spinRow

	for _, amount in { 10, 50, 100 } do
		local btn = newButton({
			Name = "Grant" .. tostring(amount),
			ZIndex = 32,
			Size = UDim2.new(0.31, 0, 1, 0),
			BackgroundColor3 = Color3.fromRGB(90, 180, 120),
			Text = "+" .. tostring(amount) .. " GIROS",
			Parent = spinRow,
		})
		btn.MouseButton1Click:Connect(function()
			AdminRemote:FireServer("grant_spins", amount)
		end)
	end

	newText({
		Name = "ForceTitle",
		ZIndex = 31,
		Position = UDim2.fromOffset(20, 158),
		Size = UDim2.new(1, -40, 0, 22),
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = COLORS.Soft,
		Text = "FORZAR GIRO POR RAREZA",
		Parent = panel,
	})

	local list = Instance.new("Frame")
	list.Name = "RarityButtons"
	list.Position = UDim2.fromOffset(20, 188)
	list.Size = UDim2.new(1, -40, 0, 260)
	list.BackgroundTransparency = 1
	list.ZIndex = 31
	list.Parent = panel
	local listLayout = Instance.new("UIListLayout")
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 8)
	listLayout.Parent = list

	for index, rarity in Races.Rarities do
		local btn = newButton({
			Name = "Force" .. rarity.Id,
			LayoutOrder = index,
			ZIndex = 32,
			Size = UDim2.new(1, 0, 0, 44),
			BackgroundColor3 = COLORS.Card,
			TextColor3 = rarity.Color,
			Text = "FORZAR " .. rarity.Name,
			Parent = list,
		})
		local stroke = Instance.new("UIStroke")
		stroke.Color = rarity.Color
		stroke.Thickness = 2
		stroke.Parent = btn
		btn.MouseButton1Click:Connect(function()
			AdminGui.hide()
			if onForceRoll then
				onForceRoll()
			end
			AdminRemote:FireServer("force_roll", rarity.Id)
		end)
	end

	UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.F2 then
			AdminGui.toggle()
		end
	end)
end

return AdminGui
