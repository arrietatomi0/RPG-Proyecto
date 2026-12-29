-- Pestaña TAB: inventario (visual), giros de raza y árbol de habilidades.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Races = require(ReplicatedStorage.Shared.Races)
local Classes = require(ReplicatedStorage.Shared.Classes)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ClassSelectGui = require(script.Parent.ClassSelectGui)
local AdminGui = require(script.Parent.AdminGui)
local WindowManager = require(script.Parent.WindowManager)
local InventoryPage = require(script.Parent.InventoryPage)
local SkillTreePage = require(script.Parent.SkillTreePage)
local QuestPage = require(script.Parent.QuestPage)

local RaceGui = {}

local player = Players.LocalPlayer
local RollRemote = Remotes.get("RollRace")
local BuySpinRemote = Remotes.get("BuySpin")
local StateRemote = Remotes.get("RaceState")
local ClassStateRemote = Remotes.get("ClassState")

local panel: Frame
local modal: Frame
local bannerLabel: TextLabel
local currentLabel: TextLabel
local spinsLabel: TextLabel
local classLabel: TextLabel
local rollButton: TextButton
local roulette: Frame
local rouletteStrip: Frame
local rouletteMarker: Frame
local rouletteRarity: TextLabel
local rouletteTitle: TextLabel
local rouletteAnimConnection: RBXScriptConnection? = nil
local epicPop: TextLabel
local epicFlash: Frame
local rouletteActive = false
local rouletteToken = 0

local TICKER_WIDTH = 720
local TICKER_CARDS = 51
local WIN_INDEX = 26 -- La raza ganadora queda en el centro, con 25 cartas a ambos lados.
local CARD_STEP = 156
local CARD_WIDTH = 128
local WIN_CARD_WIDTH = 144
local CARD_HEIGHT = 90
local WIN_CARD_HEIGHT = 102
local rouletteEndOffset = 0
local rarityRow: Frame
local raceList: ScrollingFrame
local detailScroll: ScrollingFrame
local modalTitle: TextLabel

local rarityTiles: { [string]: { frame: Frame, stroke: UIStroke, countLabel: TextLabel? } } = {}
local lastPity: { [string]: number } = {}
local raceCollection: { [string]: boolean } = { Humano = true }
local rollHistory: { any } = {}
local currentSpinCost = Config.Economy.SpinGoldCost
local buySpinButton: TextButton? = nil
local currentRaceId = "Humano"
local currentClassId: string? = nil
local selectedRarity = "Comun"
local selectedRaceId: string? = "Humano"
local isOpen = false
local inventoryPage: Frame
local racePage: Frame
local skillsPage: Frame
local questsPage: Frame
local tabButtons: { [string]: TextButton } = {}
local currentTab = "Inventory"

local COLORS = {
	Panel = Color3.fromRGB(14, 16, 26),
	Card = Color3.fromRGB(26, 30, 46),
	Text = Color3.fromRGB(235, 238, 250),
	Soft = Color3.fromRGB(175, 184, 206),
	Gold = Color3.fromRGB(255, 195, 70),
	Green = Color3.fromRGB(120, 225, 150),
	Red = Color3.fromRGB(255, 120, 120),
	Roll = Color3.fromRGB(175, 105, 255),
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
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.TextWrapped = true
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

local function setBanner(text: string, color: Color3)
	bannerLabel.Text = text
	bannerLabel.TextColor3 = color
end

local function refreshPityLabels()
	for rarityId, tile in rarityTiles do
		local label = tile.countLabel
		if label then
			local remaining = lastPity[rarityId]
			if rarityId ~= "Comun" and type(remaining) == "number" then
				if remaining <= 1 then
					label.Text = "¡garantizada!"
					label.TextColor3 = COLORS.Gold
				else
					label.Text = string.format("garantía en %d", remaining)
					label.TextColor3 = COLORS.Soft
				end
			else
				local count = #Races.byRarity(rarityId)
				label.Text = string.format("%d raza%s", count, if count == 1 then "" else "s")
				label.TextColor3 = COLORS.Soft
			end
		end
	end
end

local function countDiscovered(): number
	local n = 0
	for _, unlocked in pairs(raceCollection) do
		if unlocked then
			n += 1
		end
	end
	return n
end

local function refreshLabels()
	local race = Races.get(currentRaceId)
	local rarity = race and Races.getRarity(race.Rarity)
	currentLabel.Text = string.format(
		"TU RAZA: %s   ·   %s   ·   COLECCIÓN: %d / %d",
		race and race.Name or "—",
		rarity and rarity.Name or "—",
		countDiscovered(),
		#Races.List
	)
	currentLabel.TextColor3 = rarity and rarity.Color or COLORS.Text

	for rarityId, tile in rarityTiles do
		local active = rarityId == selectedRarity
		tile.stroke.Enabled = active
		tile.frame.BackgroundColor3 = active and Color3.fromRGB(44, 40, 66) or COLORS.Card
	end

	local classData = Classes.get(currentClassId)
	classLabel.Text = classData and string.format("CLASE: %s  ·  Cambiar", classData.Name) or "CLASE: —  ·  Elegir"
	classLabel.TextColor3 = classData and classData.Color or COLORS.Soft
end

local rebuildDetail: () -> ()

local function rebuildRaceList()
	raceList:ClearAllChildren()

	newText({
		Name = "SectionTitle",
		Size = UDim2.new(1, 0, 0, 24),
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextColor3 = (Races.getRarity(selectedRarity) or {}).Color or COLORS.Soft,
		Text = "RAZAS DE " .. ((Races.getRarity(selectedRarity) or {}).Name or ""),
		Parent = raceList,
	})

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 8)
	layout.Parent = raceList

	local order = 0
	for _, race in Races.byRarity(selectedRarity) do
		order += 1
		local tile = Instance.new("Frame")
		tile.LayoutOrder = order
		tile.Size = UDim2.new(1, -6, 0, 56)
		tile.BackgroundColor3 = selectedRaceId == race.Id and Color3.fromRGB(52, 45, 78) or COLORS.Card
		tile.BorderSizePixel = 0
		tile.Parent = raceList
		addCorner(tile, 10)

		local isCurrent = race.Id == currentRaceId
		local stroke = Instance.new("UIStroke")
		stroke.Color = isCurrent and COLORS.Gold or ((Races.getRarity(selectedRarity) or {}).Color or COLORS.Soft)
		stroke.Thickness = isCurrent and 3 or 1
		stroke.Enabled = isCurrent or selectedRaceId == race.Id
		stroke.Parent = tile

		local accent = Instance.new("Frame")
		accent.Position = UDim2.fromOffset(0, 0)
		accent.Size = UDim2.new(0, 5, 1, 0)
		accent.BackgroundColor3 = (Races.getRarity(selectedRarity) or {}).Color or COLORS.Soft
		accent.BorderSizePixel = 0
		accent.Parent = tile

		newText({
			Name = "RaceName",
			Position = UDim2.fromOffset(16, 8),
			Size = UDim2.new(1, -80, 0, 22),
			Font = Enum.Font.GothamBold,
			TextSize = 16,
			Text = race.Name,
			Parent = tile,
		})
		newText({
			Name = "Percent",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -12, 0, 8),
			Size = UDim2.fromOffset(60, 22),
			Font = Enum.Font.GothamBold,
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextColor3 = (Races.getRarity(selectedRarity) or {}).Color or COLORS.Soft,
			Text = Races.formatPercent(race.PercentInRarity),
			Parent = tile,
		})
		newText({
			Name = "Tag",
			Position = UDim2.fromOffset(16, 32),
			Size = UDim2.new(1, -30, 0, 18),
			TextSize = 12,
			TextColor3 = if isCurrent then COLORS.Gold elseif raceCollection[race.Id] then COLORS.Green else COLORS.Soft,
			Text = if isCurrent then "★ RAZA ACTUAL" elseif raceCollection[race.Id] then "✓ Descubierta · " .. race.Title else "🔒 " .. race.Title,
			Parent = tile,
		})

		tile.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 then
				selectedRaceId = race.Id
				rebuildRaceList()
				rebuildDetail()
			end
		end)
	end
end

rebuildDetail = function()
	detailScroll:ClearAllChildren()

	local race = Races.get(selectedRaceId)
	if not race or race.Rarity ~= selectedRarity then
		newText({
			Name = "Hint",
			Position = UDim2.fromOffset(20, 30),
			Size = UDim2.new(1, -40, 0, 60),
			Font = Enum.Font.GothamMedium,
			TextSize = 16,
			TextColor3 = COLORS.Soft,
			Text = "Elige una raza a la izquierda para ver su ficha y su habilidad.",
			Parent = detailScroll,
		})
		return
	end

	local rarity = Races.getRarity(race.Rarity)
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 8)
	layout.Parent = detailScroll

	local order = 0
	local function line(font: Enum.Font, size: number, color: Color3, text: string)
		order += 1
		return newText({
			LayoutOrder = order,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Font = font,
			TextSize = size,
			TextColor3 = color,
			Text = text,
			Parent = detailScroll,
		})
	end

	line(Enum.Font.GothamBlack, 24, rarity and rarity.Color or COLORS.Text, race.Name)
	line(Enum.Font.GothamMedium, 14, COLORS.Soft, race.Title .. "  ·  " .. (rarity and rarity.Name or "") .. " " .. Races.formatPercent(race.PercentInRarity))
	line(Enum.Font.Gotham, 14, COLORS.Text, race.Description)
	line(Enum.Font.GothamBold, 14, COLORS.Gold, "Pasiva real en combate: " .. race.Ability.Name .. " — " .. race.Ability.Description)

	if #rollHistory > 0 then
		local recent = {}
		for i = 1, math.min(6, #rollHistory) do
			local h = rollHistory[i]
			local r = Races.get(h.raceId)
			table.insert(recent, if r then r.Name else tostring(h.raceId))
		end
		line(Enum.Font.GothamMedium, 12, COLORS.Soft, "Últimas tiradas: " .. table.concat(recent, " → "))
	end
end

-- Selecciona una raza visual con las mismas probabilidades (solo para la cinta).
local function randomVisualRace(): any
	local rarityRoll = math.random() * 100
	local cumulative = 0
	local rarityId = "Comun"
	for _, rarity in Races.Rarities do
		cumulative += rarity.Percent
		if rarityRoll < cumulative then
			rarityId = rarity.Id
			break
		end
	end
	local raceRoll = math.random() * 100
	cumulative = 0
	local chosen = Races.byRarity(rarityId)[1]
	for _, race in Races.byRarity(rarityId) do
		cumulative += race.PercentInRarity
		if raceRoll < cumulative then
			chosen = race
			break
		end
	end
	return chosen
end

local function createTickerCard(race: any, index: number)
	local rarity = Races.getRarity(race.Rarity)
	local color = rarity and rarity.Color or COLORS.Soft
	local isEpic = race.Rarity == "Legendaria" or race.Rarity == "Secreta"
	local isWinner = index == WIN_INDEX

	local width = if isWinner then WIN_CARD_WIDTH else CARD_WIDTH
	local height = if isWinner then WIN_CARD_HEIGHT else CARD_HEIGHT
	local centerOffset = (index - 1) * CARD_STEP + CARD_STEP / 2
	local card = Instance.new("Frame")
	card.Name = string.format("Card_%d_%s", index, race.Id)
	card.Position = UDim2.fromOffset(centerOffset - width / 2, (110 - height) / 2)
	card.Size = UDim2.fromOffset(width, height)
	card.BackgroundColor3 = if isWinner then Color3.fromRGB(44, 40, 66) else COLORS.Card
	card.BorderSizePixel = 0
	card.Parent = rouletteStrip
	addCorner(card, 10)

	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = if isWinner then 4 elseif isEpic then 3 else 1
	stroke.Parent = card

	local accent = Instance.new("Frame")
	accent.Size = UDim2.new(1, 0, 0, if isWinner then 7 else 5)
	accent.BackgroundColor3 = color
	accent.BorderSizePixel = 0
	accent.Parent = card

	-- Solo el nombre; la rareza se reconoce por el color.
	newText({
		Name = "RaceName",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.55),
		Size = UDim2.new(1, -16, 0, 54),
		Font = Enum.Font.GothamBlack,
		TextSize = if isWinner then 20 else 16,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextColor3 = color,
		Text = race.Name,
		Parent = card,
	})

	-- Las razas épicas "saltan" al aparecer en la cinta.
	if isEpic then
		local baseY = card.Position.Y.Offset
		card.Position = UDim2.fromOffset(card.Position.X.Offset, baseY + 18)
		TweenService:Create(card, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Position = UDim2.fromOffset(card.Position.X.Offset, baseY),
		}):Play()
	end
end

local function stopRouletteAnimation()
	if rouletteAnimConnection then
		rouletteAnimConnection:Disconnect()
		rouletteAnimConnection = nil
	end
end

-- Curva de movimiento de la cinta (0..1):
-- 1) arranque suave (acelera hacia la derecha), 2) giro veloz constante,
-- 3) frenado largo y suave (cae a velocidad 0 de forma continua al final).
local function rouletteProgress(t: number): number
	if t <= 0 then
		return 0
	end
	if t >= 1 then
		return 1
	end
	local tAccel = 0.10 -- 10 % inicial: acelera
	local tCruiseEnd = 0.38 -- 28 % central: giro rápido constante
	local brakeTime = 1 - tCruiseEnd -- 62 % final: frenado lento y pausado
	-- Velocidad pico para que la distancia total sea exactamente 1.
	local denom = 0.5 * tAccel + (tCruiseEnd - tAccel) + brakeTime / 3
	local peakSpeed = 1 / denom
	if t <= tAccel then
		return 0.5 * peakSpeed * t * t / tAccel
	end
	local dAccel = 0.5 * peakSpeed * tAccel
	if t <= tCruiseEnd then
		return dAccel + peakSpeed * (t - tAccel)
	end
	local dCruise = peakSpeed * (tCruiseEnd - tAccel)
	local dBrake = peakSpeed * brakeTime / 3
	local u = (t - tCruiseEnd) / brakeTime
	return dAccel + dCruise + dBrake * (1 - (1 - u) ^ 3)
end

local function startRoulette(payload: any)
	stopRouletteAnimation()
	rouletteToken += 1
	rouletteActive = true
	roulette.Visible = true
	epicPop.Visible = false
	epicFlash.Visible = false
	rollButton.BackgroundTransparency = 0.5
	rouletteStrip:ClearAllChildren()

	local finalRace = Races.get(tostring(payload.rolledRaceId)) or randomVisualRace()
	local finalRarity = Races.getRarity(finalRace.Rarity)
	rouletteMarker.BackgroundColor3 = finalRarity and finalRarity.Color or COLORS.Gold
	rouletteRarity.Text = ""
	rouletteTitle.Text = "GIRANDO  → → →"
	rouletteTitle.TextColor3 = COLORS.Gold

	-- La ganadora va en el centro de la cinta, con razas posibles a ambos lados.
	for index = 1, TICKER_CARDS do
		createTickerCard(if index == WIN_INDEX then finalRace else randomVisualRace(), index)
	end

	-- La cinta arranca desplazada a la izquierda y avanza hacia la DERECHA
	-- hasta que la carta ganadora queda bajo el marcador central.
	local centerX = TICKER_WIDTH / 2
	local startIndex = TICKER_CARDS - 2
	local startOffset = centerX - ((startIndex - 1) * CARD_STEP + CARD_STEP / 2)
	rouletteEndOffset = centerX - ((WIN_INDEX - 1) * CARD_STEP + CARD_STEP / 2)
	rouletteStrip.Position = UDim2.fromOffset(startOffset, 0)

	local rawDuration = tonumber(payload.duration) or Config.Race.RollAnimationTime
	-- Termina un poco antes del aviso del servidor para dejar la carta final quieta un instante.
	local totalTime = math.max(0.6, rawDuration - 0.35)
	local travel = rouletteEndOffset - startOffset
	local token = rouletteToken
	local startClock = os.clock()
	rouletteAnimConnection = RunService.RenderStepped:Connect(function()
		if token ~= rouletteToken or not rouletteActive then
			stopRouletteAnimation()
			return
		end
		local t = math.clamp((os.clock() - startClock) / totalTime, 0, 1)
		local progress = rouletteProgress(t)
		rouletteStrip.Position = UDim2.fromOffset(startOffset + travel * progress, 0)
		if t >= 1 then
			rouletteStrip.Position = UDim2.fromOffset(rouletteEndOffset, 0)
			stopRouletteAnimation()
		end
	end)
end

local function finishRoulette(payload: any)
	stopRouletteAnimation()
	rouletteActive = false
	-- Asegurar que la carta ganadora quede exactamente bajo el marcador central.
	rouletteStrip.Position = UDim2.fromOffset(rouletteEndOffset, 0)
	rollButton.BackgroundTransparency = 0

	local race = Races.get(tostring(payload.rolledRaceId))
	local rarity = Races.getRarity(tostring(payload.rolledRarityId))
	local hold = 0.5

	-- Salto de epicidad para Legendaria y Secreta.
	if race and rarity and (rarity.Id == "Legendaria" or rarity.Id == "Secreta") then
		hold = 1.35
		epicPop.Text = "✦  " .. race.Name .. "  ✦"
		epicPop.TextColor3 = rarity.Color
		epicPop.Visible = true
		epicPop.Position = UDim2.new(0.5, 0, 0.64, 0)
		epicFlash.BackgroundColor3 = rarity.Color
		epicFlash.BackgroundTransparency = 0.78
		epicFlash.Visible = true

		TweenService:Create(epicPop, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Position = UDim2.new(0.5, 0, 0.44, 0),
			TextSize = 48,
		}):Play()
		TweenService:Create(epicFlash, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 1,
		}):Play()
	end

	local token = rouletteToken
	task.delay(hold, function()
		if token == rouletteToken and not rouletteActive then
			roulette.Visible = false
			epicPop.Visible = false
			epicFlash.Visible = false
		end
	end)
end

local function onState(payload: any)
	if type(payload) ~= "table" then
		return
	end
	if type(payload.pity) == "table" then
		lastPity = payload.pity
		refreshPityLabels()
	end
	if type(payload.collection) == "table" then
		raceCollection = payload.collection
	end
	if type(payload.history) == "table" then
		rollHistory = payload.history
	end
	if type(payload.spinCost) == "number" then
		currentSpinCost = payload.spinCost
		if buySpinButton then
			buySpinButton.Text = string.format("+1 GIRO (%d ORO)", currentSpinCost)
		end
	end
	if type(payload.raceId) == "string" then
		currentRaceId = payload.raceId
	end
	if type(payload.spins) == "number" then
		spinsLabel.Text = string.format("GIROS: %d", payload.spins)
		rollButton.Text = payload.spins > 0 and "GIRAR (1 GIRO)" or "SIN GIROS"
	end

	local event = payload.event
	if event == "rolling" then
		startRoulette(payload)
		setBanner("Girando...", COLORS.Gold)
		return
	elseif event == "rolled" then
		finishRoulette(payload)
		modal.Visible = false
		local rarity = Races.getRarity(tostring(payload.rolledRarityId))
		setBanner(
			string.format("¡Obtuviste %s  [%s]!", tostring(payload.rolledRaceName), tostring(payload.rolledRarityName)),
			rarity and rarity.Color or COLORS.Gold
		)
		-- Mostrar automáticamente la rareza y raza obtenidas.
		if rarity then
			selectedRarity = rarity.Id
			selectedRaceId = tostring(payload.rolledRaceId)
		end
	elseif event == "confirm_required" then
		modalTitle.Text = string.format(
			"Tienes una raza %s: %s.\n¿Quieres arriesgarla a cambio de un nuevo giro?",
			tostring(payload.currentRarityName),
			tostring(payload.currentRaceName)
		)
		modal.Visible = true
		setBanner("Confirma si quieres reemplazar tu raza actual.", COLORS.Gold)
	elseif event == "error" then
		setBanner(tostring(payload.message), COLORS.Red)
	elseif event == "spin_earned" then
		setBanner(tostring(payload.message), COLORS.Green)
	elseif event == "init" then
		setBanner("Elige una rareza para explorar, o pulsa GIRAR.", COLORS.Soft)
	end

	refreshLabels()
	rebuildRaceList()
	rebuildDetail()
end

local function buildRarityRow(parent: Instance)
	rarityRow = Instance.new("Frame")
	rarityRow.Name = "RarityRow"
	rarityRow.Position = UDim2.fromOffset(16, 148)
	rarityRow.Size = UDim2.new(1, -32, 0, 104)
	rarityRow.BackgroundTransparency = 1
	rarityRow.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 10)
	layout.Parent = rarityRow

	-- Orden fijo: Común → Rara → Épica → Legendaria → Secreta.
	for index, rarity in Races.Rarities do
		local card = Instance.new("Frame")
		card.Name = rarity.Id .. "Tile"
		card.LayoutOrder = index
		card.Size = UDim2.new(0.185, 0, 0, 100)
		card.BackgroundColor3 = COLORS.Card
		card.BorderSizePixel = 0
		card.Parent = rarityRow
		addCorner(card, 12)

		local stroke = Instance.new("UIStroke")
		stroke.Color = rarity.Color
		stroke.Thickness = 3
		stroke.Enabled = false
		stroke.Parent = card

		local accent = Instance.new("Frame")
		accent.Size = UDim2.new(1, 0, 0, 6)
		accent.BackgroundColor3 = rarity.Color
		accent.BorderSizePixel = 0
		accent.Parent = card

		local percentText = Races.formatPercent(rarity.Percent)
		newText({
			Name = "Percent",
			Position = UDim2.fromOffset(14, 14),
			Size = UDim2.new(1, -28, 0, 38),
			Font = Enum.Font.GothamBlack,
			TextSize = if #percentText > 5 then 24 elseif #percentText > 4 then 28 else 32,
			TextColor3 = rarity.Color,
			Text = percentText,
			Parent = card,
		})
		newText({
			Name = "Name",
			Position = UDim2.fromOffset(14, 56),
			Size = UDim2.new(1, -28, 0, 22),
			Font = Enum.Font.GothamBold,
			TextSize = 14,
			Text = rarity.Name,
			Parent = card,
		})
		local rarityRaceCount = #Races.byRarity(rarity.Id)
		local countLabel = newText({
			Name = "Count",
			Position = UDim2.fromOffset(14, 78),
			Size = UDim2.new(1, -28, 0, 16),
			TextSize = 11,
			TextColor3 = COLORS.Soft,
			Text = string.format("%d raza%s", rarityRaceCount, if rarityRaceCount == 1 then "" else "s"),
			Parent = card,
		})

		card.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 then
				selectedRarity = rarity.Id
				local firstRace = Races.byRarity(rarity.Id)[1]
				selectedRaceId = firstRace and firstRace.Id or nil
				refreshLabels()
				rebuildRaceList()
				rebuildDetail()
			end
		end)

		rarityTiles[rarity.Id] = { frame = card, stroke = stroke, countLabel = countLabel }
	end
	refreshPityLabels()
end

local function buildModal(parent: Instance)
	local overlay = Instance.new("Frame")
	overlay.Name = "ConfirmModal"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	overlay.BackgroundTransparency = 0.5
	overlay.Visible = false
	overlay.ZIndex = 10
	overlay.Parent = parent

	local box = Instance.new("Frame")
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.fromScale(0.5, 0.5)
	box.Size = UDim2.fromOffset(460, 210)
	box.BackgroundColor3 = COLORS.Panel
	box.BorderSizePixel = 0
	box.ZIndex = 11
	box.Parent = overlay
	addCorner(box, 14)

	modalTitle = newText({
		Name = "Question",
		ZIndex = 12,
		Position = UDim2.fromOffset(22, 22),
		Size = UDim2.new(1, -44, 0, 84),
		Font = Enum.Font.GothamBold,
		TextSize = 18,
		Text = "",
		Parent = box,
	})

	local accept = newButton({
		Name = "Accept",
		ZIndex = 12,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, -100, 0, 130),
		Size = UDim2.fromOffset(180, 50),
		BackgroundColor3 = COLORS.Roll,
		Text = "Sí, girar",
		Parent = box,
	})
	accept.MouseButton1Click:Connect(function()
		overlay.Visible = false
		RollRemote:FireServer(true)
	end)

	local cancel = newButton({
		Name = "Cancel",
		ZIndex = 12,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 100, 0, 130),
		Size = UDim2.fromOffset(140, 50),
		BackgroundColor3 = Color3.fromRGB(80, 84, 100),
		Text = "Cancelar",
		Parent = box,
	})
	cancel.MouseButton1Click:Connect(function()
		overlay.Visible = false
	end)

	return overlay
end

local function refreshTabButtons()
	for tabId, button in tabButtons do
		local active = tabId == currentTab
		button.BackgroundColor3 = active and COLORS.Roll or COLORS.Card
		button.TextColor3 = active and Color3.fromRGB(255, 255, 255) or COLORS.Soft
		local stroke = button:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Enabled = active
		end
	end
end

local function setTab(tabId: string, force: boolean?)
	if tabId ~= "Inventory" and tabId ~= "Races" and tabId ~= "Skills" and tabId ~= "Quests" then
		return
	end
	if not force and rouletteActive and tabId ~= currentTab then
		return
	end
	if not racePage or not inventoryPage or not skillsPage or not questsPage then
		return
	end
	currentTab = tabId
	inventoryPage.Visible = tabId == "Inventory"
	racePage.Visible = tabId == "Races"
	skillsPage.Visible = tabId == "Skills"
	questsPage.Visible = tabId == "Quests"
	if tabId ~= "Races" then
		modal.Visible = false
	end
	refreshTabButtons()
	if tabId == "Skills" then
		SkillTreePage.onShown()
	end
end

local function openRaceWindow()
	local wasOpen = isOpen
	isOpen = true
	panel.Visible = true
	if not wasOpen then
		-- Al abrir con TAB se muestra siempre el inventario por defecto.
		setTab(if rouletteActive then "Races" else "Inventory", true)
	end
end

local function closeRaceWindow()
	isOpen = false
	panel.Visible = false
	modal.Visible = false
end

function RaceGui.toggle(force: boolean?)
	if force == nil then
		WindowManager.toggle("RaceGui")
	elseif force then
		WindowManager.show("RaceGui")
	else
		WindowManager.hide("RaceGui")
	end
end

function RaceGui.openTab(tabId: string)
	WindowManager.show("RaceGui")
	setTab(tabId, true)
end

function RaceGui.isOpen(): boolean
	return isOpen
end

function RaceGui.start()
	local playerGui = player:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = "RaceGui"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	panel = Instance.new("Frame")
	panel.Name = "RacePanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromScale(0.86, 0.86)
	panel.BackgroundColor3 = COLORS.Panel
	panel.BackgroundTransparency = 0.06
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.ZIndex = 5
	panel.Parent = gui
	addCorner(panel, 18)

	local constraint = Instance.new("UISizeConstraint")
	constraint.MaxSize = Vector2.new(980, 640)
	constraint.MinSize = Vector2.new(760, 520)
	constraint.Parent = panel

	-- Páginas de la ventana: Inventario (por defecto), Razas y Habilidades.
	racePage = Instance.new("Frame")
	racePage.Name = "RacePage"
	racePage.Size = UDim2.fromScale(1, 1)
	racePage.BackgroundTransparency = 1
	racePage.BorderSizePixel = 0
	racePage.Visible = false
	racePage.Parent = panel

	inventoryPage = InventoryPage.create(panel)
	skillsPage = SkillTreePage.create(panel)
	questsPage = QuestPage.create(panel)

	-- Pestañas arriba a la izquierda.
	local tabBar = Instance.new("Frame")
	tabBar.Name = "TabBar"
	tabBar.Position = UDim2.fromOffset(20, 12)
	tabBar.Size = UDim2.fromOffset(556, 34)
	tabBar.BackgroundTransparency = 1
	tabBar.ZIndex = 20
	tabBar.Parent = panel

	local function newTabButton(name: string, text: string, position: UDim2, size: UDim2): TextButton
		local button = newButton({
			Name = name,
			Position = position,
			Size = size,
			BackgroundColor3 = COLORS.Card,
			Text = text,
			TextSize = 14,
			ZIndex = 20,
			Parent = tabBar,
		})
		local stroke = Instance.new("UIStroke")
		stroke.Color = COLORS.Roll
		stroke.Thickness = 2
		stroke.Enabled = false
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = button
		return button
	end

	local inventoryTab = newTabButton("InventoryTab", "INVENTARIO", UDim2.fromOffset(0, 0), UDim2.fromOffset(150, 34))
	inventoryTab.Activated:Connect(function()
		setTab("Inventory")
	end)
	tabButtons.Inventory = inventoryTab

	local racesTab = newTabButton("RacesTab", "RAZAS", UDim2.fromOffset(158, 0), UDim2.fromOffset(108, 34))
	racesTab.Activated:Connect(function()
		setTab("Races")
	end)
	tabButtons.Races = racesTab

	local skillsTab = newTabButton("SkillsTab", "HABILIDADES", UDim2.fromOffset(274, 0), UDim2.fromOffset(140, 34))
	skillsTab.Activated:Connect(function()
		setTab("Skills")
	end)
	tabButtons.Skills = skillsTab

	local questsTab = newTabButton("QuestsTab", "MISIONES", UDim2.fromOffset(422, 0), UDim2.fromOffset(124, 34))
	questsTab.Activated:Connect(function()
		setTab("Quests")
	end)
	tabButtons.Quests = questsTab

	local closeBtn = newButton({
		Name = "Close",
		Position = UDim2.new(1, -54, 0, 14),
		Size = UDim2.fromOffset(36, 32),
		BackgroundColor3 = Color3.fromRGB(90, 60, 70),
		Text = "X",
		ZIndex = 20,
		Parent = panel,
	})
	closeBtn.MouseButton1Click:Connect(function()
		RaceGui.toggle(false)
	end)

	local adminBtn = newButton({
		Name = "AdminButton",
		Position = UDim2.new(1, -130, 0, 14),
		Size = UDim2.fromOffset(70, 32),
		BackgroundColor3 = Color3.fromRGB(70, 80, 110),
		Text = "ADMIN",
		Visible = RunService:IsStudio() or (game.CreatorId ~= 0 and game.CreatorId == player.UserId),
		ZIndex = 20,
		Parent = panel,
	})
	adminBtn.MouseButton1Click:Connect(function()
		-- Admin se abre desde esta ventana: si se cierra la ventana TAB, Admin
		-- tambien se cierra (jerarquia de ventanas en WindowManager).
		AdminGui.show("RaceGui")
	end)

	currentLabel = newText({
		Name = "CurrentRace",
		Position = UDim2.fromOffset(20, 54),
		Size = UDim2.new(1, -40, 0, 24),
		Font = Enum.Font.GothamBold,
		TextSize = 16,
		Text = "TU RAZA: Humano   ·   COMÚN",
		Parent = racePage,
	})

	spinsLabel = newText({
		Name = "Spins",
		Position = UDim2.fromOffset(20, 88),
		Size = UDim2.fromOffset(180, 26),
		Font = Enum.Font.GothamBold,
		TextSize = 16,
		TextColor3 = COLORS.Gold,
		Text = "GIROS: 0",
		Parent = racePage,
	})

	classLabel = newText({
		Name = "Class",
		Position = UDim2.fromOffset(210, 88),
		Size = UDim2.fromOffset(260, 26),
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		Text = "CLASE: —  ·  Elegir",
		Parent = racePage,
	})
	classLabel.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			RaceGui.toggle(false)
			ClassSelectGui.show()
		end
	end)

	buySpinButton = newButton({
		Name = "BuySpinButton",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -228, 0, 84),
		Size = UDim2.fromOffset(162, 40),
		BackgroundColor3 = Color3.fromRGB(190, 142, 48),
		Text = string.format("+1 GIRO (%d ORO)", currentSpinCost),
		Parent = racePage,
	})
	buySpinButton.MouseButton1Click:Connect(function()
		if rouletteActive then
			return
		end
		BuySpinRemote:FireServer()
	end)

	rollButton = newButton({
		Name = "RollButton",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -20, 0, 84),
		Size = UDim2.fromOffset(200, 40),
		BackgroundColor3 = COLORS.Roll,
		Text = "GIRAR (1 GIRO)",
		Parent = racePage,
	})
	rollButton.MouseButton1Click:Connect(function()
		if rouletteActive then
			return
		end
		RollRemote:FireServer(false)
	end)

	bannerLabel = newText({
		Name = "Banner",
		Position = UDim2.fromOffset(20, 122),
		Size = UDim2.new(1, -40, 0, 22),
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextColor3 = COLORS.Soft,
		Text = "Elige una rareza para explorar, o pulsa GIRAR.",
		Parent = racePage,
	})

	buildRarityRow(racePage)

	-- Zona inferior: lista de razas de la rareza + ficha de la raza seleccionada.
	local lower = Instance.new("Frame")
	lower.Name = "Lower"
	lower.Position = UDim2.fromOffset(16, 266)
	lower.Size = UDim2.new(1, -32, 1, -282)
	lower.BackgroundTransparency = 1
	lower.Parent = racePage

	local split = Instance.new("UIListLayout")
	split.FillDirection = Enum.FillDirection.Horizontal
	split.Padding = UDim.new(0, 14)
	split.Parent = lower

	raceList = Instance.new("ScrollingFrame")
	raceList.Name = "RaceList"
	raceList.Size = UDim2.new(0, 290, 1, 0)
	raceList.BackgroundColor3 = COLORS.Card
	raceList.BackgroundTransparency = 0.4
	raceList.BorderSizePixel = 0
	raceList.ScrollBarThickness = 6
	raceList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	raceList.CanvasSize = UDim2.new(0, 0, 0, 0)
	raceList.Parent = lower
	addCorner(raceList, 12)

	local listPadding = Instance.new("UIPadding")
	listPadding.PaddingTop = UDim.new(0, 12)
	listPadding.PaddingLeft = UDim.new(0, 10)
	listPadding.PaddingRight = UDim.new(0, 10)
	listPadding.Parent = raceList

	detailScroll = Instance.new("ScrollingFrame")
	detailScroll.Name = "Detail"
	detailScroll.Size = UDim2.new(1, -304, 1, 0)
	detailScroll.BackgroundColor3 = COLORS.Card
	detailScroll.BackgroundTransparency = 0.4
	detailScroll.BorderSizePixel = 0
	detailScroll.ScrollBarThickness = 6
	detailScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	detailScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	detailScroll.Parent = lower
	addCorner(detailScroll, 12)

	local detailPadding = Instance.new("UIPadding")
	detailPadding.PaddingTop = UDim.new(0, 14)
	detailPadding.PaddingLeft = UDim.new(0, 18)
	detailPadding.PaddingRight = UDim.new(0, 18)
	detailPadding.Parent = detailScroll

	modal = buildModal(gui)

	WindowManager.register("RaceGui", {
		show = openRaceWindow,
		hide = closeRaceWindow,
		isVisible = function()
			return isOpen
		end,
	})

	-- Ruleta tipo caja: cinta de razas que se desplaza de izquierda a derecha.
	roulette = Instance.new("Frame")
	roulette.Name = "Roulette"
	roulette.AnchorPoint = Vector2.new(0.5, 0.5)
	roulette.Position = UDim2.fromScale(0.5, 0.5)
	roulette.Size = UDim2.fromOffset(TICKER_WIDTH + 40, 210)
	roulette.BackgroundColor3 = COLORS.Panel
	roulette.BorderSizePixel = 0
	roulette.Visible = false
	roulette.ZIndex = 8
	roulette.Parent = racePage
	addCorner(roulette, 16)

	local rouletteStroke = Instance.new("UIStroke")
	rouletteStroke.Color = COLORS.Roll
	rouletteStroke.Thickness = 3
	rouletteStroke.Parent = roulette

	rouletteTitle = newText({
		Name = "RouletteTitle",
		ZIndex = 9,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.new(1, -20, 0, 20),
		Font = Enum.Font.GothamBlack,
		TextSize = 14,
		TextColor3 = COLORS.Gold,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "GIRANDO  → → →",
		Parent = roulette,
	})

	local ticker = Instance.new("Frame")
	ticker.Name = "Ticker"
	ticker.Position = UDim2.fromOffset(20, 38)
	ticker.Size = UDim2.fromOffset(TICKER_WIDTH, 110)
	ticker.BackgroundColor3 = Color3.fromRGB(8, 10, 16)
	ticker.BorderSizePixel = 0
	ticker.ClipsDescendants = true
	ticker.ZIndex = 9
	ticker.Parent = roulette
	addCorner(ticker, 10)

	rouletteStrip = Instance.new("Frame")
	rouletteStrip.Name = "Strip"
	rouletteStrip.Size = UDim2.fromOffset(TICKER_CARDS * CARD_STEP, 110)
	rouletteStrip.BackgroundTransparency = 1
	rouletteStrip.ZIndex = 10
	rouletteStrip.Parent = ticker

	rouletteMarker = Instance.new("Frame")
	rouletteMarker.Name = "CenterMarker"
	rouletteMarker.AnchorPoint = Vector2.new(0.5, 0)
	rouletteMarker.Position = UDim2.fromOffset(TICKER_WIDTH / 2, 0)
	rouletteMarker.Size = UDim2.fromOffset(4, 110)
	rouletteMarker.BackgroundColor3 = COLORS.Gold
	rouletteMarker.BorderSizePixel = 0
	rouletteMarker.ZIndex = 12
	rouletteMarker.Parent = ticker

	rouletteRarity = newText({
		Name = "RouletteCaption",
		ZIndex = 9,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 158),
		Size = UDim2.new(1, -20, 0, 28),
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		TextColor3 = COLORS.Soft,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "",
		Parent = roulette,
	})

	epicFlash = Instance.new("Frame")
	epicFlash.Name = "EpicFlash"
	epicFlash.Size = UDim2.fromScale(1, 1)
	epicFlash.BackgroundColor3 = COLORS.Gold
	epicFlash.BackgroundTransparency = 1
	epicFlash.BorderSizePixel = 0
	epicFlash.Visible = false
	epicFlash.ZIndex = 10
	epicFlash.Parent = racePage

	epicPop = newText({
		Name = "EpicPop",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.44, 0),
		Size = UDim2.fromOffset(760, 90),
		Font = Enum.Font.GothamBlack,
		TextSize = 30,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextStrokeColor3 = Color3.fromRGB(0, 0, 0),
		TextStrokeTransparency = 0.25,
		Visible = false,
		ZIndex = 11,
		Parent = racePage,
	})
	StateRemote.OnClientEvent:Connect(onState)
	ClassStateRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) == "table" then
			currentClassId = payload.classId
			refreshLabels()
		end
	end)

	UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Tab then
			RaceGui.toggle()
		elseif input.KeyCode == Enum.KeyCode.Escape and isOpen then
			if modal.Visible then
				modal.Visible = false
			else
				RaceGui.toggle(false)
			end
		end
	end)

	setTab("Inventory", true)
	refreshLabels()
	rebuildRaceList()
	rebuildDetail()
end

return RaceGui
