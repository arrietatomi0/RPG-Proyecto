-- Árboles de habilidades por clase.
-- Ambas clases usan 3 ramas con la misma dinámica:
--   Mago: Fuego, Hielo y Tierra (elementos).
--   Guerrero: Tanque, Paladin y Espadachín (especialidades).
-- Cada rama tiene su autoataque inicial ya desbloqueado y las habilidades
-- Q (nivel 5), E (nivel 10) y R (nivel 20). Al aprender la primera habilidad
-- de una rama se elige esa rama y quedan bloqueadas las otras dos.
-- El admin puede quitar habilidades / resetear el árbol para probar todas.
-- El servidor valida y aplica los modificadores; el cliente solo dibuja el árbol.

local SkillTrees = {}

local function makeNode(id: string, name: string, short: string, icon: string, kind: string, requiredLevel: number, requires: { string }, x: number, y: number, description: string, effect: any?): any
	return {
		Id = id,
		Name = name,
		Short = short,
		Icon = icon,
		Kind = kind,
		RequiredLevel = requiredLevel,
		Cost = 1,
		Requires = requires,
		Pos = { X = x, Y = y },
		Description = description,
		Effect = effect,
	}
end

-- Colores y fondos de cada rama (Mago: elementos; Guerrero: especialidades).
SkillTrees.ElementOrder = { "Fuego", "Hielo", "Tierra" } -- orden por defecto (Mago)

SkillTrees.Elements = {
	-- Mago
	Fuego = {
		Id = "Fuego",
		Name = "FUEGO",
		DisplayName = "Fuego",
		Icon = "F",
		Color = Color3.fromRGB(255, 96, 70), -- Rojo
		BackgroundTop = Color3.fromRGB(132, 42, 30),
		BackgroundBottom = Color3.fromRGB(36, 12, 12),
	},
	Hielo = {
		Id = "Hielo",
		Name = "HIELO",
		DisplayName = "Hielo",
		Icon = "H",
		Color = Color3.fromRGB(120, 210, 255), -- Celeste
		BackgroundTop = Color3.fromRGB(30, 76, 124),
		BackgroundBottom = Color3.fromRGB(10, 22, 38),
	},
	Tierra = {
		Id = "Tierra",
		Name = "TIERRA",
		DisplayName = "Tierra",
		Icon = "T",
		Color = Color3.fromRGB(196, 140, 84), -- Marrón
		BackgroundTop = Color3.fromRGB(100, 70, 42),
		BackgroundBottom = Color3.fromRGB(32, 22, 16),
	},
	-- Guerrero
	Tanque = {
		Id = "Tanque",
		Name = "TANQUE",
		DisplayName = "Tanque",
		Icon = "T",
		Color = Color3.fromRGB(110, 170, 255), -- Azul acero
		BackgroundTop = Color3.fromRGB(28, 58, 92),
		BackgroundBottom = Color3.fromRGB(10, 18, 30),
	},
	Paladin = {
		Id = "Paladin",
		Name = "PALADIN",
		DisplayName = "Paladin",
		Icon = "P",
		Color = Color3.fromRGB(255, 205, 88), -- Dorado amarillento
		BackgroundTop = Color3.fromRGB(118, 82, 24),
		BackgroundBottom = Color3.fromRGB(36, 24, 10),
	},
	Espadachin = {
		Id = "Espadachin",
		Name = "ESPADACHÍN",
		DisplayName = "Espadachín",
		Icon = "E",
		Color = Color3.fromRGB(120, 232, 165), -- Verde
		BackgroundTop = Color3.fromRGB(24, 74, 48),
		BackgroundBottom = Color3.fromRGB(10, 22, 16),
	},
}

local function makeAutoNode(classId: string, element: string, choiceLower: string): any
	local elementDef = SkillTrees.Elements[element]
	local display = elementDef and elementDef.DisplayName or element
	local node = makeNode(
		string.format("%s_auto_%s", string.lower(classId), string.lower(element)),
		"Autoataque de " .. display,
		"AUTOATAQUE",
		elementDef and elementDef.Icon or "?",
		"AutoAttack",
		1,
		{},
		0.5,
		0.20,
		string.format(
			"Autoataque de %s. Ya viene desbloqueado desde el inicio; tu %s se elige al entrar al juego.",
			display,
			choiceLower
		)
	)
	node.Cost = 0
	node.Element = element
	node.Slot = nil
	return node
end

local function makeElementNode(classId: string, element: string, slot: string, name: string, short: string, requiredLevel: number, requires: { string }, x: number, y: number): any
	local elementDef = SkillTrees.Elements[element]
	local display = elementDef and elementDef.DisplayName or element
	local node = makeNode(
		string.format("%s_%s_%s", string.lower(classId), string.lower(element), string.lower(slot)),
		name,
		short,
		slot,
		"Ability",
		requiredLevel,
		requires,
		x,
		y,
		string.format(
			"Habilidad %s de %s (se desbloquea al nivel %d). Por ahora es una maqueta visual: el hechizo todavía no está implementado.",
			slot,
			display,
			requiredLevel
		)
	)
	node.Element = element
	node.Slot = slot
	return node
end

local function buildElementNodes(classId: string, elements: { string }, names: any, choiceLower: string): { any }
	local nodes = {}
	for _, element in elements do
		table.insert(nodes, makeAutoNode(classId, element, choiceLower))
		local qId = string.format("%s_%s_q", string.lower(classId), string.lower(element))
		local eId = string.format("%s_%s_e", string.lower(classId), string.lower(element))
		local elementNames = names[element]
		local q = elementNames.Q
		local e = elementNames.E
		local r = elementNames.R
		-- Progresión vertical: autoataque arriba, luego Q -> E -> R una debajo de la otra.
		table.insert(nodes, makeElementNode(classId, element, "Q", q.Name, q.Short, 5, {}, 0.5, 0.42))
		table.insert(nodes, makeElementNode(classId, element, "E", e.Name, e.Short, 10, { qId }, 0.5, 0.62))
		table.insert(nodes, makeElementNode(classId, element, "R", r.Name, r.Short, 20, { eId }, 0.5, 0.82))
	end
	return nodes
end

local magoNames = {
	Fuego = {
		Q = { Name = "Explosión Ígnea", Short = "Explosión" },
		E = { Name = "Vórtice de Fuego", Short = "Vórtice" },
		R = { Name = "Cataclismo Estelar", Short = "Cataclismo" },
	},
	Hielo = {
		Q = { Name = "Lanzas de Escarcha", Short = "Lanzas" },
		E = { Name = "Rueda de Escarcha", Short = "Rueda" },
		R = { Name = "Estallido de Escarcha", Short = "Estallido" },
	},
	Tierra = {
		Q = { Name = "Lanza de Piedra", Short = "Lanza de Piedra" },
		E = { Name = "Sismo", Short = "Sismo" },
		R = { Name = "Titán de Roca", Short = "Titán de Roca" },
	},
}

local guerreroNames = {
	Tanque = {
		Q = { Name = "Grito de Guerra", Short = "Grito de Guerra" },
		E = { Name = "Pisotón Titánico", Short = "Pisotón" },
		R = { Name = "Escudos Titánicos", Short = "Escudos" },
	},
	Paladin = {
		Q = { Name = "Tajo Circular", Short = "Tajo Circular" },
		E = { Name = "Embestida", Short = "Embestida" },
		R = { Name = "Espada Gigante", Short = "Espada Gigante" },
	},
	Espadachin = {
		Q = { Name = "Tornado de Filos", Short = "Tornado" },
		E = { Name = "Tajos Dimensionales", Short = "Tajos" },
		R = { Name = "Último Suspiro", Short = "Último Suspiro" },
	},
}

local magoNodes = buildElementNodes("Mago", SkillTrees.ElementOrder, magoNames, "elemento")
for _, node in ipairs(magoNodes) do
	if node.Id == "mago_fuego_q" then
		node.Description = "Habilidad Q de Fuego (nivel 5): lanza una explosión ígnea en el punto señalado."
	elseif node.Id == "mago_fuego_e" then
		node.Description = "Habilidad E de Fuego (nivel 10): crea un vórtice de llamas que daña en el área."
	elseif node.Id == "mago_fuego_r" then
		node.Description = "Habilidad R de Fuego (nivel 20): desata el Cataclismo Estelar sobre el área señalada."
	elseif node.Id == "mago_hielo_q" then
		node.Description = "Habilidad Q de Hielo (nivel 5): hace llover lanzas de escarcha sobre el área señalada, con varios impactos."
	elseif node.Id == "mago_hielo_e" then
		node.Description = "Habilidad E de Hielo (nivel 10): lanza una rueda de escarcha que viaja hacia el cursor y daña a todos los enemigos a su paso."
	elseif node.Id == "mago_hielo_r" then
		node.Description = "Habilidad R de Hielo (nivel 20): invoca un estallido de escarcha en el punto del cursor que congela y daña en área grande."
	elseif node.Id == "mago_tierra_q" then
		node.Description = "Habilidad Q de Tierra (nivel 5): dispara una lanza de piedra hacia el cursor que atraviesa enemigos y los aturde brevemente."
	elseif node.Id == "mago_tierra_e" then
		node.Description = "Habilidad E de Tierra (nivel 10): desata un sismo de 3 pulsos en el punto señalado que rompe la armadura enemiga."
	elseif node.Id == "mago_tierra_r" then
		node.Description = "Habilidad R de Tierra (nivel 20): invoca al Titán de Roca, aplastando un área masiva con aturdimiento y otorgándote un Escudo de Piedra."
	end
end

local guerreroNodes = buildElementNodes("Guerrero", { "Tanque", "Paladin", "Espadachin" }, guerreroNames, "especialidad")
for _, node in ipairs(guerreroNodes) do
	if node.Id == "guerrero_tanque_q" then
		node.Description = "Habilidad Q de Tanque (nivel 5): grito de guerra que golpea a todos los enemigos alrededor del jugador con una onda de 360°."
	elseif node.Id == "guerrero_tanque_e" then
		node.Description = "Habilidad E de Tanque (nivel 10): pisotón que quiebra el suelo en un abanico de 180° hacia el cursor, siguiendo al jugador."
	elseif node.Id == "guerrero_tanque_r" then
		node.Description = "Habilidad R de Tanque (nivel 20): invoca tres escudos titánicos que caen alrededor del jugador siguiéndolo mientras caen y quedan clavados en el suelo al impactar."
	elseif node.Id == "guerrero_paladin_q" then
		node.Description = "Habilidad Q de Paladin (nivel 5): tajo circular que golpea a todos los enemigos alrededor."
	elseif node.Id == "guerrero_paladin_e" then
		node.Description = "Habilidad E de Paladin (nivel 10): embestida hacia el cursor que atraviesa y daña a los enemigos."
	elseif node.Id == "guerrero_paladin_r" then
		node.Description = "Habilidad R de Paladin (nivel 20): hace caer una espada gigante al frente con una gran explosión en área."
	elseif node.Id == "guerrero_espadachin_q" then
		node.Description = "Habilidad Q de Espadachín (nivel 5): lanza un tornado de filos desde delante del jugador hacia el cursor (rango medio) que daña a los enemigos a su paso."
	elseif node.Id == "guerrero_espadachin_e" then
		node.Description = "Habilidad E de Espadachín (nivel 10): desata una ráfaga de tajos dimensionales en el punto señalado por el cursor."
	elseif node.Id == "guerrero_espadachin_r" then
		node.Description = "Habilidad R de Espadachín (nivel 20): desencadena el Último Suspiro en el punto señalado: ráfaga de tajos y un tajo vertical devastador."
	end
end

SkillTrees.Trees = {
	Guerrero = {
		Id = "Guerrero",
		Layout = "Elements",
		ChoiceTitle = "Especialidad",
		ChoiceUpper = "ESPECIALIDAD",
		ChoiceLower = "especialidad",
		Elements = { "Tanque", "Paladin", "Espadachin" },
		Nodes = guerreroNodes,
	},
	Mago = {
		Id = "Mago",
		Layout = "Elements",
		ChoiceTitle = "Elemento",
		ChoiceUpper = "ELEMENTO",
		ChoiceLower = "elemento",
		Elements = SkillTrees.ElementOrder,
		Nodes = magoNodes,
	},
}

local nodesByClass: { [string]: { [string]: any } } = {}
for classId, tree in SkillTrees.Trees do
	local map: { [string]: any } = {}
	for _, node in tree.Nodes do
		map[node.Id] = node
	end
	nodesByClass[classId] = map
end

function SkillTrees.get(classId: string?): any
	if type(classId) ~= "string" then
		return nil
	end
	return SkillTrees.Trees[classId]
end

function SkillTrees.getNode(classId: string?, nodeId: string?): any
	if type(classId) ~= "string" or type(nodeId) ~= "string" then
		return nil
	end
	local map = nodesByClass[classId]
	return map and map[nodeId] or nil
end

function SkillTrees.getElement(elementId: string?): any
	if type(elementId) ~= "string" then
		return nil
	end
	return SkillTrees.Elements[elementId]
end

-- Nombre visible de una rama (Fuego, Tanque, Espadachín...).
function SkillTrees.elementDisplayName(elementId: string?): string
	local def = SkillTrees.getElement(elementId)
	return if def then (def.DisplayName or def.Name or elementId) else tostring(elementId)
end

-- Primer nodo de habilidad Q de la clase (la ranura Q actual se desbloquea con él).
function SkillTrees.getAbilityNode(classId: string?): any
	local tree = SkillTrees.get(classId)
	if not tree then
		return nil
	end
	for _, node in tree.Nodes do
		if node.Kind == "Ability" and (node.Slot == nil or node.Slot == "Q") then
			return node
		end
	end
	return nil
end

-- Calcula los modificadores de combate a partir de los nodos aprendidos del jugador.
-- `learned` es un mapa { [nodeId] = true } de la clase indicada.
function SkillTrees.computeModifiers(classId: string?, learned: { [string]: boolean }?): any
	local modifiers = {
		damageMult = 1,
		rangeMult = 1,
		cooldownMult = 1,
		maxHealthBonus = 0,
		abilityUnlocked = false,
	}
	local tree = SkillTrees.get(classId)
	if not tree or type(learned) ~= "table" then
		return modifiers
	end
	for _, node in tree.Nodes do
		if learned[node.Id] then
			-- La ranura Q se desbloquea con el nodo Q; E y R quedan como nodos visuales por ahora.
			if node.Kind == "Ability" and (node.Slot == nil or node.Slot == "Q") then
				modifiers.abilityUnlocked = true
			end
			local effect = node.Effect
			if type(effect) == "table" then
				if effect.Stat == "BasicDamage" then
					modifiers.damageMult += effect.Percent or 0
				elseif effect.Stat == "BasicRange" then
					modifiers.rangeMult += effect.Percent or 0
				elseif effect.Stat == "BasicCooldown" then
					modifiers.cooldownMult += effect.Percent or 0
				elseif effect.Stat == "MaxHealth" then
					modifiers.maxHealthBonus += effect.Flat or 0
				end
			end
		end
	end
	modifiers.cooldownMult = math.max(0.4, modifiers.cooldownMult)
	return modifiers
end

-- Validación básica de los datos (ids únicos, requisitos existentes y nodos por rama).
function SkillTrees.validate(): (boolean, string?)
	for classId, tree in SkillTrees.Trees do
		local seen: { [string]: boolean } = {}
		local abilityCount = 0
		for _, node in tree.Nodes do
			if seen[node.Id] then
				return false, string.format("%s: nodo repetido %s", classId, node.Id)
			end
			seen[node.Id] = true
			if node.Kind == "Ability" then
				abilityCount += 1
			end
			if type(node.RequiredLevel) ~= "number" or node.RequiredLevel < 1 then
				return false, string.format("%s/%s: nivel requerido inválido", classId, node.Id)
			end
			for _, reqId in node.Requires or {} do
				if not nodesByClass[classId][reqId] then
					return false, string.format("%s/%s: requisito inexistente %s", classId, node.Id, reqId)
				end
			end
		end
		if abilityCount < 1 then
			return false, string.format("%s: debe tener al menos una habilidad desbloqueable", classId)
		end
		if tree.Layout == "Elements" then
			for _, element in tree.Elements or {} do
				local hasAuto, hasQ, hasE, hasR = false, false, false, false
				for _, node in tree.Nodes do
					if node.Element == element then
						if node.Kind == "AutoAttack" then
							hasAuto = true
						elseif node.Slot == "Q" and node.RequiredLevel == 5 then
							hasQ = true
						elseif node.Slot == "E" and node.RequiredLevel == 10 then
							hasE = true
						elseif node.Slot == "R" and node.RequiredLevel == 20 then
							hasR = true
						end
					end
				end
				if not (hasAuto and hasQ and hasE and hasR) then
					return false, string.format("%s/%s: faltan nodos (auto, Q nv.5, E nv.10, R nv.20)", classId, element)
				end
			end
		end
	end
	return true, nil
end

return SkillTrees
