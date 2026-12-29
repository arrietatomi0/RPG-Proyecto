-- Guarda los enemigos de la partida actual y aplica daño decidido por el servidor.
-- Los enemigos son estáticos y no atacan por ahora; solo su sprite los representa.
-- El cliente dibuja el sprite (etiqueta "Enemy" + atributo "EnemyKind") y lo gira
-- hacia el jugador más cercano.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)

local EnemyService = {}

local nextId = 0
-- entities[id] = {
--   id: number, kind: string, displayName: string, zone: string, model: Model,
--   hitPart: BasePart, hitRadius: number,
--   health: number, maxHealth: number, alive: boolean,
--   billboard: BillboardGui?, healthFill: Frame?,
-- }
local entities: { [number]: any } = {}
local defeatedCallbacks: { (entity: any) -> () } = {}

local function updateHealthBar(entity: any)
	local fill = entity.healthFill
	if not fill then
		return
	end
	local ratio = 0
	if entity.maxHealth > 0 then
		ratio = math.clamp(entity.health / entity.maxHealth, 0, 1)
	end
	fill.Size = UDim2.new(0.956 * ratio, 0, 0.72, 0)
end

local function buildHealthBillboard(body: BasePart, titleText: string): (BillboardGui, Frame)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "HealthBar"
	-- Tamaño fijo en studs: la barra escala con el zoom igual que el enemigo.
	billboard.Size = UDim2.fromScale(9, 2.3)
	billboard.StudsOffset = Vector3.new(0, 3.8, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 140
	billboard.Adornee = body
	billboard.Parent = body

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Size = UDim2.fromScale(1, 0.42)
	title.Font = Enum.Font.GothamBold
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(255, 235, 200)
	title.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	title.TextStrokeTransparency = 0.3
	title.Text = titleText
	title.Parent = billboard

	local barBackground = Instance.new("Frame")
	barBackground.Name = "BarBackground"
	barBackground.Position = UDim2.fromScale(0.055, 0.58)
	barBackground.Size = UDim2.fromScale(0.89, 0.3)
	barBackground.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
	barBackground.BorderSizePixel = 0
	barBackground.Parent = billboard

	local fill = Instance.new("Frame")
	fill.Name = "BarFill"
	fill.Position = UDim2.fromScale(0.022, 0.14)
	fill.Size = UDim2.new(0.956, 0, 0.72, 0)
	fill.BackgroundColor3 = Color3.fromRGB(226, 96, 84)
	fill.BorderSizePixel = 0
	fill.Parent = barBackground

	return billboard, fill
end

-- options.Respawn = false deja al enemigo muerto (se usa en las salas de pasillo,
-- donde el portal se abre al limpiar la sala).
function EnemyService.createEnemy(kind: string, basePosition: Vector3, zone: string?, options: any?)
	local data = (Config.Enemies :: any)[kind]
	if not data then
		warn(string.format("[%s] Enemigo desconocido: %s", Config.GameName, tostring(kind)))
		return nil
	end
	local shouldRespawn = true
	if type(options) == "table" and options.Respawn == false then
		shouldRespawn = false
	end
	nextId += 1
	local id = nextId

	local model = Instance.new("Model")
	model.Name = "Enemy_" .. kind
	model:SetAttribute("EnemyKind", kind)
	model:SetAttribute("Alive", true)
	model.Parent = workspace

	-- Una sola parte invisible: es el cuerpo que recibe golpes y donde se cuelga el sprite.
	local torso = Instance.new("Part")
	torso.Name = "Torso"
	torso.Anchored = true
	torso.CanCollide = false
	torso.CanTouch = false
	torso.CanQuery = false
	torso.CastShadow = false
	torso.Transparency = 1
	torso.Size = Vector3.new(2.2, 4, 1.4)
	torso.CFrame = CFrame.new(basePosition + Vector3.new(0, 3, 0))
	torso.Material = Enum.Material.SmoothPlastic
	torso.TopSurface = Enum.SurfaceType.Smooth
	torso.BottomSurface = Enum.SurfaceType.Smooth
	torso.Parent = model
	model.PrimaryPart = torso

	local billboard, healthFill = buildHealthBillboard(torso, data.DisplayName)

	local entity = {
		id = id,
		kind = kind,
		displayName = data.DisplayName,
		zone = zone or "Lobby",
		model = model,
		hitPart = torso,
		hitRadius = 1.1,
		health = data.Health,
		maxHealth = data.Health,
		alive = true,
		respawn = shouldRespawn,
		billboard = billboard,
		healthFill = healthFill,
	}
	entities[id] = entity
	CollectionService:AddTag(model, "Enemy")
	updateHealthBar(entity)
	return entity
end

-- Devuelve los enemigos vivos dentro de un arco horizontal (opcionalmente filtra por zona).
function EnemyService.getTargetsInArc(origin: Vector3, direction: Vector3, range: number, arcDegrees: number, zone: string?): { any }
	local targets = {}
	local cosHalf = math.cos(math.rad(arcDegrees * 0.5))
	for _, entity in entities do
		if entity.alive and (not zone or entity.zone == zone) then
			local offset = entity.hitPart.Position - origin
			local flat = Vector3.new(offset.X, 0, offset.Z)
			local distance = flat.Magnitude
			if distance - entity.hitRadius <= range then
				if distance < 0.01 or flat:Dot(direction) / distance >= cosHalf then
					table.insert(targets, entity)
				end
			end
		end
	end
	return targets
end

-- Devuelve los enemigos vivos dentro de un radio horizontal (opcionalmente filtra por zona).
function EnemyService.getTargetsInRadius(origin: Vector3, radius: number, zone: string?): { any }
	local targets = {}
	for _, entity in entities do
		if entity.alive and (not zone or entity.zone == zone) then
			local offset = entity.hitPart.Position - origin
			local flat = Vector3.new(offset.X, 0, offset.Z)
			if flat.Magnitude - entity.hitRadius <= radius then
				table.insert(targets, entity)
			end
		end
	end
	return targets
end

-- Devuelve los enemigos vivos a lo largo de un segmento horizontal (pasillo de
-- ancho `radius`, por ejemplo la embestida del Paladin). Filtra opcionalmente por zona.
function EnemyService.getTargetsInSegment(origin: Vector3, target: Vector3, radius: number, zone: string?): { any }
	local targets = {}
	local ax, az = origin.X, origin.Z
	local dx, dz = target.X - ax, target.Z - az
	local len2 = dx * dx + dz * dz
	for _, entity in entities do
		if entity.alive and (not zone or entity.zone == zone) then
			local pos = entity.hitPart.Position
			local t = 0
			if len2 > 0.0001 then
				t = math.clamp(((pos.X - ax) * dx + (pos.Z - az) * dz) / len2, 0, 1)
			end
			local closestX, closestZ = ax + dx * t, az + dz * t
			local dist = math.sqrt((pos.X - closestX) ^ 2 + (pos.Z - closestZ) ^ 2)
			if dist - entity.hitRadius <= radius then
				table.insert(targets, entity)
			end
		end
	end
	return targets
end

-- Aplica daño a un enemigo. Devuelve el resultado para mostrar el aviso al cliente.
function EnemyService.applyDamage(entity: any, amount: number, _attacker: Player?): { amount: number, position: Vector3, killed: boolean }?
	if not entity or not entity.alive then
		return nil
	end
	entity.health = math.max(0, entity.health - amount)
	local killed = entity.health <= 0
	updateHealthBar(entity)
	local hitPosition = entity.hitPart.Position + Vector3.new(0, 1.6, 0)

	if killed then
		entity.alive = false
		entity.model:SetAttribute("Alive", false)
		if entity.billboard then
			entity.billboard.Enabled = false
		end
		for _, callback in defeatedCallbacks do
			local ok, err = pcall(callback, entity)
			if not ok then
				warn("[EnemyService] Error en callback de derrota:", err)
			end
		end
		if entity.respawn then
			local data = (Config.Enemies :: any)[entity.kind]
			local respawnDelay = if data then data.RespawnDelay else 1.5
			task.delay(respawnDelay, function()
				if entities[entity.id] ~= entity then
					return
				end
				entity.health = entity.maxHealth
				entity.alive = true
				entity.model:SetAttribute("Alive", true)
				if entity.billboard then
					entity.billboard.Enabled = true
				end
				updateHealthBar(entity)
			end)
		end
	end

	return { amount = amount, position = hitPosition, killed = killed, kind = entity.kind }
end

-- Cantidad de enemigos vivos (en total o filtrado por zona/sala).
function EnemyService.getAliveCount(zone: string?): number
	local count = 0
	for _, entity in entities do
		if entity.alive and (not zone or entity.zone == zone) then
			count += 1
		end
	end
	return count
end

-- Registra un callback que se llama cuando un enemigo es derrotado.
function EnemyService.onDefeated(callback: (entity: any) -> ())
	if type(callback) == "function" then
		table.insert(defeatedCallbacks, callback)
	end
end

-- Reinicia todos los enemigos de una sala: revive a los derrotados y les llena la vida.
function EnemyService.respawnZone(zone: string): number
	local count = 0
	for _, entity in entities do
		if entity.zone == zone then
			entity.health = entity.maxHealth
			entity.alive = true
			entity.model:SetAttribute("Alive", true)
			if entity.billboard then
				entity.billboard.Enabled = true
			end
			updateHealthBar(entity)
			count += 1
		end
	end
	return count
end

-- Quita una entidad (se usará al destruir salas en fases más adelante).
function EnemyService.removeEntity(entity: any)
	if not entity then
		return
	end
	entities[entity.id] = nil
	if entity.model then
		entity.model:Destroy()
	end
end

return EnemyService
