-- Entrada del jugador (teclado y mouse), mira con el cursor, dash local y cooldowns.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Classes = require(ReplicatedStorage.Shared.Classes)
local FireSpells = require(ReplicatedStorage.Shared.FireSpells)
local HieloSpells = require(ReplicatedStorage.Shared.HieloSpells)
local PaladinSpells = require(ReplicatedStorage.Shared.PaladinSpells)
local EspadachinSpells = require(ReplicatedStorage.Shared.EspadachinSpells)
local TanqueSpells = require(ReplicatedStorage.Shared.TanqueSpells)
local SkillTrees = require(ReplicatedStorage.Shared.SkillTrees)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Effects = require(script.Parent.Effects)
local Hud = require(script.Parent.Hud)
local PixelFx = require(script.Parent.PixelFx)
local SpriteController = require(script.Parent.SpriteController)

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
local AdminStateRemote = Remotes.get("AdminState")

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

local function isFireMage(): boolean
	return currentClass ~= nil
		and currentClass.Id == FireSpells.ClassId
		and currentElement == FireSpells.ElementId
end

local function isIceMage(): boolean
	return currentClass ~= nil
		and currentClass.Id == HieloSpells.ClassId
		and currentElement == HieloSpells.ElementId
end

local function isPaladin(): boolean
	return currentClass ~= nil
		and currentClass.Id == PaladinSpells.ClassId
		and currentElement == PaladinSpells.ElementId
end

local function isEspadachin(): boolean
	return currentClass ~= nil
		and currentClass.Id == EspadachinSpells.ClassId
		and currentElement == EspadachinSpells.ElementId
end

local function isTanque(): boolean
	return currentClass ~= nil
		and currentClass.Id == TanqueSpells.ClassId
		and currentElement == TanqueSpells.ElementId
end

local function knowsNode(nodeId: string): boolean
	return learnedNodes[nodeId] == true
end

-- Actualiza nombres/candados de las ranuras Q/E/R del HUD según la clase y elemento.
local function refreshHudSlots()
	if not currentClass then
		return
	end
	Hud.setAbilityIcons(
		if isFireMage() then "Fuego"
		elseif isIceMage() then "Hielo"
		elseif isPaladin() then "Paladin"
		elseif isEspadachin() then "Espadachin"
		elseif isTanque() then "Tanque"
		else nil
	)
	if isFireMage() then
		for _, spellKey in { "Q", "E", "R" } do
			local spell = FireSpells.Spells[spellKey]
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
	elseif isIceMage() then
		for _, spellKey in { "Q", "E", "R" } do
			local spell = HieloSpells.Spells[spellKey]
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
	elseif isPaladin() then
		for _, spellKey in { "Q", "E", "R" } do
			local spell = PaladinSpells.Spells[spellKey]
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
	elseif isEspadachin() then
		for _, spellKey in { "Q", "E", "R" } do
			local spell = EspadachinSpells.Spells[spellKey]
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
	elseif isTanque() then
		for _, spellKey in { "Q", "E", "R" } do
			local spell = TanqueSpells.Spells[spellKey]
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

-- Punto del piso bajo el cursor (mismo plano de suelo que usan los efectos).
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

-- Altura de los pies del sprite 2D del personaje (el sprite se dibuja con su
-- centro en root+0.2 y mide Config.Sprite.Height). Los efectos centrados en el
-- personaje se anclan aca para que el arco/onda nazca pegado a sus pies.
local function spriteFeetY(root: BasePart): number
	return root.Position.Y - (Config.Sprite.Height * 0.5 - 0.2)
end

-- Dirección de movimiento según WASD y la vista actual de la cámara.
local function getKeyboardMoveDirection(): Vector3
	local camera = workspace.CurrentCamera
	if not camera then
		return Vector3.new(0, 0, 0)
	end
	local look = camera.CFrame.LookVector
	local forward = Vector3.new(look.X, 0, look.Z)
	if forward.Magnitude < 0.001 then
		return Vector3.new(0, 0, 0)
	end
	forward = forward.Unit
	local right = forward:Cross(Vector3.new(0, 1, 0))

	local move = Vector3.new(0, 0, 0)
	if UserInputService:IsKeyDown(Enum.KeyCode.W) then
		move += forward
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) then
		move -= forward
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) then
		move += right
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) then
		move -= right
	end
	if move.Magnitude > 0.001 then
		return move.Unit
	end
	return Vector3.new(0, 0, 0)
end

local function flatDirection(from: Vector3, toPosition: Vector3): Vector3
	local offset = toPosition - from
	local flat = Vector3.new(offset.X, 0, offset.Z)
	if flat.Magnitude < 0.001 then
		return Vector3.new(0, 0, 0)
	end
	return flat.Unit
end

local function getBasicStats(basic: any): any
	return {
		Kind = basic.Kind,
		Name = basic.Name,
		Damage = basic.Damage,
		Cooldown = basic.Cooldown * progressionMods.cooldownMult,
		Range = basic.Range * progressionMods.rangeMult,
		ArcDegrees = basic.ArcDegrees,
		ProjectileSpeed = basic.ProjectileSpeed,
		HitRadius = basic.HitRadius,
	}
end

local function tryAttack()
	local _, _, root = getCharacterParts()
	if not root or not currentClass or dashing or charging then
		return
	end
	if not noCooldowns and now() < cooldownUntil.attack then
		return
	end
	local basicBase = if isFireMage()
		then FireSpells.Basic
		elseif isIceMage() then HieloSpells.Basic
		elseif isPaladin() then PaladinSpells.Basic
		elseif isEspadachin() then EspadachinSpells.Basic
		elseif isTanque() then TanqueSpells.Basic
		else currentClass.Basic
	local basic = getBasicStats(basicBase)
	cooldownUntil.attack = if noCooldowns then 0 else now() + basic.Cooldown

	local aimPoint = getAimPoint(root)
	if not aimPoint then
		return
	end
	local direction = flatDirection(root.Position, aimPoint)
	if direction.Magnitude < 0.001 then
		local look = root.CFrame.LookVector
		direction = Vector3.new(look.X, 0, look.Z).Unit
	end
	if basic.Kind == "Melee" then
		if isPaladin() then
			-- Tajo direccional del Paladin: hoja segun el cursor, a la altura de
			-- los pies del sprite (no al piso, para que hacia abajo no quede bajo).
			local feetY = spriteFeetY(root)
			Effects.swordSlash(Vector3.new(root.Position.X, feetY, root.Position.Z), direction, root)
		elseif isEspadachin() then
			-- Tajo Rift: hoja direccional segun el cursor, con el corte centrado
			-- delante del jugador; alterna con su espejo para formar la cruz.
			local useAlt = espadachinSlashAlternate
			espadachinSlashAlternate = not espadachinSlashAlternate
			local feetY = spriteFeetY(root)
			Effects.riftSlash(Vector3.new(root.Position.X, feetY, root.Position.Z), direction, useAlt, root)
		elseif isTanque() then
			local groundY = root.Position.Y - 3
			Effects.crushingBlow(Vector3.new(root.Position.X, groundY, root.Position.Z), direction, root)
		else
			PixelFx.playSlash(root.Position, direction, basic.Range, basic.ArcDegrees, root)
		end
		SpriteController.playAttackSwing(direction)
		if isTanque() then
			-- El arco del Golpe Aplastante nace a sus pies: el personaje va delante (0,8 s).
			-- Paladin y Espadachin usan la regla direccional de playAttackSwing:
			-- hacia la camara el efecto se dibuja por delante del personaje; hacia
			-- arriba (lejos de la camara) el personaje pasa por delante del efecto.
			SpriteController.setEffectOverlay(0.8)
		end
	elseif basic.Kind == "Projectile" then
		local groundY = root.Position.Y - 3
		-- La animacion arranca al instante del clic; el proyectil viaja en su
		-- propio hilo para no frenar el ataque hasta que impacte.
		SpriteController.playAttackSwing(direction)
		if isFireMage() then
			local castOrigin = root.Position + Vector3.new(0, 2, 0)
			task.spawn(Effects.fireballProjectile, castOrigin, direction, basic, groundY)
		elseif isIceMage() then
			-- Sale de un punto centrado del personaje (cerca del baculo), no desde
			-- la cabeza del sprite.
			local castOrigin = root.Position + Vector3.new(0, -0.2, 0)
			task.spawn(Effects.iceShardProjectile, castOrigin, direction, basic, groundY)
		else
			local castOrigin = root.Position + Vector3.new(0, 1, 0)
			task.spawn(Effects.astralProjectile, castOrigin, direction, basic, groundY)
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
	cooldownUntil.dash = if noCooldowns then 0 else now() + Config.Dash.Cooldown
	dashing = true
	dashEndsAt = now() + Config.Dash.Duration
	humanoid.WalkSpeed = Config.Dash.Speed
	humanoid:Move(dashDirection, false)
	Effects.dashTrail(root)
	DashRemote:FireServer()
end

local function tryAbility()
	local _, _, root = getCharacterParts()
	if not root or not currentClass or dashing or charging then
		return
	end
	if not progressionMods.abilityUnlocked then
		local t = now()
		if t - lastLockedNotice > 1.2 then
			lastLockedNotice = t
			Effects.floatingText(
				root.Position + Vector3.new(0, 4, 0),
				"Habilidad bloqueada · nivel 5",
				Color3.fromRGB(255, 170, 130)
			)
		end
		return
	end
	if not noCooldowns and now() < cooldownUntil.ability then
		return
	end
	local ability = currentClass.Ability
	cooldownUntil.ability = if noCooldowns then 0 else now() + ability.Cooldown

	local aimPoint = getAimPoint(root)
	if not aimPoint then
		local look = root.CFrame.LookVector
		aimPoint = root.Position + Vector3.new(look.X, 0, look.Z).Unit * ability.Range
	end
	if ability.Kind == "Spin" then
		local feetY = spriteFeetY(root)
		PixelFx.play("Shockwave", Vector3.new(root.Position.X, feetY, root.Position.Z), {
			Follow = root,
		})
	elseif ability.Kind == "Meteor" then
		local offset = aimPoint - root.Position
		local flat = Vector3.new(offset.X, 0, offset.Z)
		if flat.Magnitude > ability.Range then
			flat = flat.Unit * ability.Range
		end
		local target = root.Position + flat
		-- Sin caída: el vórtice de fuego aparece directo en el punto señalado.
		PixelFx.play("FireVortex", Vector3.new(target.X, target.Y - 3, target.Z))
	end
	AbilityRemote:FireServer(aimPoint)
end

-- Habilidades del Mago de Fuego (Q/E/R) con sus animaciones propias.
local function tryFireSpell(spellKey: string)
	local _, _, root = getCharacterParts()
	if not root or not currentClass or dashing or charging or not isFireMage() then
		return
	end
	local spell = FireSpells.Spells[spellKey]
	if not spell then
		return
	end
	local node = SkillTrees.getNode(currentClass.Id, spell.NodeId)
	local requiredLevel = if node then node.RequiredLevel else 5
	if not knowsNode(spell.NodeId) then
		local t = now()
		if t - lastLockedNotice > 1.2 then
			lastLockedNotice = t
			Effects.floatingText(
				root.Position + Vector3.new(0, 4, 0),
				string.format("Habilidad bloqueada · nivel %d", requiredLevel),
				Color3.fromRGB(255, 170, 130)
			)
		end
		return
	end
	local cdKey = spell.Action
	if not noCooldowns and now() < cooldownUntil[cdKey] then
		return
	end
	cooldownUntil[cdKey] = if noCooldowns then 0 else now() + spell.Cooldown

	local aimPoint = getAimPoint(root)
	if not aimPoint then
		local look = root.CFrame.LookVector
		aimPoint = root.Position + Vector3.new(look.X, 0, look.Z).Unit * spell.Range
	end
	local offset = aimPoint - root.Position
	local flat = Vector3.new(offset.X, 0, offset.Z)
	if flat.Magnitude > spell.Range then
		flat = flat.Unit * spell.Range
	end
	local target = root.Position + flat
	local groundY = root.Position.Y - 3
	if spellKey == "Q" then
		PixelFx.play("FireExplosion", Vector3.new(target.X, groundY, target.Z))
		AbilityRemote:FireServer(aimPoint)
	elseif spellKey == "E" then
		PixelFx.play("FireVortex", Vector3.new(target.X, groundY, target.Z), { Speed = 1 })
		AbilityERemote:FireServer(aimPoint)
	elseif spellKey == "R" then
		PixelFx.play("StarbladeCataclysm", Vector3.new(target.X, groundY, target.Z))
		-- Marca en el suelo la zona exacta donde impacta la R (radio de daño).
		Effects.castZone(
			Vector3.new(target.X, groundY, target.Z),
			spell.Radius or 10,
			6.2,
			Color3.fromRGB(255, 150, 70)
		)
		AbilityRRemote:FireServer(aimPoint)
	end
end

-- Habilidades del Mago de Hielo (Q/E/R) con sus animaciones propias.
local function tryHieloSpell(spellKey: string)
	local _, _, root = getCharacterParts()
	if not root or not currentClass or dashing or charging or not isIceMage() then
		return
	end
	local spell = HieloSpells.Spells[spellKey]
	if not spell then
		return
	end
	local node = SkillTrees.getNode(currentClass.Id, spell.NodeId)
	local requiredLevel = if node then node.RequiredLevel else 5
	if not knowsNode(spell.NodeId) then
		local t = now()
		if t - lastLockedNotice > 1.2 then
			lastLockedNotice = t
			Effects.floatingText(
				root.Position + Vector3.new(0, 4, 0),
				string.format("Habilidad bloqueada · nivel %d", requiredLevel),
				Color3.fromRGB(255, 170, 130)
			)
		end
		return
	end
	local cdKey = spell.Action
	if not noCooldowns and now() < cooldownUntil[cdKey] then
		return
	end
	cooldownUntil[cdKey] = if noCooldowns then 0 else now() + spell.Cooldown

	local aimPoint = getAimPoint(root)
	if not aimPoint then
		local look = root.CFrame.LookVector
		local flatLook = Vector3.new(look.X, 0, look.Z)
		if flatLook.Magnitude < 0.001 then
			flatLook = Vector3.new(0, 0, -1)
		else
			flatLook = flatLook.Unit
		end
		aimPoint = root.Position + flatLook * spell.Range
	end
	local groundY = root.Position.Y - 3

	if spellKey == "Q" then
		local offset = aimPoint - root.Position
		local flat = Vector3.new(offset.X, 0, offset.Z)
		if flat.Magnitude > spell.Range then
			flat = flat.Unit * spell.Range
		end
		local target = root.Position + flat
		local groundPos = Vector3.new(target.X, groundY, target.Z)
		Effects.frostLanceRain(groundPos)
		AbilityRemote:FireServer(aimPoint)
	elseif spellKey == "E" then
		local direction = flatDirection(root.Position, aimPoint)
		if direction.Magnitude < 0.001 then
			local look = root.CFrame.LookVector
			local flatLook = Vector3.new(look.X, 0, look.Z)
			if flatLook.Magnitude < 0.001 then
				direction = Vector3.new(0, 0, -1)
			else
				direction = flatLook.Unit
			end
		end
		local offset = aimPoint - root.Position
		local flat = Vector3.new(offset.X, 0, offset.Z)
		local dist = math.min(flat.Magnitude, spell.Range)
		local startDist = spell.StartOffset
		local endDist = math.max(startDist, dist)
		local startPoint = root.Position + direction * startDist
		local endPoint = root.Position + direction * endDist
		Effects.frostWheel(
			Vector3.new(startPoint.X, groundY, startPoint.Z),
			Vector3.new(endPoint.X, groundY, endPoint.Z),
			groundY
		)
		AbilityERemote:FireServer(aimPoint)
	elseif spellKey == "R" then
		local offset = aimPoint - root.Position
		local flat = Vector3.new(offset.X, 0, offset.Z)
		if flat.Magnitude > spell.Range then
			flat = flat.Unit * spell.Range
		end
		local target = root.Position + flat
		Effects.iceShatter(Vector3.new(target.X, groundY, target.Z))
		AbilityRRemote:FireServer(aimPoint)
	end
end

-- Habilidades del Paladin (Q/E/R) con sus animaciones de espada.
local function tryPaladinSpell(spellKey: string)
	local _, humanoid, root = getCharacterParts()
	if not root or not currentClass or dashing or charging or not isPaladin() then
		return
	end
	local spell = PaladinSpells.Spells[spellKey]
	if not spell then
		return
	end
	local node = SkillTrees.getNode(currentClass.Id, spell.NodeId)
	local requiredLevel = if node then node.RequiredLevel else 5
	if not knowsNode(spell.NodeId) then
		local t = now()
		if t - lastLockedNotice > 1.2 then
			lastLockedNotice = t
			Effects.floatingText(
				root.Position + Vector3.new(0, 4, 0),
				string.format("Habilidad bloqueada · nivel %d", requiredLevel),
				Color3.fromRGB(255, 170, 130)
			)
		end
		return
	end
	local cdKey = spell.Action
	if not noCooldowns and now() < cooldownUntil[cdKey] then
		return
	end
	cooldownUntil[cdKey] = if noCooldowns then 0 else now() + spell.Cooldown

	local aimPoint = getAimPoint(root)
	if not aimPoint then
		local look = root.CFrame.LookVector
		local flatLook = Vector3.new(look.X, 0, look.Z)
		if flatLook.Magnitude < 0.001 then
			flatLook = Vector3.new(0, 0, -1)
		else
			flatLook = flatLook.Unit
		end
		aimPoint = root.Position + flatLook * (spell.Range or spell.Distance or 6)
	end
	local groundY = root.Position.Y - 3
	local feetY = spriteFeetY(root)

	if spellKey == "Q" then
		PixelFx.play("FullCircleSlash", Vector3.new(root.Position.X, feetY, root.Position.Z), {
			Follow = root,
			PaletteTransform = Effects.goldRecolor,
		})
		AbilityRemote:FireServer(aimPoint)
	elseif spellKey == "E" then
		local direction = flatDirection(root.Position, aimPoint)
		if direction.Magnitude < 0.001 then
			local look = root.CFrame.LookVector
			direction = Vector3.new(look.X, 0, look.Z)
			if direction.Magnitude < 0.001 then
				direction = Vector3.new(0, 0, -1)
			else
				direction = direction.Unit
			end
		end
		local midpoint = root.Position + direction * (spell.Distance * 0.5)
		Effects.chargeSlash(Vector3.new(midpoint.X, feetY, midpoint.Z), direction)

		-- Carga del personaje: se desplaza en línea recta mientras dura la embestida.
		charging = true
		chargeDirection = direction
		chargeEndsAt = now() + spell.Duration
		chargeSpeed = spell.Distance / math.max(0.05, spell.Duration)
		if humanoid then
			humanoid.WalkSpeed = chargeSpeed
			humanoid:Move(chargeDirection, false)
		end
		AbilityERemote:FireServer(aimPoint)
	elseif spellKey == "R" then
		local offset = aimPoint - root.Position
		local flat = Vector3.new(offset.X, 0, offset.Z)
		if flat.Magnitude > spell.Range then
			flat = flat.Unit * spell.Range
		end
		local target = root.Position + flat
		PixelFx.play("GiantSword", Vector3.new(target.X, groundY, target.Z), {
			PaletteTransform = Effects.goldRecolor,
		})
		AbilityRRemote:FireServer(aimPoint)
	end
end

-- Habilidades del Espadachin (Q/E/R) con sus animaciones propias.
local function tryEspadachinSpell(spellKey: string)
	local _, _, root = getCharacterParts()
	if not root or not currentClass or dashing or charging or not isEspadachin() then
		return
	end
	local spell = EspadachinSpells.Spells[spellKey]
	if not spell then
		return
	end
	local node = SkillTrees.getNode(currentClass.Id, spell.NodeId)
	local requiredLevel = if node then node.RequiredLevel else 5
	if not knowsNode(spell.NodeId) then
		local t = now()
		if t - lastLockedNotice > 1.2 then
			lastLockedNotice = t
			Effects.floatingText(
				root.Position + Vector3.new(0, 4, 0),
				string.format("Habilidad bloqueada · nivel %d", requiredLevel),
				Color3.fromRGB(255, 170, 130)
			)
		end
		return
	end
	local cdKey = spell.Action
	if not noCooldowns and now() < cooldownUntil[cdKey] then
		return
	end
	cooldownUntil[cdKey] = if noCooldowns then 0 else now() + spell.Cooldown

	local aimPoint = getAimPoint(root)
	if not aimPoint then
		local look = root.CFrame.LookVector
		local flatLook = Vector3.new(look.X, 0, look.Z)
		if flatLook.Magnitude < 0.001 then
			flatLook = Vector3.new(0, 0, -1)
		else
			flatLook = flatLook.Unit
		end
		aimPoint = root.Position + flatLook * (spell.Range or 8)
	end
	local groundY = root.Position.Y - 3

	if spellKey == "Q" then
		-- El tornado nace delante del jugador (punto A) y viaja hacia el cursor
		-- (punto B) con el limite de rango de la habilidad.
		local direction = flatDirection(root.Position, aimPoint)
		if direction.Magnitude < 0.001 then
			local look = root.CFrame.LookVector
			local flatLook = Vector3.new(look.X, 0, look.Z)
			if flatLook.Magnitude < 0.001 then
				direction = Vector3.new(0, 0, -1)
			else
				direction = flatLook.Unit
			end
		end
		local offset = aimPoint - root.Position
		local flat = Vector3.new(offset.X, 0, offset.Z)
		local dist = math.min(flat.Magnitude, spell.Range)
		local startDist = spell.StartOffset
		local endDist = math.max(startDist, dist)
		local startPoint = root.Position + direction * startDist
		local endPoint = root.Position + direction * endDist
		Effects.bladeTornado(
			Vector3.new(startPoint.X, groundY, startPoint.Z),
			Vector3.new(endPoint.X, groundY, endPoint.Z),
			groundY
		)
		AbilityRemote:FireServer(aimPoint)
	elseif spellKey == "E" then
		local offset = aimPoint - root.Position
		local flat = Vector3.new(offset.X, 0, offset.Z)
		if flat.Magnitude > spell.Range then
			flat = flat.Unit * spell.Range
		end
		local target = root.Position + flat
		Effects.dimensionalRend(Vector3.new(target.X, groundY, target.Z))
		AbilityERemote:FireServer(aimPoint)
	elseif spellKey == "R" then
		local offset = aimPoint - root.Position
		local flat = Vector3.new(offset.X, 0, offset.Z)
		if flat.Magnitude > spell.Range then
			flat = flat.Unit * spell.Range
		end
		local target = root.Position + flat
		Effects.lastBreath(Vector3.new(target.X, groundY, target.Z))
		AbilityRRemote:FireServer(aimPoint)
	end
end

-- Habilidades del Tanque (Q/E/R): todas nacen en el jugador y lo siguen
-- mientras duran. La dirección (en E y el clic izquierdo) la marca el cursor,
-- sin importar hacia dónde esté mirando el personaje.
local function tryTanqueSpell(spellKey: string)
	local _, _, root = getCharacterParts()
	if not root or not currentClass or dashing or charging or not isTanque() then
		return
	end
	local spell = TanqueSpells.Spells[spellKey]
	if not spell then
		return
	end
	local node = SkillTrees.getNode(currentClass.Id, spell.NodeId)
	local requiredLevel = if node then node.RequiredLevel else 5
	if not knowsNode(spell.NodeId) then
		local t = now()
		if t - lastLockedNotice > 1.2 then
			lastLockedNotice = t
			Effects.floatingText(
				root.Position + Vector3.new(0, 4, 0),
				string.format("Habilidad bloqueada — nivel %d", requiredLevel),
				Color3.fromRGB(255, 170, 130)
			)
		end
		return
	end
	local cdKey = spell.Action
	if not noCooldowns and now() < cooldownUntil[cdKey] then
		return
	end
	cooldownUntil[cdKey] = if noCooldowns then 0 else now() + spell.Cooldown

	local aimPoint = getAimPoint(root)
	if not aimPoint then
		local look = root.CFrame.LookVector
		local flatLook = Vector3.new(look.X, 0, look.Z)
		if flatLook.Magnitude < 0.001 then
			flatLook = Vector3.new(0, 0, -1)
		else
			flatLook = flatLook.Unit
		end
		aimPoint = root.Position + flatLook * (spell.Range or 6)
	end
	local groundY = root.Position.Y - 3
	local castGround = Vector3.new(root.Position.X, groundY, root.Position.Z)

	if spellKey == "Q" then
		Effects.warCry(castGround, root)
		SpriteController.setEffectOverlay(1.45)
		AbilityRemote:FireServer(aimPoint)
	elseif spellKey == "E" then
		local direction = flatDirection(root.Position, aimPoint)
		if direction.Magnitude < 0.001 then
			local look = root.CFrame.LookVector
			local flatLook = Vector3.new(look.X, 0, look.Z)
			if flatLook.Magnitude < 0.001 then
				direction = Vector3.new(0, 0, -1)
			else
				direction = flatLook.Unit
			end
		end
		Effects.titanStomp(castGround, direction, root)
		SpriteController.setEffectOverlay(2.45)
		AbilityERemote:FireServer(aimPoint)
	elseif spellKey == "R" then
		Effects.titanShield(castGround, root)
		SpriteController.setEffectOverlay(4.15)
		AbilityRRemote:FireServer(aimPoint)
	end
end

local function onFeedback(payload: any)
	if type(payload) ~= "table" then
		return
	end
	if payload.kind == "hit" then
		if typeof(payload.position) == "Vector3" and type(payload.amount) == "number" then
			Effects.floatingText(payload.position, tostring(math.floor(payload.amount + 0.5)), Color3.fromRGB(255, 225, 120))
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
	elseif payload.kind == "notice" then
		if type(payload.message) == "string" then
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				Effects.floatingText(
					root.Position + Vector3.new(0, 4.5, 0),
					payload.message,
					Color3.fromRGB(255, 185, 120)
				)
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
				if isFireMage() then
					tryFireSpell("Q")
				elseif isIceMage() then
					tryHieloSpell("Q")
				elseif isPaladin() then
					tryPaladinSpell("Q")
				elseif isEspadachin() then
					tryEspadachinSpell("Q")
				elseif isTanque() then
					tryTanqueSpell("Q")
				else
					tryAbility()
				end
			elseif input.KeyCode == Enum.KeyCode.E then
				if isFireMage() then
					tryFireSpell("E")
				elseif isIceMage() then
					tryHieloSpell("E")
				elseif isPaladin() then
					tryPaladinSpell("E")
				elseif isEspadachin() then
					tryEspadachinSpell("E")
				elseif isTanque() then
					tryTanqueSpell("E")
				end
			elseif input.KeyCode == Enum.KeyCode.R then
				if isFireMage() then
					tryFireSpell("R")
				elseif isIceMage() then
					tryHieloSpell("R")
				elseif isPaladin() then
					tryPaladinSpell("R")
				elseif isEspadachin() then
					tryEspadachinSpell("R")
				elseif isTanque() then
					tryTanqueSpell("R")
				end
			end
		end
	end)

	FeedbackRemote.OnClientEvent:Connect(onFeedback)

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
		local character, humanoid, root = getCharacterParts()
		if not root or not humanoid then
			if dashing then
				dashing = false
			end
			if charging then
				charging = false
			end
			return
		end

		if humanoid.AutoRotate then
			humanoid.AutoRotate = false
		end

		-- Mira: el personaje apunta al cursor.
		local aimPoint = getAimPoint(root)
		if aimPoint then
			local direction = flatDirection(root.Position, aimPoint)
			if direction.Magnitude > 0.001 then
				facingDirection = direction
			end
		end

		-- Dash: mover con velocidad alta solo durante su duración.
		if dashing then
			if now() >= dashEndsAt then
				dashing = false
				humanoid.WalkSpeed = Config.Player.WalkSpeed
			else
				humanoid:Move(dashDirection, false)
			end
		end

		-- Embestida del Paladin: avanza en línea recta durante su duración.
		if charging then
			if now() >= chargeEndsAt then
				charging = false
				humanoid.WalkSpeed = Config.Player.WalkSpeed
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
