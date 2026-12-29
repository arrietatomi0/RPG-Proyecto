-- Entrada del jugador (teclado y mouse), mira con el cursor, dash local,
-- cooldowns escalados con CDR real, animaciones de personaje+arma conectadas a
-- TODAS las habilidades (Basic/Q/E/R en las 6 ramas, incluyendo Mago de Tierra),
-- telegrafía de enemigos, cámara shake y feedback visual.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Classes = require(ReplicatedStorage.Shared.Classes)
local SpellCatalog = require(ReplicatedStorage.Shared.SpellCatalog)
local SkillTrees = require(ReplicatedStorage.Shared.SkillTrees)
local StatusEffects = require(ReplicatedStorage.Shared.StatusEffects)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Effects = require(script.Parent.Effects)
local Hud = require(script.Parent.Hud)
local PixelFx = require(script.Parent.PixelFx)
local SpriteController = require(script.Parent.SpriteController)
local CameraController = require(script.Parent.CameraController)
local AudioController = require(script.Parent.AudioController)

local CombatController = {}
local player = Players.LocalPlayer

local AttackRemote = Remotes.get("Attack")
local DashRemote = Remotes.get("Dash")
local AbilityRemote = Remotes.get("Ability")
local AbilityERemote = Remotes.get("AbilityE")
local AbilityRRemote = Remotes.get("AbilityR")
local FeedbackRemote = Remotes.get("CombatFeedback")
local ClassStateRemote = Remotes.get("ClassState")
local ProgressStateRemote = Remotes.get("ProgressState")
local StatsStateRemote = Remotes.get("StatsState")
local AdminStateRemote = Remotes.get("AdminState")
local TelegraphRemote = Remotes.get("EnemyTelegraph")

local currentClass: any = nil
local currentElement: string? = nil
local learnedNodes: { [string]: boolean } = {}
local progressionMods = {
	damageMult = 1,
	rangeMult = 1,
	cooldownMult = 1,
	maxHealthBonus = 0,
	abilityUnlocked = false,
}
local statsCdr = 0
local statsDashCdr = 0
local statsWalkSpeed = Config.Player.WalkSpeed
local lastLockedNotice = 0

local cooldownUntil = { attack = 0, dash = 0, ability = 0, e = 0, r = 0 }
local noCooldowns = false
local dashing = false
local dashEndsAt = 0
local dashDirection = Vector3.new(0, 0, -1)
local charging = false
local chargeEndsAt = 0
local chargeDirection = Vector3.new(0, 0, -1)
local chargeSpeed = 0
local espadachinSlashAlternate = false
local facingDirection = Vector3.new(0, 0, -1)

local function now(): number
	return os.clock()
end

local function knowsNode(nodeId: string): boolean
	return learnedNodes[nodeId] == true
end

local function effectiveCooldown(baseCooldown: number, isDash: boolean?): number
	local cdr = if isDash then statsDashCdr else statsCdr
	return math.max(0.15, baseCooldown * (1 - cdr))
end

local function refreshHudSlots()
	if not currentClass then
		return
	end
	local branch = SpellCatalog.getBranch(currentClass.Id, currentElement)
	Hud.setAbilityIcons(if branch then branch.IconSet else nil)
	if branch and branch.Module and branch.Module.Spells then
		for _, spellKey in ipairs({ "Q", "E", "R" }) do
			local spell = branch.Module.Spells[spellKey]
			if spell then
				local node = SkillTrees.getNode(currentClass.Id, spell.NodeId)
				local requiredLevel = if node then node.RequiredLevel else 5
				Hud.setSlot(
					spell.Action,
					spell.Name,
					true,
					not knowsNode(spell.NodeId),
					string.format("BLOQUEADA\nNIVEL %d", requiredLevel)
				)
			end
		end
	else
		local abilityName = if currentClass.Ability then currentClass.Ability.Name else "Habilidad"
		local locked = not progressionMods.abilityUnlocked
		Hud.setSlot("ability", abilityName, true, locked, "BLOQUEADA\nNIVEL 5")
		Hud.setSlot("e", "", false, true)
		Hud.setSlot("r", "", false, true)
	end
end

local function getCharacterParts(): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	if not character then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or humanoid.Health <= 0 then
		return character, nil, nil
	end
	return character, humanoid :: Humanoid, root :: BasePart
end

local function getAimPoint(root: BasePart): Vector3?
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	local mouseLocation = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(mouseLocation.X, mouseLocation.Y)
	if math.abs(ray.Direction.Y) < 0.0001 then
		return nil
	end
	local groundY = root.Position.Y - 3
	local t = (groundY - ray.Origin.Y) / ray.Direction.Y
	if t <= 0 then
		return nil
	end
	return ray.Origin + ray.Direction * t
end

local function spriteFeetY(root: BasePart): number
	return root.Position.Y - (Config.Sprite.Height * 0.5 - 0.2)
end

local function getKeyboardMoveDirection(): Vector3
	local camera = workspace.CurrentCamera
	if not camera then
		return Vector3.zero
	end
	local look = camera.CFrame.LookVector
	local forward = Vector3.new(look.X, 0, look.Z)
	if forward.Magnitude < 0.001 then
		return Vector3.zero
	end
	forward = forward.Unit
	local right = forward:Cross(Vector3.new(0, 1, 0))

	local move = Vector3.zero
	if UserInputService:IsKeyDown(Enum.KeyCode.W) then move += forward end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) then move -= forward end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) then move += right end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) then move -= right end
	return if move.Magnitude > 0.001 then move.Unit else Vector3.zero
end

local function flatDirection(from: Vector3, toPosition: Vector3): Vector3
	local offset = toPosition - from
	local flat = Vector3.new(offset.X, 0, offset.Z)
	return if flat.Magnitude < 0.001 then Vector3.zero else flat.Unit
end

local function safeDirection(root: BasePart, aimPoint: Vector3): Vector3
	local dir = flatDirection(root.Position, aimPoint)
	if dir.Magnitude > 0.001 then
		return dir
	end
	local look = root.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	return if flatLook.Magnitude > 0.001 then flatLook.Unit else Vector3.new(0, 0, -1)
end

local function clampTarget(origin: Vector3, aimPoint: Vector3, range: number): Vector3
	local offset = aimPoint - origin
	local flat = Vector3.new(offset.X, 0, offset.Z)
	if flat.Magnitude > range then
		flat = flat.Unit * range
	end
	return origin + flat
end

-- Origen ligeramente adelantado hacia la punta del bastón para que los proyectiles
-- nazcan conectados al arma y no desde el centro vacío del personaje.
local function staffMuzzleOrigin(root: BasePart, direction: Vector3, heightOffset: number): Vector3
	return root.Position + direction * 1.45 + Vector3.new(0, heightOffset, 0)
end

local function tryAttack()
	local _, _, root = getCharacterParts()
	if not root or not currentClass or dashing or charging then
		return
	end
	if not noCooldowns and now() < cooldownUntil.attack then
		return
	end
	local basicBase = SpellCatalog.getBasic(currentClass.Id, currentElement)
	if not basicBase then
		return
	end
	local basic = {
		Kind = basicBase.Kind,
		Name = basicBase.Name,
		Damage = basicBase.Damage,
		Cooldown = effectiveCooldown(basicBase.Cooldown * progressionMods.cooldownMult, false),
		Range = basicBase.Range * progressionMods.rangeMult,
		ArcDegrees = basicBase.ArcDegrees,
		ProjectileSpeed = basicBase.ProjectileSpeed,
		HitRadius = basicBase.HitRadius,
	}
	cooldownUntil.attack = if noCooldowns then 0 else now() + basic.Cooldown

	local aimPoint = getAimPoint(root)
	if not aimPoint then
		return
	end
	local direction = safeDirection(root, aimPoint)
	local animProfile = SpellCatalog.getBasicAnim(currentClass.Id, currentElement)
	SpriteController.playAbilityAnim(animProfile, direction)
	AudioController.play(if basic.Kind == "Projectile" then "Cast" else "Swing", 0.08)

	if basic.Kind == "Melee" then
		local feetY = spriteFeetY(root)
		if currentElement == "Paladin" then
			Effects.swordSlash(Vector3.new(root.Position.X, feetY, root.Position.Z), direction, root)
		elseif currentElement == "Espadachin" then
			local useAlt = espadachinSlashAlternate
			espadachinSlashAlternate = not espadachinSlashAlternate
			Effects.riftSlash(Vector3.new(root.Position.X, feetY, root.Position.Z), direction, useAlt, root)
		elseif currentElement == "Tanque" then
			Effects.crushingBlow(Vector3.new(root.Position.X, root.Position.Y - 3, root.Position.Z), direction, root)
			SpriteController.setEffectOverlay(0.8)
		else
			PixelFx.playSlash(root.Position, direction, basic.Range, basic.ArcDegrees, root)
		end
	elseif basic.Kind == "Projectile" then
		local groundY = root.Position.Y - 3
		if currentElement == "Fuego" then
			task.spawn(Effects.fireballProjectile, staffMuzzleOrigin(root, direction, 1.3), direction, basic, groundY)
		elseif currentElement == "Hielo" then
			task.spawn(Effects.iceShardProjectile, staffMuzzleOrigin(root, direction, 0.2), direction, basic, groundY)
		elseif currentElement == "Tierra" then
			task.spawn(Effects.earthProjectile, staffMuzzleOrigin(root, direction, 0.6), direction, basic, groundY)
		else
			task.spawn(Effects.astralProjectile, staffMuzzleOrigin(root, direction, 0.9), direction, basic, groundY)
		end
	end
	AttackRemote:FireServer(aimPoint)
end

local function tryDash()
	local _, humanoid, root = getCharacterParts()
	if not humanoid or not root or not currentClass or dashing or charging then
		return
	end
	if not noCooldowns and now() < cooldownUntil.dash then
		return
	end

	local direction = getKeyboardMoveDirection()
	if direction.Magnitude < 0.001 then
		local aimPoint = getAimPoint(root)
		if aimPoint then
			direction = flatDirection(root.Position, aimPoint)
		end
	end
	if direction.Magnitude < 0.001 then
		local look = root.CFrame.LookVector
		direction = Vector3.new(look.X, 0, look.Z)
	end
	if direction.Magnitude < 0.001 then
		direction = Vector3.new(0, 0, -1)
	end

	dashDirection = direction.Unit
	cooldownUntil.dash = if noCooldowns then 0 else now() + effectiveCooldown(Config.Dash.Cooldown, true)
	dashing = true
	dashEndsAt = now() + Config.Dash.Duration
	humanoid.WalkSpeed = Config.Dash.Speed
	humanoid:Move(dashDirection, false)
	Effects.dashTrail(root)
	DashRemote:FireServer()
end

-- Dispara cualquier habilidad Q / E / R usando SpellCatalog + animaciones conectadas al sprite.
local function trySpell(spellKey: string)
	local _, humanoid, root = getCharacterParts()
	if not root or not currentClass or dashing or charging then
		return
	end
	local spell = SpellCatalog.getSpell(currentClass.Id, currentElement, spellKey)
	if not spell then
		return
	end

	local cdKey = spell.Action or (if spellKey == "E" then "e" elseif spellKey == "R" then "r" else "ability")
	local unlocked = if spell.NodeId then knowsNode(spell.NodeId) else progressionMods.abilityUnlocked
	if not unlocked then
		local node = if spell.NodeId then SkillTrees.getNode(currentClass.Id, spell.NodeId) else nil
		local reqLvl = if node then node.RequiredLevel else 5
		local t = now()
		if t - lastLockedNotice > 1.2 then
			lastLockedNotice = t
			Effects.floatingText(
				root.Position + Vector3.new(0, 4, 0),
				string.format("Habilidad bloqueada · nivel %d", reqLvl),
				Color3.fromRGB(255, 170, 130)
			)
		end
		return
	end
	if not noCooldowns and now() < cooldownUntil[cdKey] then
		return
	end
	cooldownUntil[cdKey] = if noCooldowns then 0 else now() + effectiveCooldown(spell.Cooldown, false)

	local aimPoint = getAimPoint(root)
	if not aimPoint then
		local look = root.CFrame.LookVector
		local flatLook = Vector3.new(look.X, 0, look.Z)
		flatLook = if flatLook.Magnitude > 0.001 then flatLook.Unit else Vector3.new(0, 0, -1)
		aimPoint = root.Position + flatLook * (spell.Range or spell.Distance or 10)
	end
	local direction = safeDirection(root, aimPoint :: Vector3)
	local groundY = root.Position.Y - 3
	local feetY = spriteFeetY(root)
	local castGround = Vector3.new(root.Position.X, groundY, root.Position.Z)

	-- ¡ANIMACIÓN DEL PERSONAJE + ARMA CONECTADA A LA HABILIDAD!
	local animProfile = SpellCatalog.getSpellAnim(currentClass.Id, currentElement, spellKey)
	SpriteController.playAbilityAnim(animProfile, direction)
	AudioController.play("Cast", 0.06)

	local kind = spell.Kind
	if kind == "Explosion" then
		local target = clampTarget(root.Position, aimPoint :: Vector3, spell.Range)
		PixelFx.play("FireExplosion", Vector3.new(target.X, groundY, target.Z))
		CameraController.shake(0.30, 0.18)
	elseif kind == "Vortex" then
		local target = clampTarget(root.Position, aimPoint :: Vector3, spell.Range)
		PixelFx.play("FireVortex", Vector3.new(target.X, groundY, target.Z), { Speed = 1 })
	elseif kind == "Cataclysm" then
		local target = clampTarget(root.Position, aimPoint :: Vector3, spell.Range)
		PixelFx.play("StarbladeCataclysm", Vector3.new(target.X, groundY, target.Z))
		Effects.castZone(Vector3.new(target.X, groundY, target.Z), spell.Radius or 10, 6.2, Color3.fromRGB(255, 150, 70))
		task.delay(3.55, function() CameraController.shake(0.75, 0.35) end)
	elseif kind == "LanceRain" then
		local target = clampTarget(root.Position, aimPoint :: Vector3, spell.Range)
		Effects.frostLanceRain(Vector3.new(target.X, groundY, target.Z))
	elseif kind == "FrostWheel" then
		local offset = (aimPoint :: Vector3) - root.Position
		local dist = math.min(Vector3.new(offset.X, 0, offset.Z).Magnitude, spell.Range)
		local startPt = root.Position + direction * (spell.StartOffset or 2.0)
		local endPt = root.Position + direction * math.max(spell.StartOffset or 2.0, dist)
		Effects.frostWheel(Vector3.new(startPt.X, groundY, startPt.Z), Vector3.new(endPt.X, groundY, endPt.Z), groundY)
	elseif kind == "IceShatter" then
		local target = clampTarget(root.Position, aimPoint :: Vector3, spell.Range)
		Effects.iceShatter(Vector3.new(target.X, groundY, target.Z))
		task.delay(0.66, function() CameraController.shake(0.65, 0.28) end)
	elseif kind == "EarthLance" then
		local offset = (aimPoint :: Vector3) - root.Position
		local dist = math.min(Vector3.new(offset.X, 0, offset.Z).Magnitude, spell.Range)
		local startPt = root.Position + direction * (spell.StartOffset or 1.5)
		local endPt = root.Position + direction * math.max((spell.StartOffset or 1.5) + 4, dist)
		Effects.earthLance(startPt, endPt, groundY)
		CameraController.shake(0.28, 0.16)
	elseif kind == "EarthQuake" then
		local target = clampTarget(root.Position, aimPoint :: Vector3, spell.Range)
		Effects.earthQuake(Vector3.new(target.X, groundY, target.Z))
		CameraController.shake(0.42, 0.24)
	elseif kind == "EarthTitan" then
		local target = clampTarget(root.Position, aimPoint :: Vector3, spell.Range)
		Effects.earthTitan(Vector3.new(target.X, groundY, target.Z), spell.Radius or 10)
		task.delay(0.68, function() CameraController.shake(0.85, 0.36) end)
	elseif kind == "Circle" then
		PixelFx.play("FullCircleSlash", Vector3.new(root.Position.X, feetY, root.Position.Z), {
			Follow = root,
			PaletteTransform = Effects.goldRecolor,
		})
		CameraController.shake(0.28, 0.16)
	elseif kind == "Charge" then
		local midpoint = root.Position + direction * (spell.Distance * 0.5)
		Effects.chargeSlash(Vector3.new(midpoint.X, feetY, midpoint.Z), direction)
		charging = true
		chargeDirection = direction
		chargeEndsAt = now() + spell.Duration
		chargeSpeed = spell.Distance / math.max(0.05, spell.Duration)
		if humanoid then
			humanoid.WalkSpeed = chargeSpeed
			humanoid:Move(chargeDirection, false)
		end
	elseif kind == "GiantSword" then
		local target = clampTarget(root.Position, aimPoint :: Vector3, spell.Range)
		PixelFx.play("GiantSword", Vector3.new(target.X, groundY, target.Z), {
			PaletteTransform = Effects.goldRecolor,
		})
		task.delay(1.35, function() CameraController.shake(0.8, 0.32) end)
	elseif kind == "Tornado" then
		local offset = (aimPoint :: Vector3) - root.Position
		local dist = math.min(Vector3.new(offset.X, 0, offset.Z).Magnitude, spell.Range)
		local startPt = root.Position + direction * (spell.StartOffset or 2.0)
		local endPt = root.Position + direction * math.max(spell.StartOffset or 2.0, dist)
		Effects.bladeTornado(Vector3.new(startPt.X, groundY, startPt.Z), Vector3.new(endPt.X, groundY, endPt.Z), groundY)
	elseif kind == "Rend" then
		local target = clampTarget(root.Position, aimPoint :: Vector3, spell.Range)
		Effects.dimensionalRend(Vector3.new(target.X, groundY, target.Z))
	elseif kind == "LastBreath" then
		local target = clampTarget(root.Position, aimPoint :: Vector3, spell.Range)
		Effects.lastBreath(Vector3.new(target.X, groundY, target.Z))
		task.delay(2.05, function() CameraController.shake(0.75, 0.30) end)
	elseif kind == "WarCry" then
		Effects.warCry(castGround, root)
		SpriteController.setEffectOverlay(1.45)
		CameraController.shake(0.35, 0.22)
	elseif kind == "TitanStomp" then
		Effects.titanStomp(castGround, direction, root)
		SpriteController.setEffectOverlay(2.45)
		task.delay(0.32, function() CameraController.shake(0.50, 0.24) end)
	elseif kind == "TitanShield" then
		Effects.titanShield(castGround, root)
		SpriteController.setEffectOverlay(4.15)
		task.delay(1.35, function() CameraController.shake(0.85, 0.34) end)
	elseif kind == "Spin" then
		PixelFx.play("Shockwave", Vector3.new(root.Position.X, feetY, root.Position.Z), { Follow = root })
	elseif kind == "Meteor" then
		local target = clampTarget(root.Position, aimPoint :: Vector3, spell.Range)
		PixelFx.play("FireVortex", Vector3.new(target.X, groundY, target.Z))
	end

	if spellKey == "Q" then
		AbilityRemote:FireServer(aimPoint)
	elseif spellKey == "E" then
		AbilityERemote:FireServer(aimPoint)
	elseif spellKey == "R" then
		AbilityRRemote:FireServer(aimPoint)
	end
end

local function onFeedback(payload: any)
	if type(payload) ~= "table" then
		return
	end
	if payload.kind == "hit" then
		if typeof(payload.position) == "Vector3" and type(payload.amount) == "number" then
			local numText = tostring(math.floor(payload.amount + 0.5))
			local color = Color3.fromRGB(255, 225, 120)
			if payload.crit then
				numText = "★ " .. numText .. "!"
				color = Color3.fromRGB(255, 130, 68)
				if payload.source == player.Name then
					CameraController.shake(0.24, 0.12)
					AudioController.play("Crit", 0.08)
				end
			elseif type(payload.status) == "string" then
				local stDef = StatusEffects.get(payload.status)
				if stDef then
					color = stDef.Color
				end
			elseif payload.source == player.Name then
				AudioController.play("Hit", 0.1)
			end
			Effects.floatingText(payload.position, numText, color)
			if payload.killed then
				Effects.floatingText(
					(payload.position :: Vector3) + Vector3.new(0, 2.2, 0),
					"¡Derrotado!",
					Color3.fromRGB(255, 130, 110)
				)
				if type(payload.xp) == "number" and payload.xp > 0 then
					Effects.floatingText(
						(payload.position :: Vector3) + Vector3.new(0, 3.6, 0),
						string.format("+%d XP", payload.xp),
						Color3.fromRGB(150, 190, 255)
					)
				end
			end
		end
	elseif payload.kind == "dragon_breath" then
		if typeof(payload.position) == "Vector3" then
			Effects.dragonBreath(payload.position, tonumber(payload.radius) or 7.5)
		end
	elseif payload.kind == "player_hit" then
		SpriteController.playHitFlash()
		CameraController.shake(0.38, 0.18)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			if payload.saved then
				Effects.floatingText(root.Position + Vector3.new(0, 4.2, 0), "✦ ¡GRACIA CELESTIAL!", Color3.fromRGB(255, 225, 120))
			elseif (payload.amount or 0) > 0 then
				Effects.floatingText(root.Position + Vector3.new(0, 3.8, 0), "-" .. tostring(payload.amount), Color3.fromRGB(255, 92, 92))
			elseif (payload.absorbed or 0) > 0 then
				Effects.floatingText(root.Position + Vector3.new(0, 3.8, 0), "ESCUDO -" .. tostring(payload.absorbed), Color3.fromRGB(125, 220, 255))
			end
		end
	elseif payload.kind == "dodged" then
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			Effects.floatingText(root.Position + Vector3.new(0, 4.0, 0), "¡ESQUIVADO!", Color3.fromRGB(130, 240, 255))
		end
	elseif payload.kind == "loot" or payload.kind == "notice" then
		if type(payload.message) == "string" then
			if payload.kind == "loot" then
				AudioController.play("Loot", 0.04)
			end
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local col = if payload.kind == "loot" then Color3.fromRGB(255, 215, 95) else Color3.fromRGB(255, 185, 120)
				Effects.floatingText(root.Position + Vector3.new(0, 4.5, 0), payload.message, col)
			end
		end
	elseif payload.kind == "denied" then
		local action = payload.action
		if payload.reason == "locked" then
			return
		end
		if not noCooldowns and type(action) == "string" and type(payload.remaining) == "number" and cooldownUntil[action] then
			local serverTarget = now() + math.max(0, payload.remaining)
			if serverTarget > cooldownUntil[action] then
				cooldownUntil[action] = serverTarget
			end
		end
	end
end

local function onTelegraph(payload: any)
	if type(payload) ~= "table" or typeof(payload.position) ~= "Vector3" then
		return
	end
	if payload.kind == "circle" then
		Effects.telegraphCircle(payload.position, tonumber(payload.radius) or 5.5, tonumber(payload.duration) or 0.7, payload.color)
	elseif payload.kind == "line" and typeof(payload.direction) == "Vector3" then
		Effects.telegraphLine(payload.position, payload.direction, tonumber(payload.length) or 22, tonumber(payload.duration) or 0.7, payload.color)
	elseif payload.kind == "projectile" and typeof(payload.direction) == "Vector3" then
		Effects.enemyProjectile(payload.position, payload.direction, tonumber(payload.speed) or 42, tonumber(payload.range) or 34, payload.color)
	end
end

local function updateFacing(root: BasePart, dt: number)
	local targetDirection = facingDirection
	if charging then
		targetDirection = chargeDirection
	elseif dashing then
		targetDirection = dashDirection
	end
	if targetDirection.Magnitude < 0.001 then
		return
	end
	local look = root.CFrame.LookVector
	local currentYaw = math.atan2(-look.X, -look.Z)
	local targetYaw = math.atan2(-targetDirection.X, -targetDirection.Z)
	local delta = math.atan2(math.sin(targetYaw - currentYaw), math.cos(targetYaw - currentYaw))
	local step = math.min(1, Config.Player.TurnSpeed * dt)
	local newYaw = currentYaw + delta * step
	root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, newYaw, 0)
end

function CombatController.start()
	Hud.setAbilityLocked(true)

	StatsStateRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		if type(payload.cooldownReduction) == "number" then
			statsCdr = payload.cooldownReduction
		end
		if type(payload.dashCooldownReduction) == "number" then
			statsDashCdr = payload.dashCooldownReduction
		end
		if type(payload.moveSpeed) == "number" then
			statsWalkSpeed = payload.moveSpeed
		end
	end)

	ProgressStateRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		if type(payload.modifiers) == "table" then
			local mods = payload.modifiers
			progressionMods.damageMult = tonumber(mods.damageMult) or 1
			progressionMods.rangeMult = tonumber(mods.rangeMult) or 1
			progressionMods.cooldownMult = tonumber(mods.cooldownMult) or 1
			progressionMods.maxHealthBonus = tonumber(mods.maxHealthBonus) or 0
			progressionMods.abilityUnlocked = mods.abilityUnlocked == true
		end
		if type(payload.classId) == "string" then
			local classData = Classes.get(payload.classId)
			if classData then
				currentClass = classData
			end
		end
		local previousElement = currentElement
		currentElement = if type(payload.element) == "string" then payload.element else nil
		learnedNodes = if type(payload.learned) == "table" then payload.learned else {}
		if previousElement ~= currentElement then
			cooldownUntil.ability = 0
			cooldownUntil.e = 0
			cooldownUntil.r = 0
		end
		refreshHudSlots()
	end)

	ClassStateRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		currentClass = Classes.get(payload.classId)
		Hud.setClass(currentClass)
		cooldownUntil.attack = 0
		cooldownUntil.dash = 0
		cooldownUntil.ability = 0
		cooldownUntil.e = 0
		cooldownUntil.r = 0
		refreshHudSlots()
	end)

	player.CharacterAdded:Connect(function()
		cooldownUntil.attack = 0
		cooldownUntil.dash = 0
		cooldownUntil.ability = 0
		cooldownUntil.e = 0
		cooldownUntil.r = 0
		dashing = false
		charging = false
		espadachinSlashAlternate = false
	end)

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			tryAttack()
		elseif input.UserInputType == Enum.UserInputType.Keyboard then
			if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
				tryDash()
			elseif input.KeyCode == Enum.KeyCode.Q then
				trySpell("Q")
			elseif input.KeyCode == Enum.KeyCode.E then
				trySpell("E")
			elseif input.KeyCode == Enum.KeyCode.R then
				trySpell("R")
			end
		end
	end)

	FeedbackRemote.OnClientEvent:Connect(onFeedback)
	TelegraphRemote.OnClientEvent:Connect(onTelegraph)

	AdminStateRemote.OnClientEvent:Connect(function(state: any)
		if type(state) ~= "table" then
			return
		end
		noCooldowns = state.noCooldown == true
		if noCooldowns then
			cooldownUntil.attack = 0
			cooldownUntil.dash = 0
			cooldownUntil.ability = 0
			cooldownUntil.e = 0
			cooldownUntil.r = 0
		end
	end)

	RunService.RenderStepped:Connect(function(dt: number)
		local _, humanoid, root = getCharacterParts()
		if not root or not humanoid then
			dashing = false
			charging = false
			return
		end

		if humanoid.AutoRotate then
			humanoid.AutoRotate = false
		end

		local aimPoint = getAimPoint(root)
		if aimPoint then
			local direction = flatDirection(root.Position, aimPoint)
			if direction.Magnitude > 0.001 then
				facingDirection = direction
			end
		end

		if dashing then
			if now() >= dashEndsAt then
				dashing = false
				humanoid.WalkSpeed = statsWalkSpeed
			else
				humanoid:Move(dashDirection, false)
			end
		end

		if charging then
			if now() >= chargeEndsAt then
				charging = false
				humanoid.WalkSpeed = statsWalkSpeed
			else
				humanoid:Move(chargeDirection, false)
			end
		end

		updateFacing(root, dt)

		if noCooldowns then
			Hud.setCooldown("ability", 0)
			Hud.setCooldown("e", 0)
			Hud.setCooldown("r", 0)
			Hud.setCooldown("dash", 0)
		else
			Hud.setCooldown("ability", math.max(0, cooldownUntil.ability - now()))
			Hud.setCooldown("e", math.max(0, cooldownUntil.e - now()))
			Hud.setCooldown("r", math.max(0, cooldownUntil.r - now()))
			Hud.setCooldown("dash", math.max(0, cooldownUntil.dash - now()))
		end
	end)
end

return CombatController
