-- Dibuja los efectos de ataque pixel-art (Guerrero y Mago) en la pantalla.
-- Cada efecto es una imagen editable (EditableImage) que se actualiza fotograma
-- a fotograma sobre un BillboardGui anclado a un punto del mundo.
-- Los fotogramas están comprimidos (RLE + base64) en Shared/Assets/CombatFx.luau.
local AssetService = game:GetService("AssetService")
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
local started = false

-- Valores de cada carácter base64 (-1 si no es válido).
local base64Values = table.create(256, -1)
do
	local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	for i = 1, #alphabet do
		base64Values[string.byte(alphabet, i)] = i - 1
	end
end

local function getFxFolder(): Folder
	local folder = workspace:FindFirstChild("PixelFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "PixelFx"
		folder.Parent = workspace
	end
	return folder :: Folder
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
local function decodeFrame(effect: any, cache: { [number]: buffer }, frameIndex: number): buffer
	local cached = cache[frameIndex]
	if cached then
		return cached
	end
	local runs, runCount = decodeBase64(effect.Frames[frameIndex + 1])
	local out = buffer.create(effect.Width * effect.Height * 4)
	local palette = effect.Palette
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
	local pxPerStud = Config.CombatFx.PixelsPerStud
	-- Tamaño fijo en studs: el efecto escala con el zoom igual que el escenario.
	local widthStuds = settings.Width * scale / pxPerStud
	local heightStuds = settings.Height * scale / pxPerStud
	local anchorY = options.AnchorY or data.OriginY

	-- El punto de ancla del efecto (el piso) se alinea con la posición del mundo.
	local anchorOffset = (anchorY - data.Height / 2) / data.Height * heightStuds

	local part = Instance.new("Part")
	part.Name = "Fx_" .. effectName
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.CFrame = CFrame.new(position + Vector3.new(0, anchorOffset, 0))
	part.Parent = getFxFolder()

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "FxCanvas"
	billboard.Size = UDim2.fromScale(widthStuds, heightStuds)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 300
	billboard.Adornee = part
	billboard.Parent = part

	local image = Instance.new("ImageLabel")
	image.Name = "Pixels"
	image.BackgroundTransparency = 1
	image.BorderSizePixel = 0
	image.Size = UDim2.fromScale(1, 1)
	image.Position = UDim2.fromScale(0, 0)
	image.ImageContent = Content.fromObject(editable)
	image.ResampleMode = Enum.ResamplerMode.Pixelated
	image.Rotation = options.Rotation or 0
	image.Parent = billboard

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

	local cache = frameCaches[data]
	if not cache then
		cache = {}
		frameCaches[data] = cache
	end

	local fx = {
		startTime = os.clock(),
		fps = fps,
		startFrame = startFrame,
		endFrame = endFrame,
		data = data,
		cache = cache,
		part = part,
		editable = editable,
		frame = -1,
	}
	activeEffects[#activeEffects + 1] = fx

	local handle = {}
	-- Mueve el efecto (mientras siga vivo). Devuelve false si ya terminó.
	function handle.setPosition(_, newPosition: Vector3): boolean
		if part.Parent == nil then
			return false
		end
		part.CFrame = CFrame.new(newPosition + Vector3.new(0, anchorOffset, 0))
		return true
	end
	-- Corta el efecto antes de que termine su animación.
	function handle.stop(_)
		if part.Parent ~= nil then
			part:Destroy()
		end
	end
	return handle
end

-- Tajo del Guerrero: un abanico de líneas de tajo que cubre el arco real del
-- golpe (ArcDegrees) y llega hasta su alcance (Range). Devuelve true si dibujó algo.
function PixelFx.playSlash(originPosition: Vector3, direction: Vector3, range: number, arcDegrees: number): boolean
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
			if PixelFx.play("Slash", center, { Rotation = rotation }) then
				played = true
			end
		else
			task.delay(delay, function()
				PixelFx.play("Slash", center, { Rotation = rotation })
			end)
		end
	end
	return played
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
			if fx.part.Parent == nil then
				table.remove(activeEffects, i)
			else
				local frame = fx.startFrame + math.floor((now - fx.startTime) * fx.fps)
				if frame > fx.endFrame then
					fx.part:Destroy()
					table.remove(activeEffects, i)
				elseif frame ~= fx.frame then
					fx.frame = frame
					fx.editable:WritePixelsBuffer(
						Vector2.zero,
						Vector2.new(fx.data.Width, fx.data.Height),
						decodeFrame(fx.data, fx.cache, frame)
					)
				end
			end
		end
	end)
end

return PixelFx
