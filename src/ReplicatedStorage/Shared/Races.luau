-- Sistema de razas y rarezas para RPG.
-- Hay una sola raza por rareza (5 razas en total). Los porcentajes están definidos
-- aquí para que sean fáciles de revisar y editar.
-- Regla de la tirada: primero se elige la rareza (0..100 continuo) y luego la raza
-- dentro de esa rareza (0..100). Las probabilidades de rareza son constantes.
local Races = {}

Races.Rarities = {
	{
		Id = "Comun",
		Name = "COMÚN",
		Percent = 64.49,
		Color = Color3.fromRGB(180, 190, 205),
		Description = "El punto de partida de la mayoría de los aventureros.",
	},
	{
		Id = "Rara",
		Name = "RARA",
		Percent = 30,
		Color = Color3.fromRGB(95, 180, 255),
		Description = "Sangre destacada, con dones por encima del común.",
	},
	{
		Id = "Epica",
		Name = "ÉPICA",
		Percent = 5,
		Color = Color3.fromRGB(195, 120, 255),
		Description = "Linajes marcados por el poder y por un precio.",
	},
	{
		Id = "Legendaria",
		Name = "LEGENDARIA",
		Percent = 0.5,
		Color = Color3.fromRGB(255, 195, 70),
		Description = "Razas de leyenda, rara vez vistas en el reino.",
	},
	{
		Id = "Secreta",
		Name = "SECRETA",
		Percent = 0.01,
		Color = Color3.fromRGB(255, 90, 130),
		Description = "Seres casi míticos. La Deidad tiene solo un 0,01 % de aparecer.",
	},
}

-- Garantía (pity): número máximo de tiradas sin obtener la rareza (o una mejor)
-- que se toleran antes de garantizarla en la siguiente. Depende de la probabilidad
-- de cada rareza: techo(100 / porcentaje).
-- Común: 2 · Rara: 4 · Épica: 20 · Legendaria: 200 · Secreta: 10000.
for _, rarity in Races.Rarities do
	rarity.GuaranteeRolls = math.max(1, math.ceil(100 / rarity.Percent))
end

-- Cada raza: id, nombre, rareza, porcentaje interno dentro de su rareza y ficha de texto.
-- La ficha visible tiene 3 líneas: título · rareza y %, descripción y habilidad.
-- El sprite de cada raza vive en Client/SpriteController (RaceSprites) salvo Humano,
-- que usa el sprite base PlayerSprite.
Races.List = {
	-- COMÚN (64,49 %): Humano
	{
		Id = "Humano",
		Name = "Humano",
		Rarity = "Comun",
		PercentInRarity = 100,
		Title = "El adaptable",
		Description = "Sin dones sobrenaturales, pero capaz de aprender cualquier oficio con rapidez.",
		Ability = { Name = "Adaptación", Description = "Asimila técnicas y herramientas de cualquier disciplina sin resistencia." },
	},

	-- RARA (30 %): Orco
	{
		Id = "Orco",
		Name = "Orco",
		Rarity = "Rara",
		PercentInRarity = 100,
		Title = "El de ímpetu brutal",
		Description = "Músculo, colmillos y una voluntad que rara vez se quiebra.",
		Ability = { Name = "Ímpetu Brutal", Description = "Descarga un golpe pesado capaz de romper la guardia enemiga." },
	},

	-- ÉPICA (5 %): Tiefling
	{
		Id = "Tiefling",
		Name = "Tiefling",
		Rarity = "Epica",
		PercentInRarity = 100,
		Title = "El heredero de la brasa",
		Description = "Sangre infernal contenida en un cuerpo mortal; poder y estigma a partes iguales.",
		Ability = { Name = "Llama Infernal", Description = "Invoca una llamarada breve que envuelve el arma o las manos." },
	},

	-- LEGENDARIA (0,5 %): Draconido
	{
		Id = "Draconido",
		Name = "Dracónido",
		Rarity = "Legendaria",
		PercentInRarity = 100,
		Title = "El de sangre de dragón",
		Description = "Huesos duros, escamas y un aliento que recuerda a los grandes wyrms.",
		Ability = { Name = "Aliento Dracónico", Description = "Exhala una ráfaga elemental en cono con un tiempo de recarga largo." },
	},

	-- SECRETA (0,01 %): Deidad
	{
		Id = "Deidad",
		Name = "Deidad",
		Rarity = "Secreta",
		PercentInRarity = 100,
		Title = "Descendiente de seres celestiales",
		Description = "Un pie en el reino mortal y el otro en la luz alta; fuerza y protección de origen divino.",
		Ability = { Name = "Descenso Celestial", Description = "Despliega un halo de protección y un golpe de luz purificadora." },
	},
}

local byId: { [string]: any } = {}
for _, race in Races.List do
	byId[race.Id] = race
end

local rarityById: { [string]: any } = {}
for _, rarity in Races.Rarities do
	rarityById[rarity.Id] = rarity
end

function Races.get(raceId: string): any
	return byId[raceId]
end

function Races.getRarity(rarityId: string): any
	return rarityById[rarityId]
end

-- Posición de una rareza en la tabla (1 = Común ... 5 = Secreta). Sirve para
-- comparar rarezas: una rareza mayor (más rara) también cumple a las menores.
function Races.rarityRank(rarityId: string): number
	for index, rarity in Races.Rarities do
		if rarity.Id == rarityId then
			return index
		end
	end
	return 1
end

-- Devuelve las razas de una rareza ordenadas de menor a mayor porcentaje interno.
function Races.byRarity(rarityId: string): { any }
	local result = {}
	for _, race in Races.List do
		if race.Rarity == rarityId then
			table.insert(result, race)
		end
	end
	table.sort(result, function(a, b)
		return a.PercentInRarity < b.PercentInRarity
	end)
	return result
end

-- Formatea un porcentaje para la interfaz: "60%", "0.5%", "0.01%", "64.49%".
function Races.formatPercent(value: number): string
	local rounded = math.floor(value * 100 + 0.5) / 100
	if rounded == math.floor(rounded) then
		return string.format("%d%%", math.floor(rounded))
	end
	local text = string.format("%.2f", rounded)
	text = string.gsub(text, "0+$", "")
	text = string.gsub(text, "%.$", "")
	return text .. "%"
end

-- Comprobación interna: las sumas deben ser 100 % (con margen para decimales).
function Races.validate(): (boolean, string)
	local EPSILON = 0.001
	local raritySum = 0
	for _, rarity in Races.Rarities do
		raritySum += rarity.Percent
		local innerSum = 0
		for _, race in Races.byRarity(rarity.Id) do
			innerSum += race.PercentInRarity
		end
		if math.abs(innerSum - 100) > EPSILON then
			return false, string.format("Rareza %s suma %.2f %%, debe sumar 100 %%", rarity.Name, innerSum)
		end
	end
	if math.abs(raritySum - 100) > EPSILON then
		return false, string.format("Rarezas suman %.2f %%, deben sumar 100 %%", raritySum)
	end
	return true, "OK"
end

return Races
