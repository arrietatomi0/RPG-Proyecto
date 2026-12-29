-- Servidor: enemigos con IA en tiempo real, movimiento dentro de los límites de
-- cada sala, ataques telegrafiados (esquivables con Dash), estados alterados
-- (Quemadura, Escarcha, Congelado, Aturdido, Sangrado, Armadura Rota),
-- enemigos Élite y Jefes de Piso con múltiples patrones.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Enemies = require(ReplicatedStorage.Shared.Enemies)
local StatusEffects = require(ReplicatedStorage.Shared.StatusEffects)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local EnemyService = {}

local nextId = 0
local entities: { [number]: any } = {}
local defeatedCallbacks: { (entity: any, killer: Player?) -> () } = {}
local playerHitHandler: ((Player, number, Vector3, any) -> boolean)? = nil
local damageNumberHandler: ((Vector3, number, boolean, Player?, string?, boolean?, string?) -> ())? = nil
local aiStarted = false

function EnemyService.setPlayerHitHandler(fn: (Player, number, Vector3, any) -> boolean)
	playerHitHandler = fn
end

function EnemyService.setDamageFeedbackHandler(fn: (Vector3, number, boolean, Player?, string?, boolean?, string?) -> ())
	damageNumberHandler = fn
end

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

local function buildHealthBillboard(body: BasePart, titleText: string, titleColor: Color3, isBoss: boolean): (BillboardGui, Frame)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "HealthBar"
	billboard.Size = if isBoss then UDim2.fromScale(12, 2.8) else UDim2.fromScale(9.5, 2.3)
	billboard.StudsOffset = Vector3.new(0, if isBoss then 5.2 else 3.8, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 150
	billboard.Adornee = body
	billboard.Parent = body

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Size = UDim2.fromScale(1, 0.44)
	title.Font = Enum.Font.GothamBold
	title.TextScaled = true
	title.TextColor3 = titleColor
	title.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	title.TextStrokeTransparency = 0.25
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
	fill.BackgroundColor3 = if isBoss then Color3.fromRGB(255, 115, 70) else Color3.fromRGB(226, 96, 84)
	fill.BorderSizePixel = 0
	fill.Parent = barBackground

	return billboard, fill
end

local function updateStatusAttribute(entity: any)
	local primary = ""
	if entity.statuses.Freeze then
		primary = "Freeze"
	elseif entity.statuses.Stun then
		primary = "Stun"
	elseif entity.statuses.Burn then
		primary = "Burn"
	elseif entity.statuses.Bleed then
		primary = "Bleed"
	elseif entity.statuses.Chill then
		primary = "Chill"
	elseif entity.statuses.ArmorBreak then
		primary = "ArmorBreak"
	end
	if entity.model:GetAttribute("StatusEffect") ~= primary then
		entity.model:SetAttribute("StatusEffect", primary)
	end
end

local function getPlayersInZone(zone: string, bounds: any?): { { player: Player, root: BasePart } }
	local out = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if hum and hum.Health > 0 and root and root:IsA("BasePart") then
			local inZone = false
			if bounds then
				inZone = root.Position.X >= bounds.minX - 6
					and root.Position.X <= bounds.maxX + 6
					and root.Position.Z >= bounds.minZ - 6
					and root.Position.Z <= bounds.maxZ + 6
			else
				inZone = true
			end
			if inZone then
				table.insert(out, { player = player, root = root })
			end
		end
	end
	return out
end

local function fireBossStateForEntity(entity: any, forceHide: boolean?)
	if not entity.isBoss then
		return
	end
	local remote = Remotes.get("BossState")
	local zonePlayers = getPlayersInZone(entity.zone, entity.bounds)
	local payload = {
		active = (not forceHide) and entity.alive == true,
		name = entity.bossTitle or entity.displayName,
		health = math.floor(entity.health + 0.5),
		maxHealth = math.floor(entity.maxHealth + 0.5),
		enraged = entity.enraged == true,
		zone = entity.zone,
	}
	for _, entry in ipairs(zonePlayers) do
		remote:FireClient(entry.player, payload)
	end
end

-- Crea un enemigo con soporte para Élite, Jefes y límites de sala.
function EnemyService.createEnemy(kind: string, basePosition: Vector3, zone: string?, options: any?)
	local archetype = Enemies.get(kind)
	if not archetype then
		warn(string.format("[%s] Enemigo desconocido: %s", Config.GameName, tostring(kind)))
		return nil
	end
	local opts = if type(options) == "table" then options else {}
	local shouldRespawn = opts.Respawn ~= false

	local isBoss = archetype.IsBoss == true
	local affix = if (not isBoss and opts.Elite == true) then Enemies.randomAffix() else nil

	local maxHealth = math.floor(archetype.Health * (if affix then affix.HealthMult else 1) + 0.5)
	local attackDamage = math.floor(archetype.AttackDamage * (if affix then affix.DamageMult else 1) + 0.5)
	local moveSpeed = archetype.MoveSpeed * (if affix and affix.SpeedMult then affix.SpeedMult else 1)
	local attackCooldown = archetype.AttackCooldown * (if affix and affix.CooldownMult then affix.CooldownMult else 1)
	local rewardMult = if affix and affix.RewardMult then affix.RewardMult else 1

	local displayName = archetype.DisplayName
	local titleColor = Color3.fromRGB(255, 235, 200)
	if isBoss then
		titleColor = Color3.fromRGB(255, 175, 95)
	elseif affix then
		displayName = affix.Prefix .. " " .. archetype.DisplayName
		titleColor = affix.Color
	end

	nextId += 1
	local id = nextId

	local model = Instance.new("Model")
	model.Name = "Enemy_" .. kind
	model:SetAttribute("EnemyKind", archetype.SpriteKind or kind)
	model:SetAttribute("ArchetypeId", kind)
	model:SetAttribute("Alive", true)
	model:SetAttribute("Moving", false)
	model:SetAttribute("WindingUp", false)
	model:SetAttribute("StatusEffect", "")
	model:SetAttribute("Scale", (archetype.Scale or 1) * (if affix then 1.18 else 1))
	model:SetAttribute("IsBoss", isBoss)
	model:SetAttribute("IsElite", affix ~= nil)
	if affix then
		model:SetAttribute("TintColor", affix.Color)
	elseif archetype.Tint then
		model:SetAttribute("TintColor", archetype.Tint)
	end
	model.Parent = workspace

	local torso = Instance.new("Part")
	torso.Name = "Torso"
	torso.Anchored = true
	torso.CanCollide = false
	torso.CanTouch = false
	torso.CanQuery = false
	torso.CastShadow = false
	torso.Transparency = 1
	torso.Size = Vector3.new(2.2, 4, 1.4)
	local spawnPos = Vector3.new(basePosition.X, 3, basePosition.Z)
	torso.CFrame = CFrame.new(spawnPos)
	torso.Material = Enum.Material.SmoothPlastic
	torso.TopSurface = Enum.SurfaceType.Smooth
	torso.BottomSurface = Enum.SurfaceType.Smooth
	torso.Parent = model
	model.PrimaryPart = torso

	local billboard, healthFill = buildHealthBillboard(torso, displayName, titleColor, isBoss)

	local entity = {
		id = id,
		kind = kind,
		spriteKind = archetype.SpriteKind or kind,
		archetype = archetype,
		displayName = displayName,
		bossTitle = archetype.BossTitle,
		zone = zone or "Lobby",
		bounds = opts.Bounds,
		spawnPosition = spawnPos,
		model = model,
		hitPart = torso,
		hitRadius = if isBoss then 1.9 else 1.15,
		health = maxHealth,
		maxHealth = maxHealth,
		baseMaxHealth = archetype.Health,
		attackDamage = attackDamage,
		moveSpeed = moveSpeed,
		attackCooldown = attackCooldown,
		windupTime = archetype.WindupTime or 0.65,
		rewardMult = rewardMult,
		xpReward = math.floor((archetype.XpReward or 14) * rewardMult + 0.5),
		goldMin = math.floor((archetype.GoldMin or 12) * rewardMult + 0.5),
		goldMax = math.floor((archetype.GoldMax or 20) * rewardMult + 0.5),
		spinReward = archetype.SpinReward or 0,
		isBoss = isBoss,
		isElite = affix ~= nil,
		affix = affix,
		enraged = false,
		alive = true,
		respawn = shouldRespawn,
		billboard = billboard,
		healthFill = healthFill,
		-- Estado IA
		aiState = "Idle", -- Idle | Chase | Windup | Recover
		nextAttackAt = os.clock() + 0.8 + math.random() * 0.6,
		stateEndsAt = 0,
		patternIndex = 0,
		pendingAttack = nil,
		-- Estados alterados
		statuses = {},
	}
	entities[id] = entity
	CollectionService:AddTag(model, "Enemy")
	updateHealthBar(entity)
	return entity
end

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

-- Aplica un estado alterado a un enemigo (con soporte de acumulaciones y congelamiento).
function EnemyService.applyStatus(entity: any, statusId: string, duration: number?, sourcePlayer: Player?)
	if not entity or not entity.alive then
		return
	end
	local def = StatusEffects.get(statusId)
	if not def or def.Kind ~= "Debuff" then
		return
	end
	local now = os.clock()
	local dur = duration or def.DefaultDuration or 3.0
	-- Los jefes resisten parcialmente el aturdimiento/congelamiento (50% duración).
	if entity.isBoss and (statusId == "Stun" or statusId == "Freeze") then
		dur *= 0.45
	end

	local existing = entity.statuses[statusId]
	if existing then
		existing.expiresAt = math.max(existing.expiresAt, now + dur)
		existing.stacks = math.min(def.MaxStacks or 1, (existing.stacks or 1) + 1)
		existing.source = sourcePlayer or existing.source
	else
		entity.statuses[statusId] = {
			id = statusId,
			stacks = 1,
			expiresAt = now + dur,
			nextTickAt = if def.TickInterval then now + def.TickInterval else nil,
			source = sourcePlayer,
		}
	end

	-- 3 acumulaciones de Escarcha -> Congelado.
	if statusId == "Chill" and def.FreezeAtStacks and entity.statuses.Chill.stacks >= def.FreezeAtStacks then
		entity.statuses.Chill = nil
		EnemyService.applyStatus(entity, "Freeze", StatusEffects.List.Freeze.DefaultDuration, sourcePlayer)
		return
	end

	-- Aturdido o Congelado cancela la preparación del ataque enemigo.
	if def.CancelAttack and entity.aiState == "Windup" then
		entity.aiState = "Chase"
		entity.pendingAttack = nil
		entity.model:SetAttribute("WindingUp", false)
		entity.nextAttackAt = now + 0.7
	end
	updateStatusAttribute(entity)
end

-- Aplica daño a un enemigo (tiene en cuenta Armadura Rota y Congelado).
function EnemyService.applyDamage(entity: any, amount: number, attacker: Player?): any?
	if not entity or not entity.alive then
		return nil
	end
	local bonusMult = 1
	if entity.statuses.ArmorBreak then
		bonusMult += StatusEffects.List.ArmorBreak.DamageTakenBonus or 0.22
	end
	if entity.statuses.Freeze then
		bonusMult += StatusEffects.List.Freeze.DamageTakenBonus or 0.15
	end
	local finalAmount = math.max(1, math.floor(amount * bonusMult + 0.5))

	entity.health = math.max(0, entity.health - finalAmount)
	local killed = entity.health <= 0
	updateHealthBar(entity)

	-- Fase enfurecida del Jefe al bajar de 50% de vida.
	if entity.isBoss and not entity.enraged and not killed and entity.health <= entity.maxHealth * 0.5 then
		entity.enraged = true
		entity.attackCooldown *= 0.78
		entity.moveSpeed *= 1.15
		entity.model:SetAttribute("Enraged", true)
		local zonePlayers = getPlayersInZone(entity.zone, entity.bounds)
		for _, entry in ipairs(zonePlayers) do
			Remotes.get("CombatFeedback"):FireClient(entry.player, {
				kind = "notice",
				message = "⚠ ¡" .. entity.displayName .. " entró en FURIA!",
			})
		end
	end

	-- Señal para destello blanco de impacto en el cliente.
	entity.model:SetAttribute("LastHitAt", os.clock())
	fireBossStateForEntity(entity, killed)

	local hitPosition = entity.hitPart.Position + Vector3.new(0, 1.6, 0)

	if killed then
		entity.alive = false
		entity.aiState = "Idle"
		entity.pendingAttack = nil
		entity.statuses = {}
		entity.model:SetAttribute("Alive", false)
		entity.model:SetAttribute("Moving", false)
		entity.model:SetAttribute("WindingUp", false)
		entity.model:SetAttribute("StatusEffect", "")
		if entity.billboard then
			entity.billboard.Enabled = false
		end
		for _, callback in defeatedCallbacks do
			local ok, err = pcall(callback, entity, attacker)
			if not ok then
				warn("[EnemyService] Error en callback de derrota:", err)
			end
		end
		if entity.respawn then
			local respawnDelay = entity.archetype.RespawnDelay or 1.5
			task.delay(respawnDelay, function()
				if entities[entity.id] ~= entity then
					return
				end
				entity.health = entity.maxHealth
				entity.alive = true
				entity.enraged = false
				entity.hitPart.CFrame = CFrame.new(entity.spawnPosition)
				entity.model:SetAttribute("Alive", true)
				entity.model:SetAttribute("Enraged", false)
				if entity.billboard then
					entity.billboard.Enabled = true
				end
				updateHealthBar(entity)
			end)
		end
	end

	return {
		amount = finalAmount,
		position = hitPosition,
		killed = killed,
		kind = entity.kind,
		entity = entity,
	}
end

function EnemyService.getAliveCount(zone: string?): number
	local count = 0
	for _, entity in entities do
		if entity.alive and (not zone or entity.zone == zone) then
			count += 1
		end
	end
	return count
end

function EnemyService.getBossInZone(zone: string): any?
	for _, entity in entities do
		if entity.alive and entity.isBoss and entity.zone == zone then
			return entity
		end
	end
	return nil
end

function EnemyService.onDefeated(callback: (entity: any, killer: Player?) -> ())
	if type(callback) == "function" then
		table.insert(defeatedCallbacks, callback)
	end
end

-- Reinicia todos los enemigos de un piso de la Torre para una nueva Run.
function EnemyService.respawnZone(zone: string): number
	local count = 0
	for _, entity in entities do
		if entity.zone == zone then
			local affix = entity.affix
			entity.maxHealth = math.floor(entity.archetype.Health * (if affix then affix.HealthMult else 1) + 0.5)
			entity.attackDamage = math.floor(entity.archetype.AttackDamage * (if affix then affix.DamageMult else 1) + 0.5)
			local totalReward = if affix and affix.RewardMult then affix.RewardMult else 1
			entity.rewardMult = totalReward
			entity.xpReward = math.floor((entity.archetype.XpReward or 14) * totalReward + 0.5)
			entity.goldMin = math.floor((entity.archetype.GoldMin or 12) * totalReward + 0.5)
			entity.goldMax = math.floor((entity.archetype.GoldMax or 20) * totalReward + 0.5)
			entity.health = entity.maxHealth
			entity.alive = true
			entity.enraged = false
			entity.aiState = "Idle"
			entity.pendingAttack = nil
			entity.statuses = {}
			entity.attackCooldown = entity.archetype.AttackCooldown * (if affix and affix.CooldownMult then affix.CooldownMult else 1)
			entity.moveSpeed = entity.archetype.MoveSpeed * (if affix and affix.SpeedMult then affix.SpeedMult else 1)
			entity.hitPart.CFrame = CFrame.new(entity.spawnPosition)
			entity.model:SetAttribute("Alive", true)
			entity.model:SetAttribute("Moving", false)
			entity.model:SetAttribute("WindingUp", false)
			entity.model:SetAttribute("Enraged", false)
			entity.model:SetAttribute("StatusEffect", "")
			if entity.billboard then
				entity.billboard.Enabled = true
			end
			updateHealthBar(entity)
			fireBossStateForEntity(entity, false)
			count += 1
		end
	end
	return count
end

function EnemyService.removeEntity(entity: any)
	if not entity then
		return
	end
	entities[entity.id] = nil
	if entity.model then
		entity.model:Destroy()
	end
end

-- ---------------------------------------------------------------------------
-- Bucle de IA de enemigos y ticks de estados alterados (Heartbeat en servidor)
-- ---------------------------------------------------------------------------
local function fireTelegraph(zonePlayers: { any }, payload: any)
	local remote = Remotes.get("EnemyTelegraph")
	for _, entry in ipairs(zonePlayers) do
		remote:FireClient(entry.player, payload)
	end
end

local function spawnEnemyProjectile(entity: any, origin: Vector3, direction: Vector3, damage: number, speed: number, radius: number, color: Color3)
	local maxRange = 34
	local zonePlayers = getPlayersInZone(entity.zone, entity.bounds)
	fireTelegraph(zonePlayers, {
		kind = "projectile",
		position = Vector3.new(origin.X, 1.0, origin.Z),
		direction = direction,
		speed = speed,
		range = maxRange,
		color = color,
	})
	task.spawn(function()
		local step = speed * 0.035
		local traveled = 0
		while traveled < maxRange do
			traveled += step
			local pos = origin + direction * traveled
			if entity.bounds then
				if pos.X < entity.bounds.minX - 1 or pos.X > entity.bounds.maxX + 1
					or pos.Z < entity.bounds.minZ - 1 or pos.Z > entity.bounds.maxZ + 1 then
					return
				end
			end
			for _, entry in ipairs(getPlayersInZone(entity.zone, entity.bounds)) do
				local diff = entry.root.Position - pos
				if Vector3.new(diff.X, 0, diff.Z).Magnitude <= radius then
					if playerHitHandler then
						local hit = playerHitHandler(entry.player, damage, pos, entity)
						if hit and entity.affix and entity.affix.LifeSteal and entity.alive then
							entity.health = math.min(entity.maxHealth, entity.health + math.floor(damage * entity.affix.LifeSteal + 0.5))
							updateHealthBar(entity)
						end
					end
					return
				end
			end
			task.wait(0.035)
		end
	end)
end

local function hitPlayersInCircle(entity: any, center: Vector3, radius: number, damage: number)
	if not playerHitHandler then
		return
	end
	for _, entry in ipairs(getPlayersInZone(entity.zone, entity.bounds)) do
		local diff = entry.root.Position - center
		if Vector3.new(diff.X, 0, diff.Z).Magnitude <= radius then
			local hit = playerHitHandler(entry.player, damage, center, entity)
			if hit and entity.affix and entity.affix.LifeSteal and entity.alive then
				entity.health = math.min(entity.maxHealth, entity.health + math.floor(damage * entity.affix.LifeSteal + 0.5))
				updateHealthBar(entity)
			end
		end
	end
end

local function beginEnemyAttack(entity: any, targetPos: Vector3, zonePlayers: { any }, now: number)
	local arch = entity.archetype
	local style = arch.AttackStyle or "MeleeCircle"
	local windup = entity.windupTime
	if entity.statuses.Chill then
		windup /= (StatusEffects.List.Chill.AttackSpeedMult or 0.72)
	end
	if entity.enraged then
		windup *= 0.85
	end

	local pos = entity.hitPart.Position
	local flat = Vector3.new(targetPos.X - pos.X, 0, targetPos.Z - pos.Z)
	local dir = if flat.Magnitude > 0.01 then flat.Unit else Vector3.new(0, 0, 1)

	entity.aiState = "Windup"
	entity.stateEndsAt = now + windup
	entity.model:SetAttribute("WindingUp", true)
	entity.model:SetAttribute("Moving", false)

	if style == "MeleeCircle" then
		local center = Vector3.new(pos.X, 0, pos.Z) + dir * 2.2
		local radius = arch.AttackRadius or 5.5
		entity.pendingAttack = { kind = "circle", center = center, radius = radius, damage = entity.attackDamage }
		fireTelegraph(zonePlayers, {
			kind = "circle",
			position = center,
			radius = radius,
			duration = windup,
			color = Color3.fromRGB(255, 88, 72),
		})
	elseif style == "RangedBolt" then
		entity.pendingAttack = {
			kind = "bolt",
			origin = Vector3.new(pos.X, 1.0, pos.Z),
			direction = dir,
			damage = entity.attackDamage,
			speed = arch.ProjectileSpeed or 42,
			radius = arch.ProjectileRadius or 2.2,
			color = Color3.fromRGB(165, 220, 255),
		}
		fireTelegraph(zonePlayers, {
			kind = "line",
			position = Vector3.new(pos.X, 0, pos.Z),
			direction = dir,
			length = 22,
			duration = windup,
			color = Color3.fromRGB(175, 220, 255),
		})
	elseif style == "GroundZone" then
		local center = Vector3.new(targetPos.X, 0, targetPos.Z)
		local radius = arch.AttackRadius or 5.5
		entity.pendingAttack = { kind = "circle", center = center, radius = radius, damage = entity.attackDamage }
		fireTelegraph(zonePlayers, {
			kind = "circle",
			position = center,
			radius = radius,
			duration = windup,
			color = Color3.fromRGB(205, 110, 255),
		})
	elseif style == "BossPatterns" then
		local patterns = arch.Patterns or { "MeleeSlam", "RadialRing" }
		entity.patternIndex = (entity.patternIndex % #patterns) + 1
		local pattern = patterns[entity.patternIndex]
		if pattern == "MeleeSlam" then
			local center = Vector3.new(pos.X, 0, pos.Z) + dir * 3.5
			local radius = (arch.AttackRadius or 8.5)
			entity.pendingAttack = { kind = "circle", center = center, radius = radius, damage = math.floor(entity.attackDamage * 1.15) }
			fireTelegraph(zonePlayers, {
				kind = "circle",
				position = center,
				radius = radius,
				duration = windup,
				color = Color3.fromRGB(255, 85, 65),
			})
		elseif pattern == "RadialRing" then
			local center = Vector3.new(pos.X, 0, pos.Z)
			local radius = (arch.AttackRadius or 9.0) * 1.35
			entity.pendingAttack = { kind = "circle", center = center, radius = radius, damage = entity.attackDamage }
			fireTelegraph(zonePlayers, {
				kind = "circle",
				position = center,
				radius = radius,
				duration = windup * 1.15,
				color = Color3.fromRGB(255, 140, 55),
			})
			entity.stateEndsAt = now + windup * 1.15
		elseif pattern == "TripleBolt" then
			entity.pendingAttack = {
				kind = "triple_bolt",
				origin = Vector3.new(pos.X, 1.0, pos.Z),
				direction = dir,
				damage = math.floor(entity.attackDamage * 0.85),
				speed = arch.ProjectileSpeed or 42,
				radius = arch.ProjectileRadius or 2.3,
				color = Color3.fromRGB(255, 120, 90),
			}
			for _, deg in ipairs({ -20, 0, 20 }) do
				local rad = math.rad(deg)
				local c, s = math.cos(rad), math.sin(rad)
				local spreadDir = Vector3.new(dir.X * c - dir.Z * s, 0, dir.X * s + dir.Z * c)
				fireTelegraph(zonePlayers, {
					kind = "line",
					position = Vector3.new(pos.X, 0, pos.Z),
					direction = spreadDir,
					length = 26,
					duration = windup,
					color = Color3.fromRGB(255, 130, 85),
				})
			end
		elseif pattern == "GroundBarrage" then
			local centers = {
				Vector3.new(targetPos.X, 0, targetPos.Z),
				Vector3.new(targetPos.X + 7.5, 0, targetPos.Z - 4.5),
				Vector3.new(targetPos.X - 7.5, 0, targetPos.Z + 4.5),
			}
			entity.pendingAttack = { kind = "multi_circle", centers = centers, radius = 5.4, damage = entity.attackDamage }
			for _, c in ipairs(centers) do
				fireTelegraph(zonePlayers, {
					kind = "circle",
					position = c,
					radius = 5.4,
					duration = windup * 1.1,
					color = Color3.fromRGB(255, 90, 115),
				})
			end
			entity.stateEndsAt = now + windup * 1.1
		end
	end
end

local function executePendingAttack(entity: any)
	local atk = entity.pendingAttack
	entity.pendingAttack = nil
	entity.model:SetAttribute("WindingUp", false)
	if not atk then
		return
	end
	if atk.kind == "circle" then
		hitPlayersInCircle(entity, atk.center, atk.radius, atk.damage)
	elseif atk.kind == "multi_circle" then
		for _, c in ipairs(atk.centers) do
			hitPlayersInCircle(entity, c, atk.radius, atk.damage)
		end
	elseif atk.kind == "bolt" then
		spawnEnemyProjectile(entity, atk.origin, atk.direction, atk.damage, atk.speed, atk.radius, atk.color)
	elseif atk.kind == "triple_bolt" then
		local baseDir = atk.direction
		for _, deg in ipairs({ -20, 0, 20 }) do
			local rad = math.rad(deg)
			local c, s = math.cos(rad), math.sin(rad)
			local spreadDir = Vector3.new(baseDir.X * c - baseDir.Z * s, 0, baseDir.X * s + baseDir.Z * c)
			spawnEnemyProjectile(entity, atk.origin, spreadDir, atk.damage, atk.speed, atk.radius, atk.color)
		end
	end
end

function EnemyService.start()
	if aiStarted then
		return
	end
	aiStarted = true

	local bossSyncTimer = 0
	RunService.Heartbeat:Connect(function(dt: number)
		local now = os.clock()
		bossSyncTimer += dt
		local shouldSyncBoss = bossSyncTimer >= 0.35
		if shouldSyncBoss then
			bossSyncTimer = 0
		end

		for _, entity in pairs(entities) do
			if not entity.alive or not entity.hitPart or not entity.hitPart.Parent then
				continue
			end

			-- 1) Procesar estados alterados (expiración + DoTs)
			local immobilized = false
			local speedMult = 1
			local statusChanged = false
			for statusId, st in pairs(entity.statuses) do
				if now >= st.expiresAt then
					entity.statuses[statusId] = nil
					statusChanged = true
				else
					local def = StatusEffects.get(statusId)
					if def then
						if def.Immobilize then
							immobilized = true
						end
						if def.MoveSpeedMult then
							speedMult *= def.MoveSpeedMult
						end
						if def.TickInterval and st.nextTickAt and now >= st.nextTickAt then
							st.nextTickAt = now + def.TickInterval
							local tickDmg = (def.DamagePerTick or 4) * (st.stacks or 1)
							local res = EnemyService.applyDamage(entity, tickDmg, st.source)
							if res and damageNumberHandler then
								damageNumberHandler(res.position, res.amount, res.killed, st.source, res.kind, false, statusId)
							end
							if not entity.alive then
								break
							end
						end
					end
				end
			end
			if not entity.alive then
				continue
			end
			if statusChanged then
				updateStatusAttribute(entity)
			end

			if shouldSyncBoss and entity.isBoss then
				fireBossStateForEntity(entity, false)
			end

			-- 2) IA de movimiento y combate
			if immobilized then
				entity.model:SetAttribute("Moving", false)
				continue
			end

			if entity.aiState == "Windup" then
				if now >= entity.stateEndsAt then
					executePendingAttack(entity)
					entity.aiState = "Recover"
					entity.stateEndsAt = now + 0.32
					local cd = entity.attackCooldown
					if entity.statuses.Chill then
						cd /= (StatusEffects.List.Chill.AttackSpeedMult or 0.72)
					end
					entity.nextAttackAt = now + cd
				end
				continue
			elseif entity.aiState == "Recover" then
				if now >= entity.stateEndsAt then
					entity.aiState = "Chase"
				end
				continue
			end

			-- Buscar al jugador vivo más cercano en la misma sala.
			local zonePlayers = getPlayersInZone(entity.zone, entity.bounds)
			local pos = entity.hitPart.Position
			local nearestEntry: any = nil
			local nearestDist = math.huge
			for _, entry in ipairs(zonePlayers) do
				local diff = entry.root.Position - pos
				local d = Vector3.new(diff.X, 0, diff.Z).Magnitude
				if d < nearestDist then
					nearestDist = d
					nearestEntry = entry
				end
			end

			local arch = entity.archetype
			if not nearestEntry or nearestDist > (arch.AggroRange or 36) then
				-- Volver lentamente a su punto base si está lejos.
				local toHome = entity.spawnPosition - pos
				local homeFlat = Vector3.new(toHome.X, 0, toHome.Z)
				if homeFlat.Magnitude > 1.5 then
					local step = homeFlat.Unit * (entity.moveSpeed * 0.55 * speedMult * dt)
					entity.hitPart.CFrame = CFrame.new(pos + step)
					entity.model:SetAttribute("Moving", true)
				else
					entity.model:SetAttribute("Moving", false)
				end
				entity.aiState = "Idle"
				continue
			end

			local targetPos = nearestEntry.root.Position
			local attackRange = arch.AttackRange or 5.2
			if nearestDist <= attackRange and now >= entity.nextAttackAt then
				beginEnemyAttack(entity, targetPos, zonePlayers, now)
				continue
			end

			-- Movimiento: perseguir (o mantener distancia en arqueros/chamanes).
			local desiredMove = Vector3.zero
			local toTarget = Vector3.new(targetPos.X - pos.X, 0, targetPos.Z - pos.Z)
			local dist = toTarget.Magnitude
			local preferred = arch.PreferredRange
			if preferred then
				if dist > preferred + 2.5 then
					desiredMove = toTarget.Unit
				elseif dist < preferred - 4.0 and dist > 0.1 then
					desiredMove = -toTarget.Unit * 0.7
				end
			elseif dist > (attackRange * 0.78) then
				desiredMove = toTarget.Unit
			end

			-- Separación suave entre enemigos para evitar que se apilen.
			for _, other in pairs(entities) do
				if other ~= entity and other.alive and other.zone == entity.zone then
					local away = pos - other.hitPart.Position
					local flatAway = Vector3.new(away.X, 0, away.Z)
					local d = flatAway.Magnitude
					local minSep = (entity.hitRadius + other.hitRadius) * 1.15
					if d > 0.01 and d < minSep then
						desiredMove += flatAway.Unit * ((minSep - d) / minSep) * 1.4
					end
				end
			end

			if desiredMove.Magnitude > 0.08 then
				local step = desiredMove.Unit * (entity.moveSpeed * speedMult * dt)
				local newX = pos.X + step.X
				local newZ = pos.Z + step.Z
				if entity.bounds then
					newX = math.clamp(newX, entity.bounds.minX, entity.bounds.maxX)
					newZ = math.clamp(newZ, entity.bounds.minZ, entity.bounds.maxZ)
				end
				entity.hitPart.CFrame = CFrame.new(newX, pos.Y, newZ)
				entity.model:SetAttribute("Moving", true)
			else
				entity.model:SetAttribute("Moving", false)
			end
		end
	end)
end

return EnemyService
