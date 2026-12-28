-- Dibuja sprites 2D (rectángulos de color en Frames) sobre un BillboardGui y
-- calcula la dirección del sprite según la cámara isométrica.
-- Lo usan el jugador (SpriteController) y los enemigos (EnemySpriteController).
local SpriteRenderer = {}

-- Elige la dirección del sprite mirando hacia dónde apunta el personaje
-- respecto de la pantalla (la cámara isométrica).
function SpriteRenderer.directionForFacing(facing: Vector3, cameraRight: Vector3, cameraAway: Vector3): string
	local flat = Vector3.new(facing.X, 0, facing.Z)
	if flat.Magnitude < 0.001 then
		return "Down"
	end
	flat = flat.Unit
	local screenX = flat:Dot(cameraRight)
	local screenY = flat:Dot(cameraAway)
	if math.abs(screenX) >= math.abs(screenY) then
		return if screenX > 0 then "Right" else "Left"
	end
	return if screenY > 0 then "Up" else "Down"
end

-- Crea las bases vectoriales de la cámara (derecha y alejándose de ella) aplanadas en XZ.
function SpriteRenderer.cameraBasis(camera: Camera): (Vector3, Vector3)
	local camLook = camera.CFrame.LookVector
	local camRight = camera.CFrame.RightVector
	local cameraAway = Vector3.new(camLook.X, 0, camLook.Z)
	if cameraAway.Magnitude < 0.001 then
		cameraAway = Vector3.new(0, 0, -1)
	else
		cameraAway = cameraAway.Unit
	end
	local cameraRight = Vector3.new(camRight.X, 0, camRight.Z)
	if cameraRight.Magnitude < 0.001 then
		cameraRight = Vector3.new(1, 0, 0)
	else
		cameraRight = cameraRight.Unit
	end
	return cameraRight, cameraAway
end

-- Estado de dibujo de un sprite. El "sprite" debe tener GridWidth, GridHeight, Palette y Frames.
function SpriteRenderer.createState(canvas: Frame): any
	return {
		canvas = canvas,
		pool = {},
		used = 0,
		direction = "",
		frame = -1,
	}
end

function SpriteRenderer.drawFrame(state: any, sprite: any, direction: string, frameIndex: number)
	local frames = sprite.Frames[direction]
	local rects = frames and frames[frameIndex + 1]
	if not rects then
		return
	end
	local gridW = sprite.GridWidth
	local gridH = sprite.GridHeight
	local pool = state.pool

	for i, rect in rects do
		local pixel = pool[i]
		if not pixel then
			pixel = Instance.new("Frame")
			pixel.Name = "Px"
			pixel.BorderSizePixel = 0
			pixel.BackgroundTransparency = 0
			pixel.Parent = state.canvas
			pool[i] = pixel
		end
		local color = sprite.Palette[rect[5]]
		pixel.Visible = true
		if color then
			pixel.BackgroundColor3 = color
		end
		pixel.Position = UDim2.new(rect[1] / gridW, 0, rect[2] / gridH, 0)
		pixel.Size = UDim2.new(rect[3] / gridW, 0, rect[4] / gridH, 0)
	end

	for i = #rects + 1, state.used do
		local pixel = pool[i]
		if pixel then
			pixel.Visible = false
		end
	end

	state.used = #rects
	state.direction = direction
	state.frame = frameIndex
end

return SpriteRenderer
