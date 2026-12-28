-- Dibuja el sprite 2D del personaje jugable sobre el avatar oculto de Roblox.
-- Toma la hoja de 4 direcciones (frente, izquierda, derecha, espalda) x 4 fotogramas
-- desde ReplicatedStorage.Shared.Assets.PlayerSprite.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local PlayerSprite = require(ReplicatedStorage.Shared.Assets.PlayerSprite)
local SpriteRenderer = require(script.Parent.SpriteRenderer)

local SpriteController = {}
local player = Players.LocalPlayer

local states: { [Model]: any } = {}

-- Orden de fotogramas al caminar (índices 1..4 dentro de cada dirección).
-- Los fotogramas 2 y 4 son los pasos; 3 es la pose intermedia. El 1 es la pose quieta.
local WALK_ORDER = { 2, 3, 4, 3 }

local function attach(character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	if not root then
		return
	end
	local old = root:FindFirstChild("PlayerSpriteGui")
	if old then
		old:Destroy()
	end

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "PlayerSpriteGui"
	-- Tamaño en studs (scale): el sprite mantiene su tamaño en el mundo y
	-- crece o se achica con el zoom igual que el escenario.
	billboard.Size = UDim2.fromScale(Config.Sprite.Width, Config.Sprite.Height)
	billboard.StudsOffset = Vector3.new(0, 0.2, 0)
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 200
	billboard.Adornee = root
	billboard.Parent = root

	local canvas = Instance.new("Frame")
	canvas.Name = "SpriteCanvas"
	canvas.AnchorPoint = Vector2.new(0.5, 0.5)
	canvas.Position = UDim2.fromScale(0.5, 0.5)
	canvas.Size = UDim2.fromScale(1, 1)
	canvas.BackgroundTransparency = 1
	canvas.BorderSizePixel = 0
	canvas.Parent = billboard

	local state = SpriteRenderer.createState(canvas)
	state.root = root
	state.billboard = billboard
	state.walkStep = 0
	state.timer = 0
	state.swingStart = nil
	state.swingDirection = Vector3.new(0, 0, -1)
	states[character] = state
	SpriteRenderer.drawFrame(state, PlayerSprite, "Down", 0)
end

-- Impulso leve del personaje al atacar: el sprite se adelanta un poco hacia la
-- dirección del golpe y se inclina, como un amago de brazo. Dura muy poco.
function SpriteController.playAttackSwing(direction: Vector3)
	local character = player.Character
	local state = character and states[character]
	if not state then
		return
	end
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 0.001 then
		return
	end
	state.swingDirection = flat.Unit
	state.swingStart = os.clock()
end

-- Aplica el impulso del sprite sobre su lienzo. Devuelve la fuerza (0..1) para
-- que el llamador decida si cambia la pose.
local function applySwing(state: any, cameraRight: Vector3, cameraAway: Vector3): number
	local start = state.swingStart
	if not start then
		return 0
	end
	local swing = Config.CombatFx.AttackSwing
	local progress = (os.clock() - start) / swing.Duration
	if progress >= 1 then
		state.swingStart = nil
		state.canvas.Position = UDim2.fromScale(0.5, 0.5)
		state.canvas.Rotation = 0
		return 0
	end
	local strength = math.sin(progress * math.pi)
	local dir = state.swingDirection
	local sx = dir:Dot(cameraRight)
	local sy = -dir:Dot(cameraAway)
	local len = math.sqrt(sx * sx + sy * sy)
	if len > 0.001 then
		sx /= len
		sy /= len
	end
	-- El desplazamiento se expresa como fracción del lienzo para que escale
	-- junto con el sprite (que tiene tamaño fijo en studs).
	local offset = strength * swing.Offset
	state.canvas.Position = UDim2.new(0.5 + sx * offset / Config.Sprite.Width, 0, 0.5 + sy * offset / Config.Sprite.Height, 0)
	state.canvas.Rotation = strength * swing.TiltDegrees * sx
	return strength
end

local function findCharacterState(character: Model): any
	if not states[character] then
		attach(character)
	end
	return states[character]
end

function SpriteController.start()
	local function watch(player: Player)
		player.CharacterAdded:Connect(function(character)
			states[character] = nil
			task.defer(findCharacterState, character)
		end)
		if player.Character then
			task.defer(findCharacterState, player.Character)
		end
	end

	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local character = player.Character
		if character then
			states[character] = nil
		end
	end)

	RunService.RenderStepped:Connect(function(dt: number)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local cameraRight, cameraAway = SpriteRenderer.cameraBasis(camera)

		for character, state in states do
			if character.Parent == nil or state.canvas.Parent == nil or state.root.Parent == nil then
				states[character] = nil
				continue
			end

			local humanoid = character:FindFirstChildOfClass("Humanoid")
			local moving = humanoid ~= nil and humanoid.Health > 0 and humanoid.MoveDirection.Magnitude > 0.05

			local direction = SpriteRenderer.directionForFacing(state.root.CFrame.LookVector, cameraRight, cameraAway)
			local frameIndex = 0

			local swingStrength = applySwing(state, cameraRight, cameraAway)

			if moving then
				state.timer += dt
				if state.timer >= Config.Sprite.FrameTime then
					state.timer -= Config.Sprite.FrameTime
					state.walkStep = (state.walkStep % #WALK_ORDER) + 1
					frameIndex = WALK_ORDER[state.walkStep] - 1
				elseif state.walkStep == 0 then
					frameIndex = WALK_ORDER[1] - 1
				else
					frameIndex = WALK_ORDER[state.walkStep] - 1
				end
			else
				state.walkStep = 0
				state.timer = 0
				if swingStrength > 0 then
					frameIndex = 1 -- pose con las piernas abiertas durante el golpe
				end
			end

			if direction ~= state.direction or frameIndex ~= state.frame then
				SpriteRenderer.drawFrame(state, PlayerSprite, direction, frameIndex)
			end
		end
	end)
end

return SpriteController
