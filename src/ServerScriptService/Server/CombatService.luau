-- Valida ataque, dash y habilidad en el servidor. El cliente solo pide; aquí se decide.
-- El comportamiento de ataque básico y habilidad depende de la clase elegida (Shared/Classes.luau).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local FireSpells = require(ReplicatedStorage.Shared.FireSpells)
local HieloSpells = require(ReplicatedStorage.Shared.HieloSpells)
local PaladinSpells = require(ReplicatedStorage.Shared.PaladinSpells)
local EspadachinSpells = require(ReplicatedStorage.Shared.EspadachinSpells)
local TanqueSpells = require(ReplicatedStorage.Shared.TanqueSpells)
local Items = require(ReplicatedStorage.Shared.Items)
local ItemService = require(script.Parent.ItemService)
local EnemyService = require(script.Parent.EnemyService)
local WorldService = require(script.Parent.WorldService)
local RaceService = require(script.Parent.RaceService)
local ClassService = require(script.Parent.ClassService)
local ProgressionService = require(script.Parent.ProgressionService)

local CombatService = {}

-- states[Player] = { nextAttack, nextDash, nextAbility, nextAbilityE, nextAbilityR, invulnerableUntil }
local states: { [Player]: any } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function getState(player: Player)
	local state = states[player]
	if not state then
		state = {
			nextAttack = 0,
			nextDash = 0,
			nextAbility = 0,
			nextAbilityE = 0,
			nextAbilityR = 0,
			invulnerableUntil = 0,
			noCooldowns = false,
		}
		states[player] = state
	end
	return state
end

local function isFireMage(player: Player): boolean
	return ClassService.get(player) == FireSpells.ClassId
		and ProgressionService.getElement(player) == FireSpells.ElementId
end

local function isIceMage(player: Player): boolean
	return ClassService.get(player) == HieloSpells.ClassId
		and ProgressionService.getElement(player) == HieloSpells.ElementId
end

local function isPaladin(player: Player): boolean
	return ClassService.get(player) == PaladinSpells.ClassId
		and ProgressionService.getElement(player) == PaladinSpells.ElementId
end

local function isEspadachin(player: Player): boolean
	return ClassService.get(player) == EspadachinSpells.ClassId
		and ProgressionService.getElement(player) == EspadachinSpells.ElementId
end

local function isTanque(player: Player): boolean
	return ClassService.get(player) == TanqueSpells.ClassId
		and ProgressionService.getElement(player) == TanqueSpells.ElementId
end

-- Punto objetivo a distancia maxima `range` desde `origin` en la direccion de aimPoint.
local function clampTarget(origin: Vector3, aimPoint: Vector3, range: number): Vector3
	local offset = aimPoint - origin
	local flat = Vector3.new(offset.X, 0, offset.Z)
	if flat.Magnitude > range then
		flat = flat.Unit * range
	end
	return origin + flat
end

local function sendFeedback(player: Player, payload: { [string]: any })
	Remotes.get("CombatFeedback"):FireClient(player, payload)
end

local function getAliveRoot(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or humanoid.Health <= 0 then
		return nil
	end
	return root :: BasePart
end

local function isFiniteVector3(value: any): boolean
	if typeof(value) ~= "Vector3" then
		return false
	end
	local v = value :: Vector3
	if v.X ~= v.X or v.Y ~= v.Y or v.Z ~= v.Z then
		return false -- descarta NaN
	end
	return math.abs(v.X) < 1e6 and math.abs(v.Y) < 1e6 and math.abs(v.Z) < 1e6
end

local function flatDirection(from: Vector3, toPosition: Vector3): Vector3?
	local offset = toPosition - from
	local flat = Vector3.new(offset.X, 0, offset.Z)
	if flat.Magnitude < 0.001 then
		return nil
	end
	return flat.Unit
end

function CombatService.isInvulnerable(player: Player): boolean
	local state = states[player]
	if not state then
		return false
	end
	return now() < state.invulnerableUntil
end

function CombatService.setupCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.MaxHealth = Config.Player.MaxHealth
	humanoid.Health = Config.Player.MaxHealth
	humanoid.WalkSpeed = Config.Player.WalkSpeed
	humanoid.AutoRotate = false
	if not Config.Player.JumpEnabled then
		humanoid.UseJumpPower = true
		humanoid.JumpPower = 0
		humanoid.JumpHeight = 0
	end
	local state = getState(player)
	state.nextAttack = 0
	state.nextDash = 0
	state.nextAbility = 0
	state.nextAbilityE = 0
	state.nextAbilityR = 0
	state.invulnerableUntil = 0
	-- Aplica la vida extra de las pasivas de la clase y deja la vida llena.
	ProgressionService.syncCharacter(player, true)
end

function CombatService.removePlayer(player: Player)
	states[player] = nil
end

-- Modo de pruebas del admin: sin enfriamientos para ataques y habilidades.
function CombatService.setNoCooldowns(player: Player, enabled: boolean)
	local state = getState(player)
	state.noCooldowns = enabled == true
	if not state.noCooldowns then
		state.nextAttack = 0
		state.nextDash = 0
		state.nextAbility = 0
		state.nextAbilityE = 0
		state.nextAbilityR = 0
	end
end

function CombatService.getNoCooldowns(player: Player): boolean
	local state = states[player]
	return state ~= nil and state.noCooldowns == true
end

-- Al cambiar de clase se limpian los enfriamientos de ataque y habilidad.
function CombatService.resetCooldowns(player: Player)
	local state = states[player]
	if not state then
		return
	end
	state.nextAttack = 0
	state.nextAbility = 0
	state.nextAbilityE = 0
	state.nextAbilityR = 0
end

local function fireHit(position: Vector3, amount: number, killed: boolean, source: Player, kind: string?)
	local xpReward = 0
	if killed and kind then
		local enemyData = (Config.Enemies :: any)[kind]
		if enemyData and enemyData.XpReward then
			xpReward = enemyData.XpReward
		end
	end
	Remotes.get("CombatFeedback"):FireAllClients({
		kind = "hit",
		amount = amount,
		position = position,
		killed = killed,
		source = source.Name,
		xp = xpReward,
	})
	if killed then
		RaceService.onDummyDefeated(source)
		if xpReward > 0 then
			ProgressionService.addXp(source, xpReward)
		end
		-- Botin: al matar un enemigo puede caer un objeto al inventario.
		local dropDef = Items.rollDrop(kind)
		if dropDef then
			local granted = ItemService.grantItem(source, dropDef.Id)
			if granted then
				sendFeedback(source, { kind = "notice", message = "Objeto obtenido: " .. dropDef.Name })
			end
		end
	end
end

local function damageTargets(targets: { any }, amount: number, source: Player)
	for _, entity in targets do
		local result = EnemyService.applyDamage(entity, amount, source)
		if result then
			fireHit(result.position, result.amount, result.killed, source, result.kind or entity.kind)
		end
	end
end

-- Estadísticas efectivas de un ataque básico con las pasivas de la clase aplicadas.
local function getBasicStats(basic: any, mods: any): any
	return {
		Kind = basic.Kind,
		Name = basic.Name,
		Damage = basic.Damage * (mods.damageMult or 1),
		Cooldown = basic.Cooldown * (mods.cooldownMult or 1),
		Range = basic.Range * (mods.rangeMult or 1),
		ArcDegrees = basic.ArcDegrees,
		ProjectileSpeed = basic.ProjectileSpeed,
		HitRadius = basic.HitRadius,
		HitDelay = basic.HitDelay,
	}
end

-- Proyectil del Mago: viaje simulado en el servidor (sin efectos visuales por ahora).
local function fireProjectile(player: Player, origin: Vector3, direction: Vector3, basic: any, zone: string)
	local stepSize = basic.ProjectileSpeed * 0.03
	local start = origin + Vector3.new(0, 1, 0)
	local traveled = 0
	while traveled < basic.Range and player.Parent do
		traveled += stepSize
		if traveled > basic.Range then
			traveled = basic.Range
		end
		local point = start + direction * traveled
		local targets = EnemyService.getTargetsInRadius(point, basic.HitRadius, zone)
		if #targets > 0 then
			damageTargets({ targets[1] }, basic.Damage, player)
			return
		end
		task.wait(0.03)
	end
end

local function onAttack(player: Player, aimPoint: any)
	local root = getAliveRoot(player)
	if not root then
		return
	end
	local classData = ClassService.getData(player)
	if not classData then
		return
	end
	if not isFiniteVector3(aimPoint) then
		return
	end
	local mods = ProgressionService.getModifiers(player)
	local basicBase = if isFireMage(player)
		then FireSpells.Basic
		elseif isIceMage(player) then HieloSpells.Basic
		elseif isPaladin(player) then PaladinSpells.Basic
		elseif isEspadachin(player) then EspadachinSpells.Basic
		elseif isTanque(player) then TanqueSpells.Basic
		else classData.Basic
	local basic = getBasicStats(basicBase, mods)
	local state = getState(player)
	local current = now()
	if not state.noCooldowns and current < state.nextAttack then
		return
	end
	state.nextAttack = current + basic.Cooldown

	local direction = flatDirection(root.Position, aimPoint :: Vector3)
	if not direction then
		local look = root.CFrame.LookVector
		direction = flatDirection(root.Position, root.Position + look * 5) or Vector3.new(0, 0, -1)
	end

	local zone = WorldService.getZone(root.Position)
	if basic.Kind == "Projectile" then
		task.spawn(function()
			fireProjectile(player, root.Position, direction, basic, zone)
		end)
	else
		local targets = EnemyService.getTargetsInArc(root.Position, direction, basic.Range, basic.ArcDegrees, zone)
		local hitDelay = basic.HitDelay or 0
		if hitDelay > 0 then
			task.delay(hitDelay, function()
				if player.Parent then
					damageTargets(targets, basic.Damage, player)
				end
			end)
		else
			damageTargets(targets, basic.Damage, player)
		end
	end
end

local function onDash(player: Player)
	local root = getAliveRoot(player)
	if not root or not ClassService.isChosen(player) then
		return
	end
	local state = getState(player)
	local current = now()
	if not state.noCooldowns and current < state.nextDash then
		sendFeedback(player, {
			kind = "denied",
			action = "dash",
			remaining = state.nextDash - current,
		})
		return
	end
	state.nextDash = current + Config.Dash.Cooldown
	state.invulnerableUntil = current + Config.Dash.Invulnerability
end

local function onAbility(player: Player, aimPoint: any)
	local root = getAliveRoot(player)
	if not root then
		return
	end
	local classData = ClassService.getData(player)
	if not classData then
		return
	end
	-- Mago de Fuego: Q = Explosión Ígnea (requiere el nodo Q de Fuego).
	if isFireMage(player) then
		local spell = FireSpells.Spells.Q
		if not ProgressionService.hasNode(player, spell.NodeId) then
			sendFeedback(player, { kind = "denied", action = "ability", reason = "locked", remaining = 0 })
			return
		end
		if not isFiniteVector3(aimPoint) then
			return
		end
		local state = getState(player)
		local current = now()
		if not state.noCooldowns and current < state.nextAbility then
			sendFeedback(player, { kind = "denied", action = "ability", remaining = state.nextAbility - current })
			return
		end
		state.nextAbility = current + spell.Cooldown
		local target = clampTarget(root.Position, aimPoint :: Vector3, spell.Range)
		local zone = WorldService.getZone(root.Position)
		task.delay(spell.Delay or 0, function()
			if not player.Parent then
				return
			end
			local liveRoot = getAliveRoot(player)
			if not liveRoot or WorldService.getZone(liveRoot.Position) ~= zone then
				return
			end
			local targets = EnemyService.getTargetsInRadius(target, spell.Radius, zone)
			damageTargets(targets, spell.Damage, player)
		end)
		return
	end

	-- Mago de Hielo: Q = Lanzas de Escarcha (varios impactos en el área señalada).
	if isIceMage(player) then
		local spell = HieloSpells.Spells.Q
		if not ProgressionService.hasNode(player, spell.NodeId) then
			sendFeedback(player, { kind = "denied", action = "ability", reason = "locked", remaining = 0 })
			return
		end
		if not isFiniteVector3(aimPoint) then
			return
		end
		local state = getState(player)
		local current = now()
		if not state.noCooldowns and current < state.nextAbility then
			sendFeedback(player, { kind = "denied", action = "ability", remaining = state.nextAbility - current })
			return
		end
		state.nextAbility = current + spell.Cooldown
		local target = clampTarget(root.Position, aimPoint :: Vector3, spell.Range)
		local zone = WorldService.getZone(root.Position)
		for _, hit in spell.Hits do
			task.delay(hit.Time, function()
				if not player.Parent then
					return
				end
				local liveRoot = getAliveRoot(player)
				if not liveRoot or WorldService.getZone(liveRoot.Position) ~= zone then
					return
				end
				local targets = EnemyService.getTargetsInRadius(target, hit.Radius or spell.Radius, zone)
				damageTargets(targets, hit.Damage, player)
			end)
		end
		return
	end

	-- Tanque: Q = Grito de Guerra (onda de 360° alrededor del jugador).
	if isTanque(player) then
		local spell = TanqueSpells.Spells.Q
		if not ProgressionService.hasNode(player, spell.NodeId) then
			sendFeedback(player, { kind = "denied", action = "ability", reason = "locked", remaining = 0 })
			return
		end
		local state = getState(player)
		local current = now()
		if not state.noCooldowns and current < state.nextAbility then
			sendFeedback(player, { kind = "denied", action = "ability", remaining = state.nextAbility - current })
			return
		end
		state.nextAbility = current + spell.Cooldown
		local zone = WorldService.getZone(root.Position)
		task.delay(spell.Delay or 0, function()
			if not player.Parent then
				return
			end
			-- La onda sigue al jugador: se mide desde su posición en el impacto.
			local liveRoot = getAliveRoot(player)
			if not liveRoot or WorldService.getZone(liveRoot.Position) ~= zone then
				return
			end
			local targets = EnemyService.getTargetsInRadius(liveRoot.Position, spell.Radius, zone)
			damageTargets(targets, spell.Damage, player)
		end)
		return
	end

	-- Espadachin: Q = Tornado de Filos (viaja delante del jugador hacia el cursor).
	if isEspadachin(player) then
		local spell = EspadachinSpells.Spells.Q
		if not ProgressionService.hasNode(player, spell.NodeId) then
			sendFeedback(player, { kind = "denied", action = "ability", reason = "locked", remaining = 0 })
			return
		end
		if not isFiniteVector3(aimPoint) then
			return
		end
		local state = getState(player)
		local current = now()
		if not state.noCooldowns and current < state.nextAbility then
			sendFeedback(player, { kind = "denied", action = "ability", remaining = state.nextAbility - current })
			return
		end
		state.nextAbility = current + spell.Cooldown

		local start = root.Position
		local direction = flatDirection(start, aimPoint :: Vector3)
		if not direction then
			local look = root.CFrame.LookVector
			direction = flatDirection(start, start + look * 5) or Vector3.new(0, 0, -1)
		end
		local offset = (aimPoint :: Vector3) - start
		local flat = Vector3.new(offset.X, 0, offset.Z)
		local dist = math.min(flat.Magnitude, spell.Range)
		local startDist = spell.StartOffset
		local endDist = math.max(startDist, dist)
		local pointA = start + direction * startDist
		local pointB = start + direction * endDist
		local pathLength = (pointB - pointA).Magnitude
		local zone = WorldService.getZone(start)

		-- Cada enemigo del recorrido recibe el golpe cuando el tornado pasa por su
		-- posición (mismo instante que el avance visible en la animación).
		local targets = EnemyService.getTargetsInSegment(pointA, pointB, spell.HitRadius, zone)
		for _, entity in targets do
			local pos = entity.hitPart.Position
			local tFrac = 0
			if pathLength > 0.001 then
				tFrac = math.clamp(((pos - pointA):Dot(direction)) / pathLength, 0, 1)
			end
			local hitTime = spell.TravelStart + tFrac * spell.TravelDuration
			local targetEntity = entity
			task.delay(hitTime, function()
				if not player.Parent then
					return
				end
				local liveRoot = getAliveRoot(player)
				if not liveRoot or WorldService.getZone(liveRoot.Position) ~= zone then
					return
				end
				damageTargets({ targetEntity }, spell.Damage, player)
			end)
		end
		return
	end

	-- Paladin: Q = Tajo Circular (área alrededor del personaje, igual radio que el Golpe Giratorio).
	if isPaladin(player) then
		local spell = PaladinSpells.Spells.Q
		if not ProgressionService.hasNode(player, spell.NodeId) then
			sendFeedback(player, { kind = "denied", action = "ability", reason = "locked", remaining = 0 })
			return
		end
		local state = getState(player)
		local current = now()
		if not state.noCooldowns and current < state.nextAbility then
			sendFeedback(player, { kind = "denied", action = "ability", remaining = state.nextAbility - current })
			return
		end
		state.nextAbility = current + spell.Cooldown
		local castPosition = root.Position
		local zone = WorldService.getZone(castPosition)
		task.delay(spell.Delay or 0, function()
			if not player.Parent then
				return
			end
			local liveRoot = getAliveRoot(player)
			if not liveRoot or WorldService.getZone(liveRoot.Position) ~= zone then
				return
			end
			local targets = EnemyService.getTargetsInRadius(castPosition, spell.Radius, zone)
			damageTargets(targets, spell.Damage, player)
		end)
		return
	end

	local mods = ProgressionService.getModifiers(player)
	if not mods.abilityUnlocked then
		sendFeedback(player, {
			kind = "denied",
			action = "ability",
			reason = "locked",
			remaining = 0,
		})
		return
	end
	local ability = classData.Ability
	local state = getState(player)
	local current = now()
	if not state.noCooldowns and current < state.nextAbility then
		sendFeedback(player, {
			kind = "denied",
			action = "ability",
			remaining = state.nextAbility - current,
		})
		return
	end
	state.nextAbility = current + ability.Cooldown

	local zone = WorldService.getZone(root.Position)
	if ability.Kind == "Meteor" then
		if not isFiniteVector3(aimPoint) then
			return
		end
		local offset = (aimPoint :: Vector3) - root.Position
		local flat = Vector3.new(offset.X, 0, offset.Z)
		if flat.Magnitude > ability.Range then
			flat = flat.Unit * ability.Range
		end
		local target = root.Position + flat

		-- Sin gráficos por ahora: tras un breve delay el impacto daña el área señalada.
		task.delay(ability.Delay, function()
			if not player.Parent then
				return
			end
			local liveRoot = getAliveRoot(player)
			if not liveRoot or WorldService.getZone(liveRoot.Position) ~= zone then
				return
			end
			local targets = EnemyService.getTargetsInRadius(target, ability.Radius, zone)
			damageTargets(targets, ability.Damage, player)
		end)
	else
		local targets = EnemyService.getTargetsInRadius(root.Position, ability.Radius, zone)
		damageTargets(targets, ability.Damage, player)
	end
end

-- Mago de Fuego: E = Vórtice de Fuego (daño por ticks en el área).
-- Paladin: E = Embestida (carga hacia el cursor que daña a los enemigos del recorrido).
local function onAbilityE(player: Player, aimPoint: any)
	local root = getAliveRoot(player)
	if not root then
		return
	end

	-- Mago de Hielo: E = Rueda de Escarcha (viaja hacia el cursor dañando a su paso).
	if isIceMage(player) then
		local spell = HieloSpells.Spells.E
		if not ProgressionService.hasNode(player, spell.NodeId) then
			sendFeedback(player, { kind = "denied", action = "e", reason = "locked", remaining = 0 })
			return
		end
		if not isFiniteVector3(aimPoint) then
			return
		end
		local state = getState(player)
		local current = now()
		if not state.noCooldowns and current < state.nextAbilityE then
			sendFeedback(player, { kind = "denied", action = "e", remaining = state.nextAbilityE - current })
			return
		end
		state.nextAbilityE = current + spell.Cooldown

		local start = root.Position
		local direction = flatDirection(start, aimPoint :: Vector3)
		if not direction then
			local look = root.CFrame.LookVector
			direction = flatDirection(start, start + look * 5) or Vector3.new(0, 0, -1)
		end
		local offset = (aimPoint :: Vector3) - start
		local flat = Vector3.new(offset.X, 0, offset.Z)
		local dist = math.min(flat.Magnitude, spell.Range)
		local startDist = spell.StartOffset
		local endDist = math.max(startDist, dist)
		local pointA = start + direction * startDist
		local pointB = start + direction * endDist
		local pathLength = (pointB - pointA).Magnitude
		local zone = WorldService.getZone(start)
		local targets = EnemyService.getTargetsInSegment(pointA, pointB, spell.HitRadius, zone)
		for _, entity in targets do
			local pos = entity.hitPart.Position
			local tFrac = 0
			if pathLength > 0.001 then
				tFrac = math.clamp(((pos - pointA):Dot(direction)) / pathLength, 0, 1)
			end
			local hitTime = spell.TravelStart + tFrac * spell.TravelDuration
			local targetEntity = entity
			task.delay(hitTime, function()
				if not player.Parent then
					return
				end
				local liveRoot = getAliveRoot(player)
				if not liveRoot or WorldService.getZone(liveRoot.Position) ~= zone then
					return
				end
				damageTargets({ targetEntity }, spell.Damage, player)
			end)
		end
		return
	end

	-- Tanque: E = Pisotón Titánico (abanico de 180° hacia el cursor, siguiendo al jugador).
	if isTanque(player) then
		local spell = TanqueSpells.Spells.E
		if not ProgressionService.hasNode(player, spell.NodeId) then
			sendFeedback(player, { kind = "denied", action = "e", reason = "locked", remaining = 0 })
			return
		end
		if not isFiniteVector3(aimPoint) then
			return
		end
		local state = getState(player)
		local current = now()
		if not state.noCooldowns and current < state.nextAbilityE then
			sendFeedback(player, { kind = "denied", action = "e", remaining = state.nextAbilityE - current })
			return
		end
		state.nextAbilityE = current + spell.Cooldown

		local start = root.Position
		local direction = flatDirection(start, aimPoint :: Vector3)
		if not direction then
			local look = root.CFrame.LookVector
			direction = flatDirection(start, start + look * 5) or Vector3.new(0, 0, -1)
		end
		local zone = WorldService.getZone(start)
		task.delay(spell.Delay or 0, function()
			if not player.Parent then
				return
			end
			local liveRoot = getAliveRoot(player)
			if not liveRoot or WorldService.getZone(liveRoot.Position) ~= zone then
				return
			end
			local targets = EnemyService.getTargetsInArc(liveRoot.Position, direction, spell.Range, spell.ArcDegrees, zone)
			damageTargets(targets, spell.Damage, player)
		end)
		return
	end

	if isEspadachin(player) then
		local spell = EspadachinSpells.Spells.E
		if not ProgressionService.hasNode(player, spell.NodeId) then
			sendFeedback(player, { kind = "denied", action = "e", reason = "locked", remaining = 0 })
			return
		end
		if not isFiniteVector3(aimPoint) then
			return
		end
		local state = getState(player)
		local current = now()
		if not state.noCooldowns and current < state.nextAbilityE then
			sendFeedback(player, { kind = "denied", action = "e", remaining = state.nextAbilityE - current })
			return
		end
		state.nextAbilityE = current + spell.Cooldown

		local target = clampTarget(root.Position, aimPoint :: Vector3, spell.Range)
		local zone = WorldService.getZone(root.Position)
		for _, hit in spell.Hits do
			task.delay(hit.Time, function()
				if not player.Parent then
					return
				end
				local liveRoot = getAliveRoot(player)
				if not liveRoot or WorldService.getZone(liveRoot.Position) ~= zone then
					return
				end
				local targets = EnemyService.getTargetsInRadius(target, hit.Radius or spell.Radius, zone)
				damageTargets(targets, hit.Damage, player)
			end)
		end
		return
	end

	if isPaladin(player) then
		local spell = PaladinSpells.Spells.E
		if not ProgressionService.hasNode(player, spell.NodeId) then
			sendFeedback(player, { kind = "denied", action = "e", reason = "locked", remaining = 0 })
			return
		end
		if not isFiniteVector3(aimPoint) then
			return
		end
		local state = getState(player)
		local current = now()
		if not state.noCooldowns and current < state.nextAbilityE then
			sendFeedback(player, { kind = "denied", action = "e", remaining = state.nextAbilityE - current })
			return
		end
		state.nextAbilityE = current + spell.Cooldown

		local start = root.Position
		local direction = flatDirection(start, aimPoint :: Vector3)
		if not direction then
			local look = root.CFrame.LookVector
			direction = flatDirection(start, start + look * 5) or Vector3.new(0, 0, -1)
		end
		local finish = start + direction * spell.Distance
		local zone = WorldService.getZone(start)
		task.delay(spell.HitDelay or 0, function()
			if not player.Parent then
				return
			end
			local liveRoot = getAliveRoot(player)
			if not liveRoot or WorldService.getZone(liveRoot.Position) ~= zone then
				return
			end
			local targets = EnemyService.getTargetsInSegment(start, finish, spell.Width, zone)
			damageTargets(targets, spell.Damage, player)
		end)
		return
	end

	if not isFireMage(player) then
		return
	end
	local spell = FireSpells.Spells.E
	if not ProgressionService.hasNode(player, spell.NodeId) then
		sendFeedback(player, { kind = "denied", action = "e", reason = "locked", remaining = 0 })
		return
	end
	if not isFiniteVector3(aimPoint) then
		return
	end
	local state = getState(player)
	local current = now()
	if not state.noCooldowns and current < state.nextAbilityE then
		sendFeedback(player, { kind = "denied", action = "e", remaining = state.nextAbilityE - current })
		return
	end
	state.nextAbilityE = current + spell.Cooldown

	local target = clampTarget(root.Position, aimPoint :: Vector3, spell.Range)
	local zone = WorldService.getZone(root.Position)
	task.spawn(function()
		local ticks = math.max(1, math.floor(spell.Duration / spell.TickInterval + 0.001))
		for _ = 1, ticks do
			if not player.Parent then
				return
			end
			local liveRoot = getAliveRoot(player)
			if not liveRoot or WorldService.getZone(liveRoot.Position) ~= zone then
				return
			end
			local targets = EnemyService.getTargetsInRadius(target, spell.Radius, zone)
			damageTargets(targets, spell.Damage, player)
			task.wait(spell.TickInterval)
		end
	end)
end

-- Mago de Fuego: R = Cataclismo Estelar (golpes en los momentos de impacto de la animación).
-- Paladin: R = Espada Gigante (cae al frente y explota en un área grande).
local function onAbilityR(player: Player, aimPoint: any)
	local root = getAliveRoot(player)
	if not root then
		return
	end

	-- Mago de Hielo: R = Estallido de Escarcha (explosión en el punto del cursor).
	if isIceMage(player) then
		local spell = HieloSpells.Spells.R
		if not ProgressionService.hasNode(player, spell.NodeId) then
			sendFeedback(player, { kind = "denied", action = "r", reason = "locked", remaining = 0 })
			return
		end
		if not isFiniteVector3(aimPoint) then
			return
		end
		local state = getState(player)
		local current = now()
		if not state.noCooldowns and current < state.nextAbilityR then
			sendFeedback(player, { kind = "denied", action = "r", remaining = state.nextAbilityR - current })
			return
		end
		state.nextAbilityR = current + spell.Cooldown
		local target = clampTarget(root.Position, aimPoint :: Vector3, spell.Range)
		local zone = WorldService.getZone(root.Position)
		task.delay(spell.Delay or 0, function()
			if not player.Parent then
				return
			end
			local liveRoot = getAliveRoot(player)
			if not liveRoot or WorldService.getZone(liveRoot.Position) ~= zone then
				return
			end
			local targets = EnemyService.getTargetsInRadius(target, spell.Radius, zone)
			damageTargets(targets, spell.Damage, player)
		end)
		return
	end

	-- Tanque: R = Escudos Titánicos (caen alrededor del jugador; al impactar quedan fijos en ese punto).
	if isTanque(player) then
		local spell = TanqueSpells.Spells.R
		if not ProgressionService.hasNode(player, spell.NodeId) then
			sendFeedback(player, { kind = "denied", action = "r", reason = "locked", remaining = 0 })
			return
		end
		local state = getState(player)
		local current = now()
		if not state.noCooldowns and current < state.nextAbilityR then
			sendFeedback(player, { kind = "denied", action = "r", remaining = state.nextAbilityR - current })
			return
		end
		state.nextAbilityR = current + spell.Cooldown
		local zone = WorldService.getZone(root.Position)
		task.delay(spell.Delay or 0, function()
			if not player.Parent then
				return
			end
			local liveRoot = getAliveRoot(player)
			if not liveRoot or WorldService.getZone(liveRoot.Position) ~= zone then
				return
			end
			local targets = EnemyService.getTargetsInRadius(liveRoot.Position, spell.Radius, zone)
			damageTargets(targets, spell.Damage, player)
		end)
		return
	end

	if isEspadachin(player) then
		local spell = EspadachinSpells.Spells.R
		if not ProgressionService.hasNode(player, spell.NodeId) then
			sendFeedback(player, { kind = "denied", action = "r", reason = "locked", remaining = 0 })
			return
		end
		if not isFiniteVector3(aimPoint) then
			return
		end
		local state = getState(player)
		local current = now()
		if not state.noCooldowns and current < state.nextAbilityR then
			sendFeedback(player, { kind = "denied", action = "r", remaining = state.nextAbilityR - current })
			return
		end
		state.nextAbilityR = current + spell.Cooldown

		local target = clampTarget(root.Position, aimPoint :: Vector3, spell.Range)
		local zone = WorldService.getZone(root.Position)
		for _, hit in spell.Hits do
			task.delay(hit.Time, function()
				if not player.Parent then
					return
				end
				local liveRoot = getAliveRoot(player)
				if not liveRoot or WorldService.getZone(liveRoot.Position) ~= zone then
					return
				end
				local targets = EnemyService.getTargetsInRadius(target, hit.Radius or spell.Radius, zone)
				damageTargets(targets, hit.Damage, player)
			end)
		end
		return
	end

	if isPaladin(player) then
		local spell = PaladinSpells.Spells.R
		if not ProgressionService.hasNode(player, spell.NodeId) then
			sendFeedback(player, { kind = "denied", action = "r", reason = "locked", remaining = 0 })
			return
		end
		if not isFiniteVector3(aimPoint) then
			return
		end
		local state = getState(player)
		local current = now()
		if not state.noCooldowns and current < state.nextAbilityR then
			sendFeedback(player, { kind = "denied", action = "r", remaining = state.nextAbilityR - current })
			return
		end
		state.nextAbilityR = current + spell.Cooldown

		local target = clampTarget(root.Position, aimPoint :: Vector3, spell.Range)
		local zone = WorldService.getZone(root.Position)
		task.delay(spell.Delay or 0, function()
			if not player.Parent then
				return
			end
			local liveRoot = getAliveRoot(player)
			if not liveRoot or WorldService.getZone(liveRoot.Position) ~= zone then
				return
			end
			local targets = EnemyService.getTargetsInRadius(target, spell.Radius, zone)
			damageTargets(targets, spell.Damage, player)
		end)
		return
	end

	if not isFireMage(player) then
		return
	end
	local spell = FireSpells.Spells.R
	if not ProgressionService.hasNode(player, spell.NodeId) then
		sendFeedback(player, { kind = "denied", action = "r", reason = "locked", remaining = 0 })
		return
	end
	if not isFiniteVector3(aimPoint) then
		return
	end
	local state = getState(player)
	local current = now()
	if not state.noCooldowns and current < state.nextAbilityR then
		sendFeedback(player, { kind = "denied", action = "r", remaining = state.nextAbilityR - current })
		return
	end
	state.nextAbilityR = current + spell.Cooldown

	local target = clampTarget(root.Position, aimPoint :: Vector3, spell.Range)
	local zone = WorldService.getZone(root.Position)
	for _, hit in spell.Hits do
		task.delay(hit.Time, function()
			if not player.Parent then
				return
			end
			local liveRoot = getAliveRoot(player)
			if not liveRoot or WorldService.getZone(liveRoot.Position) ~= zone then
				return
			end
			local targets = EnemyService.getTargetsInRadius(target, hit.Radius or spell.Radius, zone)
			damageTargets(targets, hit.Damage, player)
		end)
	end
end

function CombatService.start()
	Remotes.get("Attack").OnServerEvent:Connect(onAttack)
	Remotes.get("Dash").OnServerEvent:Connect(onDash)
	Remotes.get("Ability").OnServerEvent:Connect(onAbility)
	Remotes.get("AbilityE").OnServerEvent:Connect(onAbilityE)
	Remotes.get("AbilityR").OnServerEvent:Connect(onAbilityR)
end

return CombatService
