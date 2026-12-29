-- Dibuja el sprite 2D del personaje jugable sobre el avatar oculto de Roblox.
-- Usa el rig (CharacterRig) para el jugador local: cuerpo + brazos + arma visible
-- (espada a dos manos para el Guerrero/Paladin, baston para el Mago) y sus
-- animaciones de ataque. El resto de los personajes usa el dibujo plano anterior.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local PlayerSprite = require(ReplicatedStorage.Shared.Assets.PlayerSprite)
local RaceSprites = require(ReplicatedStorage.Shared.Assets.RaceSprites)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local Items = require(ReplicatedStorage.Shared.Items)
local ArmorSprites = require(ReplicatedStorage.Shared.Assets.ArmorSprites)
local CharacterRig = require(script.Parent.CharacterRig)
local PixelFx = require(script.Parent.PixelFx)
local SpriteRenderer = require(script.Parent.SpriteRenderer)

local SpriteController = {}
local localPlayer = Players.LocalPlayer
local RaceStateRemote = Remotes.get("RaceState")
local ClassStateRemote = Remotes.get("ClassState")
local ItemStateRemote = Remotes.get("ItemState")
local ItemActionRemote = Remotes.get("ItemAction")

local states: { [Model]: any } = {}
local currentRaceId = "Humano"
local currentClassId: string? = nil
local currentWeaponId: string? = nil
local ARMOR_LAYER_ORDER = { "Pants", "Chest", "Helmet", "Boots", "Gloves" }
local currentArmorSprites: { any } = {}

local function spriteForRace(raceId: string): any
	local raceSprite = RaceSprites.Sprites[raceId]
	if raceSprite then
		return raceSprite
	end
	return PlayerSprite
end

-- Orden de fotogramas al caminar (indices 1..4 dentro de cada direccion).
-- Los fotogramas 2 y 4 son los pasos; 3 es la pose intermedia. El 1 es la pose quieta.
local WALK_ORDER = { 2, 3, 4, 3 }

local function attach(character: Model, isLocal: boolean)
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
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 200
	billboard.Adornee = root
	billboard.Parent = root

	local state: any = {
		root = root,
		billboard = billboard,
		isLocal = isLocal,
		walkStep = 0,
		timer = 0,
		sprite = spriteForRace(currentRaceId),
	}

	if isLocal then
		state.rig = CharacterRig.create(billboard)
		state.attackStart = nil
		state.attackBehind = false
		state.overlayUntil = nil
		state.forceOverlayUntil = nil
		state.lastDirection = nil
		state.lastFrame = nil
		state.lastRace = nil
		state.lastWeapon = nil
	else
		-- Tamaño en studs (scale): el sprite mantiene su tamaño en el mundo y
		-- crece o se achica con el zoom igual que el escenario.
		billboard.Size = UDim2.fromScale(Config.Sprite.Width, Config.Sprite.Height)
		billboard.StudsOffset = Vector3.new(0, 0.2, 0)

		local canvas = Instance.new("Frame")
		canvas.Name = "SpriteCanvas"
		canvas.AnchorPoint = Vector2.new(0.5, 0.5)
		canvas.Position = UDim2.fromScale(0.5, 0.5)
		canvas.Size = UDim2.fromScale(1, 1)
		canvas.BackgroundTransparency = 1
		canvas.BorderSizePixel = 0
		canvas.Parent = billboard

		state.canvas = canvas
		state.spriteState = SpriteRenderer.createState(canvas)
		SpriteRenderer.drawFrame(state.spriteState, state.sprite, "Down", 0)
	end

	states[character] = state
end

-- Dispara la animación de ataque básico del arma equipada (swing de espada o
-- apuntar el bastón). La direccion ya se refleja en el sprite del personaje.
function SpriteController.playAttackSwing(direction: Vector3)
	local character = localPlayer.Character
	local state = character and states[character]
	if not state or not state.isLocal then
		return
	end
	if not currentWeaponId then
		return
	end
	local now = os.clock()
	state.attackStart = now
	-- Si el golpe va hacia arriba en pantalla (lejos de la camara), el personaje
	-- queda delante del efecto y debe taparlo. Hacia abajo el efecto se superpone.
	local camera = workspace.CurrentCamera
	local flat = Vector3.new(direction.X, 0, direction.Z)
	state.attackBehind = camera ~= nil and flat.Magnitude > 0.001 and flat.Unit:Dot(camera.CFrame.UpVector) > 0.15
	state.overlayUntil = now + 0.55
end

-- Mantiene al personaje local dibujado por encima de los efectos (PixelFxGui)
-- durante `duration` segundos, sin importar hacia donde apunte el ataque. Se usa
-- en las habilidades del Tanque, que nacen en el jugador y lo rodean: asi el
-- personaje queda delante del humo/anillos/escudos que pasan por detras de el.
function SpriteController.setEffectOverlay(duration: number)
	local character = localPlayer.Character
	local state = character and states[character]
	if not state or not state.isLocal then
		return
	end
	local now = os.clock()
	state.forceOverlayUntil = math.max(state.forceOverlayUntil or 0, now + math.max(0, duration))
end

local function findCharacterState(character: Model, isLocal: boolean): any
	if not states[character] then
		attach(character, isLocal)
	end
	return states[character]
end

function SpriteController.start()
	RaceStateRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) == "table" and type(payload.raceId) == "string" then
			currentRaceId = payload.raceId
		end
	end)

	ClassStateRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) == "table" and type(payload.classId) == "string" then
			currentClassId = payload.classId
			currentWeaponId = Weapons.forClass(payload.classId)
		else
			currentClassId = nil
			currentWeaponId = nil
		end
	end)

	-- Armaduras equipadas (se superponen al sprite en orden: pantalon, pechera, etc.).
	ItemStateRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		local equipment = payload.equipment
		local list = {}
		if type(equipment) == "table" then
			for _, slotId in ipairs(ARMOR_LAYER_ORDER) do
				local item = equipment[slotId]
				if type(item) == "table" and type(item.itemId) == "string" then
					local def = Items.get(item.itemId)
					if def and type(def.Sprite) == "string" then
						local sprite = ArmorSprites.Sprites[def.Sprite]
						if sprite then
							table.insert(list, sprite)
						end
					end
				end
			end
		end
		currentArmorSprites = list
	end)
	-- Pide el estado actual del inventario/equipo al entrar (el objeto puede
	-- equiparse desde el inventario aunque no se haya abierto la ventana).
	ItemActionRemote:FireServer("request")

	local function watch(plr: Player)
		local isLocal = plr == localPlayer
		plr.CharacterAdded:Connect(function(character)
			states[character] = nil
			task.defer(findCharacterState, character, isLocal)
		end)
		if plr.Character then
			task.defer(findCharacterState, plr.Character, isLocal)
		end
	end

	Players.PlayerAdded:Connect(watch)
	for _, plr in Players:GetPlayers() do
		watch(plr)
	end
	Players.PlayerRemoving:Connect(function(plr)
		local character = plr.Character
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
		local now = os.clock()

		for character, state in states do
			if character.Parent == nil or state.root.Parent == nil then
				states[character] = nil
				continue
			end

			local humanoid = character:FindFirstChildOfClass("Humanoid")
			local moving = humanoid ~= nil and humanoid.Health > 0 and humanoid.MoveDirection.Magnitude > 0.05

			local direction = SpriteRenderer.directionForFacing(state.root.CFrame.LookVector, cameraRight, cameraAway)
			local frameIndex = 0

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
			end

			local raceSprite = spriteForRace(currentRaceId)

			if state.isLocal then
				local weaponId = currentWeaponId
				local attackProgress: number? = nil
				if state.attackStart then
					local duration = CharacterRig.attackDuration(weaponId)
					local progress = (now - state.attackStart) / duration
					if progress >= 1 then
						state.attackStart = nil
						state.lastDirection = nil -- fuerza a redibujar la pose de reposo
					else
						attackProgress = progress
					end
				end

				local occluders = PixelFx.getScreenOccluders("TitanShield", camera)
				local redrawOccluders = #occluders > 0 or state.hadOccluders == true
				state.hadOccluders = #occluders > 0

				local needsDraw = attackProgress ~= nil
					or state.lastDirection ~= direction
					or state.lastFrame ~= frameIndex
					or state.lastRace ~= currentRaceId
					or state.lastWeapon ~= weaponId
					or state.lastArmor ~= currentArmorSprites
					or redrawOccluders

				if needsDraw then
					CharacterRig.render(state.rig, {
						sprite = raceSprite,
						direction = direction,
						frame = frameIndex,
						weaponId = weaponId,
						raceId = currentRaceId,
						attackProgress = attackProgress,
						armorSprites = currentArmorSprites,
						occluders = occluders,
						root = state.root,
						camera = camera,
					})
					state.lastDirection = direction
					state.lastFrame = frameIndex
					state.lastRace = currentRaceId
					state.lastWeapon = weaponId
					state.lastArmor = currentArmorSprites
				end

				-- Capa del personaje por encima de los efectos durante ataques hacia arriba.
				if state.overlayUntil and now >= state.overlayUntil then
					state.overlayUntil = nil
					state.attackBehind = false
				end
				if state.forceOverlayUntil and now >= state.forceOverlayUntil then
					state.forceOverlayUntil = nil
				end
				local overlayVisible = (state.attackBehind == true and state.overlayUntil ~= nil) or state.forceOverlayUntil ~= nil
				CharacterRig.setOverlay(state.rig, state.root, overlayVisible, camera)
			else
				if raceSprite ~= state.sprite or direction ~= state.direction or frameIndex ~= state.frame then
					state.sprite = raceSprite
					state.direction = direction
					state.frame = frameIndex
					SpriteRenderer.drawFrame(state.spriteState, raceSprite, direction, frameIndex)
				end
			end
		end
	end)
end

return SpriteController
