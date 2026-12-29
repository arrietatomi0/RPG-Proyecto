-- Definiciones de objetos del juego (por ahora armaduras).
-- El servidor es el dueño del inventario y de lo equipado; el cliente solo
-- dibuja el estado que llega por ItemState.
local Items = {}

Items.SlotCount = 20 -- Huecos de la mochila (debe coincidir con la grilla del inventario).

Items.List = {
	pechera_cuero = {
		Id = "pechera_cuero",
		Name = "Pechera de Cuero",
		Description = "Armadura de cuero curtido. Se equipa en la ranura de Pechera.",
		Slot = "Chest",
		Sprite = "PecheraCuero", -- clave en Shared/Assets/ArmorSprites.luau
		Color = Color3.fromRGB(190, 120, 60),
	},
	pechera_hierro = {
		Id = "pechera_hierro",
		Name = "Pechera de Hierro",
		Description = "Armadura de hierro forjado. Se equipa en la ranura de Pechera.",
		Slot = "Chest",
		Sprite = "PecheraHierro",
		Color = Color3.fromRGB(150, 158, 170),
	},
	botas_hierro = {
		Id = "botas_hierro",
		Name = "Botas de Hierro",
		Description = "Botas de hierro forjado. Se equipan en la ranura de Botas.",
		Slot = "Boots",
		Sprite = "BotasHierro",
		Color = Color3.fromRGB(150, 158, 170),
	},
}

local byId: { [string]: any } = {}
for id, def in Items.List do
	byId[def.Id or id] = def
end

function Items.get(itemId: string?): any
	if type(itemId) ~= "string" then
		return nil
	end
	return byId[itemId]
end

-- Botin al derrotar enemigos: 50% de probabilidad de soltar UN objeto del pool
-- de su tier (esqueletos -> items de cuero; orcos -> items de hierro).
Items.DropChance = 0.5
Items.DropPools = {
	Skeleton = { "pechera_cuero" },
	Orc = { "pechera_hierro", "botas_hierro" },
}

-- Devuelve la definicion del objeto que suelta un enemigo (o nil si no suelta nada).
function Items.rollDrop(enemyKind: string?): any
	if type(enemyKind) ~= "string" then
		return nil
	end
	local pool = Items.DropPools[enemyKind]
	if not pool or #pool == 0 then
		return nil
	end
	if math.random() >= Items.DropChance then
		return nil
	end
	local itemId = pool[math.random(1, #pool)]
	return Items.get(itemId)
end

return Items
