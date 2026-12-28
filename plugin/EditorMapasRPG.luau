--!nonstrict
-- Editor de mapas RPG: plugin local de Roblox Studio (vista 3D en vivo).
-- Permite pintar el piso (tiles) de Lobby y Dungeon y colocar/quitar props:
--   - En la grilla 2D del panel o directamente sobre la vista previa 3D del viewport.
--   - Cada cambio se ve al instante en la vista 3D y se autoguarda en
--     ReplicatedStorage.Shared.RoomMaps (ModuleScript), que es el que leen
--     RoomTiles, WorldService y TilesetRenderer al iniciar Play.
--
-- Se instala en la carpeta de plugins de Studio con: python tools/build_plugin.py
-- (ese script embebe el pixel art de Shared/Assets/TilesetArt.luau en el plugin).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ScriptEditorService = game:GetService("ScriptEditorService")
local UserInputService = game:GetService("UserInputService")

local PLUGIN_TITLE = "Editor de mapas RPG"
local WIDGET_ID = "EditorMapasRPG_Dock"
local CELL = 22

local TILE = 3.2 -- studs por tile (RoomTiles.TileStuds)
local TILE_PX = 32 -- pixeles de textura por tile
local PIXELS_PER_STUD = 10 -- 1 px de textura = 0.1 stud
local SPRITE_LIFT = 1 / (2 * math.cos(math.rad(42))) -- igual que WorldService (pitch -42)
local PREVIEW_CENTER = Vector3.new(0, -200, 0)
local PREVIEW_FOLDER_NAME = "MapEditorPreview"
local AUTOSAVE_DELAY = 0.35

local ROOM_ORDER = { "Lobby", "Dungeon" }
local ROOMS = {
	Lobby = { Cols = 22, Rows = 22 },
	Dungeon = { Cols = 20, Rows = 20 },
}

local FLOOR_TILES = {
	Lobby = {
		{ Char = ".", Name = "Pasto", Color = Color3.fromRGB(112, 168, 76), Default = true, Images = { "Grass", "Grass2" } },
		{ Char = "*", Name = "Pasto con flores", Color = Color3.fromRGB(142, 196, 92), Images = { "GrassFlowers" } },
		{ Char = "#", Name = "Adoquin", Color = Color3.fromRGB(128, 134, 148), Images = { "Cobble" } },
	},
	Dungeon = {
		{ Char = "d", Name = "Tierra de cueva", Color = Color3.fromRGB(96, 68, 54), Default = true, Images = { "CaveDirt" } },
		{ Char = "c", Name = "Adoquin oscuro", Color = Color3.fromRGB(72, 76, 92), Images = { "DungeonCobble" } },
		{ Char = "s", Name = "Losas", Color = Color3.fromRGB(116, 128, 152), Images = { "DungeonSlab" } },
	},
}

-- Filas de tiles de cada muro (de arriba hacia abajo, igual que RoomTiles.Walls).
local WALL_ROWS = {
	Lobby = {
		{ "StoneBrickTop", "StoneBrickTop2" },
		{ "StoneBrick", "StoneBrick2" },
		{ "StoneBrickBase", "StoneBrickBase2" },
	},
	Dungeon = {
		{ "DungeonBrickTop", "DungeonBrickTop2" },
		{ "DungeonBrick", "DungeonBrick2" },
		{ "DungeonBrickBase", "DungeonBrickBase2" },
	},
}

-- Misma lista que RoomTiles.Props (Kind, tamano en tiles y una etiqueta corta para el mapa).
local PROPS = {
	{ Kind = "TreeBig", Label = "TB", W = 4, H = 4, Color = Color3.fromRGB(40, 125, 55) },
	{ Kind = "TreeRoundBig", Label = "TR", W = 2, H = 2, Color = Color3.fromRGB(55, 145, 65) },
	{ Kind = "Pine", Label = "Pi", W = 1, H = 2, Color = Color3.fromRGB(25, 95, 35) },
	{ Kind = "TreeSmall", Label = "Ts", W = 1, H = 1, Color = Color3.fromRGB(70, 160, 75) },
	{ Kind = "BigRock", Label = "BR", W = 1, H = 2, Color = Color3.fromRGB(125, 125, 135) },
	{ Kind = "Boulder", Label = "Bo", W = 1, H = 1, Color = Color3.fromRGB(145, 145, 155) },
	{ Kind = "Boulder2", Label = "B2", W = 1, H = 1, Color = Color3.fromRGB(155, 155, 165) },
	{ Kind = "NoticeBoard", Label = "NB", W = 2, H = 1, Color = Color3.fromRGB(155, 105, 55) },
	{ Kind = "Lamp", Label = "La", W = 1, H = 2, Color = Color3.fromRGB(225, 195, 80) },
	{ Kind = "Bucket", Label = "Bk", W = 1, H = 1, Color = Color3.fromRGB(175, 115, 65) },
	{ Kind = "Well", Label = "We", W = 2, H = 1, Color = Color3.fromRGB(105, 140, 175) },
	{ Kind = "Bench", Label = "Be", W = 2, H = 1, Color = Color3.fromRGB(190, 125, 65) },
	{ Kind = "Statue", Label = "St", W = 1, H = 2, Color = Color3.fromRGB(170, 170, 178) },
	{ Kind = "Column", Label = "Co", W = 1, H = 2, Color = Color3.fromRGB(185, 185, 192) },
	{ Kind = "Bush", Label = "Bu", W = 1, H = 1, Color = Color3.fromRGB(85, 155, 75) },
	{ Kind = "Pot", Label = "Po", W = 1, H = 1, Color = Color3.fromRGB(205, 125, 85) },
	{ Kind = "Mushroom", Label = "Mu", W = 1, H = 1, Color = Color3.fromRGB(225, 95, 95) },
	{ Kind = "Shrine", Label = "Sh", W = 1, H = 2, Color = Color3.fromRGB(110, 200, 200) },
	{ Kind = "ArmorStatue", Label = "AS", W = 1, H = 2, Color = Color3.fromRGB(160, 185, 205) },
	{ Kind = "StalagmiteGrey", Label = "Sg", W = 1, H = 2, Color = Color3.fromRGB(130, 130, 142) },
	{ Kind = "StalagmiteBrown", Label = "Sb", W = 1, H = 2, Color = Color3.fromRGB(150, 112, 82) },
	{ Kind = "StalagmitePurple", Label = "Sp", W = 1, H = 2, Color = Color3.fromRGB(150, 112, 172) },
	{ Kind = "RocksGrey", Label = "Rg", W = 1, H = 1, Color = Color3.fromRGB(140, 140, 150) },
	{ Kind = "RocksBrown", Label = "Rb", W = 1, H = 1, Color = Color3.fromRGB(150, 116, 86) },
	{ Kind = "RocksPurple", Label = "Rp", W = 1, H = 1, Color = Color3.fromRGB(150, 120, 172) },
	{ Kind = "RocksWhite", Label = "Rw", W = 1, H = 1, Color = Color3.fromRGB(220, 220, 226) },
	{ Kind = "CrystalBlue", Label = "Cb", W = 1, H = 1, Color = Color3.fromRGB(90, 160, 240) },
	{ Kind = "CrystalBlue2", Label = "C2", W = 1, H = 1, Color = Color3.fromRGB(120, 190, 255) },
	{ Kind = "CrystalPurple", Label = "Cp", W = 1, H = 1, Color = Color3.fromRGB(170, 110, 230) },
	{ Kind = "CrystalPurple2", Label = "C3", W = 1, H = 1, Color = Color3.fromRGB(200, 130, 250) },
	{ Kind = "Ladder", Label = "Ld", W = 1, H = 2, Color = Color3.fromRGB(160, 130, 90) },
}

local PROP_BY_KIND = {}
for _, prop in ipairs(PROPS) do
	PROP_BY_KIND[prop.Kind] = prop
end

local VALID_CHARS = {}
local FLOOR_TILE_BY_CHAR = {}
for roomName, tiles in FLOOR_TILES do
	VALID_CHARS[roomName] = {}
	FLOOR_TILE_BY_CHAR[roomName] = {}
	for _, tile in ipairs(tiles) do
		VALID_CHARS[roomName][tile.Char] = true
		FLOOR_TILE_BY_CHAR[roomName][tile.Char] = tile
	end
end

local COLORS = {
	Bg = Color3.fromRGB(24, 26, 36),
	Panel = Color3.fromRGB(33, 36, 50),
	Panel2 = Color3.fromRGB(45, 49, 66),
	Text = Color3.fromRGB(236, 239, 248),
	Soft = Color3.fromRGB(176, 184, 206),
	Dim = Color3.fromRGB(140, 148, 172),
	Accent = Color3.fromRGB(255, 205, 90),
	Good = Color3.fromRGB(120, 225, 150),
	Warn = Color3.fromRGB(255, 190, 110),
	Bad = Color3.fromRGB(255, 130, 130),
	Save = Color3.fromRGB(240, 184, 64),
	SaveText = Color3.fromRGB(32, 24, 8),
}

-- Marcador que tools/build_plugin.py reemplaza por el modulo TilesetArt de src/
-- (para que la vista previa tenga el pixel art real sin depender de require).
local EMBEDDED_TILESET_ART = nil -- @@EMBED_TILESET_ART@@

local function defaultChar(roomName)
	for _, tile in ipairs(FLOOR_TILES[roomName] or {}) do
		if tile.Default then
			return tile.Char
		end
	end
	return FLOOR_TILES[roomName][1].Char
end

local function tileNameForCell(roomName, row, col, ch)
	local tiles = FLOOR_TILES[roomName]
	if not tiles then
		return nil
	end
	for _, tile in ipairs(tiles) do
		if tile.Char == ch then
			local images = tile.Images
			if images and #images > 1 then
				-- Mismo criterio que TilesetRenderer.composeFloor para alternar variantes.
				local pick = ((row - 1) * 7 + (col - 1) * 13 + math.floor((row - 1) * (col - 1) / 3)) % #images + 1
				return images[pick]
			elseif images and #images == 1 then
				return images[1]
			end
			return nil
		end
	end
	return nil
end

-- ===========================================================================
-- Pixel art embebido (TilesetArt): decodificacion RLE + base64
-- ===========================================================================

local ART_IMAGES = nil
if type(EMBEDDED_TILESET_ART) == "table" and type(EMBEDDED_TILESET_ART.Images) == "table" then
	ART_IMAGES = EMBEDDED_TILESET_ART.Images
end

local base64Values = table.create(256, -1)
do
	local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	for i = 1, #alphabet do
		base64Values[string.byte(alphabet, i)] = i - 1
	end
end

local function decodeBase64(text)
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

local imageCache = {}
local function getArtImage(name)
	local cached = imageCache[name]
	if cached ~= nil then
		return cached or nil
	end
	local art = ART_IMAGES and ART_IMAGES[name]
	if not art then
		imageCache[name] = false
		return nil
	end
	local ok, result = pcall(function()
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
		return { width = art.Width, height = art.Height, pixels = pixels }
	end)
	if ok then
		imageCache[name] = result
		return result
	end
	imageCache[name] = false
	return nil
end

local tilePixelCache = {}
local function getTilePixels(name)
	local cached = tilePixelCache[name]
	if cached ~= nil then
		return cached or nil
	end
	local image = getArtImage(name)
	if not image or image.width ~= TILE_PX or image.height ~= TILE_PX then
		tilePixelCache[name] = false
		return nil
	end
	tilePixelCache[name] = image.pixels
	return image.pixels
end

local wallArtCache = {}
local function getWallArt(roomName)
	local cached = wallArtCache[roomName]
	if cached ~= nil then
		return cached or nil
	end
	local rows = WALL_ROWS[roomName]
	if not ART_IMAGES or not rows then
		wallArtCache[roomName] = false
		return nil
	end
	local ok, result = pcall(function()
		local widthTiles = 0
		for _, row in ipairs(rows) do
			widthTiles = math.max(widthTiles, #row)
		end
		local heightTiles = #rows
		local stripW, stripH = widthTiles * TILE_PX, heightTiles * TILE_PX
		local stripPixels = buffer.create(stripW * stripH * 4)
		for rowIndex, row in ipairs(rows) do
			for colIndex = 0, widthTiles - 1 do
				local tilePixels = getTilePixels(row[(colIndex % #row) + 1])
				if tilePixels then
					for y = 0, TILE_PX - 1 do
						buffer.copy(
							stripPixels,
							(((rowIndex - 1) * TILE_PX + y) * stripW + colIndex * TILE_PX) * 4,
							tilePixels,
							y * TILE_PX * 4,
							TILE_PX * 4
						)
					end
				end
			end
		end
		local capTiles = rows[1]
		local capW, capH = #capTiles * TILE_PX, TILE_PX
		local capPixels = buffer.create(capW * capH * 4)
		for colIndex = 0, #capTiles - 1 do
			local tilePixels = getTilePixels(capTiles[colIndex + 1])
			if tilePixels then
				for y = 0, TILE_PX - 1 do
					buffer.copy(
						capPixels,
						(y * capW + colIndex * TILE_PX) * 4,
						tilePixels,
						y * TILE_PX * 4,
						TILE_PX * 4
					)
				end
			end
		end
		local assetService = game:GetService("AssetService")
		local stripEditable = assetService:CreateEditableImage({ Size = Vector2.new(stripW, stripH) })
		stripEditable:WritePixelsBuffer(Vector2.zero, Vector2.new(stripW, stripH), stripPixels)
		local capEditable = assetService:CreateEditableImage({ Size = Vector2.new(capW, capH) })
		capEditable:WritePixelsBuffer(Vector2.zero, Vector2.new(capW, capH), capPixels)
		return {
			stripEditable = stripEditable,
			stripW = stripW,
			stripH = stripH,
			capEditable = capEditable,
			capW = capW,
			capH = capH,
		}
	end)
	if ok and result then
		wallArtCache[roomName] = result
		return result
	end
	wallArtCache[roomName] = false
	return nil
end

local EMPTY_TILE_BUFFER = buffer.create(TILE_PX * TILE_PX * 4)

-- ===========================================================================
-- Lectura y escritura de ReplicatedStorage.Shared.RoomMaps
-- ===========================================================================

local function getMapsModule()
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	if not shared then
		return nil
	end
	return shared:FindFirstChild("RoomMaps")
end

local function parseMaps(source)
	local floors, props = {}, {}
	local section, room = nil, nil
	for rawLine in (source .. "\n"):gmatch("(.-)\n") do
		local line = rawLine:gsub("\r$", "")
		if line:match("^%s*RoomMaps%.Floors%s*=%s*{") then
			section, room = "Floors", nil
		elseif line:match("^%s*RoomMaps%.Props%s*=%s*{") then
			section, room = "Props", nil
		elseif section then
			if line:match("^}") then
				section, room = nil, nil
			else
				local openName = line:match("^%s*([%a_][%w_]*)%s*=%s*{%s*$")
				if openName then
					room = openName
					floors[room] = floors[room] or {}
					props[room] = props[room] or {}
				elseif line:match("^%s*},?%s*$") then
					room = nil
				elseif room and section == "Floors" then
					local row = line:match('^%s*"([^"]*)"%s*,?%s*$')
					if row then
						table.insert(floors[room], row)
					end
				elseif room and section == "Props" then
					local kind, x, z = line:match('Kind%s*=%s*"([^"]+)"%s*,%s*X%s*=%s*([%-%d%.]+)%s*,%s*Z%s*=%s*([%-%d%.]+)')
					if kind then
						table.insert(props[room], {
							Kind = kind,
							X = tonumber(x) or 0,
							Z = tonumber(z) or 0,
						})
					end
				end
			end
		end
	end
	return floors, props
end

local function formatNum(value)
	return string.format("%.1f", value)
end

local function serializeMaps(floors, props)
	local out = {}
	table.insert(out, '-- Mapa de las salas (piso y props colocados). Lo edita el plugin "Editor de mapas RPG"')
	table.insert(out, "-- dentro de Roblox Studio, o se puede editar a mano como texto.")
	table.insert(out, "-- RoomTiles, WorldService y TilesetRenderer leen estos datos al iniciar Play.")
	table.insert(out, "local RoomMaps = {}")
	table.insert(out, "")
	table.insert(out, "RoomMaps.Floors = {")
	for _, roomName in ipairs(ROOM_ORDER) do
		table.insert(out, string.format("\t%s = {", roomName))
		for _, row in ipairs(floors[roomName] or {}) do
			table.insert(out, string.format('\t\t"%s",', row))
		end
		table.insert(out, "\t},")
	end
	table.insert(out, "}")
	table.insert(out, "")
	table.insert(out, "RoomMaps.Props = {")
	for _, roomName in ipairs(ROOM_ORDER) do
		table.insert(out, string.format("\t%s = {", roomName))
		for _, prop in ipairs(props[roomName] or {}) do
			table.insert(out, string.format(
				'\t\t{ Kind = "%s", X = %s, Z = %s },',
				prop.Kind,
				formatNum(prop.X),
				formatNum(prop.Z)
			))
		end
		table.insert(out, "\t},")
	end
	table.insert(out, "}")
	table.insert(out, "")
	table.insert(out, "return RoomMaps")
	return table.concat(out, "\n") .. "\n"
end

local function normalizeMaps(floors, props)
	for _, roomName in ipairs(ROOM_ORDER) do
		local info = ROOMS[roomName]
		local def = defaultChar(roomName)
		local rows = floors[roomName]
		if type(rows) ~= "table" then
			rows = {}
			floors[roomName] = rows
		end
		for r = 1, info.Rows do
			local row = rows[r]
			if type(row) ~= "string" then
				row = ""
			end
			if #row < info.Cols then
				row = row .. string.rep(def, info.Cols - #row)
			elseif #row > info.Cols then
				row = row:sub(1, info.Cols)
			end
			rows[r] = row:gsub(".", function(ch)
				if VALID_CHARS[roomName][ch] then
					return ch
				end
				return def
			end)
		end
		for r = #rows, info.Rows + 1, -1 do
			rows[r] = nil
		end
		if type(props[roomName]) ~= "table" then
			props[roomName] = {}
		end
	end
end

local function blankMaps()
	local floors, props = {}, {}
	for _, roomName in ipairs(ROOM_ORDER) do
		local info = ROOMS[roomName]
		local def = defaultChar(roomName)
		local rows = {}
		for r = 1, info.Rows do
			rows[r] = string.rep(def, info.Cols)
		end
		floors[roomName] = rows
		props[roomName] = {}
	end
	return floors, props
end

-- ===========================================================================
-- Estado y interfaz
-- ===========================================================================

local widget
local statusLabel
local hintLabel
local paletteHolder
local gridHolder
local gridArea
local floorTab
local propsTab
local root
local roomButtons = {}
local floorPaletteButtons = {}
local propPaletteButtons = {}
local cellFrames = {}
local paintingButton = nil
local painting3D = nil
local last3DCell = nil
local mouseOverGui = false

local state = {
	room = "Lobby",
	mode = "floor", -- "floor" | "props"
	floorTile = defaultChar("Lobby"),
	propKind = "TreeBig",
	floors = {},
	props = {},
	dirty = false,
	lastEditClock = 0,
}

local preview = {
	folder = nil,
	room = nil,
	floorPart = nil,
	floorEditable = nil,
	floorBuffer = nil,
	cols = 0,
	rows = 0,
	propsHolder = nil,
}

-- Se asignan mas abajo (seccion de vista previa 3D).
local buildPreview
local destroyPreview
local writeTileToPreview
local refreshPreviewProps
local focusPreviewCamera

local function addCorner(gui, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = gui
	return corner
end

local function setSelected(button, selected)
	local stroke = button:FindFirstChild("SelectedStroke")
	if not stroke then
		stroke = Instance.new("UIStroke")
		stroke.Name = "SelectedStroke"
		stroke.Thickness = 2
		stroke.Color = COLORS.Accent
		stroke.Parent = button
	end
	stroke.Enabled = selected
end

local function newButton(props)
	local button = Instance.new("TextButton")
	button.AutoButtonColor = false
	button.BorderSizePixel = 0
	button.BackgroundColor3 = COLORS.Panel2
	button.TextColor3 = COLORS.Text
	button.Font = Enum.Font.GothamBold
	button.TextSize = 13
	for key, value in props do
		if key ~= "Parent" then
			button[key] = value
		end
	end
	addCorner(button, 6)
	if props.Parent then
		button.Parent = props.Parent
	end
	return button
end

local function setStatus(text, color)
	if statusLabel then
		statusLabel.Text = text
		statusLabel.TextColor3 = color or COLORS.Soft
	end
end

local function updateStatus()
	if state.dirty then
		setStatus("Guardando cambios en Shared.RoomMaps...", COLORS.Warn)
	else
		setStatus("Mapa cargado y guardado en Shared.RoomMaps. Arriba de la grilla = Norte. Apreta Play para verlo en el juego.", COLORS.Soft)
	end
end

local function propMarkerAt(roomName, row, col)
	local info = ROOMS[roomName]
	local count = 0
	local firstLabel, firstColor = nil, nil
	for _, prop in ipairs(state.props[roomName] or {}) do
		local pc = math.clamp(math.floor(prop.X) + 1, 1, info.Cols)
		local pr = math.clamp(math.floor(prop.Z) + 1, 1, info.Rows)
		if pc == col and pr == row then
			count += 1
			if not firstLabel then
				local def = PROP_BY_KIND[prop.Kind]
				firstLabel = def and def.Label or string.sub(prop.Kind, 1, 2)
				firstColor = def and def.Color or Color3.fromRGB(190, 120, 60)
			end
		end
	end
	if count == 0 then
		return nil, nil
	end
	local text = firstLabel
	if count > 1 then
		text = firstLabel .. "+" .. tostring(count - 1)
	end
	return text, firstColor
end

local function refreshCell(row, col)
	local cellRow = cellFrames[row]
	local cell = cellRow and cellRow[col]
	if not cell then
		return
	end
	local rowText = (state.floors[state.room] and state.floors[state.room][row]) or ""
	local ch = string.sub(rowText, col, col)
	local tile = FLOOR_TILE_BY_CHAR[state.room][ch]
	local bg = tile and tile.Color or Color3.fromRGB(60, 62, 74)
	local label, propColor = propMarkerAt(state.room, row, col)
	if label then
		cell.BackgroundColor3 = propColor or bg
		cell.Text = label
	else
		cell.BackgroundColor3 = bg
		cell.Text = ""
	end
end

local function refreshAllCells()
	local info = ROOMS[state.room]
	for r = 1, info.Rows do
		for c = 1, info.Cols do
			refreshCell(r, c)
		end
	end
end

local function paintCell(row, col, button)
	local floors = state.floors[state.room]
	if not floors then
		return
	end
	local ch = state.floorTile
	if button == "right" then
		ch = defaultChar(state.room)
	end
	local current = floors[row]
	if not current then
		return
	end
	if string.sub(current, col, col) == ch then
		return
	end
	floors[row] = string.sub(current, 1, col - 1) .. ch .. string.sub(current, col + 1)
	state.dirty = true
	state.lastEditClock = os.clock()
	refreshCell(row, col)
	updateStatus()
	if preview.room == state.room then
		writeTileToPreview(row, col)
	end
end

local function placeProp(row, col)
	local list = state.props[state.room]
	if not list then
		return
	end
	table.insert(list, { Kind = state.propKind, X = col - 0.5, Z = row - 0.5 })
	state.dirty = true
	state.lastEditClock = os.clock()
	refreshCell(row, col)
	updateStatus()
	if preview.room == state.room then
		refreshPreviewProps()
	end
end

local function removePropAt(row, col)
	local list = state.props[state.room]
	if not list then
		return
	end
	local info = ROOMS[state.room]
	for i = #list, 1, -1 do
		local prop = list[i]
		local pc = math.clamp(math.floor(prop.X) + 1, 1, info.Cols)
		local pr = math.clamp(math.floor(prop.Z) + 1, 1, info.Rows)
		if pc == col and pr == row then
			table.remove(list, i)
			state.dirty = true
			state.lastEditClock = os.clock()
			refreshCell(row, col)
			updateStatus()
			if preview.room == state.room then
				refreshPreviewProps()
			end
			return
		end
	end
end

local function applyCell(row, col, button)
	if state.mode == "floor" then
		paintCell(row, col, button)
	elseif button == "right" then
		removePropAt(row, col)
	else
		placeProp(row, col)
	end
end

local function saveMaps(auto)
	local module = getMapsModule()
	if not module then
		local shared = ReplicatedStorage:FindFirstChild("Shared")
		if not shared then
			state.dirty = false
			setStatus("No existe ReplicatedStorage.Shared; no se pudo guardar.", COLORS.Bad)
			return false
		end
		module = Instance.new("ModuleScript")
		module.Name = "RoomMaps"
		module.Parent = shared
	end

	local source = serializeMaps(state.floors, state.props)
	local ok, err = pcall(function()
		module.Source = source
	end)
	if not ok then
		local ok2, err2 = pcall(function()
			ScriptEditorService:UpdateSourceAsync(module, function()
				return source
			end)
		end)
		if not ok2 then
			state.dirty = false
			setStatus("No se pudo guardar en Shared.RoomMaps: " .. tostring(err) .. " / " .. tostring(err2), COLORS.Bad)
			return false
		end
	end
	state.dirty = false
	if auto then
		setStatus("Guardado automatico en Shared.RoomMaps. Apreta Play para verlo en el juego.", COLORS.Good)
	else
		setStatus("Guardado en Shared.RoomMaps. Apreta Play para verlo en el juego.", COLORS.Good)
	end
	return true
end

local function refreshPaletteSelection()
	for ch, button in floorPaletteButtons do
		setSelected(button, ch == state.floorTile)
	end
	for kind, button in propPaletteButtons do
		setSelected(button, kind == state.propKind)
	end
end

local function rebuildPalette()
	paletteHolder:ClearAllChildren()
	floorPaletteButtons = {}
	propPaletteButtons = {}

	if state.mode == "floor" then
		paletteHolder.Size = UDim2.new(1, -16, 0, 68)
		local layout = Instance.new("UIGridLayout")
		layout.CellSize = UDim2.fromOffset(150, 30)
		layout.CellPadding = UDim2.fromOffset(4, 4)
		layout.FillDirection = Enum.FillDirection.Horizontal
		layout.FillDirectionMaxCells = 2
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = paletteHolder

		for index, tile in ipairs(FLOOR_TILES[state.room]) do
			local button = newButton({
				LayoutOrder = index,
				Size = UDim2.fromOffset(150, 30),
				Text = "     " .. tile.Name .. " [" .. tile.Char .. "]",
				TextXAlignment = Enum.TextXAlignment.Left,
				TextSize = 11,
				Parent = paletteHolder,
			})
			local swatch = Instance.new("Frame")
			swatch.Size = UDim2.fromOffset(14, 14)
			swatch.Position = UDim2.fromOffset(6, 8)
			swatch.BackgroundColor3 = tile.Color
			swatch.BorderSizePixel = 0
			swatch.Parent = button
			addCorner(swatch, 3)
			floorPaletteButtons[tile.Char] = button
			button.Activated:Connect(function()
				state.floorTile = tile.Char
				refreshPaletteSelection()
			end)
		end
		refreshPaletteSelection()
	else
		paletteHolder.Size = UDim2.new(1, -16, 0, 128)
		local scroller = Instance.new("ScrollingFrame")
		scroller.Name = "PropsList"
		scroller.Size = UDim2.fromScale(1, 1)
		scroller.BackgroundColor3 = COLORS.Panel
		scroller.BorderSizePixel = 0
		scroller.ScrollBarThickness = 6
		scroller.ScrollBarImageColor3 = COLORS.Panel2
		scroller.AutomaticCanvasSize = Enum.AutomaticSize.Y
		scroller.CanvasSize = UDim2.new(0, 0, 0, 0)
		scroller.Parent = paletteHolder
		addCorner(scroller, 8)

		local grid = Instance.new("UIGridLayout")
		grid.CellSize = UDim2.fromOffset(150, 24)
		grid.CellPadding = UDim2.fromOffset(4, 4)
		grid.FillDirection = Enum.FillDirection.Horizontal
		grid.FillDirectionMaxCells = 2
		grid.HorizontalAlignment = Enum.HorizontalAlignment.Left
		grid.SortOrder = Enum.SortOrder.LayoutOrder
		grid.Parent = scroller

		for index, prop in ipairs(PROPS) do
			local button = newButton({
				LayoutOrder = index,
				Size = UDim2.fromOffset(150, 24),
				Text = "     " .. prop.Label .. "  " .. prop.Kind,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextSize = 11,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Parent = scroller,
			})
			local bar = Instance.new("Frame")
			bar.Size = UDim2.fromOffset(4, 16)
			bar.Position = UDim2.fromOffset(4, 4)
			bar.BackgroundColor3 = prop.Color
			bar.BorderSizePixel = 0
			bar.Parent = button
			addCorner(bar, 2)
			propPaletteButtons[prop.Kind] = button
			button.Activated:Connect(function()
				state.propKind = prop.Kind
				refreshPaletteSelection()
			end)
		end
		refreshPaletteSelection()
	end
end

local function rebuildGrid()
	local info = ROOMS[state.room]
	local width, height = info.Cols * CELL, info.Rows * CELL
	gridArea.CanvasSize = UDim2.fromOffset(width + 8, height + 8)
	gridArea.Size = UDim2.new(1, -16, 0, math.min(height + 8, 304))
	gridHolder.Size = UDim2.fromOffset(width, height)
	gridHolder:ClearAllChildren()
	cellFrames = {}

	for r = 1, info.Rows do
		cellFrames[r] = {}
		for c = 1, info.Cols do
			local cell = Instance.new("TextButton")
			cell.Name = string.format("C%d_%d", r, c)
			cell.AutoButtonColor = false
			cell.BorderSizePixel = 0
			cell.Size = UDim2.fromOffset(CELL - 1, CELL - 1)
			cell.Position = UDim2.fromOffset((c - 1) * CELL, (r - 1) * CELL)
			cell.BackgroundColor3 = Color3.fromRGB(60, 62, 74)
			cell.Text = ""
			cell.TextSize = 9
			cell.Font = Enum.Font.GothamBold
			cell.TextColor3 = Color3.fromRGB(255, 255, 255)
			cell.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
			cell.TextStrokeTransparency = 0.35
			cell.Parent = gridHolder
			cellFrames[r][c] = cell

			cell.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 then
					if state.mode == "floor" then
						paintingButton = "left"
					else
						paintingButton = nil
					end
					applyCell(r, c, "left")
				elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
					if state.mode == "floor" then
						paintingButton = "right"
					else
						paintingButton = nil
					end
					applyCell(r, c, "right")
				end
			end)

			cell.MouseEnter:Connect(function()
				if paintingButton then
					applyCell(r, c, paintingButton)
				end
			end)
		end
	end
	refreshAllCells()
end

local function updateRoomButtons()
	for roomName, button in roomButtons do
		setSelected(button, roomName == state.room)
	end
end

local function updateModeButtons()
	if not floorTab then
		return
	end
	setSelected(floorTab, state.mode == "floor")
	setSelected(propsTab, state.mode == "props")
	floorTab.BackgroundColor3 = state.mode == "floor" and Color3.fromRGB(58, 62, 84) or COLORS.Panel2
	propsTab.BackgroundColor3 = state.mode == "props" and Color3.fromRGB(58, 62, 84) or COLORS.Panel2
end

local function updateHint()
	if not hintLabel then
		return
	end
	if state.mode == "floor" then
		hintLabel.Text = "Pincel de piso: elegi un tile arriba y hace clic o arrastra sobre la grilla o sobre el piso 3D. Clic derecho pinta el tile por defecto."
	else
		hintLabel.Text = "Props: elegi uno arriba y hace clic izquierdo en una celda (grilla o piso 3D) para colocarlo. Clic derecho sobre una celda quita el ultimo prop que tenga."
	end
end

local function refreshEverything()
	updateRoomButtons()
	updateModeButtons()
	rebuildPalette()
	rebuildGrid()
	updateHint()
	updateStatus()
end

local function loadFromStudio(showMessage)
	local module = getMapsModule()
	local floors, props
	if module then
		local ok, parsedFloors, parsedProps = pcall(function()
			return parseMaps(module.Source or "")
		end)
		if not ok then
			setStatus("Error al leer Shared.RoomMaps: " .. tostring(parsedFloors), COLORS.Bad)
			floors, props = blankMaps()
		else
			floors, props = parsedFloors, parsedProps
			normalizeMaps(floors, props)
		end
	else
		floors, props = blankMaps()
	end
	state.floors = floors
	state.props = props
	state.dirty = false
	refreshEverything()
	if widget and widget.Enabled then
		buildPreview()
	end
	if not module then
		setStatus("No se encontro Shared.RoomMaps: se creara al guardar.", COLORS.Warn)
	elseif showMessage then
		setStatus("Mapa recargado desde Studio.", COLORS.Soft)
	end
end

local function switchRoom(roomName)
	if not ROOMS[roomName] then
		return
	end
	if state.dirty then
		saveMaps(true)
	end
	state.room = roomName
	if not VALID_CHARS[roomName][state.floorTile] then
		state.floorTile = defaultChar(roomName)
	end
	refreshEverything()
	if widget and widget.Enabled then
		buildPreview()
		focusPreviewCamera()
	end
end

local function setMode(mode)
	state.mode = mode
	refreshEverything()
end

-- ===========================================================================
-- Vista previa 3D en vivo (pixel art real con EditableImage + Texture)
-- ===========================================================================

local function removePreviewFolders()
	for _, child in ipairs(workspace:GetChildren()) do
		if child.Name == PREVIEW_FOLDER_NAME or string.match(child.Name, "^" .. PREVIEW_FOLDER_NAME .. "%d+$") then
			child:Destroy()
		end
	end
end

destroyPreview = function()
	removePreviewFolders()
	preview.folder = nil
	preview.room = nil
	preview.floorPart = nil
	preview.floorEditable = nil
	preview.floorBuffer = nil
	preview.propsHolder = nil
	painting3D = nil
	last3DCell = nil
end

refreshPreviewProps = function()
	if not preview.propsHolder or not preview.room then
		return
	end
	for _, child in ipairs(preview.propsHolder:GetChildren()) do
		child:Destroy()
	end
	local roomName = preview.room
	local info = ROOMS[roomName]
	local half = info.Cols * TILE * 0.5
	for _, prop in ipairs(state.props[roomName] or {}) do
		local def = PROP_BY_KIND[prop.Kind]
		local image = getArtImage(prop.Kind)
		if def and image then
			-- Una EditableImage propia por prop (compartirla entre varios billboards en
			-- modo Edit hace que Studio dibuje damero en los pixeles transparentes).
			local okEd, editable = pcall(function()
				local assetService = game:GetService("AssetService")
				local ed = assetService:CreateEditableImage({ Size = Vector2.new(image.width, image.height) })
				ed:WritePixelsBuffer(Vector2.zero, Vector2.new(image.width, image.height), image.pixels)
				return ed
			end)
			if okEd and editable then
				local anchor = Instance.new("Part")
				anchor.Name = "Prop_" .. prop.Kind
				anchor.Anchored = true
				anchor.CanCollide = false
				anchor.CanQuery = false
				anchor.CanTouch = false
				anchor.CastShadow = false
				anchor.Locked = true
				anchor.Transparency = 1
				anchor.Size = Vector3.new(0.2, 0.2, 0.2)
				anchor.CFrame = CFrame.new(
					PREVIEW_CENTER.X - half + prop.X * TILE,
					PREVIEW_CENTER.Y + def.H * TILE * SPRITE_LIFT,
					PREVIEW_CENTER.Z - half + prop.Z * TILE
				)
				anchor.Parent = preview.propsHolder

				local billboard = Instance.new("BillboardGui")
				billboard.Name = "Sprite"
				billboard.Size = UDim2.fromScale(image.width / PIXELS_PER_STUD, image.height / PIXELS_PER_STUD)
				billboard.AlwaysOnTop = false
				billboard.MaxDistance = 500
				billboard.LightInfluence = 0
				billboard.Adornee = anchor
				billboard.Parent = anchor

				local label = Instance.new("ImageLabel")
				label.Name = "Pixels"
				label.BackgroundTransparency = 1
				label.BorderSizePixel = 0
				label.Size = UDim2.fromScale(1, 1)
				label.Position = UDim2.fromScale(0, 0)
				label.ImageContent = Content.fromObject(editable)
				label.ResampleMode = Enum.ResamplerMode.Pixelated
				label.Parent = billboard
			end
		end
	end
end

writeTileToPreview = function(row, col)
	if not preview.floorBuffer or not preview.floorEditable or not preview.room then
		return
	end
	local roomName = preview.room
	local info = ROOMS[roomName]
	local widthPx = info.Cols * TILE_PX
	local rowText = (state.floors[roomName] and state.floors[roomName][row]) or ""
	local ch = string.sub(rowText, col, col)
	local tileName = tileNameForCell(roomName, row, col, ch)
	local pixels = tileName and getTilePixels(tileName) or nil
	local src = pixels or EMPTY_TILE_BUFFER
	local ox, oy = (col - 1) * TILE_PX, (row - 1) * TILE_PX
	for y = 0, TILE_PX - 1 do
		buffer.copy(
			preview.floorBuffer,
			((oy + y) * widthPx + ox) * 4,
			src,
			y * TILE_PX * 4,
			TILE_PX * 4
		)
	end
	pcall(function()
		preview.floorEditable:WritePixelsBuffer(Vector2.new(ox, oy), Vector2.new(TILE_PX, TILE_PX), src)
	end)
end

buildPreview = function()
	destroyPreview()
	local roomName = state.room
	local info = ROOMS[roomName]
	local cols, rows = info.Cols, info.Rows
	local size = cols * TILE
	local half = size * 0.5

	local folder = Instance.new("Folder")
	folder.Name = PREVIEW_FOLDER_NAME
	folder.Archivable = false
	folder.Parent = workspace
	preview.folder = folder
	preview.room = roomName
	preview.cols = cols
	preview.rows = rows

	-- Piso: Part con Texture que cubre toda la cara superior (igual que en el juego).
	local floorPart = Instance.new("Part")
	floorPart.Name = "PreviewFloor"
	floorPart.Anchored = true
	floorPart.CanCollide = false
	floorPart.CanTouch = false
	floorPart.CanQuery = true
	floorPart.CastShadow = false
	floorPart.Locked = true
	floorPart.Size = Vector3.new(size, 1, size)
	floorPart.CFrame = CFrame.new(PREVIEW_CENTER + Vector3.new(0, -0.5, 0))
	floorPart.Color = Color3.fromRGB(26, 26, 34)
	floorPart.Material = Enum.Material.SmoothPlastic
	floorPart.TopSurface = Enum.SurfaceType.Smooth
	floorPart.BottomSurface = Enum.SurfaceType.Smooth
	floorPart.Parent = folder
	preview.floorPart = floorPart

	local editableOk = false
	if ART_IMAGES then
		local widthPx, heightPx = cols * TILE_PX, rows * TILE_PX
		local floorBuffer = buffer.create(widthPx * heightPx * 4)
		for r = 1, rows do
			local rowText = (state.floors[roomName] and state.floors[roomName][r]) or ""
			for c = 1, cols do
				local ch = string.sub(rowText, c, c)
				local tileName = tileNameForCell(roomName, r, c, ch)
				local pixels = tileName and getTilePixels(tileName) or nil
				local src = pixels or EMPTY_TILE_BUFFER
				for y = 0, TILE_PX - 1 do
					buffer.copy(
						floorBuffer,
						(((r - 1) * TILE_PX + y) * widthPx + (c - 1) * TILE_PX) * 4,
						src,
						y * TILE_PX * 4,
						TILE_PX * 4
					)
				end
			end
		end
		local okEditable, editable = pcall(function()
			local assetService = game:GetService("AssetService")
			local ed = assetService:CreateEditableImage({ Size = Vector2.new(widthPx, heightPx) })
			ed:WritePixelsBuffer(Vector2.zero, Vector2.new(widthPx, heightPx), floorBuffer)
			return ed
		end)
		if okEditable and editable then
			preview.floorBuffer = floorBuffer
			preview.floorEditable = editable
			local texture = Instance.new("Texture")
			texture.Name = "PreviewFloorTexture"
			texture.Face = Enum.NormalId.Top
			texture.TextureContent = Content.fromObject(editable)
			texture.StudsPerTileU = size
			texture.StudsPerTileV = size
			texture.Parent = floorPart
			editableOk = true
		end
	end
	if not editableOk then
		local tile = FLOOR_TILES[roomName][1]
		floorPart.Color = tile and tile.Color or Color3.fromRGB(26, 26, 34)
	end

	-- Muros alrededor del piso (misma geometria que WorldService).
	local wallHeight = 3 * TILE
	local thickness = TILE
	local wallLength = size + 2 * thickness
	local wallArt = getWallArt(roomName)
	local wallColor = Color3.fromRGB(40, 40, 56)

	local function makeWall(wallName, wallSize, position)
		local wall = Instance.new("Part")
		wall.Name = wallName
		wall.Anchored = true
		wall.CanCollide = false
		wall.CanTouch = false
		wall.CanQuery = false
		wall.CastShadow = false
		wall.Locked = true
		wall.Size = wallSize
		wall.CFrame = CFrame.new(position)
		wall.Color = wallColor
		wall.Material = Enum.Material.Slate
		wall.TopSurface = Enum.SurfaceType.Smooth
		wall.BottomSurface = Enum.SurfaceType.Smooth
		wall.Parent = folder
		if wallArt then
			for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right }) do
				local tex = Instance.new("Texture")
				tex.Face = face
				tex.TextureContent = Content.fromObject(wallArt.stripEditable)
				tex.StudsPerTileU = wallArt.stripW / PIXELS_PER_STUD
				tex.StudsPerTileV = wallArt.stripH / PIXELS_PER_STUD
				tex.Parent = wall
			end
			local cap = Instance.new("Texture")
			cap.Face = Enum.NormalId.Top
			cap.TextureContent = Content.fromObject(wallArt.capEditable)
			cap.StudsPerTileU = wallArt.capW / PIXELS_PER_STUD
			cap.StudsPerTileV = wallArt.capH / PIXELS_PER_STUD
			cap.Parent = wall
		end
		return wall
	end

	makeWall("WallNorth", Vector3.new(wallLength, wallHeight, thickness), PREVIEW_CENTER + Vector3.new(0, wallHeight * 0.5, -(half + thickness * 0.5)))
	makeWall("WallSouth", Vector3.new(wallLength, wallHeight, thickness), PREVIEW_CENTER + Vector3.new(0, wallHeight * 0.5, half + thickness * 0.5))
	makeWall("WallEast", Vector3.new(thickness, wallHeight, size), PREVIEW_CENTER + Vector3.new(half + thickness * 0.5, wallHeight * 0.5, 0))
	makeWall("WallWest", Vector3.new(thickness, wallHeight, size), PREVIEW_CENTER + Vector3.new(-(half + thickness * 0.5), wallHeight * 0.5, 0))

	-- Props (BillboardGui con el sprite real, tamano fijo en studs como en el juego).
	local holder = Instance.new("Folder")
	holder.Name = "Props"
	holder.Archivable = false
	holder.Parent = folder
	preview.propsHolder = holder
	refreshPreviewProps()
end

focusPreviewCamera = function()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local info = ROOMS[state.room]
	local size = info.Cols * TILE
	local distance = size + 18
	local target = PREVIEW_CENTER + Vector3.new(0, 5, 0)
	local rotation = CFrame.Angles(0, math.rad(45), 0) * CFrame.Angles(math.rad(-42), 0, 0)
	pcall(function()
		-- En Studio Edit hace falta Focus ademas de CFrame para que mantenga la orientacion.
		camera.Focus = CFrame.new(target)
		camera.CFrame = CFrame.new(target) * rotation * CFrame.new(0, 0, distance)
	end)
end

local pluginMouse = plugin:GetMouse()

local function getPreviewCellFromMouse()
	if not preview.floorPart or not preview.room or mouseOverGui then
		return nil
	end
	local target = pluginMouse.Target
	if target ~= preview.floorPart then
		return nil
	end
	local hit = pluginMouse.Hit
	if not hit then
		return nil
	end
	local pos = hit.Position
	local roomName = preview.room
	local info = ROOMS[roomName]
	local half = info.Cols * TILE * 0.5
	local localX = pos.X - (PREVIEW_CENTER.X - half)
	local localZ = pos.Z - (PREVIEW_CENTER.Z - half)
	local col = math.floor(localX / TILE) + 1
	local row = math.floor(localZ / TILE) + 1
	if col < 1 or col > info.Cols or row < 1 or row > info.Rows then
		return nil
	end
	return row, col
end

-- ===========================================================================
-- Construccion de la interfaz
-- ===========================================================================

local toolbar = plugin:CreateToolbar(PLUGIN_TITLE)
local toggleButton = toolbar:CreateButton("Editor de mapas", "Abrir o cerrar el editor de mapas (piso y props)", "")

local widgetInfo = DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Right, true, false, 420, 840, 300, 600)
widget = plugin:CreateDockWidgetPluginGui(WIDGET_ID, widgetInfo)
widget.Title = PLUGIN_TITLE
widget.Name = "EditorMapasRPG"

root = Instance.new("Frame")
root.Name = "Root"
root.Size = UDim2.fromScale(1, 1)
root.BackgroundColor3 = COLORS.Bg
root.BorderSizePixel = 0
root.Parent = widget

root.MouseEnter:Connect(function()
	mouseOverGui = true
end)
root.MouseLeave:Connect(function()
	mouseOverGui = false
end)

local scroll = Instance.new("ScrollingFrame")
scroll.Name = "Scroll"
scroll.Size = UDim2.fromScale(1, 1)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 8
scroll.ScrollBarImageColor3 = COLORS.Panel2
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
scroll.Parent = root

local list = Instance.new("UIListLayout")
list.Padding = UDim.new(0, 8)
list.SortOrder = Enum.SortOrder.LayoutOrder
list.HorizontalAlignment = Enum.HorizontalAlignment.Center
list.Parent = scroll

local function addSpacer(order, height)
	local frame = Instance.new("Frame")
	frame.LayoutOrder = order
	frame.Size = UDim2.new(1, -16, 0, height)
	frame.BackgroundTransparency = 1
	frame.Parent = scroll
	return frame
end

addSpacer(0, 4)

-- Fila superior: sala + centrar vista (fila 1); guardar + recargar (fila 2).
local header = Instance.new("Frame")
header.Name = "Header"
header.LayoutOrder = 1
header.Size = UDim2.new(1, -16, 0, 64)
header.BackgroundTransparency = 1
header.Parent = scroll

for index, roomName in ipairs(ROOM_ORDER) do
	local button = newButton({
		Size = UDim2.fromOffset(index == 1 and 72 or 84, 28),
		Position = UDim2.fromOffset(index == 1 and 0 or 76, 0),
		Text = roomName,
		TextSize = 12,
		Parent = header,
	})
	roomButtons[roomName] = button
	button.Activated:Connect(function()
		switchRoom(roomName)
	end)
end

local focusButton = newButton({
	Position = UDim2.fromOffset(164, 0),
	Size = UDim2.fromOffset(106, 28),
	Text = "Centrar vista",
	TextSize = 12,
	Parent = header,
})
focusButton.Activated:Connect(function()
	focusPreviewCamera()
end)

local saveButton = newButton({
	Position = UDim2.fromOffset(0, 32),
	Size = UDim2.fromOffset(150, 28),
	Text = "Guardar ahora",
	BackgroundColor3 = COLORS.Save,
	TextColor3 = COLORS.SaveText,
	TextSize = 13,
	Parent = header,
})
saveButton.Activated:Connect(function()
	saveMaps(false)
end)

local reloadButton = newButton({
	Position = UDim2.fromOffset(156, 32),
	Size = UDim2.fromOffset(100, 28),
	Text = "Recargar",
	TextSize = 12,
	Parent = header,
})
reloadButton.Activated:Connect(function()
	if state.dirty then
		saveMaps(true)
	end
	loadFromStudio(true)
end)

statusLabel = Instance.new("TextLabel")
statusLabel.Name = "Status"
statusLabel.LayoutOrder = 2
statusLabel.Size = UDim2.new(1, -16, 0, 34)
statusLabel.BackgroundTransparency = 1
statusLabel.Font = Enum.Font.GothamMedium
statusLabel.TextSize = 11
statusLabel.TextWrapped = true
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.TextYAlignment = Enum.TextYAlignment.Top
statusLabel.TextColor3 = COLORS.Soft
statusLabel.Text = ""
statusLabel.Parent = scroll

-- Pestanas de modo.
local modeRow = Instance.new("Frame")
modeRow.Name = "ModeRow"
modeRow.LayoutOrder = 3
modeRow.Size = UDim2.new(1, -16, 0, 30)
modeRow.BackgroundTransparency = 1
modeRow.Parent = scroll

floorTab = newButton({
	Size = UDim2.fromOffset(152, 28),
	Position = UDim2.fromOffset(0, 1),
	Text = "Pincel de piso",
	TextSize = 12,
	Parent = modeRow,
})
floorTab.Activated:Connect(function()
	setMode("floor")
end)

propsTab = newButton({
	Size = UDim2.fromOffset(108, 28),
	Position = UDim2.fromOffset(158, 1),
	Text = "Props",
	TextSize = 12,
	Parent = modeRow,
})
propsTab.Activated:Connect(function()
	setMode("props")
end)

-- Paleta (se reconstruye segun sala y modo).
paletteHolder = Instance.new("Frame")
paletteHolder.Name = "Palette"
paletteHolder.LayoutOrder = 4
paletteHolder.Size = UDim2.new(1, -16, 0, 68)
paletteHolder.BackgroundTransparency = 1
paletteHolder.Parent = scroll

hintLabel = Instance.new("TextLabel")
hintLabel.Name = "Hint"
hintLabel.LayoutOrder = 5
hintLabel.Size = UDim2.new(1, -16, 0, 54)
hintLabel.BackgroundTransparency = 1
hintLabel.Font = Enum.Font.GothamMedium
hintLabel.TextSize = 11
hintLabel.TextWrapped = true
hintLabel.TextXAlignment = Enum.TextXAlignment.Left
hintLabel.TextYAlignment = Enum.TextYAlignment.Top
hintLabel.TextColor3 = COLORS.Soft
hintLabel.Text = ""
hintLabel.Parent = scroll

-- Area de la grilla 2D (mini-mapa con scroll propio si el panel es angosto).
gridArea = Instance.new("ScrollingFrame")
gridArea.Name = "GridArea"
gridArea.LayoutOrder = 6
gridArea.Size = UDim2.new(1, -16, 0, 304)
gridArea.BackgroundColor3 = Color3.fromRGB(12, 14, 20)
gridArea.BorderSizePixel = 0
gridArea.ScrollBarThickness = 6
gridArea.ScrollBarImageColor3 = COLORS.Panel2
gridArea.AutomaticCanvasSize = Enum.AutomaticSize.None
gridArea.CanvasSize = UDim2.new(0, 0, 0, 0)
gridArea.ScrollingDirection = Enum.ScrollingDirection.XY
gridArea.Parent = scroll
addCorner(gridArea, 6)

gridHolder = Instance.new("Frame")
gridHolder.Name = "Grid"
gridHolder.Position = UDim2.fromOffset(2, 2)
gridHolder.BackgroundColor3 = Color3.fromRGB(12, 14, 20)
gridHolder.BorderSizePixel = 0
gridHolder.Parent = gridArea

gridHolder.MouseLeave:Connect(function()
	paintingButton = nil
end)

pcall(function()
	pluginMouse.Button1Down:Connect(function()
		if mouseOverGui or not preview.floorPart then
			return
		end
		local row, col = getPreviewCellFromMouse()
		if not row then
			return
		end
		paintingButton = nil
		painting3D = state.mode == "floor" and "left" or nil
		last3DCell = { row, col }
		applyCell(row, col, "left")
	end)
	pluginMouse.Button1Up:Connect(function()
		painting3D = nil
		last3DCell = nil
	end)
	pluginMouse.Button2Down:Connect(function()
		if mouseOverGui or not preview.floorPart then
			return
		end
		local row, col = getPreviewCellFromMouse()
		if not row then
			return
		end
		paintingButton = nil
		painting3D = state.mode == "floor" and "right" or nil
		last3DCell = { row, col }
		applyCell(row, col, "right")
	end)
	pluginMouse.Button2Up:Connect(function()
		painting3D = nil
		last3DCell = nil
	end)
end)

pcall(function()
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.MouseButton2 then
			paintingButton = nil
		end
	end)
end)

-- Bucle: pintado arrastrando en 3D + autoguardado con retraso.
task.spawn(function()
	while true do
		task.wait(0.03)
		if painting3D and preview.floorPart then
			local row, col = getPreviewCellFromMouse()
			if row and (not last3DCell or last3DCell[1] ~= row or last3DCell[2] ~= col) then
				last3DCell = { row, col }
				applyCell(row, col, painting3D)
			end
		end
		if state.dirty and (os.clock() - state.lastEditClock) >= AUTOSAVE_DELAY then
			saveMaps(true)
		end
	end
end)

local footer = Instance.new("TextLabel")
footer.Name = "Footer"
footer.LayoutOrder = 7
footer.Size = UDim2.new(1, -16, 0, 48)
footer.BackgroundTransparency = 1
footer.Font = Enum.Font.GothamMedium
footer.TextSize = 10
footer.TextWrapped = true
footer.TextXAlignment = Enum.TextXAlignment.Left
footer.TextYAlignment = Enum.TextYAlignment.Top
footer.TextColor3 = COLORS.Dim
footer.Text = "La vista 3D es una copia de edicion (se borra al cerrar el panel) y se actualiza al pintar. Guardar escribe en ReplicatedStorage.Shared.RoomMaps; apreta Play para jugar con ese mapa."
footer.Parent = scroll

addSpacer(8, 6)

-- Inicio del plugin.
toggleButton.Click:Connect(function()
	widget.Enabled = not widget.Enabled
end)

widget:GetPropertyChangedSignal("Enabled"):Connect(function()
	if widget.Enabled then
		buildPreview()
		focusPreviewCamera()
	else
		mouseOverGui = false
		destroyPreview()
	end
end)

plugin.Unloading:Connect(function()
	destroyPreview()
end)

loadFromStudio(false)
widget.Enabled = true
buildPreview()
focusPreviewCamera()
