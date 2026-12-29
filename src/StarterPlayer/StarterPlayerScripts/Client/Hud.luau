-- Interfaz del HUD: usa el kit de assets/Ui HUD (HudArt) para la barra de vida
-- y experiencia (con rellenos dinamicos) y para los marcos de las ranuras de
-- habilidad. Mantiene las funciones publicas anteriores (setSlot, setCooldown...).
local AssetService = game:GetService("AssetService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Progression = require(ReplicatedStorage.Shared.Progression)
local HudArt = require(ReplicatedStorage.Shared.Assets.HudArt)

local Hud = {}

local player = Players.LocalPlayer
local gui: ScreenGui? = nil
local healthClip: Frame? = nil
local healthText: TextLabel? = nil
local healthTrackW = 1
local xpClip: Frame? = nil
local xpText: TextLabel? = nil
local xpTrackW = 1
local levelLabel: TextLabel? = nil
local pointsLabel: TextLabel? = nil
local goldLabel: TextLabel? = nil
local runBadgeLabel: TextLabel? = nil
local shieldLabel: TextLabel? = nil
local bossBarFrame: Frame? = nil
local bossNameLabel: TextLabel? = nil
local bossFill: Frame? = nil
local bossHpLabel: TextLabel? = nil
local returnLobbyBtn: TextButton? = nil
local currentShield = 0
local currentFury = false
local levelUpBanner: TextLabel? = nil
local bannerToken = 0
local slots: { [string]: any } = {}
local iconEditables: { [string]: any } = {}

local COLORS = {
	Health = Color3.fromRGB(205, 55, 68),
	Xp = Color3.fromRGB(170, 92, 242),
	HealthText = Color3.fromRGB(255, 240, 240),
	XpText = Color3.fromRGB(225, 195, 255),
	SkillPoint = Color3.fromRGB(255, 195, 70),
	SoftText = Color3.fromRGB(205, 212, 232),
	ScoreBase = Color3.fromRGB(255, 238, 208),
}

-- Escala del kit de barras (651x191 en el sprite original).
local HUD_WIDTH = 380
local HUD_SCALE = HUD_WIDTH / HudArt.HudFrame.Width
local HUD_HEIGHT = math.floor(HudArt.HudFrame.Height * HUD_SCALE + 0.5)
local HEALTH_BOX = HudArt.Layout.Health
local XP_BOX = HudArt.Layout.Xp

-- Medidas del marco de ranura (115x113 en el sprite original).
local SLOT_SCALE = 0.84
local SLOT_FRAME_W = math.floor(HudArt.SlotFrame.Width * SLOT_SCALE + 0.5)
local SLOT_FRAME_H = math.floor(HudArt.SlotFrame.Height * SLOT_SCALE + 0.5)
local SLOT_W = 112
local SLOT_H = 118
local SLOT_FRAME_X = 7
local HOLE_X = SLOT_FRAME_X + 18
local HOLE_Y = 16
local HOLE_W = 66
local HOLE_H = 66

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

-- Decodificacion base64 + RLE de HudArt (un unico fotograma estatico por sprite).
local base64Values = table.create(256, -1)
do
	local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	for i = 1, #alphabet do
		base64Values[string.byte(alphabet, i)] = i - 1
	end
end

local function decodeBase64(text: string): (buffer, number)
	local out = buffer.create(math.floor(#text * 3 / 4) + 3)
	local outPos = 0
	local acc, bits = 0, 0
	for i = 1, #text do
		local value = base64Values[string.byte(text, i)]
		if value >= 0 then
			acc = acc * 64 + value
			bits += 6
			if bits >= 8 then
				bits -= 8
				local scale = 2 ^ bits
				local byte = math.floor(acc / scale)
				acc -= byte * scale
				buffer.writeu8(out, outPos, byte)
				outPos += 1
			end
		end
	end
	return out, outPos
end

local function createArtEditable(art: any): any
	local ok, editable = pcall(function()
		return AssetService:CreateEditableImage({ Size = Vector2.new(art.Width, art.Height) })
	end)
	if not ok or not editable then
		warn("[Hud] No se pudo crear la imagen editable del HUD")
		return nil
	end
	local runs, runCount = decodeBase64(art.Runs)
	local out = buffer.create(art.Width * art.Height * 4)
	local pos = 0
	for i = 0, runCount - 2, 2 do
		local count = buffer.readu8(runs, i)
		local color = art.Palette[buffer.readu8(runs, i + 1) + 1] or 0
		for _ = 1, count do
			buffer.writeu32(out, pos * 4, color)
			pos += 1
		end
	end
	editable:WritePixelsBuffer(Vector2.zero, Vector2.new(art.Width, art.Height), out)
	return editable
end

local function newArtLabel(parent: Instance, editable: any, name: string, size: UDim2): ImageLabel
	local label = Instance.new("ImageLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Size = size
	label.ImageContent = Content.fromObject(editable)
	label.ResampleMode = Enum.ResamplerMode.Default
	label.Parent = parent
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

	local hudFrameEditable = createArtEditable(HudArt.HudFrame)
	local healthFillEditable = createArtEditable(HudArt.HealthFill)
	local xpFillEditable = createArtEditable(HudArt.XpFill)
	local slotEditable = createArtEditable(HudArt.SlotFrame)
	iconEditables.TanqueAuto = createArtEditable(HudArt.TanqueAuto)
	iconEditables.TanqueQ = createArtEditable(HudArt.TanqueQ)
	iconEditables.TanqueE = createArtEditable(HudArt.TanqueE)
	iconEditables.TanqueR = createArtEditable(HudArt.TanqueR)
	iconEditables.PaladinAuto = createArtEditable(HudArt.PaladinAuto)
	iconEditables.PaladinQ = createArtEditable(HudArt.PaladinQ)
	iconEditables.PaladinE = createArtEditable(HudArt.PaladinE)
	iconEditables.PaladinR = createArtEditable(HudArt.PaladinR)
	iconEditables.EspadachinAuto = createArtEditable(HudArt.EspadachinAuto)
	iconEditables.EspadachinQ = createArtEditable(HudArt.EspadachinQ)
	iconEditables.EspadachinE = createArtEditable(HudArt.EspadachinE)
	iconEditables.EspadachinR = createArtEditable(HudArt.EspadachinR)
	iconEditables.FuegoAuto = createArtEditable(HudArt.FuegoAuto)
	iconEditables.FuegoQ = createArtEditable(HudArt.FuegoQ)
	iconEditables.FuegoE = createArtEditable(HudArt.FuegoE)
	iconEditables.FuegoR = createArtEditable(HudArt.FuegoR)
	iconEditables.HieloAuto = createArtEditable(HudArt.HieloAuto)
	iconEditables.HieloQ = createArtEditable(HudArt.HieloQ)
	iconEditables.HieloE = createArtEditable(HudArt.HieloE)
	iconEditables.HieloR = createArtEditable(HudArt.HieloR)

	-- -----------------------------------------------------------------------
	-- Barra de vida / experiencia con el kit de UI.
	-- -----------------------------------------------------------------------
	local hudBar = Instance.new("Frame")
	hudBar.Name = "HudBar"
	hudBar.Position = UDim2.fromOffset(18, 14)
	hudBar.Size = UDim2.fromOffset(HUD_WIDTH, HUD_HEIGHT)
	hudBar.BackgroundTransparency = 1
	hudBar.Parent = screenGui

	if hudFrameEditable then
		local frameLabel = newArtLabel(hudBar, hudFrameEditable, "BarFrame", UDim2.fromOffset(HUD_WIDTH, HUD_HEIGHT))
		frameLabel.ZIndex = 1
	end

	-- Relleno de vida (recortado por un Frame contenedor para mostrar el % real).
	healthTrackW = HEALTH_BOX.W * HUD_SCALE
	local healthClipFrame = Instance.new("Frame")
	healthClipFrame.Name = "HealthClip"
	healthClipFrame.Position = UDim2.fromOffset(
		math.floor(HEALTH_BOX.X * HUD_SCALE + 0.5),
		math.floor(HEALTH_BOX.Y * HUD_SCALE + 0.5)
	)
	healthClipFrame.Size = UDim2.fromOffset(math.floor(healthTrackW + 0.5), math.floor(HEALTH_BOX.H * HUD_SCALE + 0.5))
	healthClipFrame.BackgroundTransparency = 1
	healthClipFrame.ClipsDescendants = true
	healthClipFrame.ZIndex = 2
	healthClipFrame.Parent = hudBar
	healthClip = healthClipFrame
	if healthFillEditable then
		local healthFillLabel = newArtLabel(
			healthClipFrame,
			healthFillEditable,
			"HealthFill",
			UDim2.fromOffset(math.floor(healthTrackW + 0.5), math.floor(HEALTH_BOX.H * HUD_SCALE + 0.5))
		)
		healthFillLabel.ImageColor3 = COLORS.Health
		local grad = Instance.new("UIGradient")
		grad.Color = ColorSequence.new(Color3.fromRGB(235, 235, 235), Color3.fromRGB(255, 255, 255))
		grad.Parent = healthFillLabel
	end

	healthText = newText({
		Name = "HealthValue",
		Position = UDim2.fromOffset(
			math.floor(HEALTH_BOX.X * HUD_SCALE + 0.5),
			math.floor((HEALTH_BOX.Y - 2) * HUD_SCALE + 0.5)
		),
		Size = UDim2.fromOffset(
			math.floor(healthTrackW + 0.5),
			math.floor((HEALTH_BOX.H + 4) * HUD_SCALE + 0.5)
		),
		Text = "100 / 100",
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextSize = 12,
		Font = Enum.Font.GothamBlack,
		TextColor3 = COLORS.HealthText,
		TextStrokeColor3 = Color3.fromRGB(20, 8, 10),
		TextStrokeTransparency = 0.25,
		ZIndex = 4,
		Parent = hudBar,
	})

	-- Relleno de experiencia (la segunda barra del kit, ahora morada).
	xpTrackW = XP_BOX.W * HUD_SCALE
	local xpClipFrame = Instance.new("Frame")
	xpClipFrame.Name = "XpClip"
	xpClipFrame.Position = UDim2.fromOffset(
		math.floor(XP_BOX.X * HUD_SCALE + 0.5),
		math.floor(XP_BOX.Y * HUD_SCALE + 0.5)
	)
	xpClipFrame.Size = UDim2.fromOffset(0, math.floor(XP_BOX.H * HUD_SCALE + 0.5))
	xpClipFrame.BackgroundTransparency = 1
	xpClipFrame.ClipsDescendants = true
	xpClipFrame.ZIndex = 2
	xpClipFrame.Parent = hudBar
	xpClip = xpClipFrame
	if xpFillEditable then
		local xpFillLabel = newArtLabel(
			xpClipFrame,
			xpFillEditable,
			"XpFill",
			UDim2.fromOffset(math.floor(xpTrackW + 0.5), math.floor(XP_BOX.H * HUD_SCALE + 0.5))
		)
		xpFillLabel.ImageColor3 = COLORS.Xp
		local grad = Instance.new("UIGradient")
		grad.Color = ColorSequence.new(Color3.fromRGB(215, 200, 255), Color3.fromRGB(255, 255, 255))
		grad.Parent = xpFillLabel
	end

	-- Nivel dentro del rombo de retrato.
	local diamondCenterX = math.floor(95 * HUD_SCALE + 0.5)
	local diamondCenterY = math.floor(93 * HUD_SCALE + 0.5)
	newText({
		Name = "LevelCaption",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(diamondCenterX, diamondCenterY - 11),
		Size = UDim2.fromOffset(64, 12),
		Text = "NIVEL",
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextSize = 10,
		Font = Enum.Font.GothamBold,
		TextColor3 = Color3.fromRGB(232, 202, 166),
		ZIndex = 4,
		Parent = hudBar,
	})
	levelLabel = newText({
		Name = "Level",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(diamondCenterX, diamondCenterY + 5),
		Size = UDim2.fromOffset(64, 24),
		Text = "1",
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextScaled = true,
		Font = Enum.Font.GothamBlack,
		TextColor3 = Color3.fromRGB(255, 226, 158),
		TextStrokeColor3 = Color3.fromRGB(30, 18, 14),
		TextStrokeTransparency = 0.3,
		ZIndex = 4,
		Parent = hudBar,
	})

	-- Texto de XP y puntos debajo de las barras.
	local infoRow = Instance.new("Frame")
	infoRow.Name = "InfoRow"
	infoRow.Position = UDim2.fromOffset(math.floor(XP_BOX.X * HUD_SCALE + 0.5), math.floor(151 * HUD_SCALE + 0.5))
	infoRow.Size = UDim2.fromOffset(HUD_WIDTH - math.floor(XP_BOX.X * HUD_SCALE + 0.5) - 14, 16)
	infoRow.BackgroundTransparency = 1
	infoRow.ZIndex = 4
	infoRow.Parent = hudBar

	xpText = newText({
		Name = "XpValue",
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.fromOffset(160, 16),
		Text = "0 / 13 XP",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextSize = 11,
		Font = Enum.Font.GothamBold,
		TextColor3 = COLORS.XpText,
		TextStrokeColor3 = Color3.fromRGB(18, 10, 26),
		TextStrokeTransparency = 0.25,
		ZIndex = 4,
		Parent = infoRow,
	})
	pointsLabel = newText({
		Name = "Points",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.fromOffset(140, 16),
		Text = "PUNTOS: 0",
		TextXAlignment = Enum.TextXAlignment.Right,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextSize = 11,
		Font = Enum.Font.GothamBold,
		TextColor3 = COLORS.SoftText,
		TextStrokeColor3 = Color3.fromRGB(18, 14, 12),
		TextStrokeTransparency = 0.25,
		ZIndex = 4,
		Parent = infoRow,
	})

	-- Barra secundaria: Oro + Piso/Ciclo/Enemigos + Escudo/Furia.
	local statusStrip = Instance.new("Frame")
	statusStrip.Name = "StatusStrip"
	statusStrip.Position = UDim2.fromOffset(18, 14 + HUD_HEIGHT + 6)
	statusStrip.Size = UDim2.fromOffset(380, 26)
	statusStrip.BackgroundColor3 = Color3.fromRGB(16, 18, 28)
	statusStrip.BackgroundTransparency = 0.25
	statusStrip.BorderSizePixel = 0
	statusStrip.ZIndex = 4
	statusStrip.Parent = screenGui
	addCorner(statusStrip, 8)

	goldLabel = newText({
		Name = "GoldLabel",
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.fromOffset(110, 26),
		Text = "ORO: 50",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextSize = 12,
		Font = Enum.Font.GothamBlack,
		TextColor3 = COLORS.SkillPoint,
		ZIndex = 5,
		Parent = statusStrip,
	})
	runBadgeLabel = newText({
		Name = "RunBadge",
		Position = UDim2.fromOffset(118, 0),
		Size = UDim2.fromOffset(254, 26),
		Text = "CIUDADELA · LOBBY SEGURO",
		TextXAlignment = Enum.TextXAlignment.Right,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextSize = 11,
		Font = Enum.Font.GothamBold,
		TextColor3 = COLORS.SoftText,
		ZIndex = 5,
		Parent = statusStrip,
	})

	shieldLabel = newText({
		Name = "ShieldLabel",
		Position = UDim2.fromOffset(18, 14 + HUD_HEIGHT + 34),
		Size = UDim2.fromOffset(260, 20),
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextSize = 12,
		Font = Enum.Font.GothamBlack,
		TextColor3 = Color3.fromRGB(125, 225, 255),
		TextStrokeColor3 = Color3.fromRGB(0, 0, 0),
		TextStrokeTransparency = 0.3,
		Visible = false,
		ZIndex = 5,
		Parent = screenGui,
	})

	-- Barra de Jefe (arriba al centro, visible solo cuando hay un Jefe vivo en la sala).
	local bossFrame = Instance.new("Frame")
	bossFrame.Name = "BossBar"
	bossFrame.AnchorPoint = Vector2.new(0.5, 0)
	bossFrame.Position = UDim2.new(0.5, 0, 0, 48)
	bossFrame.Size = UDim2.fromOffset(480, 46)
	bossFrame.BackgroundColor3 = Color3.fromRGB(18, 14, 24)
	bossFrame.BackgroundTransparency = 0.14
	bossFrame.BorderSizePixel = 0
	bossFrame.Visible = false
	bossFrame.ZIndex = 7
	bossFrame.Parent = screenGui
	addCorner(bossFrame, 10)
	local bossStroke = Instance.new("UIStroke")
	bossStroke.Color = Color3.fromRGB(255, 130, 72)
	bossStroke.Thickness = 2
	bossStroke.Parent = bossFrame
	bossBarFrame = bossFrame

	bossNameLabel = newText({
		Name = "BossName",
		Position = UDim2.fromOffset(12, 3),
		Size = UDim2.new(1, -24, 0, 18),
		Text = "JEFE",
		TextSize = 13,
		Font = Enum.Font.GothamBlack,
		TextColor3 = Color3.fromRGB(255, 205, 130),
		ZIndex = 8,
		Parent = bossFrame,
	})
	local bossTrack = Instance.new("Frame")
	bossTrack.Position = UDim2.fromOffset(12, 24)
	bossTrack.Size = UDim2.new(1, -24, 0, 15)
	bossTrack.BackgroundColor3 = Color3.fromRGB(10, 10, 16)
	bossTrack.BorderSizePixel = 0
	bossTrack.ZIndex = 8
	bossTrack.Parent = bossFrame
	addCorner(bossTrack, 5)
	local bFill = Instance.new("Frame")
	bFill.Size = UDim2.fromScale(1, 1)
	bFill.BackgroundColor3 = Color3.fromRGB(235, 76, 68)
	bFill.BorderSizePixel = 0
	bFill.ZIndex = 9
	bFill.Parent = bossTrack
	addCorner(bFill, 5)
	bossFill = bFill
	bossHpLabel = newText({
		Name = "BossHp",
		Size = UDim2.fromScale(1, 1),
		Text = "680 / 680",
		TextSize = 11,
		Font = Enum.Font.GothamBlack,
		TextColor3 = Color3.fromRGB(255, 245, 240),
		ZIndex = 10,
		Parent = bossTrack,
	})

	-- Botón rápido para volver al Lobby seguro durante una run de Piso (arriba a la derecha).
	local lobbyBtn = Instance.new("TextButton")
	lobbyBtn.Name = "ReturnLobbyBtn"
	lobbyBtn.AnchorPoint = Vector2.new(1, 0)
	lobbyBtn.Position = UDim2.new(1, -18, 0, 14)
	lobbyBtn.Size = UDim2.fromOffset(132, 30)
	lobbyBtn.BackgroundColor3 = Color3.fromRGB(24, 30, 48)
	lobbyBtn.BackgroundTransparency = 0.12
	lobbyBtn.BorderSizePixel = 0
	lobbyBtn.Font = Enum.Font.GothamBlack
	lobbyBtn.TextSize = 11
	lobbyBtn.TextColor3 = Color3.fromRGB(150, 220, 255)
	lobbyBtn.Text = "⌂ VOLVER AL LOBBY"
	lobbyBtn.Visible = false
	lobbyBtn.ZIndex = 10
	lobbyBtn.Parent = screenGui
	addCorner(lobbyBtn, 8)
	local lobbyStroke = Instance.new("UIStroke")
	lobbyStroke.Color = Color3.fromRGB(95, 145, 200)
	lobbyStroke.Thickness = 1.5
	lobbyStroke.Parent = lobbyBtn
	lobbyBtn.Activated:Connect(function()
		Remotes.get("TowerAction"):FireServer("return_lobby")
	end)
	returnLobbyBtn = lobbyBtn

	-- Cartel al subir de nivel (arriba al centro).
	levelUpBanner = newText({
		Name = "LevelUpBanner",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 98),
		Size = UDim2.fromOffset(760, 40),
		Font = Enum.Font.GothamBlack,
		TextSize = 24,
		TextColor3 = COLORS.SkillPoint,
		TextStrokeColor3 = Color3.fromRGB(0, 0, 0),
		TextStrokeTransparency = 0.2,
		Text = "",
		Visible = false,
		ZIndex = 6,
		Parent = screenGui,
	})

	-- Pista de controles (arriba al centro).
	newText({
		Name = "ControlsHint",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 18),
		Size = UDim2.fromOffset(900, 26),
		Text = "WASD mover   ·   Clic atacar   ·   Shift dash   ·   Q / E / R habilidades   ·   TAB inventario / razas / habilidades",
		TextSize = 15,
		Font = Enum.Font.GothamMedium,
		TextColor3 = Color3.fromRGB(235, 238, 250),
		TextStrokeTransparency = 0.4,
		Parent = screenGui,
	})

	-- -----------------------------------------------------------------------
	-- Ranuras de habilidad (marco del kit) y boton de Dash separado a la izquierda.
	-- -----------------------------------------------------------------------
	local slotBar = Instance.new("Frame")
	slotBar.Name = "SlotBar"
	slotBar.AnchorPoint = Vector2.new(0.5, 1)
	slotBar.Position = UDim2.new(0.5, 0, 1, -10)
	slotBar.Size = UDim2.fromOffset(560, SLOT_H)
	slotBar.BackgroundTransparency = 1
	slotBar.Parent = screenGui

	local slotLayout = Instance.new("UIListLayout")
	slotLayout.FillDirection = Enum.FillDirection.Horizontal
	slotLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	slotLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	slotLayout.Padding = UDim.new(0, 12)
	slotLayout.SortOrder = Enum.SortOrder.LayoutOrder
	slotLayout.Parent = slotBar

	local function createSlot(key: string, order: number, keyText: string, nameText: string, accent: Color3, parent: Instance)
		local slot = Instance.new("Frame")
		slot.Name = key .. "Slot"
		slot.LayoutOrder = order
		slot.Size = UDim2.fromOffset(SLOT_W, SLOT_H)
		slot.BackgroundTransparency = 1
		slot.ZIndex = 1
		slot.Parent = parent

		-- Fondo oscuro dentro del hueco del marco.
		local inner = Instance.new("Frame")
		inner.Name = "Inner"
		inner.Position = UDim2.fromOffset(HOLE_X, HOLE_Y)
		inner.Size = UDim2.fromOffset(HOLE_W, HOLE_H)
		inner.BackgroundColor3 = Color3.fromRGB(22, 20, 30)
		inner.BackgroundTransparency = 0.08
		inner.BorderSizePixel = 0
		inner.ZIndex = 1
		inner.Parent = slot
		addCorner(inner, 6)

		-- Icono de la habilidad (dentro del hueco; se muestra solo si corresponde).
		local iconLabel = Instance.new("ImageLabel")
		iconLabel.Name = "Icon"
		iconLabel.Position = UDim2.fromOffset(HOLE_X, HOLE_Y)
		iconLabel.Size = UDim2.fromOffset(HOLE_W, HOLE_H)
		iconLabel.BackgroundTransparency = 1
		iconLabel.BorderSizePixel = 0
		iconLabel.ResampleMode = Enum.ResamplerMode.Default
		iconLabel.Visible = false
		iconLabel.ZIndex = 2
		iconLabel.Parent = slot
		addCorner(iconLabel, 6)

		-- Capa de enfriamiento (encima del futuro icono).
		local overlay = Instance.new("Frame")
		overlay.Name = "CooldownOverlay"
		overlay.Position = UDim2.fromOffset(HOLE_X, HOLE_Y)
		overlay.Size = UDim2.fromOffset(HOLE_W, HOLE_H)
		overlay.BackgroundColor3 = Color3.fromRGB(6, 8, 14)
		overlay.BackgroundTransparency = 0.35
		overlay.BorderSizePixel = 0
		overlay.Visible = false
		overlay.ZIndex = 3
		overlay.Parent = slot
		addCorner(overlay, 6)

		local overlayText = newText({
			Name = "Remaining",
			Size = UDim2.fromScale(1, 1),
			Text = "",
			TextSize = 22,
			Font = Enum.Font.GothamBlack,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Center,
			ZIndex = 4,
			Parent = overlay,
		})

		-- Capa de habilidad bloqueada.
		local lock = Instance.new("Frame")
		lock.Name = "LockOverlay"
		lock.Position = UDim2.fromOffset(HOLE_X, HOLE_Y)
		lock.Size = UDim2.fromOffset(HOLE_W, HOLE_H)
		lock.BackgroundColor3 = Color3.fromRGB(6, 8, 14)
		lock.BackgroundTransparency = 0.4
		lock.BorderSizePixel = 0
		lock.Visible = key == "ability"
		lock.ZIndex = 3
		lock.Parent = slot
		addCorner(lock, 6)
		local lockTextLabel = newText({
			Name = "LockText",
			Size = UDim2.fromScale(1, 1),
			Text = "BLOQUEADA\nNIVEL 5",
			TextSize = 10,
			TextWrapped = true,
			Font = Enum.Font.GothamBold,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Center,
			TextColor3 = Color3.fromRGB(220, 224, 238),
			ZIndex = 4,
			Parent = lock,
		})

		-- Marco del kit por encima del fondo y los overlays.
		if slotEditable then
			local frame = newArtLabel(slot, slotEditable, "Frame", UDim2.fromOffset(SLOT_FRAME_W, SLOT_FRAME_H))
			frame.Position = UDim2.fromOffset(SLOT_FRAME_X, 0)
			frame.ZIndex = 4
		end

		-- Letra de la tecla asignada, dentro de la ranura.
		local badgeW = if keyText == "Shift" then 40 elseif keyText == "R" then 26 else 26
		local badge = Instance.new("Frame")
		badge.Name = "KeyBadge"
		badge.Position = UDim2.fromOffset(HOLE_X + 3, HOLE_Y + 3)
		badge.Size = UDim2.fromOffset(badgeW, 20)
		badge.BackgroundColor3 = Color3.fromRGB(14, 14, 22)
		badge.BackgroundTransparency = 0.12
		badge.BorderSizePixel = 0
		badge.ZIndex = 5
		badge.Parent = slot
		addCorner(badge, 4)
		local badgeStroke = Instance.new("UIStroke")
		badgeStroke.Color = accent
		badgeStroke.Thickness = 1.4
		badgeStroke.Transparency = 0.15
		badgeStroke.Parent = badge

		local keyLabel = newText({
			Name = "Key",
			Size = UDim2.fromScale(1, 1),
			Text = keyText,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Center,
			TextSize = if keyText == "Shift" then 11 else 14,
			Font = Enum.Font.GothamBlack,
			TextColor3 = Color3.fromRGB(255, 238, 190),
			TextStrokeColor3 = Color3.fromRGB(10, 8, 8),
			TextStrokeTransparency = 0.2,
			ZIndex = 6,
			Parent = badge,
		})

		local nameLabel = newText({
			Name = "Name",
			Position = UDim2.fromOffset(2, SLOT_FRAME_H - 4),
			Size = UDim2.fromOffset(SLOT_W - 4, 22),
			Text = nameText,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Center,
			TextColor3 = COLORS.SoftText,
			Font = Enum.Font.GothamBold,
			TextScaled = true,
			TextStrokeColor3 = Color3.fromRGB(10, 10, 14),
			TextStrokeTransparency = 0.3,
			ZIndex = 4,
			Parent = slot,
		})

		slots[key] = {
			frame = slot,
			overlay = overlay,
			overlayText = overlayText,
			lockOverlay = lock,
			lockText = lockTextLabel,
			iconLabel = iconLabel,
			keyLabel = keyLabel,
			nameLabel = nameLabel,
			lastShown = nil,
		}
		return slot
	end

	createSlot("ability", 1, "Q", "Habilidad", Color3.fromRGB(255, 190, 80), slotBar)
	createSlot("e", 2, "E", "—", Color3.fromRGB(255, 130, 70), slotBar)
	createSlot("r", 3, "R", "—", Color3.fromRGB(255, 220, 100), slotBar)
	local dashSlotFrame = createSlot("dash", 4, "Shift", "Dash", Color3.fromRGB(120, 225, 255), screenGui)
	dashSlotFrame.AnchorPoint = Vector2.new(0, 1)
	dashSlotFrame.Position = UDim2.new(0, 22, 1, -20)
	dashSlotFrame.ZIndex = 2

	-- E y R quedan ocultas hasta que la clase/elemento las tenga disponibles.
	slots.e.frame.Visible = false
	slots.e.frame.Size = UDim2.fromOffset(0, 0)
	slots.r.frame.Visible = false
	slots.r.frame.Size = UDim2.fromOffset(0, 0)

	-- Actualiza la barra de vida desde el personaje local (el valor real lo manda el servidor).
	RunService.RenderStepped:Connect(function()
		local clip = healthClip
		local text = healthText
		if not clip or not text then
			return
		end
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not humanoid then
			clip.Size = UDim2.fromOffset(0, clip.Size.Y.Offset)
			text.Text = "—"
			return
		end
		local ratio = 0
		if humanoid.MaxHealth > 0 then
			ratio = math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1)
		end
		clip.Size = UDim2.fromOffset(math.floor(healthTrackW * ratio + 0.5), clip.Size.Y.Offset)
		if currentShield > 0 then
			text.Text = string.format("%d / %d  (+%d ESC)", math.ceil(humanoid.Health), math.floor(humanoid.MaxHealth), currentShield)
		else
			text.Text = string.format("%d / %d", math.ceil(humanoid.Health), math.floor(humanoid.MaxHealth))
		end
	end)

	-- Oro (EconomyState)
	Remotes.get("EconomyState").OnClientEvent:Connect(function(payload: any)
		if type(payload) == "table" and type(payload.gold) == "number" and goldLabel then
			goldLabel.Text = "ORO: " .. Progression.formatNumber(payload.gold)
		end
	end)

	-- Estadísticas dinámicas (Escudo + Furia)
	Remotes.get("StatsState").OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		currentShield = tonumber(payload.shield) or 0
		currentFury = payload.furyActive == true
		if shieldLabel then
			local parts = {}
			if currentShield > 0 then
				table.insert(parts, string.format("🛡 ESCUDO: %d", currentShield))
			end
			if currentFury then
				table.insert(parts, "🔥 FURIA ACTIVA")
			end
			if #parts > 0 then
				shieldLabel.Text = table.concat(parts, "   ·   ")
				shieldLabel.Visible = true
			else
				shieldLabel.Visible = false
			end
		end
	end)

	-- Estado de la Torre (Lobby seguro / Piso actual, temática y enemigos restantes)
	Remotes.get("TowerState").OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		local isSafe = payload.isSafeZone == true or payload.zone == "Lobby"
		if returnLobbyBtn then
			returnLobbyBtn.Visible = not isSafe
		end
		if runBadgeLabel then
			if isSafe then
				local cleared = tonumber(payload.highestFloorCleared) or 0
				local total = tonumber(payload.totalFloors) or 3
				runBadgeLabel.Text = string.format("CIUDADELA · PISOS %d/%d", cleared, total)
				runBadgeLabel.TextColor3 = Color3.fromRGB(150, 225, 255)
			else
				local floorName = string.upper(tostring(payload.floorName or payload.zone or "PISO"))
				local theme = tostring(payload.floorTheme or "")
				local alive = tonumber(payload.aliveInZone) or 0
				if alive > 0 then
					runBadgeLabel.Text = string.format("%s · %s · %d ENEM.", floorName, theme, alive)
					runBadgeLabel.TextColor3 = COLORS.SoftText
				else
					runBadgeLabel.Text = string.format("%s · ¡DESPEJADO!", floorName)
					runBadgeLabel.TextColor3 = Color3.fromRGB(130, 235, 160)
				end
			end
		end
	end)

	-- Barra de Jefe (BossState)
	Remotes.get("BossState").OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" or not bossBarFrame then
			return
		end
		local active = payload.active == true and (tonumber(payload.health) or 0) > 0
		bossBarFrame.Visible = active
		if active then
			local hp = math.max(0, tonumber(payload.health) or 0)
			local maxHp = math.max(1, tonumber(payload.maxHealth) or 1)
			local ratio = math.clamp(hp / maxHp, 0, 1)
			if bossNameLabel then
				bossNameLabel.Text = tostring(payload.name or "JEFE") .. (if payload.enraged then "  [ENFURECIDO]" else "")
			end
			if bossFill then
				bossFill.Size = UDim2.new(ratio, 0, 1, 0)
				bossFill.BackgroundColor3 = if payload.enraged then Color3.fromRGB(255, 110, 45) else Color3.fromRGB(225, 62, 62)
			end
			if bossHpLabel then
				bossHpLabel.Text = string.format("%d / %d", hp, maxHp)
			end
		end
	end)

	-- Estado de experiencia: barra, nivel y puntos de habilidad.
	Remotes.get("ProgressState").OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		local level = tonumber(payload.level) or 1
		local maxLevel = tonumber(payload.maxLevel) or 100
		local needed = tonumber(payload.xpToNext) or 0
		local xp = tonumber(payload.xp) or 0
		local points = tonumber(payload.skillPoints) or 0

		if levelLabel then
			levelLabel.Text = if level >= maxLevel then "MAX" else tostring(level)
		end
		if pointsLabel then
			pointsLabel.Text = string.format("PUNTOS: %d", points)
			pointsLabel.TextColor3 = if points > 0 then COLORS.SkillPoint else COLORS.SoftText
		end
		if xpClip and xpText then
			if level >= maxLevel or needed <= 0 then
				xpClip.Size = UDim2.fromOffset(math.floor(xpTrackW + 0.5), xpClip.Size.Y.Offset)
				xpText.Text = "NIVEL MAXIMO"
			else
				local ratio = math.clamp(xp / needed, 0, 1)
				xpClip.Size = UDim2.fromOffset(math.floor(xpTrackW * ratio + 0.5), xpClip.Size.Y.Offset)
				xpText.Text = string.format("%s / %s XP", Progression.formatNumber(xp), Progression.formatNumber(needed))
			end
		end

		if payload.event == "level_up" and levelUpBanner then
			local gainedPoints = tonumber(payload.pointsGained) or 0
			local suffix
			if gainedPoints > 0 then
				if gainedPoints == 1 then
					suffix = "+1 punto de habilidad"
				else
					suffix = string.format("+%d puntos de habilidad", gainedPoints)
				end
			else
				local interval = tonumber(payload.skillPointInterval) or 5
				local nextPoint = math.ceil((level + 1) / interval) * interval
				if nextPoint <= maxLevel then
					suffix = string.format("Próximo punto: nivel %d", nextPoint)
				else
					suffix = "Sin más puntos de habilidad"
				end
			end
			bannerToken += 1
			local token = bannerToken
			levelUpBanner.Text = string.format("¡SUBISTE AL NIVEL %d!   ·   %s", level, suffix)
			levelUpBanner.TextTransparency = 0
			levelUpBanner.TextStrokeTransparency = 0.2
			levelUpBanner.Visible = true
			task.delay(2.2, function()
				if token ~= bannerToken or not levelUpBanner then
					return
				end
				local tween = TweenService:Create(
					levelUpBanner,
					TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ TextTransparency = 1, TextStrokeTransparency = 1 }
				)
				tween:Play()
				tween.Completed:Connect(function()
					if token == bannerToken and levelUpBanner then
						levelUpBanner.Visible = false
					end
				end)
			end)
		end
	end)
end

-- Actualiza una ranura de habilidad: nombre, visibilidad y estado bloqueado.
-- key = "ability" (Q), "e", "r" o "dash".
function Hud.setSlot(key: string, name: string?, visible: boolean, locked: boolean, lockText: string?)
	local slot = slots[key]
	if not slot then
		return
	end
	slot.frame.Visible = visible
	slot.frame.Size = if visible then UDim2.fromOffset(SLOT_W, SLOT_H) else UDim2.fromOffset(0, 0)
	if type(name) == "string" then
		slot.nameLabel.Text = name
	end
	if slot.lockOverlay then
		slot.lockOverlay.Visible = visible and locked
	end
	if type(lockText) == "string" and slot.lockText then
		slot.lockText.Text = lockText
	end
end

-- Devuelve la imagen editable de un icono de habilidad (compartida con el HUD).
function Hud.getAbilityIcon(iconName: string): any
	return iconEditables[iconName]
end

-- Muestra los iconos de habilidad solo para el set indicado ("Fuego", "Hielo",
-- "Tanque", "Paladin" o "Espadachin"). setName nil (o cualquier otro) oculta
-- todos los iconos. El Dash nunca tiene icono.
local ABILITY_ICON_SETS = {
	Tanque = {
		ability = "TanqueQ",
		e = "TanqueE",
		r = "TanqueR",
	},
	Fuego = {
		ability = "FuegoQ",
		e = "FuegoE",
		r = "FuegoR",
	},
	Hielo = {
		ability = "HieloQ",
		e = "HieloE",
		r = "HieloR",
	},
	Paladin = {
		ability = "PaladinQ",
		e = "PaladinE",
		r = "PaladinR",
	},
	Espadachin = {
		ability = "EspadachinQ",
		e = "EspadachinE",
		r = "EspadachinR",
	},
}

function Hud.setAbilityIcons(setName: string?)
	local iconMap = if setName then ABILITY_ICON_SETS[setName] else nil
	for key, slot in slots do
		local iconLabel = slot.iconLabel
		if iconLabel then
			local iconName = if iconMap then iconMap[key] else nil
			local editable = if iconName then iconEditables[iconName] else nil
			if editable then
				iconLabel.ImageContent = Content.fromObject(editable)
				iconLabel.Visible = true
			else
				iconLabel.Visible = false
			end
		end
	end
end

-- Actualiza el nombre de la habilidad según la clase elegida.
function Hud.setClass(classData: any)
	local abilitySlot = slots.ability
	if abilitySlot and classData and classData.Ability then
		abilitySlot.nameLabel.Text = classData.Ability.Name
	end
end

-- Muestra u oculta el cartel de habilidad bloqueada en la ranura Q.
function Hud.setAbilityLocked(locked: boolean)
	local abilitySlot = slots.ability
	if abilitySlot and abilitySlot.lockOverlay then
		abilitySlot.lockOverlay.Visible = locked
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
