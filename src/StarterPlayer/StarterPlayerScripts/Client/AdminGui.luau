-- Menú de admin (F2) para dar giros y forzar rarezas en pruebas.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Races = require(ReplicatedStorage.Shared.Races)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local WindowManager = require(script.Parent.WindowManager)

local AdminGui = {}

local player = Players.LocalPlayer
local AdminRemote = Remotes.get("AdminAction")
local AdminStateRemote = Remotes.get("AdminState")
local panel: Frame? = nil
local onForceRoll: (() -> ())? = nil
local noCooldowns = false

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

-- parentId opcional: ventana principal desde la que se abre (si se cierra esa
-- ventana principal, Admin se cierra tambien).
function AdminGui.show(parentId: string?)
	if not panel then
		return
	end
	WindowManager.show("AdminGui", parentId)
end

function AdminGui.hide()
	if not panel then
		return
	end
	WindowManager.hide("AdminGui")
end

function AdminGui.toggle()
	if not panel then
		return
	end
	WindowManager.toggle("AdminGui")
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
	panel.Size = UDim2.fromOffset(420, 810)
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
		Name = "ProgressTitle",
		ZIndex = 31,
		Position = UDim2.fromOffset(20, 62),
		Size = UDim2.new(1, -40, 0, 22),
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = COLORS.Soft,
		Text = "EXPERIENCIA Y HABILIDADES",
		Parent = panel,
	})

	local progressRow = Instance.new("Frame")
	progressRow.Name = "ProgressButtons"
	progressRow.Position = UDim2.fromOffset(20, 88)
	progressRow.Size = UDim2.new(1, -40, 0, 40)
	progressRow.BackgroundTransparency = 1
	progressRow.ZIndex = 31
	progressRow.Parent = panel
	local progressLayout = Instance.new("UIListLayout")
	progressLayout.FillDirection = Enum.FillDirection.Horizontal
	progressLayout.SortOrder = Enum.SortOrder.LayoutOrder
	progressLayout.Padding = UDim.new(0, 8)
	progressLayout.Parent = progressRow

	local progressButtons = {
		{ Name = "GrantXp50", Text = "+50 XP", Action = "grant_xp", Payload = 50, Color = Color3.fromRGB(70, 110, 170) },
		{ Name = "GrantXp500", Text = "+500 XP", Action = "grant_xp", Payload = 500, Color = Color3.fromRGB(70, 110, 170) },
		{ Name = "GrantLevel", Text = "+1 NIVEL", Action = "grant_level", Payload = 1, Color = Color3.fromRGB(150, 110, 50) },
		{ Name = "GrantSkillPoint", Text = "+1 PUNTO", Action = "grant_skill_point", Payload = 1, Color = Color3.fromRGB(110, 80, 160) },
	}
	for index, def in progressButtons do
		local btn = newButton({
			Name = def.Name,
			LayoutOrder = index,
			ZIndex = 32,
			Size = UDim2.new(0.23, 0, 1, 0),
			BackgroundColor3 = def.Color,
			Text = def.Text,
			Parent = progressRow,
		})
		btn.MouseButton1Click:Connect(function()
			AdminRemote:FireServer(def.Action, def.Payload)
		end)
	end

	-- Quitar habilidades del árbol de la clase actual (para probar elementos y nodos).
	local skillRow = Instance.new("Frame")
	skillRow.Name = "SkillButtons"
	skillRow.Position = UDim2.fromOffset(20, 134)
	skillRow.Size = UDim2.new(1, -40, 0, 36)
	skillRow.BackgroundTransparency = 1
	skillRow.ZIndex = 31
	skillRow.Parent = panel
	local skillLayout = Instance.new("UIListLayout")
	skillLayout.FillDirection = Enum.FillDirection.Horizontal
	skillLayout.SortOrder = Enum.SortOrder.LayoutOrder
	skillLayout.Padding = UDim.new(0, 8)
	skillLayout.Parent = skillRow

	local skillButtons = {
		{ Name = "RemoveLastSkill", Text = "QUITAR ULTIMA", Action = "remove_last_skill", Color = Color3.fromRGB(140, 80, 80) },
		{ Name = "ResetSkills", Text = "RESET ARBOL", Action = "reset_skills", Color = Color3.fromRGB(120, 70, 90) },
	}
	for index, def in skillButtons do
		local btn = newButton({
			Name = def.Name,
			LayoutOrder = index,
			ZIndex = 32,
			Size = UDim2.new(0.485, 0, 1, 0),
			BackgroundColor3 = def.Color,
			Text = def.Text,
			Parent = skillRow,
		})
		btn.MouseButton1Click:Connect(function()
			AdminRemote:FireServer(def.Action)
		end)
	end

	newText({
		Name = "SpinsTitle",
		ZIndex = 31,
		Position = UDim2.fromOffset(20, 182),
		Size = UDim2.new(1, -40, 0, 22),
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = COLORS.Soft,
		Text = "GIROS GRATUITOS",
		Parent = panel,
	})

	local spinRow = Instance.new("Frame")
	spinRow.Name = "SpinButtons"
	spinRow.Position = UDim2.fromOffset(20, 208)
	spinRow.Size = UDim2.new(1, -40, 0, 44)
	spinRow.BackgroundTransparency = 1
	spinRow.ZIndex = 31
	spinRow.Parent = panel
	local spinLayout = Instance.new("UIListLayout")
	spinLayout.FillDirection = Enum.FillDirection.Horizontal
	spinLayout.SortOrder = Enum.SortOrder.LayoutOrder
	spinLayout.Padding = UDim.new(0, 12)
	spinLayout.Parent = spinRow

	for index, amount in { 10, 50, 100 } do
		local btn = newButton({
			Name = "Grant" .. tostring(amount),
			LayoutOrder = index,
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
		Position = UDim2.fromOffset(20, 264),
		Size = UDim2.new(1, -40, 0, 22),
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = COLORS.Soft,
		Text = "FORZAR GIRO POR RAREZA",
		Parent = panel,
	})

	local list = Instance.new("Frame")
	list.Name = "RarityButtons"
	list.Position = UDim2.fromOffset(20, 292)
	list.Size = UDim2.new(1, -40, 0, 230)
	list.BackgroundTransparency = 1
	list.ZIndex = 31
	list.Parent = panel
	local listLayout = Instance.new("UIListLayout")
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 6)
	listLayout.Parent = list

	for index, rarity in Races.Rarities do
		local btn = newButton({
			Name = "Force" .. rarity.Id,
			LayoutOrder = index,
			ZIndex = 32,
			Size = UDim2.new(1, 0, 0, 40),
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

	-- Pruebas de combate: quitar enfriamientos de ataque y habilidades.
	newText({
		Name = "CombatTitle",
		ZIndex = 31,
		Position = UDim2.fromOffset(20, 532),
		Size = UDim2.new(1, -40, 0, 22),
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = COLORS.Soft,
		Text = "PRUEBAS DE COMBATE",
		Parent = panel,
	})

	local noCooldownBtn = newButton({
		Name = "NoCooldown",
		ZIndex = 32,
		Position = UDim2.fromOffset(20, 558),
		Size = UDim2.new(1, -40, 0, 44),
		BackgroundColor3 = COLORS.Card,
		Text = "SIN ENFRIAMIENTO: OFF",
		Parent = panel,
	})
	local function refreshNoCooldownButton()
		if noCooldowns then
			noCooldownBtn.Text = "SIN ENFRIAMIENTO: ON"
			noCooldownBtn.BackgroundColor3 = Color3.fromRGB(180, 110, 45)
		else
			noCooldownBtn.Text = "SIN ENFRIAMIENTO: OFF"
			noCooldownBtn.BackgroundColor3 = COLORS.Card
		end
	end
	noCooldownBtn.MouseButton1Click:Connect(function()
		noCooldowns = not noCooldowns
		refreshNoCooldownButton()
		AdminRemote:FireServer("set_no_cooldown", noCooldowns)
	end)
	AdminStateRemote.OnClientEvent:Connect(function(state: any)
		if type(state) == "table" then
			noCooldowns = state.noCooldown == true
			refreshNoCooldownButton()
		end
	end)
	AdminRemote:FireServer("get_admin_state")
	refreshNoCooldownButton()

	-- Viajar directo entre pisos (para pruebas).
	newText({
		Name = "TravelTitle",
		ZIndex = 31,
		Position = UDim2.fromOffset(20, 614),
		Size = UDim2.new(1, -40, 0, 22),
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = COLORS.Soft,
		Text = "VIAJAR ENTRE PISOS",
		Parent = panel,
	})

	local travelRow = Instance.new("Frame")
	travelRow.Name = "TravelButtons"
	travelRow.Position = UDim2.fromOffset(20, 640)
	travelRow.Size = UDim2.new(1, -40, 0, 40)
	travelRow.BackgroundTransparency = 1
	travelRow.ZIndex = 31
	travelRow.Parent = panel
	local travelLayout = Instance.new("UIListLayout")
	travelLayout.FillDirection = Enum.FillDirection.Horizontal
	travelLayout.SortOrder = Enum.SortOrder.LayoutOrder
	travelLayout.Padding = UDim.new(0, 6)
	travelLayout.Parent = travelRow

	local travelTargets = {
		{ Name = "TravelLobby", Text = "LOBBY", Room = "Lobby", Color = Color3.fromRGB(70, 130, 100) },
		{ Name = "TravelFloor1", Text = "PISO 1", Room = "Floor1", Color = Color3.fromRGB(85, 145, 95) },
		{ Name = "TravelFloor2", Text = "PISO 2", Room = "Floor2", Color = Color3.fromRGB(110, 85, 165) },
		{ Name = "TravelFloor3", Text = "PISO 3", Room = "Floor3", Color = Color3.fromRGB(65, 125, 165) },
	}
	for index, def in travelTargets do
		local btn = newButton({
			Name = def.Name,
			LayoutOrder = index,
			ZIndex = 32,
			Size = UDim2.new(0.235, 0, 1, 0),
			BackgroundColor3 = def.Color,
			Text = def.Text,
			Parent = travelRow,
		})
		btn.MouseButton1Click:Connect(function()
			AdminRemote:FireServer("travel", def.Room)
		end)
	end

	-- Reinicia los enemigos de la sala en la que esta el jugador (para pruebas de drops).
	local respawnBtn = newButton({
		Name = "RespawnRoomEnemies",
		ZIndex = 32,
		Position = UDim2.fromOffset(20, 690),
		Size = UDim2.new(1, -40, 0, 40),
		BackgroundColor3 = Color3.fromRGB(120, 75, 130),
		Text = "RESPAWN ENEMIGOS DE LA SALA",
		Parent = panel,
	})
	respawnBtn.MouseButton1Click:Connect(function()
		AdminRemote:FireServer("respawn_room")
	end)

	-- Herramientas extra de prueba: Oro, Equipo, Desbloquear Pisos y Reset de Perfil.
	local extraRow = Instance.new("Frame")
	extraRow.Name = "ExtraAdminRow"
	extraRow.Position = UDim2.fromOffset(20, 740)
	extraRow.Size = UDim2.new(1, -40, 0, 44)
	extraRow.BackgroundTransparency = 1
	extraRow.ZIndex = 31
	extraRow.Parent = panel
	local extraLayout = Instance.new("UIListLayout")
	extraLayout.FillDirection = Enum.FillDirection.Horizontal
	extraLayout.SortOrder = Enum.SortOrder.LayoutOrder
	extraLayout.Padding = UDim.new(0, 6)
	extraLayout.Parent = extraRow

	local extraDefs = {
		{ Name = "GrantGold", Text = "+500 ORO", Action = "grant_gold", Payload = 500, Color = Color3.fromRGB(175, 135, 45) },
		{ Name = "TestGear", Text = "+EQUIPO", Action = "grant_test_gear", Color = Color3.fromRGB(70, 115, 165) },
		{ Name = "UnlockFloors", Text = "ABRIR PISOS", Action = "unlock_floors", Color = Color3.fromRGB(125, 80, 175) },
		{ Name = "ResetProf", Text = "RESET DATA", Action = "reset_profile", Color = Color3.fromRGB(155, 55, 65) },
	}
	for index, def in ipairs(extraDefs) do
		local btn = newButton({
			Name = def.Name,
			LayoutOrder = index,
			ZIndex = 32,
			Size = UDim2.new(0.235, 0, 1, 0),
			BackgroundColor3 = def.Color,
			Text = def.Text,
			Parent = extraRow,
		})
		btn.MouseButton1Click:Connect(function()
			AdminRemote:FireServer(def.Action, def.Payload)
		end)
	end

	WindowManager.register("AdminGui", {
		show = function()
			if panel then
				panel.Visible = true
			end
		end,
		hide = function()
			if panel then
				panel.Visible = false
			end
		end,
		isVisible = function()
			return panel ~= nil and panel.Visible == true
		end,
	})

	UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.F2 then
			AdminGui.toggle()
		end
	end)
end

return AdminGui
