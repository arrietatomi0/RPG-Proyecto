-- Armas visuales que el personaje sostiene en la mano (guerrero y mago, con
-- variantes temáticas por rama y armas equipables de botín).
-- Los sprites pixel-matched 16x24 (Sprite16), HD 32x48 (Sprite32) e iconos 24x24
-- se cargan desde Shared/Assets/WeaponSprites.luau (generado por tools/gen_paperdoll_art.py).
local WeaponSprites = require(script.Parent.Assets.WeaponSprites)

local Weapons = {}

local META = {
	Sword = {
		Id = "Sword",
		Name = "Espada de Hierro",
		Kind = "Sword",
		ClassId = "Guerrero",
		TwoHanded = true,
		BaseAngle = 0,
		GlowColor = Color3.fromRGB(220, 232, 250),
	},
	PaladinBlade = {
		Id = "PaladinBlade",
		Name = "Mandoble Solar",
		Kind = "Sword",
		ClassId = "Guerrero",
		TwoHanded = true,
		BaseAngle = 0,
		GlowColor = Color3.fromRGB(255, 220, 105),
	},
	RiftKatana = {
		Id = "RiftKatana",
		Name = "Filo del Vacío",
		Kind = "Sword",
		ClassId = "Guerrero",
		TwoHanded = false,
		BaseAngle = 0,
		GlowColor = Color3.fromRGB(130, 225, 255),
	},
	TitanHammer = {
		Id = "TitanHammer",
		Name = "Martillo Titánico",
		Kind = "Sword",
		ClassId = "Guerrero",
		TwoHanded = true,
		BaseAngle = 0,
		GlowColor = Color3.fromRGB(120, 180, 255),
	},
	Staff = {
		Id = "Staff",
		Name = "Bastón Arcano",
		Kind = "Staff",
		ClassId = "Mago",
		TwoHanded = false,
		BaseAngle = 0,
		GlowColor = Color3.fromRGB(185, 145, 255),
	},
	FireStaff = {
		Id = "FireStaff",
		Name = "Báculo Ígneo",
		Kind = "Staff",
		ClassId = "Mago",
		TwoHanded = false,
		BaseAngle = 0,
		GlowColor = Color3.fromRGB(255, 128, 52),
	},
	FrostStaff = {
		Id = "FrostStaff",
		Name = "Báculo Glacial",
		Kind = "Staff",
		ClassId = "Mago",
		TwoHanded = false,
		BaseAngle = 0,
		GlowColor = Color3.fromRGB(130, 225, 255),
	},
	EarthStaff = {
		Id = "EarthStaff",
		Name = "Báculo Telúrico",
		Kind = "Staff",
		ClassId = "Mago",
		TwoHanded = false,
		BaseAngle = 0,
		GlowColor = Color3.fromRGB(220, 168, 92),
	},
}

local function arrayPaletteToMap(palArray: { Color3 }): { [string]: Color3 }
	local map: { [string]: Color3 } = {}
	local firstByte = string.byte("a")
	for i, color in ipairs(palArray) do
		map[string.char(firstByte + i - 1)] = color
	end
	return map
end

Weapons.List = {}
for id, meta in pairs(META) do
	local art = WeaponSprites.Sprites[id]
	local def = table.clone(meta)
	if art then
		def.Palette = arrayPaletteToMap(art.Palette)
		def.PaletteArray = art.Palette
		def.IconPalette = art.IconPalette or art.Palette
		def.Icon = art.Icon
		def.Sprite16 = art.Sprite16
		local s = art.Sprite16
		if s then
			def.GridWidth = s.GridWidth
			def.GridHeight = s.GridHeight
			def.PivotX = s.PivotX
			def.PivotY = s.PivotY
			def.TipX = s.TipX
			def.TipY = s.TipY
			def.Rows = s.Rows
		end
	end
	Weapons.List[id] = def
end

Weapons.ByClass = {
	Guerrero = "Sword",
	Mago = "Staff",
}

Weapons.BySubtype = {
	Tanque = "TitanHammer",
	Paladin = "PaladinBlade",
	Espadachin = "RiftKatana",
	Fuego = "FireStaff",
	Hielo = "FrostStaff",
	Tierra = "EarthStaff",
}

function Weapons.get(id: string?): any
	if type(id) ~= "string" then
		return nil
	end
	return Weapons.List[id]
end

function Weapons.forClass(classId: string?, subtypeId: string?): string?
	if type(subtypeId) == "string" and Weapons.BySubtype[subtypeId] then
		return Weapons.BySubtype[subtypeId]
	end
	if type(classId) ~= "string" then
		return nil
	end
	return Weapons.ByClass[classId]
end

return Weapons
