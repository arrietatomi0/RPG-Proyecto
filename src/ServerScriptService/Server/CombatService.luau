-- Valida ataque, dash y habilidad en el servidor. El cliente solo pide; aquí se decide.
-- El comportamiento de ataque básico y habilidad depende de la clase elegida (Shared/Classes.luau).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local EnemyService = require(script.Parent.EnemyService)
local WorldService = require(script.Parent.WorldService)
local RaceService = require(script.Parent.RaceService)
local ClassService = require(script.Parent.ClassService)

local CombatService = {}

-- states[Player] = { nextAttack, nextDash, nextAbility, invulnerableUntil }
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
			invulnerableUntil = 0,
		}
		states[player] = state
	end
	return state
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
	state.invulnerableUntil = 0
end

function CombatService.removePlayer(player: Player)
	states[player] = nil
end

-- Al cambiar de clase se limpian los enfriamientos de ataque y habilidad.
function CombatService.resetCooldowns(player: Player)
	local state = states[player]
	if not state then
		return
	end
	state.nextAttack = 0
	state.nextAbility = 0
end

local function fireHit(position: Vector3, amount: number, killed: boolean, source: Player)
	Remotes.get("CombatFeedback"):FireAllClients({
		kind = "hit",
		amount = amount,
		position = position,
		killed = killed,
		source = source.Name,
	})
	if killed then
		RaceService.onDummyDefeated(source)
	end
end

local function damageTargets(targets: { any }, amount: number, source: Player)
	for _, entity in targets do
		local result = EnemyService.applyDamage(entity, amount, source)
		if result then
			fireHit(result.position, result.amount, result.killed, source)
		end
	end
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
	local basic = classData.Basic
	local state = getState(player)
	local current = now()
	if current < state.nextAttack then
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
		damageTargets(targets, basic.Damage, player)
	end
end

local function onDash(player: Player)
	local root = getAliveRoot(player)
	if not root or not ClassService.isChosen(player) then
		return
	end
	local state = getState(player)
	local current = now()
	if current < state.nextDash then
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
	local ability = classData.Ability
	local state = getState(player)
	local current = now()
	if current < state.nextAbility then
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

function CombatService.start()
	Remotes.get("Attack").OnServerEvent:Connect(onAttack)
	Remotes.get("Dash").OnServerEvent:Connect(onDash)
	Remotes.get("Ability").OnServerEvent:Connect(onAbility)
end

return CombatService
