-- Página de Inventario de la ventana TAB:
--   - 6 ranuras de equipo (Casco, Pechera, Pantalones, Botas, Guantes y Arma).
--   - Mochila de 20 huecos con arrastrar/soltar Y clic para inspeccionar.
--   - Panel de Estadísticas Reales (Vida, Defensa, Daño, Crítico, CDR, Velocidad, Oro).
--   - Inspector de Objeto con botones de 1 clic: EQUIPAR/QUITAR, FORJAR (+1..+5) y VENDER.
--   - Vista previa 2D en vivo (CharacterRig 2x sub-pixel) con armaduras, arma en mano y giro 4 direcciones.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local AssetService = game:GetService("AssetService")

local Config = require(ReplicatedStorage.Shared.Config)
local Items = require(ReplicatedStorage.Shared.Items)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local Progression = require(ReplicatedStorage.Shared.Progression)
local PlayerSprite = require(ReplicatedStorage.Shared.Assets.PlayerSprite)
local RaceSprites = require(ReplicatedStorage.Shared.Assets.RaceSprites)
local ArmorSprites = require(ReplicatedStorage.Shared.Assets.ArmorSprites)
local WeaponSprites = require(ReplicatedStorage.Shared.Assets.WeaponSprites)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local CharacterRig = require(script.Parent.CharacterRig)

local ItemActionRemote = Remotes.get("ItemAction")
local ItemStateRemote = Remotes.get("ItemState")
local RaceStateRemote = Remotes.get("RaceState")
local ClassStateRemote = Remotes.get("ClassState")
local ProgressStateRemote = Remotes.get("ProgressState")
local StatsStateRemote = Remotes.get("StatsState")
local EconomyStateRemote = Remotes.get("EconomyState")
local RequestRaceRemote = Remotes.get("RequestRace")

local InventoryPage = {}

local SLOT_COUNT = Items.SlotCount
local PREVIEW_BOX_SIZE = 140
local DOLL_W = 246
local DOLL_H = 250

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
	Gold = Color3.fromRGB(255, 202, 76),
	Green = Color3.fromRGB(115, 226, 150),
	Red = Color3.fromRGB(230, 96, 96),
	Blue = Color3.fromRGB(98, 175, 255),
}

local EQUIPMENT_SLOTS = {
	{ Id = "Helmet", Label = "Casco", Position = UDim2.fromOffset(80, 0), Size = UDim2.fromOffset(86, 46) },
	{ Id = "Weapon", Label = "Arma", Position = UDim2.fromOffset(0, 62), Size = UDim2.fromOffset(70, 50) },
	{ Id = "Gloves", Label = "Guantes", Position = UDim2.fromOffset(0, 124), Size = UDim2.fromOffset(70, 50) },
	{ Id = "Chest", Label = "Pechera", Position = UDim2.fromOffset(176, 62), Size = UDim2.fromOffset(70, 50) },
	{ Id = "Pants", Label = "Pantalones", Position = UDim2.fromOffset(176, 124), Size = UDim2.fromOffset(70, 50) },
	{ Id = "Boots", Label = "Botas", Position = UDim2.fromOffset(80, 202), Size = UDim2.fromOffset(86, 46) },
}

local SLOT_LABELS = {
	Helmet = "Casco",
	Chest = "Pechera",
	Pants = "Pantalones",
	Gloves = "Guantes",
	Boots = "Botas",
	Weapon = "Arma",
}

local PREVIEW_DIRECTIONS = { "Down", "Right", "Up", "Left" }
local PREVIEW_ARMOR_ORDER = { "Pants", "Boots", "Chest", "Helmet", "Gloves" }

local inventoryItems: { any } = {}
local equipmentItems: { [string]: any } = {}
local currentRaceId = "Humano"
local currentClassId: string? = nil
local currentSubtypeId: string? = nil
local currentGold = Config.Economy.StartingGold
local currentStats: any = nil
local selectedItemRef: { source: string, uid: number, slot: string? }? = nil
local previewDirIndex = 1

local page: Frame
local rootGui: ScreenGui? = nil
local counterLabel: TextLabel
local statsLabel: TextLabel
local inventoryCard: Frame
local previewRig: any = nil
local itemSlots: { any } = {}
local equipSlots: { [string]: any } = {}

-- Inspector inferior
local inspectorName: TextLabel
local inspectorMeta: TextLabel
local inspectorStats: TextLabel
local equipBtn: TextButton
local forgeBtn: TextButton
local sellBtn: TextButton

local iconCache: { [string]: any } = {}
local drag: any = nil
local ghost: ImageLabel? = nil
local dragGone = false

local function colorToU32(color: Color3): number
	local r = math.floor(math.clamp(color.R, 0, 1) * 255 + 0.5)
	local g = math.floor(math.clamp(color.G, 0, 1) * 255 + 0.5)
	local b = math.floor(math.clamp(color.B, 0, 1) * 255 + 0.5)
	return r + g * 256 + b * 65536 + 255 * 16777216
end

local function tintColor3(c: Color3, tint: Color3): Color3
	local lum = math.clamp(0.299 * c.R + 0.587 * c.G + 0.114 * c.B, 0.12, 1.0)
	local scale = math.clamp(lum * 1.45, 0.18, 1.15)
	return Color3.new(
		math.clamp(tint.R * scale, 0, 1),
		math.clamp(tint.G * scale, 0, 1),
		math.clamp(tint.B * scale, 0, 1)
	)
end

local function getMouseGuiPosition(): Vector2
	return UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
end

local function pointInRect(point: Vector2, position: Vector2, size: Vector2): boolean
	return point.X >= position.X and point.X <= position.X + size.X
		and point.Y >= position.Y and point.Y <= position.Y + size.Y
end

-- Construye un EditableImage desde un bloque Icon 24x24 (soporta Icon.Data compacto o Icon.Rows).
local function buildIconEditableFromAsset(icon: any, palette: { Color3 }, tint: Color3?): any
	if not icon or not palette or (not icon.Data and not icon.Rows) then
		return nil
	end
	local w, h = icon.Width, icon.Height
	local ok, editable = pcall(function()
		return AssetService:CreateEditableImage({ Size = Vector2.new(w, h) })
	end)
	if not ok or not editable then
		return nil
	end
	local buf = buffer.create(w * h * 4)
	local firstByte = string.byte("a")
	local flatData = icon.Data
	for y = 0, h - 1 do
		local row = if not flatData then (icon.Rows[y + 1] or "") else ""
		for x = 0, w - 1 do
			local ch = if flatData
				then string.sub(flatData, y * w + x + 1, y * w + x + 1)
				else string.sub(row, x + 1, x + 1)
			local u32 = 0
			if ch ~= "." and ch ~= "" then
				local c3 = palette[string.byte(ch) - firstByte + 1]
				if c3 then
					if tint then
						c3 = tintColor3(c3, tint)
					end
					u32 = colorToU32(c3)
				end
			end
			buffer.writeu32(buf, (y * w + x) * 4, u32)
		end
	end
	editable:WritePixelsBuffer(Vector2.zero, Vector2.new(w, h), buf)
	return editable
end

-- Crea y cachea el icono EditableImage 24x24 para cualquier armadura o arma.
local function getItemIconEditable(itemId: string?): any
	if type(itemId) ~= "string" then
		return nil
	end
	local cached = iconCache[itemId]
	if cached ~= nil then
		return cached or nil
	end
	local def = Items.get(itemId)
	if not def then
		iconCache[itemId] = false
		return nil
	end

	-- 1) Armadura desde ArmorSprites.luau (24x24, 16 colores)
	if type(def.Sprite) == "string" then
		local sprite = ArmorSprites.Sprites[def.Sprite]
		if sprite and sprite.Icon then
			local editable = buildIconEditableFromAsset(sprite.Icon, sprite.IconPalette or sprite.Palette, def.TintColor)
			if editable then
				iconCache[itemId] = editable
				return editable
			end
		end
	end

	-- 2) Arma desde WeaponSprites.luau (24x24, 16 colores)
	if type(def.WeaponId) == "string" then
		local wSprite = WeaponSprites.Sprites[def.WeaponId]
		if wSprite and wSprite.Icon then
			local editable = buildIconEditableFromAsset(wSprite.Icon, wSprite.IconPalette or wSprite.Palette, nil)
			if editable then
				iconCache[itemId] = editable
				return editable
			end
		end
	end

	iconCache[itemId] = false
	return nil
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
	local editable = getItemIconEditable(itemId)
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

local function findSelectedItem(): (any?, string?, string?)
	if not selectedItemRef then
		return nil, nil, nil
	end
	for _, item in ipairs(inventoryItems) do
		if item.uid == selectedItemRef.uid then
			return item, "inventory", nil
		end
	end
	for slotId, item in pairs(equipmentItems) do
		if item.uid == selectedItemRef.uid then
			return item, "equipment", slotId
		end
	end
	return nil, nil, nil
end

local function formatItemStats(def: any, lvl: number): string
	local stats = Items.computeStats(def, lvl)
	local parts = {}
	if stats.MaxHealth then table.insert(parts, string.format("+%d Vida", stats.MaxHealth)) end
	if stats.Defense then table.insert(parts, string.format("+%d%% Def", math.floor(stats.Defense * 100 + 0.5))) end
	if stats.DamagePct then table.insert(parts, string.format("+%d%% Daño", math.floor(stats.DamagePct * 100 + 0.5))) end
	if stats.CritChance then table.insert(parts, string.format("+%d%% Crít", math.floor(stats.CritChance * 100 + 0.5))) end
	if stats.CooldownReduction then table.insert(parts, string.format("-%d%% Enfr.", math.floor(stats.CooldownReduction * 100 + 0.5))) end
	if stats.MoveSpeedPct then table.insert(parts, string.format("+%d%% Vel.", math.floor(stats.MoveSpeedPct * 100 + 0.5))) end
	return table.concat(parts, "  ·  ")
end

local function refreshInspector()
	if not inspectorName then
		return
	end
	local item, source = findSelectedItem()
	if not item then
		inspectorName.Text = "Selecciona un objeto"
		inspectorName.TextColor3 = COLORS.Soft
		inspectorMeta.Text = "Haz clic en un objeto para equiparlo, forjarlo (+1..+5) o venderlo por Oro."
		inspectorStats.Text = ""
		equipBtn.Visible = false
		forgeBtn.Visible = false
		sellBtn.Visible = false
		return
	end
	local def = Items.get(item.itemId)
	if not def then
		return
	end
	local lvl = item.level or 0
	local rarity = Items.getRarity(def.Rarity)
	local suffix = if lvl > 0 then string.format(" +%d", lvl) else ""
	inspectorName.Text = def.Name .. suffix
	inspectorName.TextColor3 = rarity.Color
	inspectorMeta.Text = string.format("%s · %s · %s", rarity.Name, SLOT_LABELS[def.Slot] or def.Slot, def.Description or "")
	inspectorStats.Text = formatItemStats(def, lvl)

	equipBtn.Visible = true
	if source == "equipment" then
		equipBtn.Text = "QUITAR"
		equipBtn.BackgroundColor3 = Color3.fromRGB(92, 98, 126)
	else
		equipBtn.Text = "EQUIPAR"
		equipBtn.BackgroundColor3 = COLORS.Green
	end

	forgeBtn.Visible = true
	if lvl >= Config.Economy.MaxUpgradeLevel then
		forgeBtn.Text = "FORJA MÁX (+5)"
		forgeBtn.BackgroundColor3 = Color3.fromRGB(58, 62, 82)
	else
		local cost = Items.upgradeCost(def, lvl)
		forgeBtn.Text = string.format("FORJAR +%d (%d ORO)", lvl + 1, cost)
		forgeBtn.BackgroundColor3 = if currentGold >= cost then COLORS.Blue else Color3.fromRGB(58, 62, 82)
	end

	sellBtn.Visible = source == "inventory"
	if sellBtn.Visible then
		local val = Items.sellValue(def, lvl)
		sellBtn.Text = string.format("VENDER (+%d ORO)", val)
		sellBtn.BackgroundColor3 = COLORS.Red
	end
end

local function refreshStatsPanel()
	if not statsLabel then
		return
	end
	if not currentStats then
		statsLabel.Text = string.format("ORO: %s", Progression.formatNumber(currentGold))
		return
	end
	statsLabel.Text = string.format(
		"VIDA: %d  ·  DEF: %d%%  ·  DAÑO: +%d%%\nCRÍT: %d%%  ·  CDR: %d%%  ·  VEL: %d\nORO: %s",
		math.floor(currentStats.maxHealth or 100),
		math.floor((currentStats.defense or 0) * 100 + 0.5),
		math.floor((currentStats.damagePct or 0) * 100 + 0.5),
		math.floor((currentStats.critChance or 0) * 100 + 0.5),
		math.floor((currentStats.cooldownReduction or 0) * 100 + 0.5),
		math.floor(currentStats.moveSpeed or 16),
		Progression.formatNumber(currentGold)
	)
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
	local def = Items.get(item and item.itemId)
	if not def then
		return
	end
	selectedItemRef = { source = from, uid = item.uid, slot = slotId }
	refreshInspector()

	clearDragVisuals()
	drag = {
		item = item,
		from = from,
		slot = slotId,
		def = def,
	}
	local iconEditable = getItemIconEditable(item.itemId)
	if rootGui and iconEditable then
		local g = Instance.new("ImageLabel")
		g.Name = "ItemDragGhost"
		g.AnchorPoint = Vector2.new(0.5, 0.5)
		g.Size = UDim2.fromOffset(48, 48)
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
	slot.ZIndex = 3
	slot.Parent = parent
	addCorner(slot, 8)
	local stroke = addStroke(slot, COLORS.SlotBorder, 1.5, 0.15)

	local box = Instance.new("Frame")
	box.Name = "Icon"
	box.AnchorPoint = Vector2.new(0.5, 0)
	box.Position = UDim2.new(0.5, 0, 0, 3)
	box.Size = UDim2.fromOffset(28, 28)
	box.BackgroundColor3 = COLORS.IconBox
	box.BorderSizePixel = 0
	box.ZIndex = 4
	box.Parent = slot
	addCorner(box, 5)
	addStroke(box, COLORS.SlotBorder, 1, 0.35)

	local iconLabel = makeIconLabel(box, "ItemIcon", UDim2.fromOffset(24, 24), 5)

	local lvlTag = newText({
		Name = "LvlTag",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -2, 0, 1),
		Size = UDim2.fromOffset(24, 12),
		Font = Enum.Font.GothamBlack,
		TextSize = 9,
		TextColor3 = COLORS.Gold,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
		ZIndex = 6,
		Parent = slot,
	})

	newText({
		Name = "Label",
		Position = UDim2.new(0, 2, 1, -14),
		Size = UDim2.new(1, -4, 0, 12),
		Font = Enum.Font.GothamBold,
		TextSize = 8,
		TextColor3 = COLORS.Soft,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextWrapped = false,
		Text = string.upper(def.Label),
		ZIndex = 4,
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
		lvlTag = lvlTag,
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
	slot.Size = UDim2.fromOffset(66, 66)
	slot.BackgroundColor3 = COLORS.Slot
	slot.BorderSizePixel = 0
	slot.Parent = parent
	addCorner(slot, 9)
	local stroke = addStroke(slot, COLORS.SlotBorder, 1.5, 0.2)

	local plus = newText({
		Name = "Plus",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(28, 28),
		Font = Enum.Font.GothamBlack,
		TextSize = 20,
		TextColor3 = COLORS.Faint,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextWrapped = false,
		Text = "+",
		Parent = slot,
	})

	local iconLabel = makeIconLabel(slot, "ItemIcon", UDim2.fromOffset(48, 48), 3)
	iconLabel.Position = UDim2.new(0.5, 0, 0.41, 0)

	local lvlTag = newText({
		Name = "LvlTag",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -3, 0, 2),
		Size = UDim2.fromOffset(24, 12),
		Font = Enum.Font.GothamBlack,
		TextSize = 9,
		TextColor3 = COLORS.Gold,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
		ZIndex = 6,
		Parent = slot,
	})

	local nameLabel = newText({
		Name = "ItemName",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -2),
		Size = UDim2.new(1, -4, 0, 13),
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
		stroke = stroke,
		plus = plus,
		icon = iconLabel,
		lvlTag = lvlTag,
		name = nameLabel,
		hit = hit,
	}
	itemSlots[index] = rec
	return rec
end

local function refreshPreview()
	if not previewRig then
		return
	end
	local raceSprite = RaceSprites.Sprites[currentRaceId] or PlayerSprite
	local armorEntries = {}
	for _, slotId in ipairs(PREVIEW_ARMOR_ORDER) do
		local item = equipmentItems[slotId]
		if item then
			local def = Items.get(item.itemId)
			if def then
				if type(def.Sprite) == "string" and ArmorSprites.Sprites[def.Sprite] then
					table.insert(armorEntries, {
						sprite = ArmorSprites.Sprites[def.Sprite],
						tint = def.TintColor,
						slot = def.Slot,
					})
				elseif type(def.BandPaint) == "table" then
					table.insert(armorEntries, {
						band = def.BandPaint,
						slot = def.Slot,
					})
				end
			end
		end
	end

	local weaponId: string? = nil
	local wItem = equipmentItems.Weapon
	if type(wItem) == "table" and type(wItem.itemId) == "string" then
		local wDef = Items.get(wItem.itemId)
		if wDef and type(wDef.WeaponId) == "string" then
			weaponId = wDef.WeaponId
		end
	end
	if not weaponId then
		weaponId = Weapons.forClass(currentClassId, currentSubtypeId)
	end

	CharacterRig.renderPreview(previewRig, {
		sprite = raceSprite,
		raceId = currentRaceId,
		direction = PREVIEW_DIRECTIONS[previewDirIndex] or "Down",
		frame = 0,
		armorSprites = armorEntries,
		weaponId = weaponId,
	})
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
				local rarity = Items.getRarity(def and def.Rarity)
				setIconItem(rec.icon, item.itemId)
				rec.name.Text = if def then def.Name else tostring(item.itemId)
				rec.lvlTag.Text = if (item.level or 0) > 0 then ("+" .. tostring(item.level)) else ""
				rec.stroke.Color = rarity.Color
				rec.stroke.Transparency = 0.25
				rec.plus.Visible = false
				rec.hit.Active = true
			else
				setIconItem(rec.icon, nil)
				rec.name.Text = ""
				rec.lvlTag.Text = ""
				rec.stroke.Color = COLORS.SlotBorder
				rec.stroke.Transparency = 0.2
				rec.plus.Visible = true
				rec.hit.Active = false
			end
		end
	end
	for slotId, rec in pairs(equipSlots) do
		local item = equipmentItems[slotId]
		if item then
			local def = Items.get(item.itemId)
			local rarity = Items.getRarity(def and def.Rarity)
			setIconItem(rec.icon, item.itemId)
			rec.lvlTag.Text = if (item.level or 0) > 0 then ("+" .. tostring(item.level)) else ""
			rec.hit.Active = true
			rec.box.BackgroundColor3 = Color3.new(
				rarity.Color.R * 0.28 + 0.10,
				rarity.Color.G * 0.28 + 0.10,
				rarity.Color.B * 0.28 + 0.10
			)
		else
			setIconItem(rec.icon, nil)
			rec.lvlTag.Text = ""
			rec.hit.Active = false
			rec.box.BackgroundColor3 = COLORS.IconBox
		end
	end
	refreshPreview()
	refreshInspector()
	refreshStatsPanel()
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

	-- Izquierda: personaje + 6 ranuras de equipo + panel de estadísticas reales.
	local characterCard = makeCard(page, "CharacterCard", UDim2.fromOffset(20, 62), UDim2.new(0.38, -28, 1, -78))
	newText({
		Name = "CharacterTitle",
		Position = UDim2.fromOffset(14, 10),
		Size = UDim2.new(1, -28, 0, 18),
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		TextColor3 = COLORS.Soft,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		Text = "PERSONAJE Y EQUIPO",
		Parent = characterCard,
	})

	local doll = Instance.new("Frame")
	doll.Name = "Doll"
	doll.AnchorPoint = Vector2.new(0.5, 0)
	doll.Position = UDim2.new(0.5, 0, 0, 34)
	doll.Size = UDim2.fromOffset(DOLL_W, DOLL_H)
	doll.BackgroundTransparency = 1
	doll.Parent = characterCard

	local preview = Instance.new("Frame")
	preview.Name = "CharacterPreview"
	preview.Position = UDim2.fromOffset((DOLL_W - PREVIEW_BOX_SIZE) / 2, 44)
	preview.Size = UDim2.fromOffset(PREVIEW_BOX_SIZE, PREVIEW_BOX_SIZE)
	preview.BackgroundTransparency = 1
	preview.BorderSizePixel = 0
	preview.ZIndex = 1
	preview.Parent = doll

	previewRig = CharacterRig.createPreview(preview)

	-- Botón compacto para rotar al personaje y ver armaduras/arma en las 4 direcciones.
	local rotateBtn = Instance.new("TextButton")
	rotateBtn.Name = "RotatePreviewBtn"
	rotateBtn.AnchorPoint = Vector2.new(0.5, 0)
	rotateBtn.Position = UDim2.new(0.5, 0, 0, 182)
	rotateBtn.Size = UDim2.fromOffset(64, 17)
	rotateBtn.BackgroundColor3 = COLORS.IconBox
	rotateBtn.BorderSizePixel = 0
	rotateBtn.Font = Enum.Font.GothamBold
	rotateBtn.TextSize = 9
	rotateBtn.TextColor3 = COLORS.Soft
	rotateBtn.Text = "↻ GIRAR"
	rotateBtn.ZIndex = 5
	rotateBtn.Parent = doll
	addCorner(rotateBtn, 6)
	addStroke(rotateBtn, COLORS.SlotBorder, 1, 0.25)
	rotateBtn.Activated:Connect(function()
		previewDirIndex = (previewDirIndex % #PREVIEW_DIRECTIONS) + 1
		refreshPreview()
	end)

	for _, def in ipairs(EQUIPMENT_SLOTS) do
		makeEquipmentSlot(doll, def)
	end

	-- Estadísticas totales del personaje debajo del muñeco.
	local statsBox = Instance.new("Frame")
	statsBox.Name = "StatsBox"
	statsBox.Position = UDim2.new(0, 12, 1, -76)
	statsBox.Size = UDim2.new(1, -24, 0, 66)
	statsBox.BackgroundColor3 = COLORS.Slot
	statsBox.BorderSizePixel = 0
	statsBox.Parent = characterCard
	addCorner(statsBox, 10)
	addStroke(statsBox, COLORS.SlotBorder, 1, 0.3)

	statsLabel = newText({
		Name = "StatsText",
		Position = UDim2.fromOffset(8, 6),
		Size = UDim2.new(1, -16, 1, -12),
		Font = Enum.Font.GothamBold,
		TextSize = 11,
		TextColor3 = COLORS.Text,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		Text = "VIDA: 100 · DEF: 0% · DAÑO: +0%",
		Parent = statsBox,
	})

	-- Derecha: mochila de 20 huecos + Inspector / Forja / Venta abajo.
	inventoryCard = makeCard(page, "InventoryCard", UDim2.new(0.38, 8, 0, 62), UDim2.new(0.62, -28, 1, -78))
	newText({
		Name = "InventoryTitle",
		Position = UDim2.fromOffset(18, 12),
		Size = UDim2.new(0.6, 0, 0, 22),
		Font = Enum.Font.GothamBlack,
		TextSize = 18,
		TextColor3 = COLORS.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		Text = "MOCHILA Y FORJA",
		Parent = inventoryCard,
	})
	counterLabel = newText({
		Name = "SlotCounter",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -18, 0, 14),
		Size = UDim2.fromOffset(120, 20),
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		TextColor3 = COLORS.Soft,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextWrapped = false,
		Text = string.format("0 / %d", SLOT_COUNT),
		Parent = inventoryCard,
	})

	local grid = Instance.new("Frame")
	grid.Name = "ItemGrid"
	grid.Position = UDim2.fromOffset(16, 44)
	grid.Size = UDim2.new(1, -32, 0, 294)
	grid.BackgroundTransparency = 1
	grid.Parent = inventoryCard

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.fromOffset(66, 66)
	gridLayout.CellPadding = UDim2.fromOffset(7, 7)
	gridLayout.FillDirection = Enum.FillDirection.Horizontal
	gridLayout.FillDirectionMaxCells = 5
	gridLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = grid

	for index = 1, SLOT_COUNT do
		makeItemSlot(grid, index)
	end

	-- Inspector del objeto seleccionado + Acciones (Equipar / Forjar / Vender)
	local inspector = Instance.new("Frame")
	inspector.Name = "Inspector"
	inspector.Position = UDim2.new(0, 16, 1, -124)
	inspector.Size = UDim2.new(1, -32, 0, 112)
	inspector.BackgroundColor3 = COLORS.Slot
	inspector.BorderSizePixel = 0
	inspector.Parent = inventoryCard
	addCorner(inspector, 10)
	addStroke(inspector, COLORS.SlotBorder, 1.2, 0.25)

	inspectorName = newText({
		Name = "Name",
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.new(1, -24, 0, 20),
		Font = Enum.Font.GothamBlack,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "Selecciona un objeto",
		Parent = inspector,
	})
	inspectorMeta = newText({
		Name = "Meta",
		Position = UDim2.fromOffset(12, 29),
		Size = UDim2.new(1, -24, 0, 20),
		Font = Enum.Font.GothamMedium,
		TextSize = 11,
		TextColor3 = COLORS.Soft,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "Haz clic en un objeto para equiparlo, forjarlo (+1..+5) o venderlo por Oro.",
		Parent = inspector,
	})
	inspectorStats = newText({
		Name = "Stats",
		Position = UDim2.fromOffset(12, 50),
		Size = UDim2.new(1, -24, 0, 18),
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextColor3 = COLORS.Green,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		Parent = inspector,
	})

	local btnRow = Instance.new("Frame")
	btnRow.Position = UDim2.fromOffset(12, 74)
	btnRow.Size = UDim2.new(1, -24, 0, 30)
	btnRow.BackgroundTransparency = 1
	btnRow.Parent = inspector
	local btnLayout = Instance.new("UIListLayout")
	btnLayout.FillDirection = Enum.FillDirection.Horizontal
	btnLayout.Padding = UDim.new(0, 8)
	btnLayout.Parent = btnRow

	local function makeActionBtn(name: string, text: string, color: Color3, widthScale: number): TextButton
		local b = Instance.new("TextButton")
		b.Name = name
		b.Size = UDim2.new(widthScale, -6, 1, 0)
		b.BackgroundColor3 = color
		b.BorderSizePixel = 0
		b.Font = Enum.Font.GothamBlack
		b.TextSize = 11
		b.TextColor3 = Color3.fromRGB(16, 18, 28)
		b.Text = text
		b.Visible = false
		b.Parent = btnRow
		addCorner(b, 7)
		return b
	end

	equipBtn = makeActionBtn("EquipBtn", "EQUIPAR", COLORS.Green, 0.28)
	forgeBtn = makeActionBtn("ForgeBtn", "FORJAR", COLORS.Blue, 0.40)
	sellBtn = makeActionBtn("SellBtn", "VENDER", COLORS.Red, 0.32)

	equipBtn.Activated:Connect(function()
		local item, source, slotId = findSelectedItem()
		if not item then return end
		if source == "equipment" and slotId then
			ItemActionRemote:FireServer("unequip", { slot = slotId })
		else
			ItemActionRemote:FireServer("equip", { uid = item.uid })
		end
	end)
	forgeBtn.Activated:Connect(function()
		local item = findSelectedItem()
		if item then
			ItemActionRemote:FireServer("upgrade", { uid = item.uid })
		end
	end)
	sellBtn.Activated:Connect(function()
		local item, source = findSelectedItem()
		if item and source == "inventory" then
			ItemActionRemote:FireServer("sell", { uid = item.uid })
			selectedItemRef = nil
		end
	end)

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

	RaceStateRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) == "table" and type(payload.raceId) == "string" then
			if payload.raceId ~= currentRaceId then
				currentRaceId = payload.raceId
				refreshPreview()
			end
		end
	end)

	ClassStateRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) == "table" and type(payload.classId) == "string" then
			currentClassId = payload.classId
		else
			currentClassId = nil
		end
		refreshPreview()
	end)

	ProgressStateRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) == "table" then
			if type(payload.classId) == "string" then
				currentClassId = payload.classId
			end
			currentSubtypeId = if type(payload.element) == "string" then payload.element else nil
			refreshPreview()
		end
	end)

	StatsStateRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) == "table" then
			currentStats = payload
			refreshStatsPanel()
		end
	end)

	EconomyStateRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) == "table" and type(payload.gold) == "number" then
			currentGold = payload.gold
			refreshStatsPanel()
			refreshInspector()
		end
	end)

	refreshInventoryUi()
	ItemActionRemote:FireServer("request")
	RequestRaceRemote:FireServer()
	return page
end

return InventoryPage
