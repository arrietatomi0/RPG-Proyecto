-- Diseño de las salas con los tilesets de assets/intersect/resources/tilesets.
-- El servidor arma el piso, los muros y los puntos de decoración con estos datos;
-- el cliente dibuja el pixel art (Shared/Assets/TilesetArt.luau) encima.
-- Los MAPAS de piso y la colocación de props viven en Shared/RoomMaps.luau (los edita
-- el plugin "Editor de mapas RPG" en Studio). Acá están las leyendas de tiles, los
-- muros y las definiciones de props; al final se combinan con RoomMaps.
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
	},
	Dungeon = {
		Legend = {
			["d"] = "CaveDirt", -- tierra de cueva
			["c"] = "DungeonCobble", -- adoquín oscuro (borde de la arena)
			["s"] = "DungeonSlab", -- losas (arena y camino al portal)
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
	},
	Dungeon = {
		Floor = "Dungeon",
		Walls = "Dungeon",
	},
}

-- Combina los mapas y props editados (Shared/RoomMaps.luau) con las definiciones de arriba.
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
