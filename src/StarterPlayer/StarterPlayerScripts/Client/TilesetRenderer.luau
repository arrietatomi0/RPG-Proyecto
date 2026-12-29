-- Dibuja las salas con pixel art de tilesets (Shared/Assets/TilesetArt.luau):
--  - Pisos: un mapa de tiles (Shared/RoomTiles.luau) en una EditableImage aplicada
--    como Texture sobre la cara superior del piso.
--  - Muros: una tira de tiles que se repite como Texture sobre las caras de cada muro.
--  - Props decorativos: sprites 2D (BillboardGui) sobre los puntos que marca el servidor.
-- Los tiles van como Texture (no SurfaceGui) para que se dibujen en la pasada opaca:
-- un SurfaceGui es transparente y, según el orden por distancia, puede dibujarse
-- encima de los sprites (BillboardGui) aunque estén delante suyo.
-- Los datos los arma el servidor (WorldService); acá solo se dibuja.
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RoomTiles = require(ReplicatedStorage.Shared.RoomTiles)
local TilesetArt = require(ReplicatedStorage.Shared.Assets.TilesetArt)

local TilesetRenderer = {}

local TILE_PX = 32 -- Píxeles de un tile en los tilesets.
local PIXELS_PER_STUD = 10 -- 1 px del mapa = 0.1 stud; un tile de 32 px = 3.2 studs.
local PROP_STUDS_PER_PIXEL = RoomTiles.TileStuds / TILE_PX -- Cada píxel de textura mide 0,1 stud.

local WALL_FACES = {
	Enum.NormalId.Front,
	Enum.NormalId.Back,
	Enum.NormalId.Left,
	Enum.NormalId.Right,
}

-- Imágenes decodificadas: name -> { width, height, pixels = buffer RGBA, palette }.
local images: { [string]: any } = {}
local floorEditables: { [string]: any } = {}
local wallStrips: { [string]: any } = {}
local wallCaps: { [string]: any } = {}
local propEditables: { [string]: any } = {}

-- Valores de cada carácter base64 (-1 si no es válido).
local base64Values = table.create(256, -1)
do
	local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	for i = 1, #alphabet do
		base64Values[string.byte(alphabet, i)] = i - 1
	end
end

-- Decodifica el texto base64 de una imagen a sus bytes RLE.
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

-- Devuelve la imagen decodificada (RGBA, 4 bytes por píxel) y la guarda en caché.
local function getImage(name: string): any
	local cached = images[name]
	if cached then
		return cached
	end
	local art = TilesetArt.Images[name]
	if not art then
		warn("[TilesetRenderer] Imagen desconocida: " .. tostring(name))
		return nil
	end
	local runs, runCount = decodeBase64(art.Data)
	local pixels = buffer.create(art.Width * art.Height * 4)
	local palette = art.Palette
	local pos = 0
	for i = 0, runCount - 2, 2 do
		local count = buffer.readu8(runs, i)
		local color = palette[buffer.readu8(runs, i + 1) + 1] or 0
		for _ = 1, count do
			buffer.writeu32(pixels, pos * 4, color)
			pos += 1
		end
	end
	local image = { width = art.Width, height = art.Height, pixels = pixels }
	images[name] = image
	return image
end

-- Crea una EditableImage con los píxeles indicados (nil si falla).
local function makeEditable(pixels: buffer, width: number, height: number): any
	local ok, editable = pcall(function()
		return AssetService:CreateEditableImage({ Size = Vector2.new(width, height) })
	end)
	if not ok or not editable then
		warn("[TilesetRenderer] No se pudo crear la EditableImage")
		return nil
	end
	editable:WritePixelsBuffer(Vector2.zero, Vector2.new(width, height), pixels)
	return editable
end

-- Copia un tile (32x32) dentro de un mapa de píxeles más grande.
local function blitTile(dest: buffer, destWidth: number, tileName: string, x0: number, y0: number)
	local tile = getImage(tileName)
	if not tile then
		return
	end
	local rowBytes = tile.width * 4
	for y = 0, tile.height - 1 do
		local destOffset = ((y0 + y) * destWidth + x0) * 4
		buffer.copy(dest, destOffset, tile.pixels, y * rowBytes, rowBytes)
	end
end

-- Piso uniforme: MossyFloorTile es un bloque de 64x64 px (2x2 tiles) del
-- tileset que ya conecta consigo mismo: las juntas de las losas coinciden en
-- los cuatro bordes. Se repite tal cual en toda la sala, sin giros ni mezclas
-- con otros bloques, para que todas las lineas de las losas se conecten y el
-- piso se vea como una sola pieza continua. Cada fila se elige con su
-- coordenada global para que los tramos del piso empalmen sin costura.
local tiledFloorBands: { [string]: any } = {}

local function getTiledFloorBand(sourceName: string, widthPx: number): any
	local key = sourceName .. ":" .. tostring(widthPx)
	local cached = tiledFloorBands[key]
	if cached then
		return cached
	end
	local source = getImage(sourceName)
	if not source then
		return nil
	end
	local tileW = source.width
	local tileH = source.height
	if tileW <= 0 or tileH <= 0 then
		return nil
	end
	local src = source.pixels
	local band = buffer.create(widthPx * tileH * 4)
	local blocksX = math.ceil(widthPx / tileW)
	for y = 0, tileH - 1 do
		local dstRow = y * widthPx
		local srcRow = y * tileW
		for bx = 0, blocksX - 1 do
			local dstX = bx * tileW
			local copyW = math.min(tileW, widthPx - dstX)
			if copyW > 0 then
				buffer.copy(band, (dstRow + dstX) * 4, src, srcRow * 4, copyW * 4)
			end
		end
	end
	local data = { height = tileH, pixels = band }
	tiledFloorBands[key] = data
	return data
end

local function composeQuiltedFloor(layout: any, firstRow: number, lastRow: number, widthTiles: number): (buffer?, number, number)
	local W = widthTiles * TILE_PX
	local band = getTiledFloorBand(layout.ImageSource, W)
	if not band then
		return nil, 0, 0
	end
	local outY0 = (firstRow - 1) * TILE_PX
	local outY1 = lastRow * TILE_PX
	local H = outY1 - outY0
	local out = buffer.create(W * H * 4)
	local rowBytes = W * 4
	for y = 0, H - 1 do
		local sy = (outY0 + y) % band.height
		buffer.copy(out, y * rowBytes, band.pixels, sy * rowBytes, rowBytes)
	end
	return out, W, H
end

-- Mapa de piso de un tramo de sala: una letra por tile según su leyenda.
-- rowStart (1-based) y rowCount permiten pintar solo una parte del mapa.
local function composeFloor(preset: string, rowStart: number?, rowCount: number?): (buffer?, number, number)
	local layout = RoomTiles.Floors[preset]
	if not layout or type(layout.Map) ~= "table" then
		return nil, 0, 0
	end
	local rows = layout.Map
	local firstRow = math.clamp(rowStart or 1, 1, math.max(1, #rows))
	local lastRow = if rowCount then math.min(#rows, firstRow + rowCount - 1) else #rows
	local heightTiles = math.max(0, lastRow - firstRow + 1)
	if heightTiles == 0 then
		return nil, 0, 0
	end
	local widthTiles = 0
	for rowIndex = firstRow, lastRow do
		widthTiles = math.max(widthTiles, #rows[rowIndex])
	end
	if layout.ImageSource then
		return composeQuiltedFloor(layout, firstRow, lastRow, widthTiles)
	end
	local width, height = widthTiles * TILE_PX, heightTiles * TILE_PX
	local out = buffer.create(width * height * 4)
	for rowIndex = firstRow, lastRow do
		local row = rows[rowIndex]
		for colIndex = 1, #row do
			local entry = layout.Legend[string.sub(row, colIndex, colIndex)]
			if entry then
				local tileName = entry
				if type(entry) == "table" then
					-- Variante fija según la posición del tile.
					local pick = ((rowIndex - 1) * 7 + (colIndex - 1) * 13 + math.floor((rowIndex - 1) * (colIndex - 1) / 3)) % #entry + 1
					tileName = entry[pick]
				end
				blitTile(out, width, tileName, (colIndex - 1) * TILE_PX, (rowIndex - firstRow) * TILE_PX)
			end
		end
	end
	return out, width, height
end

-- Copia una imagen completa de TilesetArt a un buffer RGBA nuevo.
local function copyImagePixels(name: string): (buffer?, number, number)
	local image = getImage(name)
	if not image then
		return nil, 0, 0
	end
	local pixels = buffer.create(image.width * image.height * 4)
	buffer.copy(pixels, 0, image.pixels, 0, image.width * image.height * 4)
	return pixels, image.width, image.height
end

-- Tira de una sola fila de tiles (se usa para la parte de arriba de los muros).
local function composeRow(tiles: { string }): (buffer?, number, number)
	local width = #tiles * TILE_PX
	local out = buffer.create(width * TILE_PX * 4)
	for index, tileName in tiles do
		blitTile(out, width, tileName, (index - 1) * TILE_PX, 0)
	end
	return out, width, TILE_PX
end

-- Tira de muro: puede ser una imagen directa (Strip) o filas de tiles que se alternan.
local function composeWall(preset: string): (buffer?, number, number)
	local layout = RoomTiles.Walls[preset]
	if not layout then
		return nil, 0, 0
	end
	if layout.Strip then
		return copyImagePixels(layout.Strip)
	end
	local rows = layout.Rows
	if not rows then
		return nil, 0, 0
	end
	local widthTiles = 0
	for _, row in rows do
		widthTiles = math.max(widthTiles, #row)
	end
	local heightTiles = #rows
	local width, height = widthTiles * TILE_PX, heightTiles * TILE_PX
	local out = buffer.create(width * height * 4)
	for rowIndex, row in rows do
		for colIndex = 0, widthTiles - 1 do
			local tileName = row[(colIndex % #row) + 1]
			blitTile(out, width, tileName, colIndex * TILE_PX, (rowIndex - 1) * TILE_PX)
		end
	end
	return out, width, height
end

local function newImageLabel(parent: Instance, editable: any): ImageLabel
	local label = Instance.new("ImageLabel")
	label.Name = "Pixels"
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Size = UDim2.fromScale(1, 1)
	label.Position = UDim2.fromScale(0, 0)
	label.ImageContent = Content.fromObject(editable)
	label.ResampleMode = Enum.ResamplerMode.Pixelated
	label.Parent = parent
	return label
end

-- Crea una Texture sobre una cara del part. Las Texture se dibujan en la pasada
-- opaca (a diferencia de un SurfaceGui) y respetan la profundidad de los sprites.
local function newTexture(parent: BasePart, face: Enum.NormalId, image: any): Texture
	local texture = Instance.new("Texture")
	texture.Name = "TilesetTexture"
	texture.Face = face
	texture.TextureContent = Content.fromObject(image)
	texture.Parent = parent
	return texture
end

-- Pinta un tramo del piso de la sala con su mapa de tiles.
local function applyFloor(part: BasePart, preset: string)
	if part:FindFirstChild("TilesetTexture") then
		return
	end
	local rowStart = part:GetAttribute("TileFloorRowStart")
	local rowCount = part:GetAttribute("TileFloorRowCount")
	if type(rowStart) ~= "number" then
		rowStart = 1
	end
	if type(rowCount) ~= "number" then
		rowCount = nil
	end
	local cacheKey = string.format("%s:%d:%s", preset, rowStart, tostring(rowCount or "all"))
	local editable = floorEditables[cacheKey]
	if not editable then
		local pixels, width, height = composeFloor(preset, rowStart, rowCount)
		if not pixels then
			warn("[TilesetRenderer] Piso desconocido: " .. tostring(preset))
			return
		end
		editable = makeEditable(pixels, width, height)
		if not editable then
			return
		end
		floorEditables[cacheKey] = editable
	end
	-- El mapa cubre toda la cara superior del piso sin repetirse.
	local texture = newTexture(part, Enum.NormalId.Top, editable)
	texture.StudsPerTileU = part.Size.X
	texture.StudsPerTileV = part.Size.Z
end

-- Pinta las caras laterales del muro con la tira de tiles de su sala.
local function applyWall(part: BasePart, preset: string)
	if part:FindFirstChild("TilesetTexture") then
		return
	end
	local strip = wallStrips[preset]
	if not strip then
		local pixels, width, height = composeWall(preset)
		if not pixels then
			warn("[TilesetRenderer] Muro desconocido: " .. tostring(preset))
			return
		end
		local editable = makeEditable(pixels, width, height)
		if not editable then
			return
		end
		strip = { editable = editable, width = width, height = height }
		wallStrips[preset] = strip
	end
	-- La imagen cubre toda la altura del muro manteniendo su proporción.
	-- (Muros viejos: tira de 32x96 px -> 3,2 x 9,6 studs; nuevos: 48x112 px.)
	local stripStudsV = part.Size.Y
	local stripStudsU = stripStudsV * (strip.width / strip.height)
	for _, face in WALL_FACES do
		local texture = newTexture(part, face, strip.editable)
		texture.StudsPerTileU = stripStudsU
		texture.StudsPerTileV = stripStudsV
	end
	-- Parte de arriba del muro: textura de tapa propia (Top/TopRotated: la misma
	-- textura de ladrillos con musgo del frente del muro, repetida a lo largo)
	-- o la primera fila de tiles como antes.
	local layout = RoomTiles.Walls[preset]
	local capName = layout.Top
	-- Los muros que corren en Z (p. ej. WallWest) usan la versión girada 90°
	-- para que las bandas crucen el espesor y el patrón se repita a lo largo.
	if capName and part.Size.X < part.Size.Z and layout.TopRotated then
		capName = layout.TopRotated
	end
	local capKey = capName or preset
	local cap = wallCaps[capKey]
	if not cap then
		local capPixels, capWidth, capHeight
		if capName then
			capPixels, capWidth, capHeight = copyImagePixels(capName)
		elseif layout.Cap then
			capPixels, capWidth, capHeight = copyImagePixels(layout.Cap)
		elseif layout.Rows then
			capPixels, capWidth, capHeight = composeRow(layout.Rows[1])
		end
		if capPixels then
			local editable = makeEditable(capPixels, capWidth, capHeight)
			if editable then
				cap = { editable = editable, width = capWidth, height = capHeight }
				wallCaps[capKey] = cap
			end
		end
	end
	if cap then
		local texture = newTexture(part, Enum.NormalId.Top, cap.editable)
		texture.StudsPerTileU = cap.width / PIXELS_PER_STUD
		texture.StudsPerTileV = cap.height / PIXELS_PER_STUD
	end
end

-- Dibuja un prop decorativo como sprite 2D centrado en su punto de anclaje.
local function applyProp(part: BasePart, kind: string)
	if part:FindFirstChild("TilePropGui") then
		return
	end
	local def = RoomTiles.Props[kind]
	if not def then
		warn("[TilesetRenderer] Prop desconocido: " .. tostring(kind))
		return
	end
	local image = getImage(def.Image)
	if not image then
		return
	end
	local editable = propEditables[def.Image]
	if not editable then
		editable = makeEditable(image.pixels, image.width, image.height)
		if not editable then
			return
		end
		propEditables[def.Image] = editable
	end
	local widthStuds = image.width * PROP_STUDS_PER_PIXEL
	local heightStuds = image.height * PROP_STUDS_PER_PIXEL

	if def.Oriented then
		-- Prop como plano 3D alineado con los ejes de la sala (no mira a la camara):
		-- queda paralelo a las paredes laterales, girado 45° como el escenario.
		part.Size = Vector3.new(widthStuds, heightStuds, 0.08)
		part.Transparency = 1
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.CFrame = CFrame.new(part.Position) * CFrame.Angles(0, -math.pi / 2, 0)

		local surface = Instance.new("SurfaceGui")
		surface.Name = "TilePropGui"
		surface.Face = Enum.NormalId.Front
		surface.AlwaysOnTop = false
		surface.LightInfluence = 0
		surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		surface.PixelsPerStud = PIXELS_PER_STUD
		surface.Adornee = part
		surface.Parent = part

		local label = newImageLabel(surface, editable)
		label.Size = UDim2.fromScale(1, 1)
		label.ResampleMode = Enum.ResamplerMode.Pixelated
		return
	end

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "TilePropGui"
	-- Tamaño en studs: cada píxel de textura mide lo mismo que en el piso
	-- (0,1 stud), así el prop escala con el zoom igual que el escenario.
	billboard.Size = UDim2.fromScale(widthStuds, heightStuds)
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 300
	billboard.LightInfluence = 0
	billboard.Adornee = part
	billboard.Parent = part
	newImageLabel(billboard, editable)
end

function TilesetRenderer.start()
	for roomName in RoomTiles.Rooms do
		local room = workspace:WaitForChild(roomName, 15)
		if room then
			for _, obj in room:GetDescendants() do
				if obj:IsA("BasePart") then
					local floorPreset = obj:GetAttribute("TileFloor")
					if type(floorPreset) == "string" then
						applyFloor(obj, floorPreset)
					end
					local wallPreset = obj:GetAttribute("TileWall")
					if type(wallPreset) == "string" then
						applyWall(obj, wallPreset)
					end
					local propKind = obj:GetAttribute("TileProp")
					if type(propKind) == "string" then
						applyProp(obj, propKind)
					end
				end
			end
		end
	end
end

return TilesetRenderer
