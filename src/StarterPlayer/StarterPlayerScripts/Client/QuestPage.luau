-- Página "MISIONES" de la ventana TAB.
-- Muestra misiones repetibles y logros permanentes con barra de progreso,
-- recompensas (Oro, XP, Giros) y botón RECLAMAR validado en servidor.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

local QuestPage = {}

local QuestActionRemote = Remotes.get("QuestAction")
local QuestStateRemote = Remotes.get("QuestState")

local COLORS = {
	Card = Color3.fromRGB(26, 30, 46),
	CardReady = Color3.fromRGB(36, 48, 42),
	Border = Color3.fromRGB(58, 64, 92),
	Text = Color3.fromRGB(235, 238, 250),
	Soft = Color3.fromRGB(175, 184, 206),
	Gold = Color3.fromRGB(255, 200, 72),
	Green = Color3.fromRGB(115, 228, 152),
	Purple = Color3.fromRGB(185, 128, 255),
}

local listFrame: ScrollingFrame
local summaryLabel: TextLabel
local lastQuests: { any } = {}

local function addCorner(parent: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function formatRewards(rewards: any): string
	if type(rewards) ~= "table" then
		return ""
	end
	local parts = {}
	if (rewards.Gold or 0) > 0 then
		table.insert(parts, string.format("+%d Oro", rewards.Gold))
	end
	if (rewards.Xp or 0) > 0 then
		table.insert(parts, string.format("+%d XP", rewards.Xp))
	end
	if (rewards.Spins or 0) > 0 then
		table.insert(parts, string.format("+%d Giro%s", rewards.Spins, if rewards.Spins == 1 then "" else "s"))
	end
	return table.concat(parts, "  ·  ")
end

local function rebuild()
	if not listFrame then
		return
	end
	for _, child in ipairs(listFrame:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

	local readyCount = 0
	for index, q in ipairs(lastQuests) do
		if q.ready then
			readyCount += 1
		end
		local card = Instance.new("Frame")
		card.Name = "Quest_" .. tostring(q.id)
		card.LayoutOrder = (if q.ready then 0 elseif not q.claimed then 100 else 200) + index
		card.Size = UDim2.new(1, -10, 0, 86)
		card.BackgroundColor3 = if q.ready then COLORS.CardReady else COLORS.Card
		card.BorderSizePixel = 0
		card.Parent = listFrame
		addCorner(card, 12)

		local stroke = Instance.new("UIStroke")
		stroke.Color = if q.ready then COLORS.Green elseif q.claimed then COLORS.Border else Color3.fromRGB(78, 86, 122)
		stroke.Thickness = if q.ready then 2.5 else 1.2
		stroke.Parent = card

		local tag = if q.repeatable then "REPETIBLE" else "LOGRO"
		if (q.completions or 0) > 0 and q.repeatable then
			tag = string.format("REPETIBLE (×%d)", q.completions)
		end

		local title = Instance.new("TextLabel")
		title.BackgroundTransparency = 1
		title.Position = UDim2.fromOffset(16, 10)
		title.Size = UDim2.new(1, -180, 0, 22)
		title.Font = Enum.Font.GothamBlack
		title.TextSize = 15
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextColor3 = if q.ready then COLORS.Green else COLORS.Text
		title.Text = tostring(q.name) .. "   [" .. tag .. "]"
		title.Parent = card

		local desc = Instance.new("TextLabel")
		desc.BackgroundTransparency = 1
		desc.Position = UDim2.fromOffset(16, 33)
		desc.Size = UDim2.new(1, -180, 0, 18)
		desc.Font = Enum.Font.GothamMedium
		desc.TextSize = 12
		desc.TextXAlignment = Enum.TextXAlignment.Left
		desc.TextColor3 = COLORS.Soft
		desc.Text = tostring(q.description)
		desc.Parent = card

		-- Barra de progreso
		local barBg = Instance.new("Frame")
		barBg.Position = UDim2.fromOffset(16, 56)
		barBg.Size = UDim2.new(0.45, 0, 0, 16)
		barBg.BackgroundColor3 = Color3.fromRGB(16, 18, 28)
		barBg.BorderSizePixel = 0
		barBg.Parent = card
		addCorner(barBg, 6)

		local ratio = math.clamp((q.progress or 0) / math.max(1, q.target or 1), 0, 1)
		local barFill = Instance.new("Frame")
		barFill.Size = UDim2.new(ratio, 0, 1, 0)
		barFill.BackgroundColor3 = if q.ready or q.claimed then COLORS.Green else COLORS.Purple
		barFill.BorderSizePixel = 0
		barFill.Parent = barBg
		addCorner(barFill, 6)

		local progLbl = Instance.new("TextLabel")
		progLbl.BackgroundTransparency = 1
		progLbl.Size = UDim2.fromScale(1, 1)
		progLbl.Font = Enum.Font.GothamBold
		progLbl.TextSize = 11
		progLbl.TextColor3 = COLORS.Text
		progLbl.Text = string.format("%d / %d", q.progress or 0, q.target or 1)
		progLbl.Parent = barBg

		local rewLbl = Instance.new("TextLabel")
		rewLbl.BackgroundTransparency = 1
		rewLbl.Position = UDim2.new(0.47, 10, 0, 56)
		rewLbl.Size = UDim2.new(0.53, -180, 0, 18)
		rewLbl.Font = Enum.Font.GothamBold
		rewLbl.TextSize = 12
		rewLbl.TextXAlignment = Enum.TextXAlignment.Left
		rewLbl.TextColor3 = COLORS.Gold
		rewLbl.Text = formatRewards(q.rewards)
		rewLbl.Parent = card

		local btn = Instance.new("TextButton")
		btn.AnchorPoint = Vector2.new(1, 0.5)
		btn.Position = UDim2.new(1, -14, 0.5, 0)
		btn.Size = UDim2.fromOffset(132, 42)
		btn.BorderSizePixel = 0
		btn.Font = Enum.Font.GothamBlack
		btn.TextSize = 13
		btn.Parent = card
		addCorner(btn, 10)

		if q.ready then
			btn.BackgroundColor3 = COLORS.Green
			btn.TextColor3 = Color3.fromRGB(16, 22, 18)
			btn.Text = "RECLAMAR"
			btn.Activated:Connect(function()
				QuestActionRemote:FireServer("claim", { questId = q.id })
			end)
		elseif q.claimed then
			btn.BackgroundColor3 = Color3.fromRGB(42, 46, 62)
			btn.TextColor3 = COLORS.Soft
			btn.Text = "COMPLETADA"
			btn.AutoButtonColor = false
		else
			btn.BackgroundColor3 = Color3.fromRGB(36, 40, 58)
			btn.TextColor3 = COLORS.Soft
			btn.Text = "EN CURSO"
			btn.AutoButtonColor = false
		end
	end

	if summaryLabel then
		summaryLabel.Text = if readyCount > 0
			then string.format("¡Tienes %d recompensa%s lista%s para reclamar!", readyCount, if readyCount == 1 then "" else "s", if readyCount == 1 then "" else "s")
			else "Derrota enemigos, limpia salas y forja equipo para ganar Oro, XP y Giros."
		summaryLabel.TextColor3 = if readyCount > 0 then COLORS.Green else COLORS.Soft
	end
end

function QuestPage.create(parent: Instance): Frame
	local page = Instance.new("Frame")
	page.Name = "QuestPage"
	page.Size = UDim2.fromScale(1, 1)
	page.BackgroundTransparency = 1
	page.BorderSizePixel = 0
	page.Visible = false
	page.Parent = parent

	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(20, 58)
	title.Size = UDim2.fromOffset(300, 26)
	title.Font = Enum.Font.GothamBlack
	title.TextSize = 20
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = COLORS.Text
	title.Text = "MISIONES Y LOGROS"
	title.Parent = page

	summaryLabel = Instance.new("TextLabel")
	summaryLabel.BackgroundTransparency = 1
	summaryLabel.Position = UDim2.fromOffset(20, 86)
	summaryLabel.Size = UDim2.new(1, -40, 0, 20)
	summaryLabel.Font = Enum.Font.GothamMedium
	summaryLabel.TextSize = 13
	summaryLabel.TextXAlignment = Enum.TextXAlignment.Left
	summaryLabel.TextColor3 = COLORS.Soft
	summaryLabel.Text = "Cargando misiones..."
	summaryLabel.Parent = page

	listFrame = Instance.new("ScrollingFrame")
	listFrame.Name = "QuestList"
	listFrame.Position = UDim2.fromOffset(20, 114)
	listFrame.Size = UDim2.new(1, -40, 1, -130)
	listFrame.BackgroundTransparency = 1
	listFrame.BorderSizePixel = 0
	listFrame.ScrollBarThickness = 6
	listFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
	listFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
	listFrame.Parent = page

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 10)
	layout.Parent = listFrame

	QuestStateRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) == "table" and type(payload.quests) == "table" then
			lastQuests = payload.quests
			rebuild()
		end
	end)

	QuestActionRemote:FireServer("request")
	return page
end

return QuestPage
