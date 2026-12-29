-- Dibuja el sprite 2D de TODOS los jugadores (local y remotos) con CharacterRig:
-- raza verdadera, armaduras equipadas (con tintes y BandPaint dentro de la silueta),
-- arma temática o equipada, animaciones conectadas a ataques básicos y habilidades
-- Q/E/R, y flash visual al recibir daño.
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
local ProgressStateRemote = Remotes.get("ProgressState")
local ItemStateRemote = Remotes.get("ItemState")
local ItemActionRemote = Remotes.get("ItemAction")
local FeedbackRemote = Remotes.get("CombatFeedback")

local states: { [Model]: any } = {}
local localRaceId = "Humano"
local localClassId: string? = nil
local localSubtypeId: string? = nil
local localEquippedWeaponId: string? = nil
local localArmorKey = ""
local localArmorEntries: { any } = {}
local mirrorCounter = 0

local ARMOR_LAYER_ORDER = { "Pants", "Boots", "Chest", "Helmet", "Gloves" }
local armorEntryCache: { [string]: { any } } = {}

local function spriteForRace(raceId: string): any
	return RaceSprites.Sprites[raceId] or PlayerSprite
end

local function buildArmorEntriesFromIds(csvIds: string): { any }
	if csvIds == "" then
		return {}
	end
	local cached = armorEntryCache[csvIds]
	if cached then
		return cached
	end
	local list = {}
	for itemId in string.gmatch(csvIds, "[^,]+") do
		local def = Items.get(itemId)
		if def then
			if type(def.Sprite) == "string" and ArmorSprites.Sprites[def.Sprite] then
				table.insert(list, {
					sprite = ArmorSprites.Sprites[def.Sprite],
					tint = def.TintColor,
					slot = def.Slot,
				})
			elseif type(def.BandPaint) == "table" then
				table.insert(list, {
					band = def.BandPaint,
					slot = def.Slot,
				})
			end
		end
	end
	armorEntryCache[csvIds] = list
	return list
end

local function resolvePlayerVisuals(plr: Player, isLocal: boolean): (string, string?, { any }, string)
	if isLocal then
		local weaponId = localEquippedWeaponId or Weapons.forClass(localClassId, localSubtypeId)
		return localRaceId, weaponId, localArmorEntries, localArmorKey
	end
	local raceId = plr:GetAttribute("RaceId")
	if type(raceId) ~= "string" or raceId == "" then
		raceId = "Humano"
	end
	local eqWeapon = plr:GetAttribute("EquippedWeaponId")
	local classId = plr:GetAttribute("ClassId")
	local subtypeId = plr:GetAttribute("SubtypeId")
	local weaponId: string? = if type(eqWeapon) == "string" and eqWeapon ~= ""
		then eqWeapon
		else Weapons.forClass(
			if type(classId) == "string" and classId ~= "" then classId else nil,
			if type(subtypeId) == "string" and subtypeId ~= "" then subtypeId else nil
		)
	local armorCsv = plr:GetAttribute("EquippedArmorIds")
	local key = if type(armorCsv) == "string" then armorCsv else ""
	return raceId, weaponId, buildArmorEntriesFromIds(key), key
end

local WALK_ORDER = { 2, 3, 4, 3 }

local function attach(plr: Player, character: Model, isLocal: boolean)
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
		player = plr,
		root = root,
		billboard = billboard,
		isLocal = isLocal,
		walkStep = 0,
		timer = 0,
		rig = CharacterRig.create(billboard, isLocal),
		attackStart = nil,
		animProfileId = nil,
		mirror = false,
		attackBehind = false,
		overlayUntil = nil,
		forceOverlayUntil = nil,
		hitFlashUntil = 0,
		lastDirection = nil,
		lastFrame = nil,
		lastRace = nil,
		lastWeapon = nil,
		lastArmorKey = nil,
	}

	states[character] = state
end

-- Dispara una animación conectada del personaje + arma (básico o Q/E/R).
function SpriteController.playAbilityAnim(profileId: string?, direction: Vector3, overlayDuration: number?, targetPlayer: Player?)
	local plr = targetPlayer or localPlayer
	local character = plr.Character
	local state = character and states[character]
	if not state then
		return
	end
	local now = os.clock()
	mirrorCounter += 1
	state.attackStart = now
	state.animProfileId = profileId or "SwordSlash"
	state.mirror = (mirrorCounter % 2) == 0

	if state.isLocal then
		local camera = workspace.CurrentCamera
		local flat = Vector3.new(direction.X, 0, direction.Z)
		state.attackBehind = camera ~= nil and flat.Magnitude > 0.001 and flat.Unit:Dot(camera.CFrame.UpVector) > 0.15
		local dur = overlayDuration or math.max(0.55, CharacterRig.attackDuration(nil, state.animProfileId))
		state.overlayUntil = now + dur
	end
end

-- Compatibilidad con llamadas previas: delega en playAbilityAnim.
function SpriteController.playAttackSwing(direction: Vector3, profileId: string?)
	SpriteController.playAbilityAnim(profileId, direction, 0.55, localPlayer)
end

function SpriteController.playHitFlash()
	local character = localPlayer.Character
	local state = character and states[character]
	if state then
		state.hitFlashUntil = os.clock() + 0.22
	end
end

function SpriteController.setEffectOverlay(duration: number)
	local character = localPlayer.Character
	local state = character and states[character]
	if not state or not state.isLocal then
		return
	end
	local now = os.clock()
	state.forceOverlayUntil = math.max(state.forceOverlayUntil or 0, now + math.max(0, duration))
end

local function findCharacterState(plr: Player, character: Model, isLocal: boolean): any
	if not states[character] then
		attach(plr, character, isLocal)
	end
	return states[character]
end

function SpriteController.start()
	RaceStateRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) == "table" and type(payload.raceId) == "string" then
			localRaceId = payload.raceId
		end
	end)

	ClassStateRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) == "table" and type(payload.classId) == "string" then
			localClassId = payload.classId
		else
			localClassId = nil
		end
	end)

	ProgressStateRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) == "table" then
			if type(payload.classId) == "string" then
				localClassId = payload.classId
			end
			localSubtypeId = if type(payload.element) == "string" then payload.element else nil
		end
	end)

	ItemStateRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		local equipment = payload.equipment
		local ids = {}
		local eqWeapon: string? = nil
		if type(equipment) == "table" then
			local wItem = equipment.Weapon
			if type(wItem) == "table" and type(wItem.itemId) == "string" then
				local wDef = Items.get(wItem.itemId)
				if wDef and type(wDef.WeaponId) == "string" then
					eqWeapon = wDef.WeaponId
				end
			end
			for _, slotId in ipairs(ARMOR_LAYER_ORDER) do
				local item = equipment[slotId]
				if type(item) == "table" and type(item.itemId) == "string" then
					table.insert(ids, item.itemId)
				end
			end
		end
		localEquippedWeaponId = eqWeapon
		localArmorKey = table.concat(ids, ",")
		localArmorEntries = buildArmorEntriesFromIds(localArmorKey)
	end)
	ItemActionRemote:FireServer("request")

	-- Reproducir animaciones de otros jugadores en multijugador cuando lanzan habilidades.
	FeedbackRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		if payload.kind == "cast" and type(payload.playerId) == "number" and payload.playerId ~= localPlayer.UserId then
			local remotePlayer = Players:GetPlayerByUserId(payload.playerId)
			if remotePlayer and typeof(payload.direction) == "Vector3" then
				SpriteController.playAbilityAnim(payload.animProfile, payload.direction, nil, remotePlayer)
			end
		end
	end)

	local function watch(plr: Player)
		local isLocal = plr == localPlayer
		plr.CharacterAdded:Connect(function(character)
			states[character] = nil
			task.defer(findCharacterState, plr, character, isLocal)
		end)
		if plr.Character then
			task.defer(findCharacterState, plr, plr.Character, isLocal)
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

			local raceId, weaponId, armorEntries, armorKey = resolvePlayerVisuals(state.player, state.isLocal)
			local raceSprite = spriteForRace(raceId)

			local attackProgress: number? = nil
			if state.attackStart then
				local duration = CharacterRig.attackDuration(weaponId, state.animProfileId)
				local progress = (now - state.attackStart) / math.max(0.05, duration)
				if progress >= 1 then
					state.attackStart = nil
					state.animProfileId = nil
					state.lastDirection = nil
				else
					attackProgress = progress
				end
			end

			local hitFlash = 0
			if state.hitFlashUntil and now < state.hitFlashUntil then
				hitFlash = math.clamp((state.hitFlashUntil - now) / 0.22, 0, 1)
			end
			local hadHitFlash = state.hadHitFlash == true
			state.hadHitFlash = hitFlash > 0

			local occluders = if state.isLocal then PixelFx.getScreenOccluders("TitanShield", camera) else {}
			local redrawOccluders = #occluders > 0 or state.hadOccluders == true
			state.hadOccluders = #occluders > 0

			local needsDraw = attackProgress ~= nil
				or hitFlash > 0
				or hadHitFlash
				or state.lastDirection ~= direction
				or state.lastFrame ~= frameIndex
				or state.lastRace ~= raceId
				or state.lastWeapon ~= weaponId
				or state.lastArmorKey ~= armorKey
				or redrawOccluders

			if needsDraw then
				CharacterRig.render(state.rig, {
					sprite = raceSprite,
					direction = direction,
					frame = frameIndex,
					weaponId = weaponId,
					raceId = raceId,
					attackProgress = attackProgress,
					animProfileId = state.animProfileId,
					mirror = state.mirror,
					hitFlash = hitFlash,
					armorSprites = armorEntries,
					occluders = occluders,
					root = state.root,
					camera = camera,
				})
				state.lastDirection = direction
				state.lastFrame = frameIndex
				state.lastRace = raceId
				state.lastWeapon = weaponId
				state.lastArmorKey = armorKey
			end

			if state.isLocal then
				if state.overlayUntil and now >= state.overlayUntil then
					state.overlayUntil = nil
					state.attackBehind = false
				end
				if state.forceOverlayUntil and now >= state.forceOverlayUntil then
					state.forceOverlayUntil = nil
				end
				local overlayVisible = (state.attackBehind == true and state.overlayUntil ~= nil) or state.forceOverlayUntil ~= nil
				CharacterRig.setOverlay(state.rig, state.root, overlayVisible, camera)
			end
		end
	end)
end

return SpriteController
