-- Entrada del jugador (teclado y mouse), mira con el cursor, dash local y cooldowns.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Classes = require(ReplicatedStorage.Shared.Classes)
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
local FeedbackRemote = Remotes.get("CombatFeedback")
local ClassStateRemote = Remotes.get("ClassState")

local currentClass: any = nil

local cooldownUntil = { attack = 0, dash = 0, ability = 0 }
local dashing = false
local dashEndsAt = 0
local dashDirection = Vector3.new(0, 0, -1)
local facingDirection = Vector3.new(0, 0, -1)

local function now(): number
	return os.clock()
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

-- Punto del suelo bajo el cursor, a la altura del root del personaje.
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
	local t = (root.Position.Y - ray.Origin.Y) / ray.Direction.Y
	if t <= 0 then
		return nil
	end
	return ray.Origin + ray.Direction * t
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

local function tryAttack()
	local _, _, root = getCharacterParts()
	if not root or not currentClass or dashing then
		return
	end
	if now() < cooldownUntil.attack then
		return
	end
	local basic = currentClass.Basic
	cooldownUntil.attack = now() + basic.Cooldown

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
		PixelFx.playSlash(root.Position, direction, basic.Range, basic.ArcDegrees)
		SpriteController.playAttackSwing(direction)
	elseif basic.Kind == "Projectile" then
		local castOrigin = root.Position + Vector3.new(0, 1, 0)
		Effects.astralProjectile(castOrigin, direction, basic, root.Position.Y - 3)
	end
	AttackRemote:FireServer(aimPoint)
end

local function tryDash()
	local _, humanoid, root = getCharacterParts()
	if not humanoid or not root or not currentClass or dashing then
		return
	end
	if now() < cooldownUntil.dash then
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
	cooldownUntil.dash = now() + Config.Dash.Cooldown
	dashing = true
	dashEndsAt = now() + Config.Dash.Duration
	humanoid.WalkSpeed = Config.Dash.Speed
	humanoid:Move(dashDirection, false)
	Effects.dashTrail(root)
	DashRemote:FireServer()
end

local function tryAbility()
	local _, _, root = getCharacterParts()
	if not root or not currentClass or dashing then
		return
	end
	if now() < cooldownUntil.ability then
		return
	end
	local ability = currentClass.Ability
	cooldownUntil.ability = now() + ability.Cooldown

	local aimPoint = getAimPoint(root)
	if not aimPoint then
		local look = root.CFrame.LookVector
		aimPoint = root.Position + Vector3.new(look.X, 0, look.Z).Unit * ability.Range
	end
	if ability.Kind == "Spin" then
		local groundY = root.Position.Y - 3
		PixelFx.play("Shockwave", Vector3.new(root.Position.X, groundY, root.Position.Z))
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
			end
		end
	elseif payload.kind == "denied" then
		local action = payload.action
		if type(action) == "string" and type(payload.remaining) == "number" and cooldownUntil[action] then
			local serverTarget = now() + math.max(0, payload.remaining)
			if serverTarget > cooldownUntil[action] then
				cooldownUntil[action] = serverTarget
			end
		end
	end
end

local function updateFacing(root: BasePart, dt: number)
	local targetDirection = facingDirection
	if dashing then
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
	ClassStateRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		currentClass = Classes.get(payload.classId)
		Hud.setClass(currentClass)
		cooldownUntil.attack = 0
		cooldownUntil.dash = 0
		cooldownUntil.ability = 0
	end)

	player.CharacterAdded:Connect(function()
		cooldownUntil.attack = 0
		cooldownUntil.dash = 0
		cooldownUntil.ability = 0
		dashing = false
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
				tryAbility()
			end
		end
	end)

	FeedbackRemote.OnClientEvent:Connect(onFeedback)

	RunService.RenderStepped:Connect(function(dt: number)
		local character, humanoid, root = getCharacterParts()
		if not root or not humanoid then
			if dashing then
				dashing = false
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

		updateFacing(root, dt)

		Hud.setCooldown("ability", math.max(0, cooldownUntil.ability - now()))
		Hud.setCooldown("dash", math.max(0, cooldownUntil.dash - now()))
	end)
end

return CombatController
