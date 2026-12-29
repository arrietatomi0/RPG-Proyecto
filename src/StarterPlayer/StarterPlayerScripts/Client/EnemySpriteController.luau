-- Dibuja el sprite 2D de cada enemigo con animación real de caminata (4 frames),
-- escala para Élites y Jefes, flash blanco de impacto, pulso de telegrafía y
-- etiqueta visual de estados alterados (Quemadura, Escarcha, Congelado, Aturdido...).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local StatusEffects = require(ReplicatedStorage.Shared.StatusEffects)
local MobSprites = require(ReplicatedStorage.Shared.Assets.MobSprites)
local SpriteRenderer = require(script.Parent.SpriteRenderer)

local EnemySpriteController = {}

local states: { [Model]: any } = {}
local spriteCache: { [string]: any } = {}
local WALK_ORDER = { 2, 3, 4, 3 }
local WALK_FRAME_TIME = 0.16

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

local function tintSpriteCanvas(state: any, tintColor: Color3?)
	local pool = state.pool
	if not pool then
		return
	end
	if not tintColor then
		-- Si volvemos a color normal, redibujar frame limpio.
		state.forceRedraw = true
		return
	end
	for i = 1, state.used do
		local px = pool[i]
		if px and px.Visible then
			local c = px.BackgroundColor3
			px.BackgroundColor3 = Color3.new(
				math.clamp(c.R * 0.45 + tintColor.R * 0.55, 0, 1),
				math.clamp(c.G * 0.45 + tintColor.G * 0.55, 0, 1),
				math.clamp(c.B * 0.45 + tintColor.B * 0.55, 0, 1)
			)
		end
	end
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

	local scale = tonumber(model:GetAttribute("Scale")) or 1
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "EnemySpriteGui"
	billboard.Size = UDim2.fromScale(Config.EnemySprite.Width * scale, Config.EnemySprite.Height * scale)
	billboard.StudsOffset = Vector3.new(0, 0.2 + (scale - 1) * 1.4, 0)
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 220
	billboard.Adornee = body
	billboard.Parent = body

	local canvas = Instance.new("Frame")
	canvas.Name = "SpriteCanvas"
	canvas.Size = UDim2.fromScale(1, 1)
	canvas.BackgroundTransparency = 1
	canvas.BorderSizePixel = 0
	canvas.Parent = billboard

	local statusLabel = Instance.new("TextLabel")
	statusLabel.Name = "StatusTag"
	statusLabel.BackgroundTransparency = 1
	statusLabel.AnchorPoint = Vector2.new(0.5, 1)
	statusLabel.Position = UDim2.new(0.5, 0, 0, -2)
	statusLabel.Size = UDim2.new(1.5, 0, 0.22, 0)
	statusLabel.Font = Enum.Font.GothamBlack
	statusLabel.TextScaled = true
	statusLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	statusLabel.TextStrokeTransparency = 0.25
	statusLabel.Text = ""
	statusLabel.Visible = false
	statusLabel.Parent = billboard

	local state = SpriteRenderer.createState(canvas)
	state.model = model
	state.body = body
	state.billboard = billboard
	state.sprite = sprite
	state.statusLabel = statusLabel
	state.walkStep = 0
	state.timer = 0
	state.lastHitSeen = 0
	state.flashUntil = 0
	state.lastTintKey = ""
	state.forceRedraw = false
	states[model] = state
	SpriteRenderer.drawFrame(state, sprite, "Down", 0)
end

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

	RunService.RenderStepped:Connect(function(dt: number)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local cameraRight, cameraAway = SpriteRenderer.cameraBasis(camera)
		local now = os.clock()

		for model, state in states do
			if model.Parent == nil or state.canvas.Parent == nil or state.body.Parent == nil then
				states[model] = nil
				continue
			end

			local alive = model:GetAttribute("Alive") ~= false
			if state.billboard.Enabled ~= alive then
				state.billboard.Enabled = alive
			end
			if not alive then
				continue
			end

			-- Detectar golpe reciente para destello blanco.
			local hitAt = model:GetAttribute("LastHitAt")
			if type(hitAt) == "number" and hitAt ~= state.lastHitSeen then
				state.lastHitSeen = hitAt
				state.flashUntil = now + 0.14
			end

			-- Animación de caminata cuando el servidor mueve al enemigo.
			local moving = model:GetAttribute("Moving") == true
			local frameIndex = 0
			if moving then
				state.timer += dt
				if state.timer >= WALK_FRAME_TIME then
					state.timer -= WALK_FRAME_TIME
					state.walkStep = (state.walkStep % #WALK_ORDER) + 1
				elseif state.walkStep == 0 then
					state.walkStep = 1
				end
				frameIndex = WALK_ORDER[state.walkStep] - 1
			else
				state.walkStep = 0
				state.timer = 0
			end

			local targetPosition = nearestPlayerPosition(state.body.Position)
			local direction = state.direction
			if targetPosition then
				local facing = targetPosition - state.body.Position
				direction = SpriteRenderer.directionForFacing(facing, cameraRight, cameraAway)
			end
			if direction == "" then
				direction = "Down"
			end

			-- Etiqueta y tinte de estado alterado / flash / telegrafía / élite.
			local statusId = model:GetAttribute("StatusEffect")
			local statusDef = if type(statusId) == "string" and statusId ~= "" then StatusEffects.get(statusId) else nil
			if statusDef then
				state.statusLabel.Text = string.upper(statusDef.Name)
				state.statusLabel.TextColor3 = statusDef.Color
				state.statusLabel.Visible = true
			else
				state.statusLabel.Visible = false
			end

			local activeTint: Color3? = nil
			local tintKey = "none"
			if now < state.flashUntil then
				activeTint = Color3.fromRGB(255, 255, 255)
				tintKey = "hit"
			elseif model:GetAttribute("WindingUp") == true and math.floor(now * 14) % 2 == 0 then
				activeTint = Color3.fromRGB(255, 110, 80)
				tintKey = "windup"
			elseif statusDef then
				activeTint = statusDef.Color
				tintKey = "status:" .. statusDef.Id
			elseif model:GetAttribute("Enraged") == true then
				activeTint = Color3.fromRGB(255, 95, 75)
				tintKey = "enraged"
			else
				local baseTint = model:GetAttribute("TintColor")
				if typeof(baseTint) == "Color3" then
					activeTint = baseTint
					tintKey = "base"
				end
			end

			if direction ~= state.direction or frameIndex ~= state.frame or tintKey ~= state.lastTintKey or state.forceRedraw then
				state.forceRedraw = false
				SpriteRenderer.drawFrame(state, state.sprite, direction, frameIndex)
				if activeTint then
					tintSpriteCanvas(state, activeTint)
				end
				state.lastTintKey = tintKey
			end
		end
	end)
end

return EnemySpriteController
