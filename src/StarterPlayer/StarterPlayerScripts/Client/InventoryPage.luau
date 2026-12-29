-- Página de Inventario de la ventana de TAB.
-- Muestra al personaje con sus ranuras de equipo (casco, pechera, pantalones,
-- botas y guantes) y una grilla de 20 huecos. Los objetos llegan del servidor
-- por ItemState; se arrastran desde la grilla a la ranura correspondiente para
-- equiparlos (y de la ranura a la grilla para desequiparlos). Lo equipado se
-- superpone al sprite del personaje en el juego y en la vista previa.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local AssetService = game:GetService("AssetService")

local Items = require(ReplicatedStorage.Shared.Items)
local PlayerSprite = require(ReplicatedStorage.Shared.Assets.PlayerSprite)
local RaceSprites = require(ReplicatedStorage.Shared.Assets.RaceSprites)
local ArmorSprites = require(ReplicatedStorage.Shared.Assets.ArmorSprites)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SpriteRenderer = require(script.Parent.SpriteRenderer)

local ItemActionRemote = Remotes.get("ItemAction")
local ItemStateRemote = Remotes.get("ItemState")
local RaceStateRemote = Remotes.get("RaceState")
local RequestRaceRemote = Remotes.get("RequestRace")

local InventoryPage = {}

local SLOT_COUNT = Items.SlotCount
local CHAR_W = 96
local CHAR_H = 144
local DOLL_W = 240
local DOLL_H = 280

local COLORS = {
	Card = Color3.fromRGB(26, 30, 46),
	CardBorder = Color3.fromRGB(58, 64, 92),
	Slot = Color3.fromRGB(18, 21, 33),
	SlotBorder = Color3.fromRGB(62, 70, 100),
	SlotHover = Color3.fromRGB(255, 205, 100),
	IconBox = Color3.fromRGB(30, 34, 52),
	Text = Color3.fromRGB(235, 238, 250),
	Soft = Color3.fromRGB(175, 184, 206),
	Dim = Color3.fromRGB(120, 128, 152),
	Faint = Color3.fromRGB(72, 80, 106),
}

-- Ranuras de equipo alrededor del personaje (coordenadas dentro del "doll" de 240x280).
local EQUIPMENT_SLOTS = {
	{ Id = "Helmet", Label = "Casco", Position = UDim2.fromOffset(75, 0), Size = UDim2.fromOffset(90, 48) },
	{ Id = "Gloves", Label = "Guantes", Position = UDim2.fromOffset(0, 128), Size = UDim2.fromOffset(70, 50) },
	{ Id = "Chest", Label = "Pechera", Position = UDim2.fromOffset(170, 88), Size = UDim2.fromOffset(70, 50) },
	{ Id = "Pants", Label = "Pantalones", Position = UDim2.fromOffset(170, 148), Size = UDim2.fromOffset(70, 50) },
	{ Id = "Boots", Label = "Botas", Position = UDim2.fromOffset(75, 232), Size = UDim2.fromOffset(90, 48) },
}

-- Estado local (se actualiza con ItemState del servidor).
local inventoryItems: { any } = {}
local equipmentItems: { [string]: any } = {}
local currentRaceId = "Humano"

local page: Frame
local rootGui: ScreenGui? = nil
local counterLabel: TextLabel
local hintLabel: TextLabel
local inventoryCard: Frame
local previewState: any = nil
local armorCanvas: Frame
local itemSlots: { any } = {}
local equipSlots: { [string]: any } = {}

local iconCache: { [any]: any } = {}
local drag: any = nil
local ghost: ImageLabel? = nil
local dragGone = false

local function colorToU32(color: Color3): number
	local r = math.floor(color.R * 255 + 0.5)
	local g = math.floor(color.G * 255 + 0.5)
	local b = math.floor(color.B * 255 + 0.5)
	return r + g * 256 + b * 65536 + 255 * 16777216
end

local function getMouseGuiPosition(): Vector2
	return UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
end

local function pointInRect(point: Vector2, position: Vector2, size: Vector2): boolean
	return point.X >= position.X and point.X <= position.X + size.X
		and point.Y >= position.Y and point.Y <= position.Y + size.Y
end

local function getItemSprite(itemId: string?): any
	local def = Items.get(itemId)
	if not def or type(def.Sprite) ~= "string" then
		return nil, nil
	end
	return def, ArmorSprites.Sprites[def.Sprite]
end

-- Crea (y cachea) la imagen editable del icono de un objeto a partir de sus filas.
local function getItemIconEditable(sprite: any): any
	local cached = iconCache[sprite]
	if cached ~= nil then
		return cached or nil
	end
	local icon = sprite.Icon
	if not icon then
		iconCache[sprite] = false
		return nil
	end
	local width, height = icon.Width, icon.Height
	local ok, editable = pcall(function()
		return AssetService:CreateEditableImage({ Size = Vector2.new(width, height) })
	end)
	if not ok or not editable then
		iconCache[sprite] = false
		return nil
	end
	local buf = buffer.create(width * height * 4)
	local firstByte = string.byte("a")
	for y = 0, height - 1 do
		local row = icon.Rows[y + 1] or ""
		for x = 0, width - 1 do
			local ch = string.sub(row, x + 1, x + 1)
			local colorU32 = 0
			if ch ~= "." and ch ~= "" then
				local color3 = sprite.Palette[string.byte(ch) - firstByte + 1]
				if color3 then
					colorU32 = colorToU32(color3)
				end
			end
			buffer.writeu32(buf, (y * width + x) * 4, colorU32)
		end
	end
	editable:WritePixelsBuffer(Vector2.zero, Vector2.new(width, height), buf)
	iconCache[sprite] = editable
	return editable
end

local function addCorner(parent: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function addStroke(parent: Instance, color: Color3, thickness: number, transparency: number): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = transparency
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

local function newText(props: { [string]: any }): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.TextColor3 = COLORS.Text
	label.Font = Enum.Font.GothamMedium
	label.TextSize = 13
	label.TextWrapped = true
	local parent = props.Parent
	for key, value in props do
		if key ~= "Parent" then
			(label :: any)[key] = value
		end
	end
	if parent then
		label.Parent = parent
	end
	return label
end

local function makeCard(parent: Instance, name: string, position: UDim2, size: UDim2): Frame
	local card = Instance.new("Frame")
	card.Name = name
	card.Position = position
	card.Size = size
	card.BackgroundColor3 = COLORS.Card
	card.BackgroundTransparency = 0.25
	card.BorderSizePixel = 0
	card.Parent = parent
	addCorner(card, 14)
	addStroke(card, COLORS.CardBorder, 1.5, 0.4)
	return card
end

-- Crea un ImageLabel de icono (sin contenido hasta que se le asigna un objeto).
local function makeIconLabel(parent: Instance, name: string, size: UDim2, zIndex: number): ImageLabel
	local image = Instance.new("ImageLabel")
	image.Name = name
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5, 0.5)
	image.Size = size
	image.BackgroundTransparency = 1
	image.BorderSizePixel = 0
	image.Visible = false
	image.ResampleMode = Enum.ResamplerMode.Pixelated
	image.ZIndex = zIndex
	image.Parent = parent
	return image
end

local function setIconItem(iconLabel: ImageLabel, itemId: string?)
	if not itemId then
		iconLabel.Visible = false
		return
	end
	local _, sprite = getItemSprite(itemId)
	local editable = if sprite then getItemIconEditable(sprite) else nil
	if editable then
		iconLabel.ImageContent = Content.fromObject(editable)
		iconLabel.Visible = true
	else
		iconLabel.Visible = false
	end
end

local function makeDragHitButton(parent: Instance): TextButton
	local hit = Instance.new("TextButton")
	hit.Name = "Hit"
	hit.Size = UDim2.fromScale(1, 1)
	hit.BackgroundTransparency = 1
	hit.BorderSizePixel = 0
	hit.Text = ""
	hit.AutoButtonColor = false
	hit.ZIndex = 8
	hit.Parent = parent
	return hit
end

local function clearDragVisuals()
	for _, rec in pairs(equipSlots) do
		rec.stroke.Color = COLORS.SlotBorder
		rec.stroke.Transparency = 0.15
		rec.stroke.Thickness = 1.5
	end
	if ghost then
		ghost:Destroy()
		ghost = nil
	end
	drag = nil
end

local function refreshEquipHighlight(mousePos: Vector2)
	local hoverSlot: string? = nil
	if drag and drag.from == "inventory" then
		for slotId, rec in pairs(equipSlots) do
			if pointInRect(mousePos, rec.frame.AbsolutePosition, rec.frame.AbsoluteSize) then
				hoverSlot = slotId
				break
			end
		end
	end
	for slotId, rec in pairs(equipSlots) do
		local active = hoverSlot == slotId and drag.def.Slot == slotId
		rec.stroke.Color = if active then COLORS.SlotHover else COLORS.SlotBorder
		rec.stroke.Transparency = if active then 0 else 0.15
		rec.stroke.Thickness = if active then 2.5 else 1.5
	end
end

local function finishDrag(dropPos: Vector2)
	if not drag then
		return
	end
	local current = drag
	clearDragVisuals()
	if not inventoryCard then
		return
	end
	local overEquip: string? = nil
	for slotId, rec in pairs(equipSlots) do
		if pointInRect(dropPos, rec.frame.AbsolutePosition, rec.frame.AbsoluteSize) then
			overEquip = slotId
			break
		end
	end
	local overInventory = pointInRect(dropPos, inventoryCard.AbsolutePosition, inventoryCard.AbsoluteSize)
	if current.from == "inventory" then
		if overEquip and current.def.Slot == overEquip then
			ItemActionRemote:FireServer("equip", { uid = current.item.uid })
		end
	elseif current.from == "equipment" then
		if overInventory or (overEquip and overEquip ~= current.slot) then
			ItemActionRemote:FireServer("unequip", { slot = current.slot })
		end
	end
end

local function beginDrag(item: any, from: string, slotId: string?)
	local def, sprite = getItemSprite(item and item.itemId)
	if not def or not sprite then
		return
	end
	clearDragVisuals()
	drag = {
		item = item,
		from = from,
		slot = slotId,
		def = def,
		sprite = sprite,
	}
	local iconEditable = getItemIconEditable(sprite)
	if rootGui and iconEditable then
		local g = Instance.new("ImageLabel")
		g.Name = "ItemDragGhost"
		g.AnchorPoint = Vector2.new(0.5, 0.5)
		g.Size = UDim2.fromOffset(56, 56)
		g.BackgroundTransparency = 1
		g.BorderSizePixel = 0
		g.ImageContent = Content.fromObject(iconEditable)
		g.ResampleMode = Enum.ResamplerMode.Pixelated
		g.ZIndex = 100
		g.Parent = rootGui
		ghost = g
		local mouse = getMouseGuiPosition()
		g.Position = UDim2.fromOffset(mouse.X, mouse.Y)
	end
	if not dragGone then
		dragGone = true
		UserInputService.InputEnded:Connect(function(input)
			if drag and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
				finishDrag(getMouseGuiPosition())
			end
		end)
		RunService.RenderStepped:Connect(function()
			if drag then
				local mouse = getMouseGuiPosition()
				if ghost then
					ghost.Position = UDim2.fromOffset(mouse.X, mouse.Y)
				end
				refreshEquipHighlight(mouse)
			end
		end)
	end
end

local function makeEquipmentSlot(parent: Instance, def: any): any
	local slot = Instance.new("Frame")
	slot.Name = "Slot_" .. def.Id
	slot.Position = def.Position
	slot.Size = def.Size
	slot.BackgroundColor3 = COLORS.Slot
	slot.BorderSizePixel = 0
	slot.Parent = parent
	addCorner(slot, 8)
	local stroke = addStroke(slot, COLORS.SlotBorder, 1.5, 0.15)

	local box = Instance.new("Frame")
	box.Name = "Icon"
	box.AnchorPoint = Vector2.new(0.5, 0)
	box.Position = UDim2.new(0.5, 0, 0, 5)
	box.Size = UDim2.fromOffset(26, 26)
	box.BackgroundColor3 = COLORS.IconBox
	box.BorderSizePixel = 0
	box.Parent = slot
	addCorner(box, 5)
	addStroke(box, COLORS.SlotBorder, 1, 0.35)

	local iconLabel = makeIconLabel(box, "ItemIcon", UDim2.fromOffset(22, 22), 3)

	newText({
		Name = "Label",
		Position = UDim2.new(0, 2, 1, -17),
		Size = UDim2.new(1, -4, 0, 13),
		Font = Enum.Font.GothamBold,
		TextSize = 8,
		TextColor3 = COLORS.Soft,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextWrapped = false,
		Text = string.upper(def.Label),
		Parent = slot,
	})

	local hit = makeDragHitButton(slot)
	hit.MouseButton1Down:Connect(function()
		local item = equipmentItems[def.Id]
		if item then
			beginDrag(item, "equipment", def.Id)
		end
	end)

	local rec = {
		frame = slot,
		box = box,
		stroke = stroke,
		icon = iconLabel,
		hit = hit,
		label = def.Label,
	}
	equipSlots[def.Id] = rec
	return rec
end

local function makeItemSlot(parent: Instance, index: number): any
	local slot = Instance.new("Frame")
	slot.Name = string.format("ItemSlot_%02d", index)
	slot.LayoutOrder = index
	slot.Size = UDim2.fromOffset(72, 72)
	slot.BackgroundColor3 = COLORS.Slot
	slot.BorderSizePixel = 0
	slot.Parent = parent
	addCorner(slot, 9)
	addStroke(slot, COLORS.SlotBorder, 1.5, 0.2)

	local plus = newText({
		Name = "Plus",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(32, 32),
		Font = Enum.Font.GothamBlack,
		TextSize = 22,
		TextColor3 = COLORS.Faint,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextWrapped = false,
		Text = "+",
		Parent = slot,
	})

	local iconLabel = makeIconLabel(slot, "ItemIcon", UDim2.fromOffset(52, 52), 3)
	iconLabel.Position = UDim2.new(0.5, 0, 0.42, 0)

	local nameLabel = newText({
		Name = "ItemName",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -3),
		Size = UDim2.new(1, -6, 0, 14),
		Font = Enum.Font.GothamBold,
		TextSize = 8,
		TextColor3 = COLORS.Soft,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextWrapped = false,
		Text = "",
		Parent = slot,
	})

	local hit = makeDragHitButton(slot)
	hit.MouseButton1Down:Connect(function()
		local item = inventoryItems[index]
		if item then
			beginDrag(item, "inventory", nil)
		end
	end)

	local rec = {
		frame = slot,
		plus = plus,
		icon = iconLabel,
		name = nameLabel,
		hit = hit,
	}
	itemSlots[index] = rec
	return rec
end

local function clearArmorPreview()
	if not armorCanvas then
		return
	end
	for _, child in ipairs(armorCanvas:GetChildren()) do
		child:Destroy()
	end
end

-- Orden de capas en la vista previa: primero pantalon, luego pechera (la
-- pechera queda por encima si se superponen en la cintura).
local PREVIEW_ARMOR_ORDER = { "Pants", "Chest", "Helmet", "Boots", "Gloves" }

local bodyMaskCache: { [any]: any } = {}
-- Mascara 16x24 de los pixeles opacos de un fotograma del sprite (para pintar
-- la armadura sobre el cuerpo igual que en el juego).
local function getPreviewBodyMask(sprite: any, direction: string, frameIndex: number): { boolean }
	local byDir = bodyMaskCache[sprite]
	if not byDir then
		byDir = {}
		bodyMaskCache[sprite] = byDir
	end
	local byFrame = byDir[direction]
	if not byFrame then
		byFrame = {}
		byDir[direction] = byFrame
	end
	local mask = byFrame[frameIndex]
	if mask then
		return mask
	end
	mask = table.create(16 * 24, false)
	local frames = sprite.Frames[direction]
	local rects = frames and frames[frameIndex + 1]
	if rects then
		local scaleX = sprite.GridWidth / 16
		local scaleY = sprite.GridHeight / 24
		for _, rect in ipairs(rects) do
			local x = math.floor(rect[1] / scaleX + 0.5)
			local y = math.floor(rect[2] / scaleY + 0.5)
			local x2 = math.floor((rect[1] + rect[3]) / scaleX + 0.5)
			local y2 = math.floor((rect[2] + rect[4]) / scaleY + 0.5)
			for yy = math.max(0, y), math.min(23, y2 - 1) do
				for xx = math.max(0, x), math.min(15, x2 - 1) do
					mask[yy * 16 + xx + 1] = true
				end
			end
		end
	end
	byFrame[frameIndex] = mask
	return mask
end

local function drawArmorPreview(armorSprite: any, zIndex: number)
	if not armorSprite or not armorSprite.Layers then
		return
	end
	local rows = armorSprite.Layers.Down
	local palette = armorSprite.Palette
	if not rows or not palette then
		return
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
						local px = Instance.new("Frame")
						px.Name = "ArmorPx"
						px.BorderSizePixel = 0
						px.BackgroundColor3 = color3
						px.Position = UDim2.new(x / 16, 0, y / 24, 0)
						px.Size = UDim2.new(1 / 16, 0, 1 / 24, 0)
						px.ZIndex = zIndex
						px.Parent = armorCanvas
					end
				end
			end
		end
	end
end

local function drawPaintPreview(armorSprite: any, mask: { boolean }, zIndex: number)
	local paint = armorSprite.Paint
	local rows = paint and paint.Textures and paint.Textures.Down
	local palette = armorSprite.Palette
	if not rows or not palette or not rows[1] then
		return
	end
	local y0 = paint.Y0 or 19
	local y1 = paint.Y1 or 22
	local minX, maxX = 99, -1
	for y = y0, y1 do
		for x = 0, 15 do
			if mask[y * 16 + x + 1] then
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
	local tw = #rows[1]
	local th = #rows
	local firstByte = string.byte("a")
	local boxWidth = maxX - minX + 1
	local boxHeight = y1 - y0 + 1
	for y = y0, y1 do
		for x = minX, maxX do
			if mask[y * 16 + x + 1] then
				local tx = math.clamp(math.floor((x - minX) * tw / boxWidth), 0, tw - 1)
				local ty = math.clamp(math.floor((y - y0) * th / boxHeight), 0, th - 1)
				local ch = string.sub(rows[ty + 1] or "", tx + 1, tx + 1)
				if ch ~= "." and ch ~= "" then
					local color3 = palette[string.byte(ch) - firstByte + 1]
					if color3 then
						local px = Instance.new("Frame")
						px.Name = "ArmorPx"
						px.BorderSizePixel = 0
						px.BackgroundColor3 = color3
						px.Position = UDim2.new(x / 16, 0, y / 24, 0)
						px.Size = UDim2.new(1 / 16, 0, 1 / 24, 0)
						px.ZIndex = zIndex
						px.Parent = armorCanvas
					end
				end
			end
		end
	end
end

local function refreshPreview()
	if not previewState then
		return
	end
	local raceSprite = RaceSprites.Sprites[currentRaceId] or PlayerSprite
	SpriteRenderer.drawFrame(previewState, raceSprite, "Down", 0)
	clearArmorPreview()
	local mask = getPreviewBodyMask(raceSprite, "Down", 0)
	for layerIndex, slotId in ipairs(PREVIEW_ARMOR_ORDER) do
		local item = equipmentItems[slotId]
		if item then
			local _, armorSprite = getItemSprite(item.itemId)
			if armorSprite then
				if armorSprite.Paint then
					drawPaintPreview(armorSprite, mask, 3 + layerIndex)
				else
					drawArmorPreview(armorSprite, 3 + layerIndex)
				end
			end
		end
	end
end

local function refreshInventoryUi()
	if counterLabel then
		counterLabel.Text = string.format("%d / %d", #inventoryItems, SLOT_COUNT)
	end
	for index = 1, SLOT_COUNT do
		local rec = itemSlots[index]
		if rec then
			local item = inventoryItems[index]
			if item then
				local def = Items.get(item.itemId)
				setIconItem(rec.icon, item.itemId)
				rec.name.Text = if def then def.Name else tostring(item.itemId)
				rec.plus.Visible = false
				rec.hit.Active = true
			else
				setIconItem(rec.icon, nil)
				rec.name.Text = ""
				rec.plus.Visible = true
				rec.hit.Active = false
			end
		end
	end
	for slotId, rec in pairs(equipSlots) do
		local item = equipmentItems[slotId]
		if item then
			setIconItem(rec.icon, item.itemId)
			local def = Items.get(item.itemId)
			rec.hit.Active = true
			rec.box.BackgroundColor3 = if def and def.Color then Color3.new(
				def.Color.R * 0.35 + 0.10,
				def.Color.G * 0.35 + 0.10,
				def.Color.B * 0.35 + 0.10
			) else COLORS.IconBox
		else
			setIconItem(rec.icon, nil)
			rec.hit.Active = false
			rec.box.BackgroundColor3 = COLORS.IconBox
		end
	end
	if hintLabel then
		if #inventoryItems > 0 then
			hintLabel.Text = "Arrastra un objeto a su ranura para equiparlo. Arrastralo de vuelta para quitarlo."
		else
			hintLabel.Text = "Los objetos que consigas van a aparecer acá. Arrastralos a su ranura para equiparlos."
		end
	end
	refreshPreview()
end

function InventoryPage.create(parent: Instance): Frame
	local newPage = Instance.new("Frame")
	newPage.Name = "InventoryPage"
	newPage.Size = UDim2.fromScale(1, 1)
	newPage.BackgroundTransparency = 1
	newPage.BorderSizePixel = 0
	newPage.Visible = false
	newPage.Parent = parent
	page = newPage
	rootGui = if parent:IsA("ScreenGui") then parent else parent:FindFirstAncestorOfClass("ScreenGui")

	-- Izquierda: personaje + ranuras de equipo.
	local characterCard = makeCard(page, "CharacterCard", UDim2.fromOffset(20, 66), UDim2.new(0.37, -30, 1, -82))
	newText({
		Name = "CharacterTitle",
		Position = UDim2.fromOffset(16, 10),
		Size = UDim2.new(1, -32, 0, 20),
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextColor3 = COLORS.Soft,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = false,
		Text = "PERSONAJE",
		Parent = characterCard,
	})

	local doll = Instance.new("Frame")
	doll.Name = "Doll"
	doll.AnchorPoint = Vector2.new(0.5, 0.5)
	doll.Position = UDim2.new(0.5, 0, 0.5, 10)
	doll.Size = UDim2.fromOffset(DOLL_W, DOLL_H)
	doll.BackgroundTransparency = 1
	doll.Parent = characterCard

	local preview = Instance.new("Frame")
	preview.Name = "CharacterPreview"
	preview.Position = UDim2.fromOffset((DOLL_W - CHAR_W) / 2, 70)
	preview.Size = UDim2.fromOffset(CHAR_W, CHAR_H)
	preview.BackgroundTransparency = 1
	preview.BorderSizePixel = 0
	preview.ZIndex = 1
	preview.Parent = doll

	local canvas = Instance.new("Frame")
	canvas.Name = "SpriteCanvas"
	canvas.Size = UDim2.fromScale(1, 1)
	canvas.BackgroundTransparency = 1
	canvas.BorderSizePixel = 0
	canvas.ZIndex = 1
	canvas.Parent = preview

	previewState = SpriteRenderer.createState(canvas)

	-- Capa de armadura superpuesta a la vista previa.
	armorCanvas = Instance.new("Frame")
	armorCanvas.Name = "ArmorCanvas"
	armorCanvas.Size = UDim2.fromScale(1, 1)
	armorCanvas.BackgroundTransparency = 1
	armorCanvas.BorderSizePixel = 0
	armorCanvas.ZIndex = 2
	armorCanvas.ClipsDescendants = false
	armorCanvas.Parent = preview

	for _, def in ipairs(EQUIPMENT_SLOTS) do
		makeEquipmentSlot(doll, def)
	end

	-- Derecha: huecos para los objetos.
	inventoryCard = makeCard(page, "InventoryCard", UDim2.new(0.37, 10, 0, 66), UDim2.new(0.63, -30, 1, -82))
	newText({
		Name = "InventoryTitle",
		Position = UDim2.fromOffset(20, 14),
		Size = UDim2.new(0.6, 0, 0, 26),
		Font = Enum.Font.GothamBlack,
		TextSize = 20,
		TextColor3 = COLORS.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = false,
		Text = "INVENTARIO",
		Parent = inventoryCard,
	})
	counterLabel = newText({
		Name = "SlotCounter",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -20, 0, 18),
		Size = UDim2.fromOffset(130, 22),
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		TextColor3 = COLORS.Soft,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = false,
		Text = string.format("0 / %d", SLOT_COUNT),
		Parent = inventoryCard,
	})

	local grid = Instance.new("Frame")
	grid.Name = "ItemGrid"
	grid.Position = UDim2.fromOffset(20, 56)
	grid.Size = UDim2.new(1, -40, 1, -104)
	grid.BackgroundTransparency = 1
	grid.Parent = inventoryCard

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.fromOffset(72, 72)
	gridLayout.CellPadding = UDim2.fromOffset(8, 8)
	gridLayout.FillDirection = Enum.FillDirection.Horizontal
	gridLayout.FillDirectionMaxCells = 5
	gridLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = grid

	for index = 1, SLOT_COUNT do
		makeItemSlot(grid, index)
	end

	hintLabel = newText({
		Name = "InventoryHint",
		Position = UDim2.new(0, 20, 1, -34),
		Size = UDim2.new(1, -40, 0, 24),
		Font = Enum.Font.GothamMedium,
		TextSize = 11,
		TextColor3 = COLORS.Dim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = false,
		Text = "Los objetos que consigas van a aparecer acá. Arrastralos a su ranura para equiparlos.",
		Parent = inventoryCard,
	})

	-- Estado del servidor: inventario y equipo.
	ItemStateRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		local newInventory = {}
		if type(payload.inventory) == "table" then
			for index, item in ipairs(payload.inventory) do
				if type(item) == "table" and type(item.itemId) == "string" then
					newInventory[index] = item
				end
			end
		end
		inventoryItems = newInventory
		local newEquipment = {}
		if type(payload.equipment) == "table" then
			for slotId, item in pairs(payload.equipment) do
				if type(item) == "table" and type(item.itemId) == "string" then
					newEquipment[slotId] = item
				end
			end
		end
		equipmentItems = newEquipment
		refreshInventoryUi()
	end)

	-- Raza actual para la vista previa (mismo sprite que en el juego).
	RaceStateRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) == "table" and type(payload.raceId) == "string" then
			if payload.raceId ~= currentRaceId then
				currentRaceId = payload.raceId
				refreshPreview()
			end
		end
	end)

	refreshInventoryUi()
	ItemActionRemote:FireServer("request")
	RequestRaceRemote:FireServer()
	return page
end

return InventoryPage
