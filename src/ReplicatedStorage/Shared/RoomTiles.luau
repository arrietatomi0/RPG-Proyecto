-- Diseño de las salas con los tilesets de assets/intersect/resources/tilesets.
-- El servidor arma el piso, los muros y los puntos de decoración con estos datos;
-- el cliente dibuja el pixel art (Shared/Assets/TilesetArt.luau) encima.
-- Edita los mapas, las listas de tiles y la lista de props para cambiar las salas.
local RoomTiles = {}

-- Tamaño de un tile en studs: 32 px de tileset dibujados al doble (64 px) a 20 px por stud.
RoomTiles.TileStuds = 3.2

-- Cada muro usa una tira de tiles que se repite a lo ancho:
-- filas de arriba hacia abajo y, en cada fila, los tiles que se alternan.
RoomTiles.Walls = {
	Lobby = {
		Rows = {
			{ "StoneBrickTop", "StoneBrickTop2" },
			{ "StoneBrick", "StoneBrick2" },
			{ "StoneBrickBase", "StoneBrickBase2" },
		},
	},
	Dungeon = {
		Rows = {
			{ "DungeonBrickTop", "DungeonBrickTop2" },
			{ "DungeonBrick", "DungeonBrick2" },
			{ "DungeonBrickBase", "DungeonBrickBase2" },
		},
	},
}

-- Mapas de piso: una letra por tile, de norte a sur. La leyenda dice qué imagen
-- usa cada letra; si tiene varias, se elige una según la posición del tile.
RoomTiles.Floors = {
	Lobby = {
		Legend = {
			["."] = { "Grass", "Grass2" }, -- césped
			["*"] = "GrassFlowers", -- césped con flores
			["#"] = "Cobble", -- empedrado (plaza y camino al portal)
		},
		Map = {
			"..**..............**..",
			".........####.........",
			".....**..####.........",
			".........####.........",
			".**......####...**....",
			".........####.........",
			"...**....####.....**..",
			".........####.........",
			".........####.........",
			".......########.......",
			".***...########.......",
			".......########.......",
			".......########.......",
			".......########..*.*..",
			".......########.......",
			".......########.......",
			".......########.......",
			".......########.......",
			"......................",
			"..**..........**......",
			"......................",
			"...*..............*...",
		},
	},
	Dungeon = {
		Legend = {
			["d"] = "CaveDirt", -- tierra de cueva
			["c"] = "DungeonCobble", -- adoquín oscuro (borde de la arena)
			["s"] = "DungeonSlab", -- losas (arena y camino al portal)
		},
		Map = {
			"dddddddddddddddddddd",
			"dddddddddddddddddddd",
			"dddddddddddddddddddd",
			"dddccccccccccccccddd",
			"dddccccccccccccccddd",
			"dddddssssssssssccddd",
			"dddddssssssssssccddd",
			"dddddssssssssssccddd",
			"dddddssssssssssccddd",
			"dddddssssssssssccddd",
			"dddddssssssssssccddd",
			"dddddssssssssssccddd",
			"dddddssssssssssccddd",
			"dddddssssssssssccddd",
			"dddddssssssssssccddd",
			"dddccccccccccccccddd",
			"dddccccccccccccccddd",
			"ddddddddssssdddddddd",
			"ddddddddssssdddddddd",
			"ddddddddssssdddddddd",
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

-- Decoración de cada sala. Kind = nombre de Props; X y Z = esquina noroeste de la
-- sala medida en tiles (el punto es el centro de la base del sprite).
RoomTiles.Rooms = {
	Lobby = {
		Floor = "Lobby",
		Walls = "Lobby",
		Props = {
			{ Kind = "TreeBig", X = 2.5, Z = 20.5 },
			{ Kind = "TreeBig", X = 19.5, Z = 7.5 },
			{ Kind = "TreeBig", X = 19.5, Z = 21.0 },
			{ Kind = "TreeRoundBig", X = 4.0, Z = 14.5 },
			{ Kind = "TreeRoundBig", X = 17.5, Z = 15.5 },
			{ Kind = "Pine", X = 15.5, Z = 4.0 },
			{ Kind = "Pine", X = 5.0, Z = 5.5 },
			{ Kind = "TreeSmall", X = 2.5, Z = 5.0 },
			{ Kind = "TreeSmall", X = 8.0, Z = 19.5 },
			{ Kind = "TreeSmall", X = 15.0, Z = 19.0 },
			{ Kind = "Well", X = 5.5, Z = 11.0 },
			{ Kind = "NoticeBoard", X = 6.0, Z = 9.0 },
			{ Kind = "Lamp", X = 9.0, Z = 9.0 },
			{ Kind = "Lamp", X = 13.0, Z = 9.0 },
			{ Kind = "Bench", X = 15.0, Z = 12.0 },
			{ Kind = "Bucket", X = 16.5, Z = 12.5 },
			{ Kind = "Bush", X = 6.0, Z = 17.5 },
			{ Kind = "Bush", X = 16.0, Z = 2.5 },
			{ Kind = "Bush", X = 19.5, Z = 16.5 },
			{ Kind = "Mushroom", X = 3.5, Z = 8.0 },
			{ Kind = "Mushroom", X = 18.5, Z = 12.5 },
			{ Kind = "Pot", X = 8.5, Z = 12.0 },
			{ Kind = "Pot", X = 13.5, Z = 16.5 },
			{ Kind = "Boulder", X = 5.5, Z = 2.0 },
			{ Kind = "Boulder2", X = 17.0, Z = 19.5 },
		},
	},
	Dungeon = {
		Floor = "Dungeon",
		Walls = "Dungeon",
		Props = {
			{ Kind = "Column", X = 3.5, Z = 3.5 },
			{ Kind = "Column", X = 16.5, Z = 3.5 },
			{ Kind = "Column", X = 3.5, Z = 16.5 },
			{ Kind = "Column", X = 16.5, Z = 16.5 },
			{ Kind = "Statue", X = 6.5, Z = 17.5 },
			{ Kind = "Statue", X = 13.5, Z = 17.5 },
			{ Kind = "Shrine", X = 5.0, Z = 1.5 },
			{ Kind = "Shrine", X = 15.0, Z = 1.5 },
			{ Kind = "Ladder", X = 12.5, Z = 1.5 },
			{ Kind = "StalagmiteGrey", X = 1.0, Z = 4.5 },
			{ Kind = "StalagmiteBrown", X = 1.0, Z = 9.0 },
			{ Kind = "StalagmitePurple", X = 1.5, Z = 14.0 },
			{ Kind = "StalagmitePurple", X = 19.0, Z = 5.0 },
			{ Kind = "StalagmiteGrey", X = 19.0, Z = 10.0 },
			{ Kind = "StalagmiteBrown", X = 19.0, Z = 14.0 },
			{ Kind = "StalagmiteGrey", X = 2.0, Z = 18.5 },
			{ Kind = "StalagmiteBrown", X = 18.0, Z = 18.5 },
			{ Kind = "RocksGrey", X = 2.0, Z = 2.0 },
			{ Kind = "RocksBrown", X = 17.5, Z = 2.0 },
			{ Kind = "RocksPurple", X = 2.0, Z = 11.5 },
			{ Kind = "RocksGrey", X = 18.0, Z = 12.5 },
			{ Kind = "RocksWhite", X = 1.5, Z = 16.5 },
			{ Kind = "RocksBrown", X = 18.5, Z = 16.5 },
			{ Kind = "CrystalBlue", X = 1.5, Z = 7.0 },
			{ Kind = "CrystalBlue2", X = 18.5, Z = 3.0 },
			{ Kind = "CrystalPurple", X = 18.5, Z = 8.0 },
			{ Kind = "CrystalPurple2", X = 1.5, Z = 12.0 },
			{ Kind = "CrystalBlue", X = 11.0, Z = 1.5 },
			{ Kind = "CrystalPurple", X = 8.5, Z = 1.5 },
		},
	},
}

return RoomTiles
