-- Servidor: valida y ejecuta ataques básicos, dash y habilidades Q/E/R usando
-- SpellCatalog (6 ramas completas incluyendo Mago de Tierra), StatsService
-- (críticos, defensa, escudos, pasivas raciales y boons), estados alterados,
-- economía, botín y ciclo de derrota roguelike.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SpellCatalog = require(ReplicatedStorage.Shared.SpellCatalog)
local Items = require(ReplicatedStorage.Shared.Items)
local ItemService = require(script.Parent.ItemService)
local EnemyService = require(script.Parent.EnemyService)
local WorldService = require(script.Parent.WorldService)
local RaceService = require(script.Parent.RaceService)
local ClassService = require(script.Parent.ClassService)
local ProgressionService = require(script.Parent.ProgressionService)
local StatsService = require(script.Parent.StatsService)
local EconomyService = require(script.Parent.EconomyService)
local QuestService = require(script.Parent.QuestService)
local TowerService = require(script.Parent.TowerService)
local ProfileService = require(script.Parent.ProfileService)

local CombatService = {}

local states: { [Player]: any } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function getState(player: Player): any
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

local function sendFeedback(player: Player, payload: { [string]: any })
	if player.Parent then
		Remotes.get("CombatFeedback"):FireClient(player, payload)
	end
end

local function broadcastCast(player: Player, animProfile: string, direction: Vector3)
	Remotes.get("CombatFeedback"):FireAllClients({
		kind = "cast",
		playerId = player.UserId,
		animProfile = animProfile,
		direction = direction,
	})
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
		return false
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

local function clampTarget(origin: Vector3, aimPoint: Vector3, range: number): Vector3
	local offset = aimPoint - origin
	local flat = Vector3.new(offset.X, 0, offset.Z)
	if flat.Magnitude > range then
		flat = flat.Unit * range
	end
	return origin + flat
end

local function effectiveCooldown(player: Player, baseCooldown: number, isDash: boolean?): number
	local stats = StatsService.get(player)
	local cdr = if isDash then (stats.dashCooldownReduction or 0) else (stats.cooldownReduction or 0)
	return math.max(0.15, baseCooldown * (1 - cdr))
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
	StatsService.recompute(player, true)
end

function CombatService.removePlayer(player: Player)
	states[player] = nil
end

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

local function handleEnemyKill(source: Player, entity: any)
	if not source or not source.Parent then
		return
	end
	local stats = StatsService.get(source)
	local profile = ProfileService.get(source)
	profile.stats.kills = (profile.stats.kills or 0) + 1
	if entity.isBoss then
		profile.stats.bossKills = (profile.stats.bossKills or 0) + 1
	elseif entity.isElite then
		profile.stats.eliteKills = (profile.stats.eliteKills or 0) + 1
	end
	ProfileService.markDirty(source)

	-- Curación al matar (si el jugador posee ese modificador).
	if (stats.healOnKillPct or 0) > 0 then
		StatsService.heal(source, math.floor(stats.maxHealth * stats.healOnKillPct + 0.5))
	end

	-- XP (con bonus racial).
	local baseXp = entity.xpReward or 14
	local finalXp = math.floor(baseXp * (1 + (stats.xpBonus or 0)) + 0.5)
	if finalXp > 0 then
		ProgressionService.addXp(source, finalXp)
	end

	-- Oro (con bonus racial).
	local baseGold = math.random(entity.goldMin or 12, entity.goldMax or 20)
	local finalGold = math.floor(baseGold * (1 + (stats.goldBonus or 0)) + 0.5)
	if finalGold > 0 then
		EconomyService.addGold(source, finalGold, "kill")
	end

	-- Giro bonus en Jefes.
	if (entity.spinReward or 0) > 0 then
		RaceService.grantSpins(source, entity.spinReward, "¡Jefe derrotado! +" .. tostring(entity.spinReward) .. " giro")
	else
		RaceService.onDummyDefeated(source)
	end

	-- Botín de equipo (garantizado en Jefes, mayor chance en Élites).
	local bonusChance = (stats.dropChanceBonus or 0) + (if entity.isElite then 0.30 else 0)
	local dropDef = Items.rollDrop(entity.kind, bonusChance, entity.isBoss == true)
	if dropDef then
		local granted = ItemService.grantItem(source, dropDef.Id)
		if granted then
			sendFeedback(source, { kind = "loot", message = "Botín obtenido: " .. dropDef.Name, rarity = dropDef.Rarity })
		end
	end

	-- Misiones.
	QuestService.record(source, "kill_any", 1)
	if entity.kind == "Skeleton" or entity.kind == "SkeletonArcher" or entity.kind == "SkeletonCaptain" or entity.kind == "BoneLord" then
		QuestService.record(source, "kill_skeleton", 1)
	elseif entity.kind == "Orc" or entity.kind == "OrcShaman" or entity.kind == "OrcWarlord" then
		QuestService.record(source, "kill_orc", 1)
	end
	if entity.isElite then
		QuestService.record(source, "kill_elite", 1)
	end
	if entity.isBoss then
		QuestService.record(source, "kill_boss", 1)
	end
end

local function emitHitFeedback(position: Vector3, amount: number, killed: boolean, source: Player?, kind: string?, crit: boolean?, statusId: string?)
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
		crit = crit == true,
		status = statusId,
		source = if source then source.Name else "",
		xp = xpReward,
	})
end

local function applyStatusesOnHit(entity: any, source: Player, spellStatus: any?)
	if not entity or not entity.alive then
		return
	end
	if spellStatus and math.random() <= (spellStatus.Chance or 1) then
		EnemyService.applyStatus(entity, spellStatus.Id, spellStatus.Duration, source)
	end
	local stats = StatsService.get(source)
	for _, proc in ipairs(stats.onHitStatuses or {}) do
		if math.random() <= (proc.Chance or 0.25) then
			EnemyService.applyStatus(entity, proc.Id, proc.Duration, source)
		end
	end
end

local function damageTargets(targets: { any }, baseAmount: number, source: Player, spellStatus: any?, zone: string?, allowDragonProc: boolean?)
	for _, entity in ipairs(targets) do
		local rolledDamage, isCrit = StatsService.rollOutgoingDamage(source, baseAmount)
		local result = EnemyService.applyDamage(entity, rolledDamage, source)
		if result then
			emitHitFeedback(result.position, result.amount, result.killed, source, result.kind or entity.kind, isCrit, nil)
			if result.killed then
				handleEnemyKill(source, result.entity or entity)
			else
				applyStatusesOnHit(entity, source, spellStatus)
			end

			-- Pasiva Dracónido: cada 4º impacto libera Aliento Dracónico en área.
			if allowDragonProc ~= false then
				local dragon = StatsService.registerPlayerHit(source)
				if dragon then
					local burstOrigin = entity.hitPart.Position
					local burstTargets = EnemyService.getTargetsInRadius(burstOrigin, dragon.BurstRadius or 7.5, zone or entity.zone)
					Remotes.get("CombatFeedback"):FireAllClients({
						kind = "dragon_breath",
						position = Vector3.new(burstOrigin.X, 0.2, burstOrigin.Z),
						radius = dragon.BurstRadius or 7.5,
					})
					damageTargets(burstTargets, dragon.BurstDamage or 22, source, { Id = "Burn", Chance = 1, Duration = 3.2 }, zone or entity.zone, false)
				end
			end
		end
	end
end

local function fireProjectile(player: Player, origin: Vector3, direction: Vector3, basic: any, zone: string, spellStatus: any?)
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
			damageTargets({ targets[1] }, basic.Damage, player, spellStatus, zone, true)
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
	local classId = ClassService.get(player)
	if not classId then
		return
	end
	if not isFiniteVector3(aimPoint) then
		return
	end
	local subtypeId = ProgressionService.getElement(player)
	local branch = SpellCatalog.getBranch(classId, subtypeId)
	local basicBase = SpellCatalog.getBasic(classId, subtypeId)
	if not basicBase then
		return
	end
	local mods = ProgressionService.getModifiers(player)
	local cooldown = effectiveCooldown(player, basicBase.Cooldown * (mods.cooldownMult or 1), false)
	local state = getState(player)
	local current = now()
	if not state.noCooldowns and current < state.nextAttack then
		return
	end
	state.nextAttack = current + cooldown

	local direction = flatDirection(root.Position, aimPoint :: Vector3)
	if not direction then
		local look = root.CFrame.LookVector
		direction = flatDirection(root.Position, root.Position + look * 5) or Vector3.new(0, 0, -1)
	end

	broadcastCast(player, SpellCatalog.getBasicAnim(classId, subtypeId), direction)

	local zone = WorldService.getZone(root.Position)
	local range = basicBase.Range * (mods.rangeMult or 1)
	local basicStatus = if branch then branch.BasicStatus else basicBase.StatusEffect

	if basicBase.Kind == "Projectile" then
		local projData = {
			Damage = basicBase.Damage,
			Range = range,
			ProjectileSpeed = basicBase.ProjectileSpeed,
			HitRadius = basicBase.HitRadius,
		}
		task.spawn(function()
			fireProjectile(player, root.Position, direction, projData, zone, basicStatus)
		end)
	else
		local hitDelay = basicBase.HitDelay or 0
		if hitDelay > 0 then
			local castPos = root.Position
			task.delay(hitDelay, function()
				if not player.Parent then
					return
				end
				local liveRoot = getAliveRoot(player)
				local origin = if liveRoot then liveRoot.Position else castPos
				local targets = EnemyService.getTargetsInArc(origin, direction, range, basicBase.ArcDegrees, zone)
				damageTargets(targets, basicBase.Damage, player, basicStatus, zone, true)
			end)
		else
			local targets = EnemyService.getTargetsInArc(root.Position, direction, range, basicBase.ArcDegrees, zone)
			damageTargets(targets, basicBase.Damage, player, basicStatus, zone, true)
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
	local cd = effectiveCooldown(player, Config.Dash.Cooldown, true)
	state.nextDash = current + cd
	state.invulnerableUntil = current + Config.Dash.Invulnerability
end

-- Ejecución unificada de cualquier hechizo Q / E / R de cualquiera de las 6 ramas.
local function castBranchSpell(player: Player, spellKey: string, aimPoint: any)
	local root = getAliveRoot(player)
	if not root then
		return
	end
	local classId = ClassService.get(player)
	if not classId then
		return
	end
	local subtypeId = ProgressionService.getElement(player)
	local branch = SpellCatalog.getBranch(classId, subtypeId)
	local spell = SpellCatalog.getSpell(classId, subtypeId, spellKey)
	if not spell then
		return
	end

	local cdField = if spellKey == "E" then "nextAbilityE" elseif spellKey == "R" then "nextAbilityR" else "nextAbility"
	local actionKey = if spellKey == "E" then "e" elseif spellKey == "R" then "r" else "ability"

	-- Verificar desbloqueo del nodo en el árbol.
	if spell.NodeId then
		if not ProgressionService.hasNode(player, spell.NodeId) then
			sendFeedback(player, { kind = "denied", action = actionKey, reason = "locked", remaining = 0 })
			return
		end
	else
		local mods = ProgressionService.getModifiers(player)
		if not mods.abilityUnlocked then
			sendFeedback(player, { kind = "denied", action = actionKey, reason = "locked", remaining = 0 })
			return
		end
	end

	local state = getState(player)
	local current = now()
	if not state.noCooldowns and current < state[cdField] then
		sendFeedback(player, { kind = "denied", action = actionKey, remaining = state[cdField] - current })
		return
	end
	state[cdField] = current + effectiveCooldown(player, spell.Cooldown, false)

	local start = root.Position
	local validAim = if isFiniteVector3(aimPoint) then (aimPoint :: Vector3) else (start + root.CFrame.LookVector * (spell.Range or 10))
	local direction = flatDirection(start, validAim) or flatDirection(start, start + root.CFrame.LookVector * 5) or Vector3.new(0, 0, -1)
	local zone = WorldService.getZone(start)

	broadcastCast(player, SpellCatalog.getSpellAnim(classId, subtypeId, spellKey), direction)

	-- Auto-curaciones y escudos de rama/hechizo (Paladín, Tanque, Mago de Tierra).
	if branch and branch.SpellHeal and branch.SpellHeal[spellKey] then
		StatsService.heal(player, branch.SpellHeal[spellKey])
	end
	if branch and branch.SpellShield and branch.SpellShield[spellKey] then
		StatsService.grantShield(player, branch.SpellShield[spellKey], 7.0)
	end
	if spell.SelfShield and spell.SelfShield > 0 then
		StatsService.grantShield(player, spell.SelfShield, spell.SelfShieldDuration or 7.0)
	end

	local spellStatus = spell.StatusEffect or (if branch and branch.SpellStatus then branch.SpellStatus[spellKey] else nil)
	local kind = spell.Kind

	if kind == "Vortex" then
		local target = clampTarget(start, validAim, spell.Range)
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
				damageTargets(targets, spell.Damage, player, spellStatus, zone, true)
				task.wait(spell.TickInterval)
			end
		end)
	elseif spell.Hits then
		local target = clampTarget(start, validAim, spell.Range)
		for _, hit in ipairs(spell.Hits) do
			task.delay(hit.Time, function()
				if not player.Parent then
					return
				end
				local liveRoot = getAliveRoot(player)
				if not liveRoot or WorldService.getZone(liveRoot.Position) ~= zone then
					return
				end
				local targets = EnemyService.getTargetsInRadius(target, hit.Radius or spell.Radius, zone)
				damageTargets(targets, hit.Damage, player, spellStatus, zone, true)
			end)
		end
	elseif kind == "Tornado" or kind == "FrostWheel" or kind == "EarthLance" then
		local offset = validAim - start
		local flat = Vector3.new(offset.X, 0, offset.Z)
		local dist = math.min(flat.Magnitude, spell.Range)
		local startDist = spell.StartOffset or 2.0
		local endDist = math.max(startDist + 2.0, dist)
		local pointA = start + direction * startDist
		local pointB = start + direction * endDist
		local pathLength = (pointB - pointA).Magnitude
		local targets = EnemyService.getTargetsInSegment(pointA, pointB, spell.HitRadius or 2.8, zone)
		for _, entity in ipairs(targets) do
			local pos = entity.hitPart.Position
			local tFrac = if pathLength > 0.001 then math.clamp(((pos - pointA):Dot(direction)) / pathLength, 0, 1) else 0
			local hitTime = (spell.TravelStart or 0.15) + tFrac * (spell.TravelDuration or 0.6)
			local targetEntity = entity
			task.delay(hitTime, function()
				if not player.Parent then
					return
				end
				local liveRoot = getAliveRoot(player)
				if not liveRoot or WorldService.getZone(liveRoot.Position) ~= zone then
					return
				end
				damageTargets({ targetEntity }, spell.Damage, player, spellStatus, zone, true)
			end)
		end
	elseif kind == "Charge" then
		local finish = start + direction * spell.Distance
		task.delay(spell.HitDelay or 0.25, function()
			if not player.Parent then
				return
			end
			local liveRoot = getAliveRoot(player)
			if not liveRoot or WorldService.getZone(liveRoot.Position) ~= zone then
				return
			end
			local targets = EnemyService.getTargetsInSegment(start, finish, spell.Width or 2.4, zone)
			damageTargets(targets, spell.Damage, player, spellStatus, zone, true)
		end)
	elseif kind == "TitanStomp" then
		task.delay(spell.Delay or 0.34, function()
			if not player.Parent then
				return
			end
			local liveRoot = getAliveRoot(player)
			if not liveRoot or WorldService.getZone(liveRoot.Position) ~= zone then
				return
			end
			local targets = EnemyService.getTargetsInArc(liveRoot.Position, direction, spell.Range, spell.ArcDegrees or 180, zone)
			damageTargets(targets, spell.Damage, player, spellStatus, zone, true)
		end)
	elseif kind == "WarCry" or kind == "TitanShield" or kind == "Spin" then
		task.delay(spell.Delay or 0, function()
			if not player.Parent then
				return
			end
			local liveRoot = getAliveRoot(player)
			if not liveRoot or WorldService.getZone(liveRoot.Position) ~= zone then
				return
			end
			local targets = EnemyService.getTargetsInRadius(liveRoot.Position, spell.Radius, zone)
			damageTargets(targets, spell.Damage, player, spellStatus, zone, true)
		end)
	elseif kind == "Circle" then
		local castPos = start
		task.delay(spell.Delay or 0, function()
			if not player.Parent then
				return
			end
			local liveRoot = getAliveRoot(player)
			if not liveRoot or WorldService.getZone(liveRoot.Position) ~= zone then
				return
			end
			local targets = EnemyService.getTargetsInRadius(castPos, spell.Radius, zone)
			damageTargets(targets, spell.Damage, player, spellStatus, zone, true)
		end)
	else
		-- Explosión / Meteor / GiantSword / IceShatter / EarthTitan: área en el punto objetivo.
		local target = clampTarget(start, validAim, spell.Range or 24)
		task.delay(spell.Delay or 0, function()
			if not player.Parent then
				return
			end
			local liveRoot = getAliveRoot(player)
			if not liveRoot or WorldService.getZone(liveRoot.Position) ~= zone then
				return
			end
			local targets = EnemyService.getTargetsInRadius(target, spell.Radius or 6, zone)
			damageTargets(targets, spell.Damage, player, spellStatus, zone, true)
		end)
	end
end

-- Daño recibido por el jugador desde enemigos (respeta Dash i-frames, Defensa, Escudo y Deidad).
local function onPlayerHitByEnemy(player: Player, rawDamage: number, hitPos: Vector3, _enemy: any): boolean
	if not player.Parent then
		return false
	end
	if CombatService.isInvulnerable(player) then
		sendFeedback(player, { kind = "dodged", position = hitPos })
		return false
	end
	local hpLost, absorbed, saved = StatsService.applyIncomingDamage(player, rawDamage)
	sendFeedback(player, {
		kind = "player_hit",
		amount = hpLost,
		absorbed = absorbed,
		saved = saved,
	})

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health <= 0 then
		-- Derrota en la Torre: restaurar vida y volver al Lobby seguro sin perder progreso.
		TowerService.onPlayerDied(player)
		task.delay(0.25, function()
			if player.Parent and player.Character then
				local liveHum = player.Character:FindFirstChildOfClass("Humanoid")
				if liveHum then
					StatsService.recompute(player, true)
				end
				WorldService.sendPlayerToLobby(player)
			end
		end)
	end
	return hpLost > 0 or absorbed > 0
end

function CombatService.start()
	EnemyService.setPlayerHitHandler(onPlayerHitByEnemy)
	EnemyService.setDamageFeedbackHandler(emitHitFeedback)

	Remotes.get("Attack").OnServerEvent:Connect(onAttack)
	Remotes.get("Dash").OnServerEvent:Connect(onDash)
	Remotes.get("Ability").OnServerEvent:Connect(function(player, aimPoint)
		castBranchSpell(player, "Q", aimPoint)
	end)
	Remotes.get("AbilityE").OnServerEvent:Connect(function(player, aimPoint)
		castBranchSpell(player, "E", aimPoint)
	end)
	Remotes.get("AbilityR").OnServerEvent:Connect(function(player, aimPoint)
		castBranchSpell(player, "R", aimPoint)
	end)
end

return CombatService
