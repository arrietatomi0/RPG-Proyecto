-- Dibuja los efectos de ataque pixel-art (Guerrero y Mago) en la pantalla.
-- Cada efecto es una imagen editable (EditableImage) que se actualiza fotograma
-- a fotograma en una ScreenGui por encima del escenario (nunca la tapan los tiles).
-- Los fotogramas están comprimidos (RLE + base64) en Shared/Assets/CombatFx.luau.
local AssetService = game:GetService("AssetService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local CombatFx = require(ReplicatedStorage.Shared.Assets.CombatFx)
local SpriteRenderer = require(script.Parent.SpriteRenderer)

local PixelFx = {}

-- Ángulo (en grados, con Y hacia abajo) del tajo en Slashing.png:
-- va desde arriba-derecha hasta abajo-izquierda.
local SLASH_SOURCE_ANGLE = 134.5
-- Mitad del largo de la línea del tajo, en píxeles de la hoja Slashing.png (64x64),
-- medida desde el centro de la celda hasta la punta.
local SLASH_HALF_LENGTH_PX = 38.9

local activeEffects: { any } = {}
local frameCaches: { [any]: { [number]: buffer } } = {}
local paletteTransformCache: { [any]: any } = {}
local started = false

-- Siluetas (en pixeles de la hoja, relativas al origen del efecto) de los
-- escudos que quedan clavados en el suelo, para ocultar al personaje cuando
-- camina por detras de un escudo que esta mas cerca de la camara.
-- Points = pares x,y del contorno; GroundY = Y del punto del suelo del escudo.
local OCCLUDER_CONFIG = {
	TitanShield = {
		FirstFrame = 28, -- cuadro en que los escudos tocan el suelo
		LastFrame = 62, -- ya empiezan a deshacerse
		Shields = {
			{
				GroundY = -15.78,
				Points = {
					-11.65, -28.05, -10.25, -39.82, -7.13, -47.89, 7.13, -47.89,
					10.25, -39.82, 11.65, -28.05, 11.65, -27.27, 9.77, -23.35,
					7.41, -19.2, 4.73, -15.61, 0, -12.7, -4.73, -15.61,
					-7.41, -19.2, -9.77, -23.35, -11.65, -27.27,
				},
			},
			{
				GroundY = 7.89,
				Points = {
					-33.82, -8.85, -33.57, -12.89, -33.12, -20.01, -31.56, -26.73,
					-30.22, -27.12, -23.08, -20.94, -21.53, -11.52, -21.08, -3.62,
					-20.83, 0.86, -21.77, 3.97, -22.95, 7.09, -24.29, 9.52,
					-26.65, 10.38, -28, 10.77, -30.36, 5.81, -31.7, 1.06, -32.88, -4.11,
				},
			},
			{
				GroundY = 7.89,
				Points = {
					20.83, 0.86, 21.08, -3.62, 21.53, -11.52, 23.08, -20.94,
					30.22, -27.12, 31.56, -26.73, 33.12, -20.01, 33.57, -12.89,
					33.82, -8.85, 32.88, -4.11, 31.7, 1.06, 30.36, 5.81,
					28, 10.77, 26.65, 10.38, 24.29, 9.52, 22.95, 7.09, 21.77, 3.97,
				},
			},
		},
	},
}

local function getTransformedPalette(data: any, transform: (number) -> number): { number }
	local cached = paletteTransformCache[data]
	if cached and cached.transform == transform then
		return cached.palette
	end
	local palette = table.create(#data.Palette)
	for i = 1, #data.Palette do
		palette[i] = transform(data.Palette[i])
	end
	paletteTransformCache[data] = { transform = transform, palette = palette }
	return palette
end

-- Valores de cada carácter base64 (-1 si no es válido).
local base64Values = table.create(256, -1)
do
	local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	for i = 1, #alphabet do
		base64Values[string.byte(alphabet, i)] = i - 1
	end
end

local fxGui: ScreenGui? = nil

local function getFxGui(): ScreenGui
	if fxGui and fxGui.Parent then
		return fxGui
	end
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = "PixelFxGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = -10 -- Detrás del HUD y los menús, pero delante del mundo 3D.
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	fxGui = gui
	return gui
end

-- Coloca en pantalla un efecto anclado a su punto del mundo, manteniendo el
-- tamaño en studs (escala con el zoom) y el píxel de origen sobre la posición.
local function updateEffectTransform(fx: any)
	local camera = workspace.CurrentCamera
	local label = fx.label
	if not camera then
		label.Visible = false
		return
	end
	local position = fx.worldPosition
	local cameraCF = camera.CFrame
	local depth = (position - cameraCF.Position):Dot(cameraCF.LookVector)
	if depth <= 0.1 then
		label.Visible = false
		return
	end
	local screenPos, onScreen = camera:WorldToViewportPoint(position)
	if not onScreen then
		label.Visible = false
		return
	end
	local viewport = camera.ViewportSize
	local focal = (viewport.Y * 0.5) / math.tan(math.rad(camera.FieldOfView) * 0.5)
	local screenPxPerStud = focal / depth
	local widthPx = fx.widthStuds * screenPxPerStud
	local heightPx = fx.heightStuds * screenPxPerStud
	-- Desplazamiento extra en pantalla (en píxeles de datos) para compensar
	-- movimiento dibujado dentro de la hoja sin rotar el sprite.
	local screenOffsetXPx = (fx.screenOffsetX or 0) * widthPx / fx.data.Width
	local screenOffsetYPx = (fx.screenOffsetY or 0) * heightPx / fx.data.Height
	local anchorScreenX = screenPos.X + screenOffsetXPx
	local anchorScreenY = screenPos.Y + screenOffsetYPx
	local originFracX = fx.originX / fx.data.Width
	local originFracY = fx.anchorY / fx.data.Height
	-- Vector del píxel de origen al centro del ImageLabel (que es su punto de
	-- rotación). Se gira igual que la imagen para que el píxel de origen quede
	-- siempre exactamente sobre `screenPos`, incluso con origen descentrado.
	local offsetX = (0.5 - originFracX) * widthPx
	local offsetY = (0.5 - originFracY) * heightPx
	local rotRad = math.rad(fx.rotation)
	local cosR, sinR = math.cos(rotRad), math.sin(rotRad)
	local centerX = anchorScreenX + offsetX * cosR - offsetY * sinR
	local centerY = anchorScreenY + offsetX * sinR + offsetY * cosR
	label.Visible = true
	label.Size = UDim2.fromOffset(widthPx, heightPx)
	label.Position = UDim2.fromOffset(centerX, centerY)
	label.Rotation = fx.rotation
end

-- Decodifica el texto base64 de un fotograma a sus bytes RLE.
-- Devuelve el buffer y cuántos bytes son válidos.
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

-- Convierte un fotograma RLE en píxeles RGBA (4 bytes por píxel) y lo guarda en caché.
local function decodeFrame(effect: any, palette: { number }, cache: { [number]: buffer }, frameIndex: number): buffer
	local cached = cache[frameIndex]
	if cached then
		return cached
	end
	local runs, runCount = decodeBase64(effect.Frames[frameIndex + 1])
	local out = buffer.create(effect.Width * effect.Height * 4)
	local pos = 0
	for i = 0, runCount - 2, 2 do
		local count = buffer.readu8(runs, i)
		local color = palette[buffer.readu8(runs, i + 1) + 1] or 0
		for _ = 1, count do
			buffer.writeu32(out, pos * 4, color)
			pos += 1
		end
	end
	cache[frameIndex] = out
	return out
end

-- Inicia un efecto en una posición del mundo. Devuelve un objeto para moverlo
-- o cortarlo, o nil si no se pudo dibujar.
-- options (todas opcionales):
--   Rotation: giro de la imagen en grados.
--   Scale: multiplica el ancho y alto de Config.CombatFx.Effects.
--   ScaleX / ScaleY: multiplican solo el ancho o solo el alto (para simular la
--   perspective del piso en efectos 2D).
--   Follow: BasePart que el efecto debe seguir (mantiene el desplazamiento
--   inicial respecto de esa parte). Sirve para que los tajos acompañen al personaje.
--   FollowDuration / FollowFrames: tras ese tiempo (segundos o cuadros desde
--   el inicio) el efecto deja de seguir a Follow y se queda fijo en el punto
--   donde estaba en ese momento.
--   PaletteTransform: funcion(colorU32) -> colorU32 que reemplaza cada color de la
--   paleta del efecto (se usa para recolorear, p. ej. las habilidades del Paladin a dorado).
--   StartFrame / EndFrame: primer y último fotograma que se dibujan.
--   Duration: segundos que tardan esos fotogramas (reemplaza a Speed).
--   Speed: multiplica la velocidad configurada.
--   AnchorY: píxel (0 = arriba) que se alinea con la posición; por defecto el piso.
function PixelFx.play(effectName: string, position: Vector3, options: { [string]: any }?): any
	local data = CombatFx.Effects[effectName]
	local settings = Config.CombatFx.Effects[effectName]
	if not data or not settings then
		return nil
	end
	if not options then
		options = {}
	end

	local ok, editable = pcall(function()
		return AssetService:CreateEditableImage({ Size = Vector2.new(data.Width, data.Height) })
	end)
	if not ok or not editable then
		warn("[PixelFx] No se pudo crear la imagen editable de " .. effectName)
		return nil
	end

	local scale = options.Scale or 1
	local scaleX = options.ScaleX or 1
	local scaleY = options.ScaleY or 1
	local pxPerStud = Config.CombatFx.PixelsPerStud
	-- Tamaño fijo en studs: el efecto escala con el zoom igual que el escenario.
	local widthStuds = settings.Width * scale * scaleX / pxPerStud
	local heightStuds = settings.Height * scale * scaleY / pxPerStud
	local anchorY = options.AnchorY or data.OriginY
	local rotation = options.Rotation or 0
	local screenOffsetX = options.ScreenOffsetX or 0
	local screenOffsetY = options.ScreenOffsetY or 0

	local image = Instance.new("ImageLabel")
	image.Name = "Fx_" .. effectName
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.BackgroundTransparency = 1
	image.BorderSizePixel = 0
	image.Size = UDim2.fromOffset(1, 1)
	image.Position = UDim2.fromOffset(0, 0)
	image.ImageContent = Content.fromObject(editable)
	image.ResampleMode = Enum.ResamplerMode.Pixelated
	image.Rotation = rotation
	image.Visible = false
	image.Parent = getFxGui()

	local lastFrame = #data.Frames - 1
	local startFrame = math.clamp(math.floor(options.StartFrame or 0), 0, lastFrame)
	local endFrame = math.clamp(math.floor(options.EndFrame or lastFrame), startFrame, lastFrame)
	local frameCount = endFrame - startFrame + 1
	local fps
	if options.Duration and options.Duration > 0 then
		fps = frameCount / options.Duration
	else
		fps = data.Fps * (options.Speed or settings.Speed or 1)
	end

	local palette = if options.PaletteTransform
		then getTransformedPalette(data, options.PaletteTransform)
		else data.Palette
	local cache = frameCaches[palette]
	if not cache then
		cache = {}
		frameCaches[palette] = cache
	end

	local followPart = options.Follow
	local followOffset = if followPart then position - followPart.Position else nil
	local followDuration = options.FollowDuration
	if followDuration == nil and options.FollowFrames then
		followDuration = math.max(0, options.FollowFrames) / fps
	end
	local fx = {
		effectName = effectName,
		startTime = os.clock(),
		fps = fps,
		startFrame = startFrame,
		endFrame = endFrame,
		data = data,
		cache = cache,
		palette = palette,
		label = image,
		editable = editable,
		frame = -1,
		worldPosition = position,
		widthStuds = widthStuds,
		heightStuds = heightStuds,
		originX = data.OriginX,
		anchorY = anchorY,
		rotation = rotation,
		screenOffsetX = screenOffsetX,
		screenOffsetY = screenOffsetY,
		followPart = followPart,
		followOffset = followOffset,
		followDuration = followDuration,
	}
	activeEffects[#activeEffects + 1] = fx

	local handle = {}
	-- Mueve el efecto (mientras siga vivo). Devuelve false si ya terminó.
	function handle.setPosition(_, newPosition: Vector3): boolean
		if image.Parent == nil then
			return false
		end
		fx.worldPosition = newPosition
		return true
	end
	-- Desplaza el dibujo en pantalla (en píxeles de datos del efecto), sin
	-- cambiar el punto del mundo al que está anclado.
	function handle.setScreenOffset(_, offsetX: number, offsetY: number)
		fx.screenOffsetX = offsetX
		fx.screenOffsetY = offsetY
	end
	-- Corta el efecto antes de que termine su animación.
	function handle.stop(_)
		if image.Parent ~= nil then
			image:Destroy()
		end
	end
	return handle
end

-- Tajo del Guerrero: un abanico de líneas de tajo que cubre el arco real del
-- golpe (ArcDegrees) y llega hasta su alcance (Range). Devuelve true si dibujó algo.
function PixelFx.playSlash(originPosition: Vector3, direction: Vector3, range: number, arcDegrees: number, followPart: BasePart?): boolean
	local camera = workspace.CurrentCamera
	if not camera then
		return false
	end
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 0.001 then
		return false
	end
	flat = flat.Unit

	local slashData = CombatFx.Effects.Slash
	local slashSettings = Config.CombatFx.Effects.Slash
	-- Mitad del largo del tajo (en studs) con el tamaño configurado.
	local halfLength = SLASH_HALF_LENGTH_PX * (slashSettings.Width / slashData.Width) / Config.CombatFx.PixelsPerStud
	-- El centro se corre hacia adelante para que la punta del tajo llegue al alcance.
	local centerDistance = math.max(0.3, range - halfLength)

	local cameraRight, cameraAway = SpriteRenderer.cameraBasis(camera)
	local fan = Config.CombatFx.SlashFan
	local played = false

	for index, fraction in fan.Offsets do
		-- Cada tajo gira hacia un lado del arco, alrededor de la mira.
		local turn = math.rad(arcDegrees * fraction)
		local cosTurn, sinTurn = math.cos(turn), math.sin(turn)
		local aim = Vector3.new(flat.X * cosTurn - flat.Z * sinTurn, 0, flat.X * sinTurn + flat.Z * cosTurn)

		-- Pasa la dirección del mundo a la pantalla (la cámara isométrica).
		local screenX = aim:Dot(cameraRight)
		local screenY = -aim:Dot(cameraAway)
		local angle = math.deg(math.atan2(screenY, screenX))
		local rotation = angle - SLASH_SOURCE_ANGLE
		rotation = ((rotation + 180) % 360) - 180

		local center = originPosition + aim * centerDistance
		local delay = (index - 1) * fan.StepDelay
		if delay <= 0 then
			if PixelFx.play("Slash", center, { Rotation = rotation, Follow = followPart }) then
				played = true
			end
		else
			task.delay(delay, function()
				PixelFx.play("Slash", center, { Rotation = rotation, Follow = followPart })
			end)
		end
	end
	return played
end

-- Devuelve las siluetas en pantalla de las partes solidas de un efecto que
-- deben tapar al personaje (p. ej. los escudos ya clavados de TitanShield).
-- Cada entrada: { poly = { Vector2... }, minX, maxX, minY, maxY, groundY }.
-- `groundY` es la Y en pantalla del punto del suelo del escudo: si es mayor que
-- la Y de los pies del personaje, el escudo esta mas cerca de la camara.
function PixelFx.getScreenOccluders(effectName: string, camera: Camera?): { any }
	local cam = camera or workspace.CurrentCamera
	if not cam then
		return {}
	end
	local config = OCCLUDER_CONFIG[effectName]
	if not config then
		return {}
	end
	local viewport = cam.ViewportSize
	if viewport.Y <= 0 then
		return {}
	end
	local focal = (viewport.Y * 0.5) / math.tan(math.rad(cam.FieldOfView) * 0.5)
	local camCF = cam.CFrame
	local now = os.clock()
	local result = {}
	for _, fx in ipairs(activeEffects) do
		if fx.effectName == effectName and fx.label.Parent ~= nil then
			local frame = fx.startFrame + math.floor((now - fx.startTime) * fx.fps)
			if frame >= config.FirstFrame and frame <= config.LastFrame then
				local depth = (fx.worldPosition - camCF.Position):Dot(camCF.LookVector)
				if depth > 0.1 then
					local screenPos, onScreen = cam:WorldToViewportPoint(fx.worldPosition)
					if onScreen then
						local pxPerStud = focal / depth
						local scaleX = fx.widthStuds * pxPerStud / fx.data.Width
						local scaleY = fx.heightStuds * pxPerStud / fx.data.Height
						local anchorX = screenPos.X + (fx.screenOffsetX or 0) * scaleX
						local anchorY = screenPos.Y + (fx.screenOffsetY or 0) * scaleY
						for _, shield in ipairs(config.Shields) do
							local pts = shield.Points
							local poly = table.create(#pts // 2)
							local minX, maxX = math.huge, -math.huge
							local minY, maxY = math.huge, -math.huge
							local index = 0
							for i = 1, #pts, 2 do
								local sx = anchorX + pts[i] * scaleX
								local sy = anchorY + pts[i + 1] * scaleY
								index += 1
								poly[index] = Vector2.new(sx, sy)
								if sx < minX then minX = sx end
								if sx > maxX then maxX = sx end
								if sy < minY then minY = sy end
								if sy > maxY then maxY = sy end
							end
							result[#result + 1] = {
								poly = poly,
								minX = minX,
								maxX = maxX,
								minY = minY,
								maxY = maxY,
								groundY = anchorY + shield.GroundY * scaleY,
							}
						end
					end
				end
			end
		end
	end
	return result
end

-- Avanza todos los efectos activos y destruye los que terminan.
function PixelFx.start()
	if started then
		return
	end
	started = true
	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		for i = #activeEffects, 1, -1 do
			local fx = activeEffects[i]
			if fx.label.Parent == nil then
				table.remove(activeEffects, i)
			else
				if fx.followPart then
					if fx.followPart.Parent then
						fx.worldPosition = fx.followPart.Position + fx.followOffset
					else
						fx.followPart = nil
					end
					if fx.followPart and fx.followDuration and (now - fx.startTime) >= fx.followDuration then
						-- Se acabo el seguimiento: queda fijo en el ultimo punto.
						fx.followPart = nil
					end
				end
				updateEffectTransform(fx)
				local frame = fx.startFrame + math.floor((now - fx.startTime) * fx.fps)
				if frame > fx.endFrame then
					fx.label:Destroy()
					table.remove(activeEffects, i)
				elseif frame ~= fx.frame then
					fx.frame = frame
					fx.editable:WritePixelsBuffer(
						Vector2.zero,
						Vector2.new(fx.data.Width, fx.data.Height),
						decodeFrame(fx.data, fx.palette, fx.cache, frame)
					)
				end
			end
		end
	end)
end

return PixelFx
