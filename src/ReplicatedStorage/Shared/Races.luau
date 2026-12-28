-- Sistema de razas y rarezas para RPG.
-- Los porcentajes están definidos aquí para que sean fáciles de revisar y editar.
-- Regla de la tirada: primero se elige la rareza (1..100) y luego la raza dentro de esa rareza (1..100).
-- Las probabilidades de rareza son constantes: no hay modificadores ni pity.

local Races = {}

Races.Rarities = {
	{
		Id = "Comun",
		Name = "COMÚN",
		Percent = 60,
		Color = Color3.fromRGB(180, 190, 205),
		Description = "El punto de partida de la mayoría de los aventureros.",
	},
	{
		Id = "Rara",
		Name = "RARA",
		Percent = 25,
		Color = Color3.fromRGB(95, 180, 255),
		Description = "Sangre destacada, con dones por encima del común.",
	},
	{
		Id = "Epica",
		Name = "ÉPICA",
		Percent = 10,
		Color = Color3.fromRGB(195, 120, 255),
		Description = "Linajes marcados por el poder y por un precio.",
	},
	{
		Id = "Legendaria",
		Name = "LEGENDARIA",
		Percent = 4,
		Color = Color3.fromRGB(255, 195, 70),
		Description = "Razas de leyenda, rara vez vistas en el reino.",
	},
	{
		Id = "Secreta",
		Name = "SECRETA",
		Percent = 1,
		Color = Color3.fromRGB(255, 90, 130),
		Description = "Seres casi míticos. Cada raza secreta tiene solo un 0,2 % de aparecer.",
	},
}

-- Cada raza: id, nombre, rareza, porcentaje interno dentro de su rareza y ficha de texto.
Races.List = {
	-- COMÚN (60 % | 25 + 25 + 25 + 25 = 100 %)
	{
		Id = "Humano",
		Name = "Humano",
		Rarity = "Comun",
		PercentInRarity = 25,
		Title = "El adaptable",
		Description = "Sin dones sobrenaturales, pero capaz de aprender cualquier oficio con rapidez.",
		Attributes = { "Atributos: equilibrados", "Fuerza: media", "Agilidad: media", "Vitalidad: media", "Magia: media" },
		Ability = { Name = "Adaptación", Description = "Asimila técnicas y herramientas de cualquier disciplina sin resistencia." },
		Advantages = { "Aprendizaje veloz", "Sin debilidades elementales", "Aceptación en casi todos los lugares" },
		Disadvantages = { "Sin bonificación natural destacada", "Depende del equipo y del entrenamiento" },
	},
	{
		Id = "Elfo",
		Name = "Elfo",
		Rarity = "Comun",
		PercentInRarity = 25,
		Title = "El de la mirada larga",
		Description = "Sentidos agudos y movimientos ligeros, criados entre bosques antiguos.",
		Attributes = { "Atributos: ágil y preciso", "Fuerza: baja", "Agilidad: alta", "Vitalidad: baja", "Magia: media" },
		Ability = { Name = "Paso Silencioso", Description = "Se desplaza sin hacer ruido y percibe presencias a distancia." },
		Advantages = { "Precisión y reflejos", "Visión en penumbra", "Afinidad con la magia de la naturaleza" },
		Disadvantages = { "Constitución frágil", "Sensibilidad a la luz cegadora" },
	},
	{
		Id = "Enano",
		Name = "Enano",
		Rarity = "Comun",
		PercentInRarity = 25,
		Title = "El inconmovible",
		Description = "Forjador de piedra y metal, resistente al cansancio y a los golpes.",
		Attributes = { "Atributos: resistente y firme", "Fuerza: alta", "Agilidad: baja", "Vitalidad: alta", "Magia: baja" },
		Ability = { Name = "Postura Firme", Description = "Afirma los pies para resistir embestidas y mantener el equilibrio." },
		Advantages = { "Alta vitalidad", "Maestría artesanal", "Resistencia al frío y al veneno" },
		Disadvantages = { "Velocidad reducida", "Reacciones más lentas" },
	},
	{
		Id = "Mediano",
		Name = "Mediano",
		Rarity = "Comun",
		PercentInRarity = 25,
		Title = "El afortunado",
		Description = "Pequeño, discreto y bendecido por una suerte que desconcierta al destino.",
		Attributes = { "Atributos: sigiloso y afortunado", "Fuerza: baja", "Agilidad: alta", "Vitalidad: media", "Magia: baja" },
		Ability = { Name = "Suerte del Hogar", Description = "Los golpes rozan y los accidentes se desvían a su favor." },
		Advantages = { "Esquiva natural", "Sigilo en espacios estrechos", "Buena fortuna en saqueos" },
		Disadvantages = { "Alcance y tamaño reducidos", "Poca fuerza bruta" },
	},

	-- RARA (25 % | 40 + 30 + 30 = 100 %)
	{
		Id = "Semielfo",
		Name = "Semielfo",
		Rarity = "Rara",
		PercentInRarity = 40,
		Title = "El de dos herencias",
		Description = "Herencia humana y élfica: combina versatilidad con sentidos refinados.",
		Attributes = { "Atributos: equilibrado y ágil", "Fuerza: media", "Agilidad: alta", "Vitalidad: media", "Magia: media" },
		Ability = { Name = "Doble Herencia", Description = "Alterna entre disciplinas humanas y dones élficos según la situación." },
		Advantages = { "Adaptabilidad y precisión", "Aceptación entre ambos linajes", "Afinidad mágica moderada" },
		Disadvantages = { "No destaca de forma extrema en nada", "Identidad a menudo dividida" },
	},
	{
		Id = "Gnomo",
		Name = "Gnomo",
		Rarity = "Rara",
		PercentInRarity = 30,
		Title = "El ingeniero",
		Description = "Mente inquieta, manos hábiles y artefactos que rara vez salen mal.",
		Attributes = { "Atributos: intelecto y destreza", "Fuerza: baja", "Agilidad: media", "Vitalidad: baja", "Magia: alta" },
		Ability = { Name = "Chispa Inventiva", Description = "Mejora o repara objetos en combate y crea soluciones improvisadas." },
		Advantages = { "Ingenio técnico", "Afinidad con la magia arcana", "Resistencia mental" },
		Disadvantages = { "Cuerpo frágil", "Poca fuerza en cuerpo a cuerpo" },
	},
	{
		Id = "Semiorco",
		Name = "Semiorco",
		Rarity = "Rara",
		PercentInRarity = 30,
		Title = "El de ímpetu brutal",
		Description = "Músculo, resistencia y una voluntad que rara vez se quiebra.",
		Attributes = { "Atributos: fuerza y resistencia", "Fuerza: muy alta", "Agilidad: baja", "Vitalidad: alta", "Magia: baja" },
		Ability = { Name = "Ímpetu Brutal", Description = "Descarga un golpe pesado capaz de romper la guardia enemiga." },
		Advantages = { "Daño físico elevado", "Templanza ante el dolor", "Presencia imponente" },
		Disadvantages = { "Reflejos lentos", "Vulnerabilidad a la magia sutil" },
	},

	-- ÉPICA (10 % | 50 + 50 = 100 %)
	{
		Id = "Tiefling",
		Name = "Tiefling",
		Rarity = "Epica",
		PercentInRarity = 50,
		Title = "El heredero de la brasa",
		Description = "Sangre infernal contenida en un cuerpo mortal; poder y estigma a partes iguales.",
		Attributes = { "Atributos: fuego y carisma", "Fuerza: media", "Agilidad: media", "Vitalidad: media", "Magia: alta" },
		Ability = { Name = "Llama Infernal", Description = "Invoca una llamarada breve que envuelve el arma o las manos." },
		Advantages = { "Resistencia al fuego", "Afinidad con magia destructiva", "Presencia persuasiva" },
		Disadvantages = { "Desconfianza social", "Debilidad a la magia sagrada" },
	},
	{
		Id = "Drow",
		Name = "Drow",
		Rarity = "Epica",
		PercentInRarity = 50,
		Title = "El de la sombra subterránea",
		Description = "Elfo oscuro de ciudadanos bajo la piedra, maestro del sigilo y del veneno.",
		Attributes = { "Atributos: sigilo y magia", "Fuerza: baja", "Agilidad: muy alta", "Vitalidad: baja", "Magia: alta" },
		Ability = { Name = "Sombra Lunar", Description = "Se funde con la oscuridad y desata un destello cegador al salir de ella." },
		Advantages = { "Sigilo superior", "Visión perfecta sin luz", "Dominio de venenos y encantamientos" },
		Disadvantages = { "Debilidad a la luz intensa", "Vitalidad limitada", "Reputación temida" },
	},

	-- LEGENDARIA (4 % | 60 + 40 = 100 %)
	{
		Id = "Draconido",
		Name = "Dracónido",
		Rarity = "Legendaria",
		PercentInRarity = 60,
		Title = "El de sangre de dragón",
		Description = "Huesos duros, escamas y un aliento que recuerda a los grandes wyrms.",
		Attributes = { "Atributos: poder y resistencia", "Fuerza: muy alta", "Agilidad: media", "Vitalidad: muy alta", "Magia: alta" },
		Ability = { Name = "Aliento Dracónico", Description = "Exhala una ráfaga elemental en cono con un tiempo de recarga largo." },
		Advantages = { "Resistencia física y elemental", "Ataques poderosos", "Aura intimidadora" },
		Disadvantages = { "Orgullo que delata sus intenciones", "Recarga larga del aliento", "Atrae cazadores de dragones" },
	},
	{
		Id = "Aeterico",
		Name = "Aetérico",
		Rarity = "Legendaria",
		PercentInRarity = 40,
		Title = "Raza original excepcional · El nacido del éter",
		Description = "Raza original: criaturas tejidas de la energía entre mundos, sin linaje conocido.",
		Attributes = { "Atributos: energía y adaptación", "Fuerza: alta", "Agilidad: alta", "Vitalidad: media", "Magia: muy alta" },
		Ability = { Name = "Resonancia del Éter", Description = "Canaliza la energía ambiental para potenciar un golpe o desviar un hechizo." },
		Advantages = { "Control de energía arcana", "Adaptación a entornos hostiles", "Aparición extremadamente rara" },
		Disadvantages = { "Inestabilidad etérea bajo estrés", "Alto coste de concentración", "Difícil de comprender para otros" },
	},

	-- SECRETA (1 % | 20 % cada una = 100 %)
	{
		Id = "Nephilim",
		Name = "Nephilim",
		Rarity = "Secreta",
		PercentInRarity = 20,
		Title = "Descendiente de seres celestiales",
		Description = "Un pie en el reino mortal y el otro en la luz alta; fuerza y protección de origen divino.",
		Attributes = { "Atributos: fuerza y protección", "Fuerza: muy alta", "Agilidad: media", "Vitalidad: muy alta", "Magia: alta" },
		Ability = { Name = "Descenso Celestial", Description = "Despliega un halo de protección y un golpe de luz purificadora." },
		Advantages = { "Resistencia a la corrupción", "Protección natural", "Presencia sobrecogedora" },
		Disadvantages = { "Atrae la atención de fuerzas oscuras", "Aislamiento entre mortales" },
	},
	{
		Id = "VampiroAncestral",
		Name = "Vampiro ancestral",
		Rarity = "Secreta",
		PercentInRarity = 20,
		Title = "El que no envejece",
		Description = "Señor de la noche de siglos pasados: regeneración, elegancia y hambre eterna.",
		Attributes = { "Atributos: vitalidad y sigilo", "Fuerza: alta", "Agilidad: muy alta", "Vitalidad: alta", "Magia: alta" },
		Ability = { Name = "Hambre Eterna", Description = "Recupera vitalidad al herir y se desvanece entre sombras." },
		Advantages = { "Regeneración continua", "Sentidos nocturnos", "Longevidad" },
		Disadvantages = { "Debilidad al sol y al fuego sagrado", "Sed constante", "Rechazo de la mayoría de los pueblos" },
	},
	{
		Id = "DragonAncestral",
		Name = "Dragón ancestral humanoide",
		Rarity = "Secreta",
		PercentInRarity = 20,
		Title = "La forma mortal del primer dragón",
		Description = "Un dragón primordial que tomó forma bípeda; cada movimiento lleva peso de siglos.",
		Attributes = { "Atributos: dominio elemental", "Fuerza: muy alta", "Agilidad: media", "Vitalidad: muy alta", "Magia: muy alta" },
		Ability = { Name = "Sobranía del Dragón", Description = "Impone su voluntad sobre el campo de batalla con aliento y presión ancestral." },
		Advantages = { "Dominio de elementos", "Armadura natural", "Poder abrumador" },
		Disadvantages = { "Orgullo ancestral", "Apetito desmedido", "Despierta leyendas y enemigos poderosos" },
	},
	{
		Id = "DemonioPrimordial",
		Name = "Demonio primordial",
		Rarity = "Secreta",
		PercentInRarity = 20,
		Title = "El anterior a los pactos",
		Description = "Entidad del abismo original, anterior a los nombres y a los sellos.",
		Attributes = { "Atributos: destrucción y voluntad", "Fuerza: muy alta", "Agilidad: alta", "Vitalidad: alta", "Magia: muy alta" },
		Ability = { Name = "Pacto del Abismo", Description = "Canjea una parte de su propia esencia por un estallido de poder devastador." },
		Advantages = { "Poder destructivo extremo", "Inmunidad al miedo", "Manda sobre llamas oscuras" },
		Disadvantages = { "Corrupción progresiva", "Coste de poder en esencia", "No puede entrar en lugares consagrados" },
	},
	{
		Id = "SerDelVacio",
		Name = "Ser del vacío",
		Rarity = "Secreta",
		PercentInRarity = 20,
		Title = "El que ocupa el espacio entre las cosas",
		Description = "Casi no existe: un pliegue de la nada con voluntad propia.",
		Attributes = { "Atributos: espacio y anulación", "Fuerza: media", "Agilidad: muy alta", "Vitalidad: media", "Magia: muy alta" },
		Ability = { Name = "Pliegue del Vacío", Description = "Se desplaza entre puntos y anula brevemente un efecto o ataque cercano." },
		Advantages = { "Teletransporte", "Anulación mágica", "Casi imposible de rastrear" },
		Disadvantages = { "Desconexión emocional", "Inestabilidad existencial", "Poca tolerancia al combate prolongado" },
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

-- Comprobación interna: las sumas deben ser exactamente 100 %.
function Races.validate(): (boolean, string)
	local raritySum = 0
	for _, rarity in Races.Rarities do
		raritySum += rarity.Percent
		local innerSum = 0
		for _, race in Races.byRarity(rarity.Id) do
			innerSum += race.PercentInRarity
		end
		if innerSum ~= 100 then
			return false, string.format("Rareza %s suma %d %%, debe sumar 100 %%", rarity.Name, innerSum)
		end
	end
	if raritySum ~= 100 then
		return false, string.format("Rarezas suman %d %%, deben sumar 100 %%", raritySum)
	end
	return true, "OK"
end

return Races
