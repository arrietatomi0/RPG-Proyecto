-- Efectos visuales que solo existen en tu pantalla. No cambian la lógica del juego.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Config = require(ReplicatedStorage.Shared.Config)
local PixelFx = require(script.Parent.PixelFx)

local Effects = {}

-- Radio del cuerpo de un enemigo, igual que EnemyService.hitRadius en el servidor.
local ENEMY_HIT_RADIUS = 1.1

local function getFxFolder(): Folder
	local folder = workspace:FindFirstChild("ClientFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "ClientFx"
		folder.Parent = workspace
	end
	return folder :: Folder
end

local function newEffectPart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(part :: any)[key] = value
	end
	part.Parent = getFxFolder()
	return part
end

-- Estela del dash.
function Effects.dashTrail(root: BasePart, color: Color3?)
	local fxColor = color or Color3.fromRGB(120, 225, 255)
	local attachmentTop = Instance.new("Attachment")
	attachmentTop.Name = "DashTrailTop"
	attachmentTop.Position = Vector3.new(0, 1.0, 0)
	attachmentTop.Parent = root

	local attachmentBottom = Instance.new("Attachment")
	attachmentBottom.Name = "DashTrailBottom"
	attachmentBottom.Position = Vector3.new(0, -0.8, 0)
	attachmentBottom.Parent = root

	local trail = Instance.new("Trail")
	trail.Name = "DashTrail"
	trail.Attachment0 = attachmentTop
	trail.Attachment1 = attachmentBottom
	trail.Lifetime = 0.22
	trail.MinLength = 0.1
	trail.Color = ColorSequence.new(fxColor)
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new(0.6)
	trail.FaceCamera = true
	trail.Parent = root

	Debris:AddItem(trail, 0.7)
	Debris:AddItem(attachmentTop, 0.7)
	Debris:AddItem(attachmentBottom, 0.7)
end

-- Número o texto flotante en el mundo (daño, "¡Derrotado!").
function Effects.floatingText(worldPosition: Vector3, text: string, color: Color3?)
	local anchor = newEffectPart({
		Size = Vector3.new(0.1, 0.1, 0.1),
		CFrame = CFrame.new(worldPosition),
		Transparency = 1,
		Material = Enum.Material.SmoothPlastic,
	})

	local billboard = Instance.new("BillboardGui")
	-- Tamaño fijo en studs: el texto flotante escala con el zoom igual que el mundo.
	billboard.Size = UDim2.fromScale(10, 2.4)
	billboard.AlwaysOnTop = true
	billboard.Adornee = anchor
	billboard.Parent = anchor

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = color or Color3.fromRGB(255, 225, 120)
	label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	label.TextStrokeTransparency = 0.2
	label.Text = text
	label.Parent = billboard

	TweenService:Create(anchor, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		CFrame = CFrame.new(worldPosition + Vector3.new(0, 2.6, 0)),
	}):Play()
	TweenService:Create(label, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	Debris:AddItem(anchor, 0.8)
end

-- true si el proyectil toca un enemigo vivo en `point` (misma regla que el servidor).
local function enemyAt(point: Vector3, radius: number): boolean
	for _, obj in workspace:GetChildren() do
		if obj:GetAttribute("EnemyKind") ~= nil and obj:GetAttribute("Alive") ~= false then
			local torso = obj:FindFirstChild("Torso")
			if torso and torso:IsA("BasePart") then
				local offset = torso.Position - point
				local flat = Vector3.new(offset.X, 0, offset.Z)
				if flat.Magnitude - ENEMY_HIT_RADIUS <= radius then
					return true
				end
			end
		end
	end
	return false
end

-- Bola arcana del Mago (clic izquierdo): viaja del Mago al enemigo a la velocidad
-- del proyectil y, al impactar (o al llegar al alcance), estalla en el piso con
-- los últimos fotogramas de AstralConvergence.
-- basic = datos Basic de la clase (Range, ProjectileSpeed, HitRadius).
function Effects.astralProjectile(startPosition: Vector3, direction: Vector3, basic: any, groundY: number)
	local offset = Vector3.new(direction.X, 0, direction.Z)
	if offset.Magnitude < 0.001 then
		return
	end
	local flatDir = offset.Unit
	local range = basic.Range
	local speed = math.max(0.01, basic.ProjectileSpeed)
	local stepSize = speed * 0.03 -- Mismo paso de simulación que el servidor.

	-- 1) Punto de impacto: el primer paso que toca un enemigo, o el alcance máximo.
	local hitDistance = range
	local traveled = 0
	while traveled < range do
		traveled = math.min(traveled + stepSize, range)
		if enemyAt(startPosition + flatDir * traveled, basic.HitRadius) then
			hitDistance = traveled
			break
		end
	end

	local settings = Config.CombatFx.AstralProjectile
	local flightTime = math.max(0.05, hitDistance / speed)
	local impactPoint = startPosition + flatDir * hitDistance

	local function explode()
		PixelFx.play("AstralConvergence", Vector3.new(impactPoint.X, groundY, impactPoint.Z), {
			StartFrame = settings.ExplosionStartFrame,
		})
	end

	-- 2) La bola de estrellas se forma y se encoge mientras viaja.
	local ball = PixelFx.play("AstralConvergence", startPosition, {
		Scale = settings.Scale,
		AnchorY = settings.BallCenterY,
		StartFrame = settings.BallStartFrame,
		EndFrame = settings.BallEndFrame,
		Duration = flightTime,
	})
	if not ball then
		task.delay(flightTime, explode)
		return
	end

	-- 3) Mover la bola en línea recta; al llegar, estalla.
	local startedAt = os.clock()
	while true do
		local progress = math.min(1, (os.clock() - startedAt) / flightTime)
		if not ball:setPosition(startPosition + flatDir * (hitDistance * progress)) then
			break
		end
		if progress >= 1 then
			break
		end
		task.wait()
	end
	ball:stop()
	explode()
end

return Effects
