-- Diseño de las salas con los tilesets de assets/intersect/resources/tilesets.
-- El servidor arma el piso, los muros y los puntos de decoración con estos datos;
-- el cliente dibuja el pixel art (Shared/Assets/TilesetArt.luau) encima.
-- Salas de la Torre:
--   * Lobby  -> Ciudadela segura (plaza de piedra y jardín con portales a la Torre)
--   * Floor1 -> Pradera de los Caídos (el mapa que antes era el vestíbulo)
--   * Floor2 -> Cripta Musgosa (losas con musgo y ladrillos húmedos)
--   * Floor3 -> Caverna Abisal (piedra oscura, losas de mazmorra y cristales)
local RoomTiles = {}

-- Tamaño de un tile en studs: 32 px de tileset dibujados al doble (64 px) a 20 px por stud.
RoomTiles.TileStuds = 3.2

RoomTiles.Walls = {
	Lobby = {
		Rows = {
			{ "StoneBrickTop", "StoneBrickTop2" },
			{ "StoneBrick", "StoneBrick2" },
			{ "StoneBrickBase", "StoneBrickBase2" },
		},
	},
	Floor1 = {
		Rows = {
			{ "StoneBrickTop", "StoneBrickTop2" },
			{ "StoneBrick", "StoneBrick2" },
			{ "StoneBrickBase", "StoneBrickBase2" },
		},
	},
	Floor2 = {
		Strip = "MossyDungeonWall",
		Top = "MossyDungeonTop",
		TopRotated = "MossyDungeonTopRot",
	},
	Floor3 = {
		Strip = "DungeonStoneWall",
		Top = "DungeonStoneWallTop",
		TopRotated = "DungeonStoneWallTop",
	},
}

RoomTiles.Floors = {
	Lobby = {
		Legend = {
			["."] = { "Grass", "Grass2" },
			["*"] = "GrassFlowers",
			["#"] = "Cobble",
		},
	},
	Floor1 = {
		Legend = {
			["."] = { "Grass", "Grass2" },
			["*"] = "GrassFlowers",
			["#"] = "Cobble",
		},
	},
	Floor2 = {
		ImageSource = "MossyFloorTile",
	},
	Floor3 = {
		Legend = {
			["."] = "DungeonSlab",
			["#"] = "DungeonCobble",
			["*"] = "CaveDirt",
		},
	},
}

-- Props decorativos: imagen de TilesetArt y tamaño en tiles (ancho x alto).
RoomTiles.Props = {
	TreeBig = { Image = "TreeBig", TilesW = 4, TilesH = 4 },
	TreeRoundBig = { Image = "TreeRoundBig", TilesW = 2, TilesH = 2 },
	Pine = { Image = "Pine", TilesW = 1, TilesH = 2 },
	TreeSmall = { Image = "TreeSmall", TilesW = 1, TilesH = 1 },
	BigRock = { Image = "BigRock", TilesW = 1, TilesH = 2 },
	Boulder = { Image = "Boulder", TilesW = 1, TilesH = 1 },
	Boulder2 = { Image = "Boulder2", TilesW = 1, TilesH = 1 },
	NoticeBoard = { Image = "NoticeBoard", TilesW = 2, TilesH = 1 },
	Lamp = { Image = "Lamp", TilesW = 1, TilesH = 2 },
	Bucket = { Image = "Bucket", TilesW = 1, TilesH = 1 },
	Well = { Image = "Well", TilesW = 2, TilesH = 1 },
	Bench = { Image = "Bench", TilesW = 2, TilesH = 1 },
	Statue = { Image = "Statue", TilesW = 1, TilesH = 2 },
	Column = { Image = "Column", TilesW = 1, TilesH = 2 },
	Bush = { Image = "Bush", TilesW = 1, TilesH = 1 },
	Pot = { Image = "Pot", TilesW = 1, TilesH = 1 },
	Mushroom = { Image = "Mushroom", TilesW = 1, TilesH = 1 },
	Shrine = { Image = "Shrine", TilesW = 1, TilesH = 2 },
	ArmorStatue = { Image = "ArmorStatue", TilesW = 1, TilesH = 2 },
	StalagmiteGrey = { Image = "StalagmiteGrey", TilesW = 1, TilesH = 2 },
	StalagmiteBrown = { Image = "StalagmiteBrown", TilesW = 1, TilesH = 2 },
	StalagmitePurple = { Image = "StalagmitePurple", TilesW = 1, TilesH = 2 },
	RocksGrey = { Image = "RocksGrey", TilesW = 1, TilesH = 1 },
	RocksBrown = { Image = "RocksBrown", TilesW = 1, TilesH = 1 },
	RocksPurple = { Image = "RocksPurple", TilesW = 1, TilesH = 1 },
	RocksWhite = { Image = "RocksWhite", TilesW = 1, TilesH = 1 },
	CrystalBlue = { Image = "CrystalBlue", TilesW = 1, TilesH = 1 },
	CrystalBlue2 = { Image = "CrystalBlue2", TilesW = 1, TilesH = 1 },
	CrystalPurple = { Image = "CrystalPurple", TilesW = 1, TilesH = 1 },
	CrystalPurple2 = { Image = "CrystalPurple2", TilesW = 1, TilesH = 1 },
	Ladder = { Image = "Ladder", TilesW = 1, TilesH = 2 },
}

RoomTiles.Rooms = {
	Lobby = {
		Floor = "Lobby",
		Walls = "Lobby",
		Width = 24,
		Length = 22,
	},
	Floor1 = {
		Floor = "Floor1",
		Walls = "Floor1",
		Width = 22,
		Length = 34,
	},
	Floor2 = {
		Floor = "Floor2",
		Walls = "Floor2",
		Width = 20,
		Length = 42,
	},
	Floor3 = {
		Floor = "Floor3",
		Walls = "Floor3",
		Width = 20,
		Length = 42,
	},
}

local okMaps, RoomMaps = pcall(require, script.Parent.RoomMaps)
if okMaps and type(RoomMaps) == "table" then
	for preset, rows in (RoomMaps.Floors or {}) do
		local floor = RoomTiles.Floors[preset]
		if floor then
			floor.Map = rows
		end
	end
	for roomName, props in (RoomMaps.Props or {}) do
		local room = RoomTiles.Rooms[roomName]
		if room then
			room.Props = props
		end
	end
end

return RoomTiles
