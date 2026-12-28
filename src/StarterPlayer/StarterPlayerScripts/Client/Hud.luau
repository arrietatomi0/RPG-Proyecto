-- Interfaz simple de la Fase 1: vida, pistas de control y enfriamientos.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Hud = {}

local player = Players.LocalPlayer
local gui: ScreenGui? = nil
local healthFill: Frame? = nil
local healthText: TextLabel? = nil
local slots: { [string]: any } = {}

local COLORS = {
	Panel = Color3.fromRGB(18, 20, 30),
	Health = Color3.fromRGB(92, 205, 120),
	Ability = Color3.fromRGB(255, 190, 80),
	Dash = Color3.fromRGB(120, 225, 255),
	SoftText = Color3.fromRGB(205, 212, 232),
}

local function addCorner(parent: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function newText(props: { [string]: any }): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.Font = Enum.Font.GothamBold
	for key, value in props do
		(label :: any)[key] = value
	end
	return label
end

function Hud.start()
	local playerGui = player:WaitForChild("PlayerGui")
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "GameHud"
	screenGui.ResetOnSpawn = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui
	gui = screenGui

	-- Vida (arriba a la izquierda).
	local healthPanel = Instance.new("Frame")
	healthPanel.Name = "HealthPanel"
	healthPanel.Position = UDim2.fromOffset(20, 20)
	healthPanel.Size = UDim2.fromOffset(280, 62)
	healthPanel.BackgroundColor3 = COLORS.Panel
	healthPanel.BackgroundTransparency = 0.25
	healthPanel.BorderSizePixel = 0
	healthPanel.Parent = screenGui
	addCorner(healthPanel, 12)

	newText({
		Name = "Title",
		Position = UDim2.fromOffset(14, 6),
		Size = UDim2.fromOffset(120, 18),
		Text = "VIDA",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextSize = 14,
		TextColor3 = Color3.fromRGB(210, 215, 235),
		Parent = healthPanel,
	})

	healthText = newText({
		Name = "Value",
		Position = UDim2.new(1, -150, 0, 4),
		Size = UDim2.fromOffset(136, 20),
		Text = "100 / 100",
		TextXAlignment = Enum.TextXAlignment.Right,
		TextSize = 14,
		Parent = healthPanel,
	})

	local barBackground = Instance.new("Frame")
	barBackground.Name = "BarBackground"
	barBackground.Position = UDim2.fromOffset(14, 32)
	barBackground.Size = UDim2.new(1, -28, 0, 18)
	barBackground.BackgroundColor3 = Color3.fromRGB(10, 12, 18)
	barBackground.BorderSizePixel = 0
	barBackground.Parent = healthPanel
	addCorner(barBackground, 6)

	healthFill = Instance.new("Frame")
	healthFill.Name = "BarFill"
	healthFill.Position = UDim2.fromOffset(2, 2)
	healthFill.Size = UDim2.new(1, -4, 1, -4)
	healthFill.BackgroundColor3 = COLORS.Health
	healthFill.BorderSizePixel = 0
	healthFill.Parent = barBackground
	addCorner(healthFill, 4)

	-- Pista de controles (arriba al centro).
	newText({
		Name = "ControlsHint",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 18),
		Size = UDim2.fromOffset(600, 26),
		Text = "WASD mover   ·   Clic atacar   ·   Shift dash   ·   Q habilidad   ·   TAB razas",
		TextSize = 15,
		Font = Enum.Font.GothamMedium,
		TextColor3 = Color3.fromRGB(235, 238, 250),
		TextStrokeTransparency = 0.4,
		Parent = screenGui,
	})

	-- Barra de habilidades (abajo al centro).
	local slotBar = Instance.new("Frame")
	slotBar.Name = "SlotBar"
	slotBar.AnchorPoint = Vector2.new(0.5, 1)
	slotBar.Position = UDim2.new(0.5, 0, 1, -20)
	slotBar.Size = UDim2.fromOffset(340, 82)
	slotBar.BackgroundTransparency = 1
	slotBar.Parent = screenGui

	local slotLayout = Instance.new("UIListLayout")
	slotLayout.FillDirection = Enum.FillDirection.Horizontal
	slotLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	slotLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	slotLayout.Padding = UDim.new(0, 14)
	slotLayout.SortOrder = Enum.SortOrder.LayoutOrder
	slotLayout.Parent = slotBar

	local function createSlot(key: string, order: number, keyText: string, nameText: string, accent: Color3)
		local slot = Instance.new("Frame")
		slot.Name = key .. "Slot"
		slot.LayoutOrder = order
		slot.Size = UDim2.fromOffset(150, 80)
		slot.BackgroundColor3 = COLORS.Panel
		slot.BackgroundTransparency = 0.2
		slot.BorderSizePixel = 0
		slot.Parent = slotBar
		addCorner(slot, 12)

		local accentBar = Instance.new("Frame")
		accentBar.Name = "Accent"
		accentBar.Position = UDim2.fromOffset(10, 8)
		accentBar.Size = UDim2.fromOffset(4, 18)
		accentBar.BackgroundColor3 = accent
		accentBar.BorderSizePixel = 0
		accentBar.Parent = slot
		addCorner(accentBar, 2)

		newText({
			Name = "Key",
			Position = UDim2.fromOffset(20, 6),
			Size = UDim2.fromOffset(120, 22),
			Text = keyText,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextSize = 16,
			Parent = slot,
		})

		local nameLabel = newText({
			Name = "Name",
			Position = UDim2.fromOffset(12, 34),
			Size = UDim2.new(1, -24, 0, 34),
			Text = nameText,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = COLORS.SoftText,
			Font = Enum.Font.GothamMedium,
			TextScaled = true,
			Parent = slot,
		})

		local overlay = Instance.new("Frame")
		overlay.Name = "CooldownOverlay"
		overlay.Size = UDim2.fromScale(1, 1)
		overlay.BackgroundColor3 = Color3.fromRGB(6, 8, 14)
		overlay.BackgroundTransparency = 0.35
		overlay.BorderSizePixel = 0
		overlay.Visible = false
		overlay.ZIndex = 2
		overlay.Parent = slot
		addCorner(overlay, 12)

		local overlayText = newText({
			Name = "Remaining",
			Size = UDim2.fromScale(1, 1),
			Text = "",
			TextSize = 30,
			ZIndex = 3,
			Parent = overlay,
		})

		slots[key] = { overlay = overlay, overlayText = overlayText, nameLabel = nameLabel, lastShown = nil }
	end

	createSlot("ability", 1, "Q", "Habilidad", COLORS.Ability)
	createSlot("dash", 2, "Shift", "Dash", COLORS.Dash)

	-- Actualiza la barra de vida desde el personaje local (el valor real lo manda el servidor).
	RunService.RenderStepped:Connect(function()
		local fill = healthFill
		local text = healthText
		if not fill or not text then
			return
		end
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not humanoid then
			fill.Size = UDim2.new(0, 0, 1, -4)
			text.Text = "—"
			return
		end
		local ratio = 0
		if humanoid.MaxHealth > 0 then
			ratio = math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1)
		end
		if ratio <= 0.001 then
			fill.Size = UDim2.new(0, 0, 1, -4)
		else
			fill.Size = UDim2.new(ratio, -4, 1, -4)
		end
		text.Text = string.format("%d / %d", math.ceil(humanoid.Health), math.floor(humanoid.MaxHealth))
	end)
end

-- Actualiza el nombre de la habilidad según la clase elegida.
function Hud.setClass(classData: any)
	local abilitySlot = slots.ability
	if abilitySlot and classData and classData.Ability then
		abilitySlot.nameLabel.Text = classData.Ability.Name
	end
end

-- key = "ability" o "dash". remaining <= 0 oculta la capa de enfriamiento.
function Hud.setCooldown(key: string, remaining: number)
	local slot = slots[key]
	if not slot then
		return
	end
	local active = remaining > 0
	if slot.overlay.Visible ~= active then
		slot.overlay.Visible = active
	end
	if active then
		local text = string.format("%.1f", remaining)
		if slot.lastShown ~= text then
			slot.lastShown = text
			slot.overlayText.Text = text
		end
	end
end

return Hud
