-- Efectos visuales que solo existen en tu pantalla. No cambian la lógica del juego.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Config = require(ReplicatedStorage.Shared.Config)
local CombatFx = require(ReplicatedStorage.Shared.Assets.CombatFx)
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
	billboard.AlwaysOnTop = false
	billboard.LightInfluence = 0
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

-- Busca el primer enemigo vivo que toca el proyectil a lo largo de su recorrido
-- (misma regla de radio que el servidor) y devuelve su posición y la distancia
-- del recorrido hasta su cuerpo. Así el impacto visual queda centrado en el
-- enemigo y no en el borde de su radio de golpe.
local function findProjectileTarget(startPosition: Vector3, flatDir: Vector3, range: number, speed: number, hitRadius: number): (Vector3?, number)
	local stepSize = math.max(0.01, speed * 0.03) -- Mismo paso de simulación que el servidor.
	local traveled = 0
	while traveled < range do
		traveled = math.min(traveled + stepSize, range)
		local point = startPosition + flatDir * traveled
		for _, obj in workspace:GetChildren() do
			if obj:GetAttribute("EnemyKind") ~= nil and obj:GetAttribute("Alive") ~= false then
				local torso = obj:FindFirstChild("Torso")
				if torso and torso:IsA("BasePart") then
					local offset = torso.Position - point
					local flat = Vector3.new(offset.X, 0, offset.Z)
					if flat.Magnitude - ENEMY_HIT_RADIUS <= hitRadius then
						local toEnemy = Vector3.new(torso.Position.X - startPosition.X, 0, torso.Position.Z - startPosition.Z)
						local hitDistance = math.clamp(toEnemy:Dot(flatDir), 0, range)
						return torso.Position, hitDistance
					end
				end
			end
		end
	end
	return nil, range
end

local function projectileImpactPosition(startPosition: Vector3, flatDir: Vector3, targetPosition: Vector3?, hitDistance: number, groundY: number): Vector3
	if targetPosition then
		return Vector3.new(targetPosition.X, groundY, targetPosition.Z)
	end
	local point = startPosition + flatDir * hitDistance
	return Vector3.new(point.X, groundY, point.Z)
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

	-- 1) Punto de impacto: el primer enemigo que toca, o el alcance máximo.
	local targetPos, hitDistance = findProjectileTarget(startPosition, flatDir, range, speed, basic.HitRadius)

	local settings = Config.CombatFx.AstralProjectile
	local flightTime = math.max(0.05, hitDistance / speed)
	local impactPoint = projectileImpactPosition(startPosition, flatDir, targetPos, hitDistance, groundY)

	local function explode()
		PixelFx.play("AstralConvergence", impactPoint, {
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

-- Zona de daño futura (por ejemplo la R de Mago de Fuego): un disco + anillo
-- en el suelo, fijo en el punto donde se apuntó, visible hasta el impacto.
function Effects.castZone(groundPosition: Vector3, radius: number, duration: number, color: Color3?)
	local zoneColor = color or Color3.fromRGB(255, 150, 70)
	local disc = newEffectPart({
		Name = "ZoneDisc",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.12, radius * 2, radius * 2),
		CFrame = CFrame.new(groundPosition + Vector3.new(0, 0.07, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = zoneColor,
		Transparency = 0.82,
	})
	Debris:AddItem(disc, duration)

	local segments = 40
	local segmentLength = (2 * math.pi * radius / segments) * 1.08
	for i = 0, segments - 1 do
		local angle = (i / segments) * math.pi * 2
		local pos = groundPosition + Vector3.new(math.cos(angle) * radius, 0.12, math.sin(angle) * radius)
		local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
		local segment = newEffectPart({
			Name = "ZoneRing",
			Size = Vector3.new(0.5, 0.12, segmentLength),
			CFrame = CFrame.new(pos, pos + tangent),
			Color = zoneColor,
			Transparency = 0.15,
		})
		Debris:AddItem(segment, duration)
	end
end

-- Ángulo en pantalla (grados, giro horario de Roblox) de una dirección del mundo.
-- La cámara es fija, así que se proyecta con sus vectores derecha/arriba.
local function screenAngleForDirection(direction: Vector3): number
	local camera = workspace.CurrentCamera
	if not camera then
		return 0
	end
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 0.001 then
		return 0
	end
	flat = flat.Unit
	local screenX = flat:Dot(camera.CFrame.RightVector)
	local screenYDown = -flat:Dot(camera.CFrame.UpVector)
	return math.deg(math.atan2(screenYDown, screenX))
end

-- Índice (0..7) de la hoja direccional para una dirección horizontal, en pasos
-- de 45°: 0 = +X, 1 = +X+Z, 2 = +Z, 3 = -X+Z, 4 = -X, 5 = -X-Z, 6 = -Z, 7 = +X-Z.
-- Es el mismo orden con el que el codex exporta las hojas direccionales 2.5D:
-- se elige la hoja ya dibujada para esa dirección en vez de rotar un sprite 2D
-- (rotarlo en pantalla lo inclinaba/torcía y lo dejaba fuera de lugar).
local function directionIndex8(direction: Vector3): number
	return math.floor(math.atan2(direction.Z, direction.X) / (math.pi / 4) + 0.5) % 8
end

-- Recoloreo de las habilidades del Paladin: los rojos, carmesies y rosados de
-- sus efectos pasan a dorado amarillento. Los colores neutros (polvo, piedra,
-- humo) y los blancos casi puros se mantienen.
-- El color entra/sale como u32 RGBA little-endian (R en el byte bajo).
local function goldRecolor(color: number): number
	if color == 0 then
		return color
	end
	local r = bit32.band(color, 0xFF)
	local g = bit32.band(bit32.rshift(color, 8), 0xFF)
	local b = bit32.band(bit32.rshift(color, 16), 0xFF)
	local a = bit32.band(bit32.rshift(color, 24), 0xFF)
	local rf, gf, bf = r / 255, g / 255, b / 255
	local maxc = math.max(rf, gf, bf)
	local minc = math.min(rf, gf, bf)
	local delta = maxc - minc
	local s = if maxc > 0 then delta / maxc else 0
	local h = 0
	if delta > 1e-6 then
		if maxc == rf then
			h = ((gf - bf) / delta) % 6
		elseif maxc == gf then
			h = (bf - rf) / delta + 2
		else
			h = (rf - gf) / delta + 4
		end
		h /= 6
		if h < 0 then
			h += 1
		end
	end
	local hd = h * 360
	local apply = if hd >= 300 then s > 0.18 elseif hd <= 35 then s > 0.40 else false
	if not apply then
		return color
	end

	-- Dorado amarillento: mismo brillo, tono fijo ~46 grados y saturacion apenas menor.
	local nh = 46 / 360
	local ns = math.min(1, s * 0.92)
	local v = maxc
	local i = math.floor(nh * 6)
	local f = nh * 6 - i
	local p = v * (1 - ns)
	local q = v * (1 - f * ns)
	local t = v * (1 - (1 - f) * ns)
	local nr, ng, nb
	local sector = i % 6
	if sector == 0 then
		nr, ng, nb = v, t, p
	elseif sector == 1 then
		nr, ng, nb = q, v, p
	elseif sector == 2 then
		nr, ng, nb = p, v, t
	elseif sector == 3 then
		nr, ng, nb = p, q, v
	elseif sector == 4 then
		nr, ng, nb = t, p, v
	else
		nr, ng, nb = v, p, q
	end
	local rr = math.floor(nr * 255 + 0.5)
	local gg = math.floor(ng * 255 + 0.5)
	local bb = math.floor(nb * 255 + 0.5)
	return rr + gg * 256 + bb * 65536 + a * 16777216
end

Effects.goldRecolor = goldRecolor

-- Tajo del Paladin (clic izquierdo): 8 hojas direccionales pre-renderizadas
-- desde el codex (assets compartidos/animaciones-espada), ancladas al piso del
-- lanzador y siguiendo al personaje. La hoja se elige según la dirección hacia
-- el cursor (no se rota el sprite en pantalla) y se recolorea a dorado.
function Effects.swordSlash(groundPosition: Vector3, direction: Vector3, followPart: BasePart?)
	PixelFx.play("SwordSlash" .. tostring(directionIndex8(direction)), groundPosition, {
		Follow = followPart,
		PaletteTransform = goldRecolor,
	})
end

-- Embestida del Paladin (E): la hoja del codex avanza hacia abajo-derecha (~27.3°)
-- con origen en el punto medio del recorrido; se rota hacia la dirección de la carga.
local CHARGE_BAKED_ANGLE = 27.3

function Effects.chargeSlash(midPosition: Vector3, direction: Vector3)
	PixelFx.play("ChargeSlash", midPosition, {
		Rotation = screenAngleForDirection(direction) - CHARGE_BAKED_ANGLE,
		PaletteTransform = goldRecolor,
	})
end

-- Giro del sprite de la bola de fuego para que su cola apunte en sentido contrario
-- al disparo. El frame exportado del codex vuela hacia abajo-derecha (~27.2°).
local FIREBALL_BAKED_ANGLE = 27.2

local function fireballRotationForDirection(direction: Vector3): number
	return screenAngleForDirection(direction) - FIREBALL_BAKED_ANGLE
end

-- Bola de Fuego del Mago de Fuego (clic izquierdo): viaja en línea recta del Mago
-- al enemigo (o al alcance máximo) y al impactar estalla con la animación de impacto.
function Effects.fireballProjectile(startPosition: Vector3, direction: Vector3, basic: any, groundY: number)
	local offset = Vector3.new(direction.X, 0, direction.Z)
	if offset.Magnitude < 0.001 then
		return
	end
	local flatDir = offset.Unit
	local range = basic.Range
	local speed = math.max(0.01, basic.ProjectileSpeed)

	local targetPos, hitDistance = findProjectileTarget(startPosition, flatDir, range, speed, basic.HitRadius)
	local flightTime = math.max(0.05, hitDistance / speed)
	local impactPoint = projectileImpactPosition(startPosition, flatDir, targetPos, hitDistance, groundY)
	local function impact()
		PixelFx.play("FireballImpact", impactPoint)
	end

	local ball = PixelFx.play("FireballProjectile", startPosition, {
		Rotation = fireballRotationForDirection(flatDir),
	})
	if not ball then
		task.delay(flightTime, impact)
		return
	end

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
	impact()
end

-- ---------------------------------------------------------------------------
-- Espadachin
-- ---------------------------------------------------------------------------

-- Tajo Rift (clic izquierdo): dos cortes diagonales fijos tomados de la
-- animacion nueva (rift-slash_d0 y su espejo recentrado) que alternan en cada
-- ataque formando siempre una cruz, en cualquier direccion. El par se dibuja
-- centrado en el punto de golpe, que se adelanta 4 studs hacia el cursor para
-- que quede delante del jugador y no encima. Sigue al personaje (Follow)
-- manteniendo el desplazamiento inicial.
local RIFT_SLASH_CENTER_DISTANCE = 4.0

function Effects.riftSlash(originPosition: Vector3, direction: Vector3, alternate: boolean?, followPart: BasePart?)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 0.001 then
		flat = Vector3.new(0, 0, -1)
	else
		flat = flat.Unit
	end
	local center = originPosition + flat * RIFT_SLASH_CENTER_DISTANCE
	local effectName = if alternate then "RiftSlashAlt" else "RiftSlash"
	PixelFx.play(effectName, center, {
		Follow = followPart,
	})
end

-- Tornado de Filos (Q): la animación exportada ya trae el tornado desplazándose
-- en diagonal isométrica (hacia abajo-derecha, ~26.6°) alrededor de su origen.
-- Para que el tornado se vea siempre erguido y viaje recto en cualquier
-- dirección, el sprite no se rota: se ancla en cada punto del recorrido A -> B y
-- se compensa por pantalla el avance dibujado dentro de la hoja. Además deja
-- una estela muy chica de motas que se apagan.
local TORNADO_BAKED_START_X = -26.57 -- avance dibujado al inicio (px de datos)
local TORNADO_BAKED_END_X = 26.57 -- avance dibujado al final (px de datos)
local TORNADO_BAKED_SLOPE = 0.5 -- en la hoja avanza 1 px en Y por cada 2 px en X
local TORNADO_TRAVEL_START = 0.25 -- cuadro 5
local TORNADO_TRAVEL_END = 1.45 -- cuadro 29

local function spawnTornadoSpeck(position: Vector3)
	local speck = newEffectPart({
		Name = "BladeTornadoTrail",
		Size = Vector3.new(0.5, 0.12, 0.5),
		CFrame = CFrame.new(position + Vector3.new(0, 0.18, 0)) * CFrame.Angles(0, math.random() * math.pi, 0),
		Color = Color3.fromRGB(170, 220, 255),
		Transparency = 0.4,
		Material = Enum.Material.Neon,
	})
	TweenService:Create(speck, TweenInfo.new(0.34, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Transparency = 1,
		Size = Vector3.new(0.18, 0.06, 0.18),
		Position = speck.Position + Vector3.new(0, 0.35, 0),
	}):Play()
	Debris:AddItem(speck, 0.38)
end

function Effects.bladeTornado(startPoint: Vector3, endPoint: Vector3, groundY: number)
	local offset = Vector3.new(endPoint.X - startPoint.X, 0, endPoint.Z - startPoint.Z)
	local pathLength = offset.Magnitude
	local direction = if pathLength > 0.001 then offset / pathLength else Vector3.new(0, 0, -1)
	local data = CombatFx.Effects.BladeTornado
	local startGround = Vector3.new(startPoint.X, groundY, startPoint.Z)

	-- Posición del ancla del mundo y desplazamiento de pantalla que cancela el
	-- avance dibujado en la hoja para que el tornado visible quede exactamente
	-- en A + dir * pathLength * progreso.
	local function stateForTime(t: number): (Vector3, number, number)
		local progress = math.clamp(
			(t - TORNADO_TRAVEL_START) / (TORNADO_TRAVEL_END - TORNADO_TRAVEL_START),
			0,
			1
		)
		local worldPos = startGround + direction * (pathLength * progress)
		local bakedX = TORNADO_BAKED_START_X + (TORNADO_BAKED_END_X - TORNADO_BAKED_START_X) * progress
		local bakedY = bakedX * TORNADO_BAKED_SLOPE
		return worldPos, -bakedX, -bakedY
	end

	local initialPos, initialOffsetX, initialOffsetY = stateForTime(0)
	local effect = PixelFx.play("BladeTornado", initialPos, {
		ScreenOffsetX = initialOffsetX,
		ScreenOffsetY = initialOffsetY,
	})
	if not effect then
		return
	end

	local duration = #data.Frames / data.Fps
	-- El avance del sprite y la estela corren en paralelo para no demorar el
	-- resto del casteo (el servidor recibe el aviso al instante).
	task.spawn(function()
		local startedAt = os.clock()
		local lastSpeckAt = -1
		while true do
			local t = os.clock() - startedAt
			if t >= duration then
				break
			end
			local worldPos, offsetX, offsetY = stateForTime(t)
			if not effect:setPosition(worldPos) then
				break
			end
			effect:setScreenOffset(offsetX, offsetY)
			-- Estela diminuta: pocas motas claras detrás del tornado mientras viaja.
			if t >= TORNADO_TRAVEL_START and t <= TORNADO_TRAVEL_END and t - lastSpeckAt >= 0.09 then
				lastSpeckAt = t
				local jitter = Vector3.new((math.random() - 0.5) * 0.6, 0, (math.random() - 0.5) * 0.6)
				spawnTornadoSpeck(worldPos - direction * 0.5 + jitter)
			end
			task.wait()
		end
		effect:stop()
	end)
end

-- Tajos Dimensionales (E): se dibuja centrado en el punto del cursor.
function Effects.dimensionalRend(groundPosition: Vector3)
	PixelFx.play("DimensionalRend", groundPosition)
end

-- Último Suspiro (R): se dibuja centrado en el punto del cursor (suelo).
function Effects.lastBreath(groundPosition: Vector3)
	PixelFx.play("LastBreath", groundPosition)
end

-- ---------------------------------------------------------------------------
-- Mago de Hielo
-- ---------------------------------------------------------------------------

-- Dardo de Escarcha (clic izquierdo): proyectil que viaja en línea recta hacia
-- el enemigo (o al alcance máximo) y estalla con IceShardImpact. La hoja base
-- apunta hacia abajo-derecha (26,6° en la cámara 2.5D).
local ICE_SHARD_BAKED_ANGLE = 26.565

function Effects.iceShardProjectile(startPosition: Vector3, direction: Vector3, basic: any, groundY: number)
	local offset = Vector3.new(direction.X, 0, direction.Z)
	if offset.Magnitude < 0.001 then
		return
	end
	local flatDir = offset.Unit
	local range = basic.Range
	local speed = math.max(0.01, basic.ProjectileSpeed)

	local targetPos, hitDistance = findProjectileTarget(startPosition, flatDir, range, speed, basic.HitRadius)
	local flightTime = math.max(0.05, hitDistance / speed)
	local impactPoint = projectileImpactPosition(startPosition, flatDir, targetPos, hitDistance, groundY)
	local function impact()
		PixelFx.play("IceShardImpact", impactPoint)
	end

	local dart = PixelFx.play("IceShardProjectile", startPosition, {
		Rotation = screenAngleForDirection(flatDir) - ICE_SHARD_BAKED_ANGLE,
	})
	if not dart then
		task.delay(flightTime, impact)
		return
	end

	local startedAt = os.clock()
	while true do
		local progress = math.min(1, (os.clock() - startedAt) / flightTime)
		if not dart:setPosition(startPosition + flatDir * (hitDistance * progress)) then
			break
		end
		if progress >= 1 then
			break
		end
		task.wait()
	end
	dart:stop()
	impact()
end

-- Rueda de Escarcha (E): avanza delante del jugador hacia el cursor. Se usan
-- 8 hojas direccionales (FrostWheel0..7) renderizadas desde el codex girando la
-- camara en pasos de 45°, ya centradas en el punto de apoyo de la rueda: asi la
-- perspectiva y orientación de la rueda son correctas en cualquier dirección
-- (sin rotar un sprite 2D, que la inclinaba/daba vuelta). La animación se
-- reproduce en el punto A y el ancla viaja en línea recta hasta B entre los
-- cuadros 7 y 26; deja una estela mínima de motas heladas.
local FROST_WHEEL_TRAVEL_START = 0.35 -- cuadro 7
local FROST_WHEEL_TRAVEL_END = 1.30 -- cuadro 26 (impacto)

local function spawnIceTrailSpeck(position: Vector3)
	local speck = newEffectPart({
		Name = "FrostWheelTrail",
		Size = Vector3.new(0.45, 0.12, 0.45),
		CFrame = CFrame.new(position + Vector3.new(0, 0.18, 0)) * CFrame.Angles(0, math.random() * math.pi, 0),
		Color = Color3.fromRGB(190, 235, 255),
		Transparency = 0.42,
		Material = Enum.Material.Neon,
	})
	TweenService:Create(speck, TweenInfo.new(0.34, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Transparency = 1,
		Size = Vector3.new(0.16, 0.06, 0.16),
		Position = speck.Position + Vector3.new(0, 0.35, 0),
	}):Play()
	Debris:AddItem(speck, 0.38)
end

function Effects.frostWheel(startPoint: Vector3, endPoint: Vector3, groundY: number)
	local offset = Vector3.new(endPoint.X - startPoint.X, 0, endPoint.Z - startPoint.Z)
	local pathLength = offset.Magnitude
	local direction = if pathLength > 0.001 then offset / pathLength else Vector3.new(0, 0, -1)
	local dirIndex = directionIndex8(direction)
	local effectName = "FrostWheel" .. tostring(dirIndex)
	local data = CombatFx.Effects[effectName]
	local startGround = Vector3.new(startPoint.X, groundY, startPoint.Z)

	local effect = PixelFx.play(effectName, startGround)
	if not effect then
		return
	end

	local duration = #data.Frames / data.Fps
	task.spawn(function()
		local startedAt = os.clock()
		local lastSpeckAt = -1
		while true do
			local t = os.clock() - startedAt
			if t >= duration then
				break
			end
			local progress = math.clamp(
				(t - FROST_WHEEL_TRAVEL_START) / (FROST_WHEEL_TRAVEL_END - FROST_WHEEL_TRAVEL_START),
				0,
				1
			)
			local worldPos = startGround + direction * (pathLength * progress)
			if not effect:setPosition(worldPos) then
				break
			end
			if t >= FROST_WHEEL_TRAVEL_START and t <= FROST_WHEEL_TRAVEL_END and t - lastSpeckAt >= 0.09 then
				lastSpeckAt = t
				local jitter = Vector3.new((math.random() - 0.5) * 0.6, 0, (math.random() - 0.5) * 0.6)
				spawnIceTrailSpeck(worldPos - direction * 0.5 + jitter)
			end
			task.wait()
		end
		effect:stop()
	end)
end

-- Lanzas de Escarcha (Q): se dibuja centrado en el punto del cursor.
function Effects.frostLanceRain(groundPosition: Vector3)
	PixelFx.play("FrostLanceRain", groundPosition)
end

-- Estallido de Escarcha (R): se dibuja centrado en el punto del cursor (suelo).
function Effects.iceShatter(groundPosition: Vector3)
	PixelFx.play("IceShatter", groundPosition)
end

-- Tanque (Guerrero). Todas las habilidades nacen en el jugador y lo siguen
-- mientras duran (Follow): si el Tanque camina, el efecto se mueve con él.
-- Las direccionales usan las 8 hojas pre-renderizadas del codex para cada
-- dirección (sin rotar sprites en pantalla); el índice sale de la dirección
-- hacia el cursor, no de hacia dónde mira el personaje.

-- Golpe Aplastante (clic izquierdo): arco de 150° hacia el cursor.
function Effects.crushingBlow(groundPosition: Vector3, direction: Vector3, followPart: BasePart?)
	PixelFx.play("CrushingBlow" .. tostring(directionIndex8(direction)), groundPosition, {
		Follow = followPart,
	})
end

-- Grito de Guerra (Q): onda de choque de 360° centrada en el jugador.
function Effects.warCry(groundPosition: Vector3, followPart: BasePart?)
	PixelFx.play("WarCry", groundPosition, { Follow = followPart })
end

-- Pisotón Titánico (E): abanico de 180° hacia el cursor.
function Effects.titanStomp(groundPosition: Vector3, direction: Vector3, followPart: BasePart?)
	PixelFx.play("TitanStomp" .. tostring(directionIndex8(direction)), groundPosition, {
		Follow = followPart,
	})
end

-- Escudos Titánicos (R): tres escudos caen en anillo alrededor del jugador.
-- Lo siguen mientras caen (canalizando) y al impactar el suelo (cuadro 28)
-- quedan clavados en ese punto, sin seguirlo mas.
local TITAN_SHIELD_IMPACT_FRAME = 28
function Effects.titanShield(groundPosition: Vector3, followPart: BasePart?)
	PixelFx.play("TitanShield", groundPosition, {
		Follow = followPart,
		FollowFrames = TITAN_SHIELD_IMPACT_FRAME,
	})
end

-- ---------------------------------------------------------------------------
-- Mago de Tierra (recoloreo telúrico sobre CombatFx + efectos de roca/fisura)
-- ---------------------------------------------------------------------------
local function earthRecolor(color: number): number
	if color == 0 then
		return color
	end
	local r = bit32.band(color, 0xFF)
	local g = bit32.band(bit32.rshift(color, 8), 0xFF)
	local b = bit32.band(bit32.rshift(color, 16), 0xFF)
	local a = bit32.band(bit32.rshift(color, 24), 0xFF)
	local lum = (0.299 * r + 0.587 * g + 0.114 * b) / 255
	local nr = math.clamp(math.floor((lum * 0.92 + 0.12) * 235), 0, 255)
	local ng = math.clamp(math.floor((lum * 0.72 + 0.06) * 205), 0, 255)
	local nb = math.clamp(math.floor((lum * 0.36) * 160), 0, 255)
	return nr + ng * 256 + nb * 65536 + a * 16777216
end

Effects.earthRecolor = earthRecolor

function Effects.earthProjectile(startPosition: Vector3, direction: Vector3, basic: any, groundY: number)
	local offset = Vector3.new(direction.X, 0, direction.Z)
	if offset.Magnitude < 0.001 then
		return
	end
	local flatDir = offset.Unit
	local range = basic.Range
	local speed = math.max(0.01, basic.ProjectileSpeed)
	local targetPos, hitDistance = findProjectileTarget(startPosition, flatDir, range, speed, basic.HitRadius)
	local flightTime = math.max(0.05, hitDistance / speed)
	local impactPoint = projectileImpactPosition(startPosition, flatDir, targetPos, hitDistance, groundY)

	local rock = newEffectPart({
		Name = "EarthBoulder",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(1.5, 1.5, 1.5),
		CFrame = CFrame.new(startPosition),
		Color = Color3.fromRGB(205, 148, 78),
		Material = Enum.Material.Slate,
	})
	local glow = newEffectPart({
		Name = "EarthGlow",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(1.85, 1.85, 1.85),
		CFrame = CFrame.new(startPosition),
		Color = Color3.fromRGB(245, 190, 96),
		Transparency = 0.65,
	})

	local startedAt = os.clock()
	while true do
		local progress = math.min(1, (os.clock() - startedAt) / flightTime)
		local pos = startPosition + flatDir * (hitDistance * progress)
		if rock.Parent then
			rock.CFrame = CFrame.new(pos) * CFrame.Angles(progress * 10, progress * 7, 0)
		end
		if glow.Parent then
			glow.CFrame = CFrame.new(pos)
		end
		if progress >= 1 then
			break
		end
		task.wait()
	end
	rock:Destroy()
	glow:Destroy()
	PixelFx.play("Shockwave", impactPoint, { Scale = 0.36, Speed = 1.8, PaletteTransform = earthRecolor })
end

function Effects.earthLance(startPoint: Vector3, endPoint: Vector3, groundY: number)
	local offset = Vector3.new(endPoint.X - startPoint.X, 0, endPoint.Z - startPoint.Z)
	local len = offset.Magnitude
	local dir = if len > 0.001 then offset / len else Vector3.new(0, 0, -1)
	local steps = math.max(4, math.floor(len / 2.2))
	task.spawn(function()
		for i = 0, steps do
			local frac = i / steps
			local pos = Vector3.new(startPoint.X, groundY, startPoint.Z) + dir * (len * frac)
			local spike = newEffectPart({
				Name = "EarthSpike",
				Size = Vector3.new(1.5, 0.4, 1.5),
				CFrame = CFrame.new(pos + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, math.random() * math.pi, 0),
				Color = Color3.fromRGB(196, 144, 82),
				Material = Enum.Material.Slate,
			})
			TweenService:Create(spike, TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Size = Vector3.new(1.4, 4.2, 1.4),
				CFrame = CFrame.new(pos + Vector3.new(0, 2.1, 0)) * CFrame.Angles(0, math.random() * 0.4, 0),
			}):Play()
			task.delay(0.32, function()
				if spike.Parent then
					TweenService:Create(spike, TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
						Transparency = 1,
						Size = Vector3.new(0.4, 0.4, 0.4),
					}):Play()
				end
			end)
			Debris:AddItem(spike, 0.62)
			task.wait(0.05)
		end
	end)
end

function Effects.earthQuake(groundPosition: Vector3)
	for i, delaySec in ipairs({ 0, 0.48, 0.96 }) do
		task.delay(delaySec, function()
			Effects.castZone(groundPosition, 6.2 + i * 0.9, 0.52, Color3.fromRGB(224, 165, 86))
			PixelFx.play("Shockwave", groundPosition, {
				Scale = 0.65 + i * 0.14,
				Speed = 1.6,
				PaletteTransform = earthRecolor,
			})
		end)
	end
end

function Effects.earthTitan(groundPosition: Vector3, radius: number)
	Effects.castZone(groundPosition, radius, 1.15, Color3.fromRGB(240, 185, 92))
	task.delay(0.55, function()
		PixelFx.play("Shockwave", groundPosition, {
			Scale = 1.25,
			Speed = 1.15,
			PaletteTransform = earthRecolor,
		})
		PixelFx.play("FireExplosion", groundPosition, {
			Scale = 1.2,
			Speed = 1.1,
			PaletteTransform = earthRecolor,
		})
	end)
end

-- ---------------------------------------------------------------------------
-- Pasivas raciales y Telegrafía de Enemigos / Jefes (esquivables con Shift)
-- ---------------------------------------------------------------------------
function Effects.dragonBreath(groundPosition: Vector3, radius: number)
	Effects.castZone(groundPosition, radius, 0.45, Color3.fromRGB(255, 165, 65))
	PixelFx.play("FireExplosion", groundPosition, { Scale = 0.72, Speed = 1.5 })
end

function Effects.telegraphCircle(groundPosition: Vector3, radius: number, duration: number, color: Color3?)
	local warnColor = color or Color3.fromRGB(255, 85, 70)
	local dur = math.max(0.15, duration)
	local outer = newEffectPart({
		Name = "TelegraphOuter",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.10, radius * 2, radius * 2),
		CFrame = CFrame.new(groundPosition + Vector3.new(0, 0.08, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = warnColor,
		Transparency = 0.76,
	})
	local fill = newEffectPart({
		Name = "TelegraphFill",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.12, 0.5, 0.5),
		CFrame = CFrame.new(groundPosition + Vector3.new(0, 0.10, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = warnColor,
		Transparency = 0.45,
	})
	TweenService:Create(fill, TweenInfo.new(dur, Enum.EasingStyle.Linear), {
		Size = Vector3.new(0.12, radius * 2, radius * 2),
		Transparency = 0.25,
	}):Play()
	Debris:AddItem(outer, dur + 0.08)
	Debris:AddItem(fill, dur + 0.08)
end

function Effects.telegraphLine(groundPosition: Vector3, direction: Vector3, length: number, duration: number, color: Color3?)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 0.001 then
		return
	end
	flat = flat.Unit
	local warnColor = color or Color3.fromRGB(175, 220, 255)
	local dur = math.max(0.15, duration)
	local mid = groundPosition + flat * (length * 0.5) + Vector3.new(0, 0.1, 0)
	local line = newEffectPart({
		Name = "TelegraphLine",
		Size = Vector3.new(1.1, 0.10, length),
		CFrame = CFrame.new(mid, mid + flat),
		Color = warnColor,
		Transparency = 0.55,
	})
	TweenService:Create(line, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Transparency = 0.15,
	}):Play()
	Debris:AddItem(line, dur + 0.06)
end

function Effects.enemyProjectile(startPosition: Vector3, direction: Vector3, speed: number, range: number, color: Color3?)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 0.001 then
		return
	end
	flat = flat.Unit
	local bolt = newEffectPart({
		Name = "EnemyBolt",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(1.3, 1.3, 1.3),
		CFrame = CFrame.new(startPosition),
		Color = color or Color3.fromRGB(255, 110, 90),
	})
	local flight = math.max(0.1, range / math.max(1, speed))
	TweenService:Create(bolt, TweenInfo.new(flight, Enum.EasingStyle.Linear), {
		CFrame = CFrame.new(startPosition + flat * range),
	}):Play()
	Debris:AddItem(bolt, flight + 0.05)
end

return Effects
