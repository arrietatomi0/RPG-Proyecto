-- Dibuja el sprite 2D de cada enemigo (modelos con la etiqueta "Enemy").
-- Los enemigos son estáticos por ahora: solo miran hacia el jugador más cercano.
-- El sprite se elige con el atributo "EnemyKind" del modelo ("Skeleton" u "Orc").
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local MobSprites = require(ReplicatedStorage.Shared.Assets.MobSprites)
local SpriteRenderer = require(script.Parent.SpriteRenderer)

local EnemySpriteController = {}

local states: { [Model]: any } = {}
local spriteCache: { [string]: any } = {}

-- Arma el sprite con la misma forma que PlayerSprite (GridWidth, GridHeight, Palette, Frames).
local function spriteFor(kind: string): any
	local def = MobSprites.Sprites[kind]
	if not def then
		return nil
	end
	local cached = spriteCache[kind]
	if not cached then
		cached = {
			GridWidth = MobSprites.GridWidth,
			GridHeight = MobSprites.GridHeight,
			Palette = def.Palette,
			Frames = def.Frames,
		}
		spriteCache[kind] = cached
	end
	return cached
end

local function attach(model: Model)
	if states[model] then
		return
	end
	local kind = model:GetAttribute("EnemyKind")
	local sprite = kind and spriteFor(tostring(kind))
	if not sprite then
		return
	end
	local body = model:WaitForChild("Torso", 5)
	if not body or not body:IsA("BasePart") then
		return
	end
	if states[model] then
		return
	end
	local old = body:FindFirstChild("EnemySpriteGui")
	if old then
		old:Destroy()
	end

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "EnemySpriteGui"
	-- Tamaño en studs: el enemigo escala con el zoom igual que el escenario.
	billboard.Size = UDim2.fromScale(Config.EnemySprite.Width, Config.EnemySprite.Height)
	billboard.StudsOffset = Vector3.new(0, 0.2, 0)
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 200
	billboard.Adornee = body
	billboard.Parent = body

	local canvas = Instance.new("Frame")
	canvas.Name = "SpriteCanvas"
	canvas.Size = UDim2.fromScale(1, 1)
	canvas.BackgroundTransparency = 1
	canvas.BorderSizePixel = 0
	canvas.Parent = billboard

	local state = SpriteRenderer.createState(canvas)
	state.model = model
	state.body = body
	state.billboard = billboard
	state.sprite = sprite
	states[model] = state
	SpriteRenderer.drawFrame(state, sprite, "Down", 0)
end

-- Posición del jugador vivo más cercano al enemigo (nil si no hay ninguno).
local function nearestPlayerPosition(enemyPosition: Vector3): Vector3?
	local best: Vector3? = nil
	local bestDistance = math.huge
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character then
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			local root = character:FindFirstChild("HumanoidRootPart")
			if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
				local offset = root.Position - enemyPosition
				local distance = Vector3.new(offset.X, 0, offset.Z).Magnitude
				if distance < bestDistance then
					bestDistance = distance
					best = root.Position
				end
			end
		end
	end
	return best
end

function EnemySpriteController.start()
	CollectionService:GetInstanceAddedSignal("Enemy"):Connect(function(instance: Instance)
		if instance:IsA("Model") then
			task.spawn(attach, instance)
		end
	end)
	CollectionService:GetInstanceRemovedSignal("Enemy"):Connect(function(instance: Instance)
		local state = states[instance :: any]
		if state then
			states[instance :: any] = nil
		end
	end)
	for _, instance in CollectionService:GetTagged("Enemy") do
		if instance:IsA("Model") then
			task.spawn(attach, instance)
		end
	end

	RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local cameraRight, cameraAway = SpriteRenderer.cameraBasis(camera)

		for model, state in states do
			if model.Parent == nil or state.canvas.Parent == nil or state.body.Parent == nil then
				states[model] = nil
				continue
			end

			-- El servidor marca "Alive" en false mientras el enemigo está derrotado.
			local alive = model:GetAttribute("Alive") ~= false
			if state.billboard.Enabled ~= alive then
				state.billboard.Enabled = alive
			end
			if not alive then
				continue
			end

			local targetPosition = nearestPlayerPosition(state.body.Position)
			if targetPosition then
				local facing = targetPosition - state.body.Position
				local direction = SpriteRenderer.directionForFacing(facing, cameraRight, cameraAway)
				if direction ~= state.direction then
					SpriteRenderer.drawFrame(state, state.sprite, direction, 0)
				end
			end
		end
	end)
end

return EnemySpriteController
