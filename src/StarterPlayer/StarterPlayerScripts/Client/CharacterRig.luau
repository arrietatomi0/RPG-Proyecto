-- Capa visual del arma del personaje jugable: dibuja el fotograma original de
-- la raza (sin agregar ni modificar partes del cuerpo) y encima el arma en la
-- mano que el sprite ya tiene.
--
-- El arma es un sprite compacto (espada 5x11, baston 5x12) con la paleta del
-- icono original. Se rasteriza con muestreo inverso (nearest neighbor) para que
-- nunca queden huecos al rotarla. Al atacar, el personaje entero (cuerpo +
-- brazo + arma) se inclina/avanza junto con el golpe: la espada hace un tajo y
-- el baston apunta hacia adelante y hace su animacion desde ahi.
local AssetService = game:GetService("AssetService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Weapons = require(ReplicatedStorage.Shared.Weapons)

local CharacterRig = {}

-- Lienzo en pixeles logicos. El sprite del personaje ocupa 16x24 en (CHAR_OX, CHAR_OY).
local CANVAS_W = 64
local CANVAS_H = 48
local CHAR_OX = 24
local CHAR_OY = 22
-- Pivote del cuerpo para inclinarse al atacar (centro de los pies).
local CHAR_PIVOT_X = 8.0
local CHAR_PIVOT_Y = 22.0

-- Duracion de la animacion de ataque basico por tipo de arma.
CharacterRig.AttackDuration = {
	Sword = 0.34,
	Staff = 0.36,
}

function CharacterRig.attackDuration(weaponId: string?): number
	return CharacterRig.AttackDuration[weaponId or ""] or CharacterRig.AttackDuration.Sword
end

-- Punto de agarre en coordenadas continuas del sprite (0..16, 0..24), ubicado
-- sobre la mano que ya dibuja cada sprite de raza en cada direccion.
local HAND_ANCHORS = {
	Humano = {
		Down = { 2.0, 15.5 },
		Left = { 6.4, 15.4 },
		Right = { 9.6, 15.4 },
		Up = { 14.0, 15.5 },
	},
	Orco = {
		Down = { 1.8, 15.3 },
		Left = { 6.4, 15.2 },
		Right = { 9.6, 15.2 },
		Up = { 14.0, 15.3 },
	},
	Tiefling = {
		Down = { 1.8, 15.2 },
		Left = { 6.4, 15.2 },
		Right = { 9.6, 15.2 },
		Up = { 14.0, 15.2 },
	},
	Draconido = {
		Down = { 1.9, 15.0 },
		Left = { 6.4, 15.0 },
		Right = { 9.6, 15.0 },
		Up = { 13.9, 15.0 },
	},
	Deidad = {
		Down = { 1.8, 15.6 },
		Left = { 6.4, 15.5 },
		Right = { 9.6, 15.5 },
		Up = { 14.0, 15.6 },
	},
}

-- Angulos del arma en grados (0 = apuntando hacia arriba, horario positivo).
local IDLE_ANGLES = {
	Sword = { Down = -15, Up = 15, Left = -50, Right = 50 },
	-- El baston apunta hacia adelante: horizontal en las vistas laterales y en
	-- diagonal hacia afuera en frente/espalda para no cruzar el cuerpo.
	Staff = { Down = -35, Up = 35, Left = -90, Right = 90 },
}
local WINDUP_ANGLES = {
	Sword = { Down = -55, Up = 55, Left = 30, Right = -30 },
	Staff = { Down = -10, Up = 10, Left = -65, Right = 65 },
}
local STRIKE_ANGLES = {
	Sword = { Down = 85, Up = -85, Left = -105, Right = 105 },
	Staff = { Down = -60, Up = 60, Left = -105, Right = 105 },
}

-- Movimiento del cuerpo al atacar: { dx, dy, anguloGrados } alrededor de los pies.
local BODY_WINDUP = {
	Sword = {
		Down = { 0.0, -0.3, -3 },
		Up = { 0.0, 0.3, 3 },
		Left = { 0.5, 0.0, 4 },
		Right = { -0.5, 0.0, -4 },
	},
	Staff = {
		Down = { 0.0, -0.2, -2 },
		Up = { 0.0, 0.2, 2 },
		Left = { 0.4, 0.0, 3 },
		Right = { -0.4, 0.0, -3 },
	},
}
local BODY_STRIKE = {
	Sword = {
		Down = { 0.4, 1.2, 5 },
		Up = { -0.4, -1.0, -5 },
		Left = { -1.2, 0.0, -8 },
		Right = { 1.2, 0.0, 8 },
	},
	Staff = {
		Down = { 0.3, 0.9, 4 },
		Up = { -0.3, -0.8, -4 },
		Left = { -1.0, 0.0, -6 },
		Right = { 1.0, 0.0, 6 },
	},
}

local function easeOut(x: number): number
	return 1 - (1 - x) * (1 - x)
end

local function easeInOut(x: number): number
	return x * x * (3 - 2 * x)
end

local function blendPose(a: any, b: any, t: number): any
	return {
		weaponAngle = a.weaponAngle + (b.weaponAngle - a.weaponAngle) * t,
		dx = a.dx + (b.dx - a.dx) * t,
		dy = a.dy + (b.dy - a.dy) * t,
		bodyAngle = a.bodyAngle + (b.bodyAngle - a.bodyAngle) * t,
	}
end

-- Estado de pose (angulo del arma + movimiento del cuerpo) para un progreso 0..1.
local function attackState(kind: string, direction: string, progress: number?): any
	local idle = {
		weaponAngle = IDLE_ANGLES[kind][direction],
		dx = 0,
		dy = 0,
		bodyAngle = 0,
	}
	if progress == nil or progress <= 0 or progress >= 1 then
		return idle
	end
	local windMove = BODY_WINDUP[kind][direction]
	local strikeMove = BODY_STRIKE[kind][direction]
	local windup = {
		weaponAngle = WINDUP_ANGLES[kind][direction],
		dx = windMove[1],
		dy = windMove[2],
		bodyAngle = windMove[3],
	}
	local strike = {
		weaponAngle = STRIKE_ANGLES[kind][direction],
		dx = strikeMove[1],
		dy = strikeMove[2],
		bodyAngle = strikeMove[3],
	}
	if progress < 0.22 then
		return blendPose(idle, windup, easeOut(progress / 0.22))
	elseif progress < 0.50 then
		return blendPose(windup, strike, easeOut((progress - 0.22) / 0.28))
	else
		return blendPose(strike, idle, easeInOut(math.min(1, (progress - 0.50) / 0.50)))
	end
end

local function colorToU32(color: Color3): number
	local r = math.floor(color.R * 255 + 0.5)
	local g = math.floor(color.G * 255 + 0.5)
	local b = math.floor(color.B * 255 + 0.5)
	return 0xFF000000 + b * 65536 + g * 256 + r
end

-- ---------------------------------------------------------------------------
-- Cache de pixeles de armas (grilla compacta con colores u32, 0 = transparente).
-- ---------------------------------------------------------------------------
local weaponGridCache: { [string]: any } = {}
local function getWeaponGrid(weapon: any): any
	local cached = weaponGridCache[weapon.Id]
	if cached then
		return cached
	end
	local rows = weapon.Rows
	local height = #rows
	local width = #rows[1]
	local colors = table.create(width * height, 0)
	for y = 0, height - 1 do
		local row = rows[y + 1]
		for x = 0, width - 1 do
			local ch = string.sub(row, x + 1, x + 1)
			local color = weapon.Palette[ch]
			if color then
				colors[y * width + x + 1] = colorToU32(color)
			end
		end
	end
	cached = { width = width, height = height, colors = colors }
	weaponGridCache[weapon.Id] = cached
	return cached
end

-- ---------------------------------------------------------------------------
-- Cache de fotogramas del cuerpo en grilla logica 16x24 (color u32 por pixel).
-- Acepta tanto PlayerSprite (grilla 32x48, 2 px logicos por pixel) como los
-- sprites de raza (grilla 16x24 directa).
-- ---------------------------------------------------------------------------
local bodyCache: { [any]: any } = {}
local function getFrameColors(sprite: any, direction: string, frameIndex: number): { number }
	local byDir = bodyCache[sprite]
	if not byDir then
		byDir = {}
		byDir[direction] = {}
		bodyCache[sprite] = byDir
	end
	local byFrame = byDir[direction]
	if not byFrame then
		byFrame = {}
		byDir[direction] = byFrame
	end
	local colors = byFrame[frameIndex]
	if colors then
		return colors
	end

	colors = table.create(16 * 24, 0)
	local frames = sprite.Frames[direction]
	local rects = frames and frames[frameIndex + 1]
	if rects then
		local scaleX = sprite.GridWidth / 16
		local scaleY = sprite.GridHeight / 24
		local palette = sprite.Palette
		for _, rect in rects do
			local x = math.floor(rect[1] / scaleX + 0.5)
			local y = math.floor(rect[2] / scaleY + 0.5)
			local x2 = math.floor((rect[1] + rect[3]) / scaleX + 0.5)
			local y2 = math.floor((rect[2] + rect[4]) / scaleY + 0.5)
			local color3 = palette[rect[5]]
			if color3 then
				local u32 = colorToU32(color3)
				for yy = math.max(0, y), math.min(23, y2 - 1) do
					local rowBase = yy * 16
					for xx = math.max(0, x), math.min(15, x2 - 1) do
						colors[rowBase + xx + 1] = u32
					end
				end
			end
		end
	end
	byFrame[frameIndex] = colors
	return colors
end

-- ---------------------------------------------------------------------------
-- Capas de armadura (grilla 16x24 por direccion): se superponen al cuerpo antes
-- de aplicar la pose de ataque, asi la armadura se mueve junto con el sprite.
-- armor = { Palette = { Color3... }, Layers = { Down = { filas "..." }, ... } }
-- Si armor.Paint existe (botas), en vez de superponer una imagen fija se pinta
-- la textura sobre los pixeles reales de los pies del cuadro actual del cuerpo:
-- asi sigue la zancada en ambos lados y en todas las razas.
-- ---------------------------------------------------------------------------
local armorLayerCache: { [any]: any } = {}
local function buildRowsColors(rows: { string }, palette: { Color3 }): { number }
	local colors = table.create(16 * 24, 0)
	if not rows or not palette then
		return colors
	end
	local firstByte = string.byte("a")
	for y = 0, 23 do
		local row = rows[y + 1]
		if row then
			for x = 0, 15 do
				local ch = string.sub(row, x + 1, x + 1)
				if ch ~= "." and ch ~= "" then
					local color3 = palette[string.byte(ch) - firstByte + 1]
					if color3 then
						colors[y * 16 + x + 1] = colorToU32(color3)
					end
				end
			end
		end
	end
	return colors
end

local function getArmorLayer(armor: any, direction: string): { number }
	local byDir = armorLayerCache[armor]
	if not byDir then
		byDir = {}
		armorLayerCache[armor] = byDir
	end
	local colors = byDir[direction]
	if colors then
		return colors
	end
	colors = buildRowsColors(armor.Layers and armor.Layers[direction], armor.Palette)
	byDir[direction] = colors
	return colors
end

local paintTextureCache: { [any]: any } = {}
local function getPaintTexture(armor: any, direction: string): any
	local byDir = paintTextureCache[armor]
	if not byDir then
		byDir = {}
		paintTextureCache[armor] = byDir
	end
	local cached = byDir[direction]
	if cached ~= nil then
		return cached or nil
	end
	local rows = armor.Paint and armor.Paint.Textures and armor.Paint.Textures[direction]
	local palette = armor.Palette
	if not rows or not palette or not rows[1] then
		byDir[direction] = false
		return nil
	end
	local width = #rows[1]
	local height = #rows
	local colors = table.create(width * height, 0)
	local firstByte = string.byte("a")
	for y = 0, height - 1 do
		local row = rows[y + 1] or ""
		for x = 0, width - 1 do
			local ch = string.sub(row, x + 1, x + 1)
			if ch ~= "." and ch ~= "" then
				local color3 = palette[string.byte(ch) - firstByte + 1]
				if color3 then
					colors[y * width + x + 1] = colorToU32(color3)
				end
			end
		end
	end
	local tex = { width = width, height = height, colors = colors }
	byDir[direction] = tex
	return tex
end

-- Pinta la textura de las botas sobre los pixeles de los pies del cuerpo actual.
local function applyArmorPaint(colors: { number }, armor: any, direction: string)
	local paint = armor.Paint
	local tex = getPaintTexture(armor, direction)
	if not paint or not tex then
		return
	end
	local y0 = paint.Y0 or 19
	local y1 = paint.Y1 or 22
	local minX, maxX = 99, -1
	for y = y0, y1 do
		for x = 0, 15 do
			if colors[y * 16 + x + 1] ~= 0 then
				if x < minX then
					minX = x
				end
				if x > maxX then
					maxX = x
				end
			end
		end
	end
	if maxX < minX then
		return
	end
	local boxWidth = maxX - minX + 1
	local boxHeight = y1 - y0 + 1
	for y = y0, y1 do
		for x = minX, maxX do
			local idx = y * 16 + x + 1
			if colors[idx] ~= 0 then
				local tx = math.clamp(math.floor((x - minX) * tex.width / boxWidth), 0, tex.width - 1)
				local ty = math.clamp(math.floor((y - y0) * tex.height / boxHeight), 0, tex.height - 1)
				local bootColor = tex.colors[ty * tex.width + tx + 1]
				if bootColor ~= 0 then
					colors[idx] = bootColor
				end
			end
		end
	end
end

local outfitCache: { [any]: any } = {}
-- armorList: lista de sprites de armadura equipados (se superponen en orden).
local function getOutfitColors(sprite: any, armorList: { any }?, direction: string, frameIndex: number): { number }
	local base = getFrameColors(sprite, direction, frameIndex)
	if not armorList or #armorList == 0 then
		return base
	end
	local bySprite = outfitCache[armorList]
	if not bySprite then
		bySprite = {}
		outfitCache[armorList] = bySprite
	end
	local byDir = bySprite[sprite]
	if not byDir then
		byDir = {}
		bySprite[sprite] = byDir
	end
	local byFrame = byDir[direction]
	if not byFrame then
		byFrame = {}
		byDir[direction] = byFrame
	end
	local colors = byFrame[frameIndex]
	if colors then
		return colors
	end
	colors = table.clone(base)
	for _, armor in ipairs(armorList) do
		if armor.Paint then
			applyArmorPaint(colors, armor, direction)
		else
			local armorColors = getArmorLayer(armor, direction)
			for i = 1, 16 * 24 do
				local armorColor = armorColors[i]
				if armorColor ~= 0 then
					colors[i] = armorColor
				end
			end
		end
	end
	byFrame[frameIndex] = colors
	return colors
end

-- ---------------------------------------------------------------------------
-- Rasterizado con muestreo inverso (nearest neighbor): cada pixel destino
-- consulta su pixel origen, asi el sprite girado queda solido y sin huecos.
-- ---------------------------------------------------------------------------
local CHAR_CORNERS = { { 0, 0 }, { 16, 0 }, { 0, 24 }, { 16, 24 } }

local function drawBody(
	buf: buffer,
	colors: { number },
	dx: number,
	dy: number,
	bodyAngleDeg: number
)
	if dx == 0 and dy == 0 and bodyAngleDeg == 0 then
		for y = 0, 23 do
			local srcRow = y * 16
			local dstRow = (CHAR_OY + y) * CANVAS_W + CHAR_OX
			for x = 0, 15 do
				local color = colors[srcRow + x + 1]
				if color ~= 0 then
					buffer.writeu32(buf, (dstRow + x) * 4, color)
				end
			end
		end
		return
	end

	local ang = math.rad(bodyAngleDeg)
	local ca, sa = math.cos(ang), math.sin(ang)
	local originX = CHAR_OX + CHAR_PIVOT_X + dx
	local originY = CHAR_OY + CHAR_PIVOT_Y + dy

	local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge
	for _, corner in CHAR_CORNERS do
		local vx = corner[1] - CHAR_PIVOT_X
		local vy = corner[2] - CHAR_PIVOT_Y
		local cx = originX + vx * ca - vy * sa
		local cy = originY + vx * sa + vy * ca
		if cx < minX then minX = cx end
		if cx > maxX then maxX = cx end
		if cy < minY then minY = cy end
		if cy > maxY then maxY = cy end
	end

	local x0 = math.max(0, math.floor(minX) - 1)
	local x1 = math.min(CANVAS_W - 1, math.ceil(maxX) + 1)
	local y0 = math.max(0, math.floor(minY) - 1)
	local y1 = math.min(CANVAS_H - 1, math.ceil(maxY) + 1)

	for py = y0, y1 do
		for px = x0, x1 do
			local dcx = px + 0.5 - originX
			local dcy = py + 0.5 - originY
			local lx = dcx * ca + dcy * sa + CHAR_PIVOT_X
			local ly = -dcx * sa + dcy * ca + CHAR_PIVOT_Y
			local sx = math.floor(lx)
			local sy = math.floor(ly)
			if sx >= 0 and sx < 16 and sy >= 0 and sy < 24 then
				local color = colors[sy * 16 + sx + 1]
				if color ~= 0 then
					buffer.writeu32(buf, (py * CANVAS_W + px) * 4, color)
				end
			end
		end
	end
end

local function drawWeapon(
	buf: buffer,
	weapon: any,
	grid: any,
	destX: number,
	destY: number,
	angleRad: number
)
	local ca, sa = math.cos(angleRad), math.sin(angleRad)
	local w, h = grid.width, grid.height
	local pivotX, pivotY = weapon.PivotX, weapon.PivotY

	local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge
	for _, corner in { { 0, 0 }, { w, 0 }, { 0, h }, { w, h } } do
		local vx = corner[1] - pivotX
		local vy = corner[2] - pivotY
		local cx = destX + vx * ca - vy * sa
		local cy = destY + vx * sa + vy * ca
		if cx < minX then minX = cx end
		if cx > maxX then maxX = cx end
		if cy < minY then minY = cy end
		if cy > maxY then maxY = cy end
	end

	local x0 = math.max(0, math.floor(minX) - 1)
	local x1 = math.min(CANVAS_W - 1, math.ceil(maxX) + 1)
	local y0 = math.max(0, math.floor(minY) - 1)
	local y1 = math.min(CANVAS_H - 1, math.ceil(maxY) + 1)
	local colors = grid.colors

	for py = y0, y1 do
		for px = x0, x1 do
			local dcx = px + 0.5 - destX
			local dcy = py + 0.5 - destY
			local lx = dcx * ca + dcy * sa + pivotX
			local ly = -dcx * sa + dcy * ca + pivotY
			local sx = math.floor(lx)
			local sy = math.floor(ly)
			if sx >= 0 and sx < w and sy >= 0 and sy < h then
				local color = colors[sy * w + sx + 1]
				if color ~= 0 then
					buffer.writeu32(buf, (py * CANVAS_W + px) * 4, color)
				end
			end
		end
	end
end

-- Capa de personaje por encima de los efectos (PixelFx esta en DisplayOrder -10,
-- esta en -5 y el HUD queda por encima). Se usa solo cuando el ataque va hacia
-- arriba en pantalla (el personaje tapa el tajo porque esta mas cerca de la camara).
local function getOverlayGui(): ScreenGui?
	local playerGui = Players.LocalPlayer and Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return nil
	end
	local gui = playerGui:FindFirstChild("CharacterOverlayGui")
	if not gui then
		local newGui = Instance.new("ScreenGui")
		newGui.Name = "CharacterOverlayGui"
		newGui.ResetOnSpawn = false
		newGui.IgnoreGuiInset = true
		newGui.DisplayOrder = -5
		newGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		newGui.Parent = playerGui
		gui = newGui
	end
	return gui :: ScreenGui
end

-- ---------------------------------------------------------------------------
-- API publica
-- ---------------------------------------------------------------------------

-- Crea el lienzo (ImageLabel + EditableImage) dentro del BillboardGui del
-- personaje y lo alinea donde estaba el sprite anterior.
function CharacterRig.create(billboard: BillboardGui): any
	local pixelStuds = Config.Sprite.Width / 16
	billboard.Size = UDim2.fromScale(CANVAS_W * pixelStuds, CANVAS_H * pixelStuds)
	local charCenterY = CHAR_OY + 12
	local shiftStuds = (charCenterY - CANVAS_H * 0.5) * pixelStuds
	billboard.StudsOffset = Vector3.new(0, 0.2 + shiftStuds, 0)

	local state = {
		billboard = billboard,
		buffer = buffer.create(CANVAS_W * CANVAS_H * 4),
		bufferSize = CANVAS_W * CANVAS_H * 4,
		canvasWorldWidth = CANVAS_W * pixelStuds,
		canvasWorldHeight = CANVAS_H * pixelStuds,
		editable = nil,
		label = nil,
		overlay = nil,
	}

	local ok, editable = pcall(function()
		return AssetService:CreateEditableImage({ Size = Vector2.new(CANVAS_W, CANVAS_H) })
	end)
	if not ok or not editable then
		warn("[CharacterRig] No se pudo crear la imagen editable del personaje")
		return state
	end

	local label = Instance.new("ImageLabel")
	label.Name = "RigCanvas"
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.ImageContent = Content.fromObject(editable)
	label.ResampleMode = Enum.ResamplerMode.Pixelated
	label.Parent = billboard

	state.editable = editable
	state.label = label

	-- Copia del mismo EditableImage en la capa de pantalla por encima de PixelFx.
	-- Se activa solo en ataques hacia arriba para que el personaje ocluya el tajo.
	local overlayGui = getOverlayGui()
	if overlayGui then
		local overlay = Instance.new("ImageLabel")
		overlay.Name = "CharacterOverlay"
		overlay.AnchorPoint = Vector2.new(0.5, 0.5)
		overlay.Position = UDim2.fromOffset(0, 0)
		overlay.Size = UDim2.fromOffset(1, 1)
		overlay.BackgroundTransparency = 1
		overlay.BorderSizePixel = 0
		overlay.ImageContent = Content.fromObject(editable)
		overlay.ResampleMode = Enum.ResamplerMode.Pixelated
		overlay.Visible = false
		overlay.Parent = overlayGui
		state.overlay = overlay
	end

	billboard.Destroying:Connect(function()
		if state.overlay then
			state.overlay:Destroy()
			state.overlay = nil
		end
		state.editable = nil
	end)

	return state
end

-- Muestra u oculta la copia del personaje por encima de los efectos y la alinea
-- con el sprite 3D (misma proyeccion que usa PixelFx).
function CharacterRig.setOverlay(state: any, root: BasePart?, visible: boolean, camera: Camera?)
	local overlay = state and state.overlay
	if not overlay then
		return
	end
	local function hideOverlay()
		if overlay.Visible then
			overlay.Visible = false
		end
		if state.billboard and state.billboard.Enabled == false then
			state.billboard.Enabled = true
		end
	end
	if not visible or not root or not camera then
		hideOverlay()
		return
	end

	local center = root.Position + state.billboard.StudsOffset
	local cf = camera.CFrame
	local depth = (center - cf.Position):Dot(cf.LookVector)
	if depth <= 0.1 then
		hideOverlay()
		return
	end
	local screenPos, onScreen = camera:WorldToViewportPoint(center)
	if not onScreen then
		hideOverlay()
		return
	end
	local viewport = camera.ViewportSize
	local focal = (viewport.Y * 0.5) / math.tan(math.rad(camera.FieldOfView) * 0.5)
	local pxPerStud = focal / depth
	overlay.Size = UDim2.fromOffset(state.canvasWorldWidth * pxPerStud, state.canvasWorldHeight * pxPerStud)
	overlay.Position = UDim2.fromOffset(screenPos.X, screenPos.Y)
	overlay.Visible = true
	-- Se oculta el BillboardGui original mientras la copia superior esta activa
	-- para que nunca se vean dos sprites del personaje a la vez.
	if state.billboard and state.billboard.Enabled then
		state.billboard.Enabled = false
	end
end

-- Oculta los pixeles del personaje que quedan detras de un escudo que esta mas
-- cerca de la camara (occluders de PixelFx, ya en coordenadas de pantalla).
-- Los pixeles borrados dejan ver el escudo que dibuja PixelFx por debajo.
local function applyOccluders(state: any, buf: buffer, info: any)
	local occluders = info.occluders
	if not occluders or #occluders == 0 then
		return
	end
	local root = info.root
	local camera = info.camera
	if not root or not camera then
		return
	end
	local center = root.Position + state.billboard.StudsOffset
	local cf = camera.CFrame
	local depth = (center - cf.Position):Dot(cf.LookVector)
	if depth <= 0.1 then
		return
	end
	local viewport = camera.ViewportSize
	if viewport.Y <= 0 then
		return
	end
	local focal = (viewport.Y * 0.5) / math.tan(math.rad(camera.FieldOfView) * 0.5)
	local pxPerStud = focal / depth
	local centerScreen, onScreen = camera:WorldToViewportPoint(center)
	if not onScreen then
		return
	end
	local feetScreen, feetOnScreen = camera:WorldToViewportPoint(root.Position - Vector3.new(0, 3, 0))
	if not feetOnScreen then
		return
	end
	local overlayWidth = state.canvasWorldWidth * pxPerStud
	local overlayHeight = state.canvasWorldHeight * pxPerStud
	if overlayWidth <= 0 or overlayHeight <= 0 then
		return
	end
	local scaleToCanvasX = CANVAS_W / overlayWidth
	local scaleToCanvasY = CANVAS_H / overlayHeight
	local halfW, halfH = CANVAS_W * 0.5, CANVAS_H * 0.5
	for _, occ in ipairs(occluders) do
		-- Un escudo mas abajo en pantalla (Y mayor en su punto del suelo) esta
		-- mas cerca de la camara que el personaje: debe taparlo.
		if occ.groundY > feetScreen.Y then
			local poly = occ.poly
			local count = #poly
			local canvasPoly = table.create(count)
			local minCX, maxCX = math.huge, -math.huge
			local minCY, maxCY = math.huge, -math.huge
			for i = 1, count do
				local p = poly[i]
				local cx = (p.X - centerScreen.X) * scaleToCanvasX + halfW
				local cy = (p.Y - centerScreen.Y) * scaleToCanvasY + halfH
				canvasPoly[i] = Vector2.new(cx, cy)
				if cx < minCX then minCX = cx end
				if cx > maxCX then maxCX = cx end
				if cy < minCY then minCY = cy end
				if cy > maxCY then maxCY = cy end
			end
			local x0 = math.max(0, math.floor(minCX))
			local x1 = math.min(CANVAS_W - 1, math.floor(maxCX))
			local y0 = math.max(0, math.floor(minCY))
			local y1 = math.min(CANVAS_H - 1, math.floor(maxCY))
			for py = y0, y1 do
				local sy = py + 0.5
				for px = x0, x1 do
					local offset = (py * CANVAS_W + px) * 4
					if buffer.readu32(buf, offset) ~= 0 then
						local sx = px + 0.5
						local inside = false
						local j = count
						for i = 1, count do
							local a = canvasPoly[i]
							local b = canvasPoly[j]
							if ((a.Y > sy) ~= (b.Y > sy))
								and (sx < (b.X - a.X) * (sy - a.Y) / (b.Y - a.Y) + a.X) then
								inside = not inside
							end
							j = i
						end
						if inside then
							buffer.writeu32(buf, offset, 0)
						end
					end
				end
			end
		end
	end
end

-- Dibuja un fotograma del personaje con su armadura y arma.
-- info: { sprite, direction, frame, weaponId?, raceId?, attackProgress?, armorSprites?,
--         occluders?, root?, camera? }
function CharacterRig.render(state: any, info: any)
	if not state.editable then
		return
	end
	local buf = state.buffer
	buffer.fill(buf, 0, 0, state.bufferSize)

	local direction = info.direction
	local frame = info.frame or 0
	local weapon = if info.weaponId then Weapons.get(info.weaponId) else nil

	local pose = attackState(weapon and weapon.Kind or "Sword", direction, info.attackProgress)

	-- Cuerpo: el fotograma original del sprite (con su brazo tal cual), inclinado
	-- y desplazado junto con el ataque. Si hay pechera equipada se superpone en
	-- la misma grilla para que siga la misma pose.
	local colors = getOutfitColors(info.sprite, info.armorSprites, direction, frame)
	drawBody(buf, colors, pose.dx, pose.dy, pose.bodyAngle)

	-- Arma: capa aparte anclada en la mano que ya tiene el sprite y rotada con
	-- el mismo movimiento del cuerpo.
	if weapon then
		local raceAnchors = HAND_ANCHORS[info.raceId or "Humano"] or HAND_ANCHORS.Humano
		local anchor = raceAnchors[direction] or raceAnchors.Down
		local bodyRad = math.rad(pose.bodyAngle)
		local bca, bsa = math.cos(bodyRad), math.sin(bodyRad)
		local vx = anchor[1] - CHAR_PIVOT_X
		local vy = anchor[2] - CHAR_PIVOT_Y
		local handX = CHAR_OX + CHAR_PIVOT_X + pose.dx + vx * bca - vy * bsa
		local handY = CHAR_OY + CHAR_PIVOT_Y + pose.dy + vx * bsa + vy * bca
		local weaponRad = math.rad(pose.weaponAngle + pose.bodyAngle - weapon.BaseAngle)
		drawWeapon(buf, weapon, getWeaponGrid(weapon), handX, handY, weaponRad)
	end

	applyOccluders(state, buf, info)
	state.editable:WritePixelsBuffer(Vector2.zero, Vector2.new(CANVAS_W, CANVAS_H), buf)
end

return CharacterRig
