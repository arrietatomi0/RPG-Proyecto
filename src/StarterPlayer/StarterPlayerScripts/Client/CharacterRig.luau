-- Capa visual Paperdoll pixel-art 16x24 nativo (0 mixels):
--   * 5 razas en grilla 16x24 sobre lienzo 64x48 + capas Paperdoll16 (4 dirs x 4 frames).
--   * Opción A para cascos cerrados (HideHair): oculta pelo sobrante y dibuja yelmo limpio.
--   * Armas 1x nativas (Weapons.luau / Sprite16): en vista Up (reposo) se dibujan DETRAS del
--     cuerpo; en Down/Left/Right los pixeles de la mano/guante pasan POR ENCIMA de la empuñadura.
--   * Coreografías por habilidad (AbilityAnimations), estelas de tajo, destello elemental y flash.
local AssetService = game:GetService("AssetService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local AbilityAnimations = require(ReplicatedStorage.Shared.AbilityAnimations)

local CharacterRig = {}

local CANVAS_W = 64
local CANVAS_H = 48
local CHAR_OX = 24
local CHAR_OY = 22
local CHAR_PIVOT_X = 8.0
local CHAR_PIVOT_Y = 22.0

local PREVIEW_W = 32
local PREVIEW_H = 32
local PREVIEW_OX = 8
local PREVIEW_OY = 6

CharacterRig.AttackDuration = {
	Sword = 0.34,
	Staff = 0.36,
}

function CharacterRig.attackDuration(weaponId: string?, animProfileId: string?): number
	if type(animProfileId) == "string" then
		local profile = AbilityAnimations.get(animProfileId)
		if profile and profile.Duration then
			return profile.Duration
		end
	end
	local weapon = if weaponId then Weapons.get(weaponId) else nil
	local kind = if weapon then weapon.Kind else "Sword"
	return CharacterRig.AttackDuration[kind] or CharacterRig.AttackDuration.Sword
end

local HAND_ANCHORS = {
	Humano = { Down = { 2.0, 15.0 }, Left = { 6.5, 15.0 }, Right = { 9.5, 15.0 }, Up = { 14.0, 15.0 } },
	Orco = { Down = { 2.0, 15.0 }, Left = { 6.5, 15.0 }, Right = { 9.5, 15.0 }, Up = { 14.0, 15.0 } },
	Tiefling = { Down = { 2.0, 15.0 }, Left = { 6.5, 15.0 }, Right = { 9.5, 15.0 }, Up = { 14.0, 15.0 } },
	Draconido = { Down = { 2.0, 15.0 }, Left = { 6.5, 15.0 }, Right = { 9.5, 15.0 }, Up = { 14.0, 15.0 } },
	Deidad = { Down = { 2.0, 15.0 }, Left = { 6.5, 15.0 }, Right = { 9.5, 15.0 }, Up = { 14.0, 15.0 } },
}

local WALK_HAND_BOB = { 0, -0.5, 0.15, -0.5 }

local IDLE_ANGLES = {
	Sword = { Down = -15, Up = 15, Left = -45, Right = 45 },
	Staff = { Down = -28, Up = 28, Left = -70, Right = 70 },
}
local WINDUP_ANGLES = {
	Sword = { Down = -58, Up = 58, Left = 34, Right = -34 },
	Staff = { Down = -10, Up = 10, Left = -58, Right = 58 },
}
local STRIKE_ANGLES = {
	Sword = { Down = 90, Up = -90, Left = -110, Right = 110 },
	Staff = { Down = -64, Up = 64, Left = -112, Right = 112 },
}

local BODY_WINDUP = {
	Sword = {
		Down = { 0.0, -0.35, -3 },
		Up = { 0.0, 0.35, 3 },
		Left = { 0.55, 0.0, 4 },
		Right = { -0.55, 0.0, -4 },
	},
	Staff = {
		Down = { 0.0, -0.25, -2 },
		Up = { 0.0, 0.25, 2 },
		Left = { 0.4, 0.0, 3 },
		Right = { -0.4, 0.0, -3 },
	},
}
local BODY_STRIKE = {
	Sword = {
		Down = { 0.45, 1.35, 6 },
		Up = { -0.45, -1.1, -6 },
		Left = { -1.35, 0.0, -9 },
		Right = { 1.35, 0.0, 9 },
	},
	Staff = {
		Down = { 0.35, 1.0, 4 },
		Up = { -0.35, -0.9, -4 },
		Left = { -1.1, 0.0, -7 },
		Right = { 1.1, 0.0, 7 },
	},
}

local function easeOut(x: number): number
	return 1 - (1 - x) * (1 - x)
end

local function easeInOut(x: number): number
	return x * x * (3 - 2 * x)
end

local function blendPose(a: any, b: any, t: number): any
	return {
		weaponAngle = a.weaponAngle + (b.weaponAngle - a.weaponAngle) * t,
		dx = a.dx + (b.dx - a.dx) * t,
		dy = a.dy + (b.dy - a.dy) * t,
		bodyAngle = a.bodyAngle + (b.bodyAngle - a.bodyAngle) * t,
		handExtraX = (a.handExtraX or 0) + ((b.handExtraX or 0) - (a.handExtraX or 0)) * t,
		handExtraY = (a.handExtraY or 0) + ((b.handExtraY or 0) - (a.handExtraY or 0)) * t,
		smearStrength = (a.smearStrength or 0) + ((b.smearStrength or 0) - (a.smearStrength or 0)) * t,
		smearDelta = (a.smearDelta or 0) + ((b.smearDelta or 0) - (a.smearDelta or 0)) * t,
	}
end

local function computePose(weaponKind: string, direction: string, progress: number?, animProfile: any?, mirror: boolean?): any
	local idle = {
		weaponAngle = IDLE_ANGLES[weaponKind][direction],
		dx = 0,
		dy = 0,
		bodyAngle = 0,
		handExtraX = 0,
		handExtraY = 0,
		smearStrength = 0,
		smearDelta = 0,
	}
	if progress == nil or progress <= 0 or progress >= 1 then
		return idle
	end

	local kind = if animProfile then animProfile.Kind else "Swing"
	local sign = if direction == "Left" then -1 elseif direction == "Right" then 1 elseif direction == "Up" then -1 else 1

	if kind == "Overhead" then
		local raised = { weaponAngle = -15 * sign, dx = -0.5 * sign, dy = -1.6, bodyAngle = -6 * sign, handExtraX = 0.5 * sign, handExtraY = -3.8, smearStrength = 0, smearDelta = 0 }
		local slam = { weaponAngle = 112 * sign, dx = 1.6 * sign, dy = 1.5, bodyAngle = 11 * sign, handExtraX = 2.0 * sign, handExtraY = 1.2, smearStrength = 1, smearDelta = -48 * sign }
		if progress < 0.34 then
			return blendPose(idle, raised, easeOut(progress / 0.34))
		elseif progress < 0.56 then
			return blendPose(raised, slam, easeOut((progress - 0.34) / 0.22))
		else
			return blendPose(slam, idle, easeInOut(math.min(1, (progress - 0.56) / 0.44)))
		end
	elseif kind == "Spin" then
		local turns = (animProfile and animProfile.SpinTurns) or 2
		local eased = easeInOut(progress)
		local spinDeg = eased * 360 * turns * sign
		local fade = math.sin(progress * math.pi)
		return {
			weaponAngle = idle.weaponAngle + spinDeg,
			dx = math.cos(eased * math.pi * 2 * turns) * 1.1 * fade,
			dy = math.sin(eased * math.pi * 2 * turns) * 0.65 * fade,
			bodyAngle = math.sin(eased * math.pi * 2 * turns) * 9 * fade,
			handExtraX = math.cos(math.rad(spinDeg)) * 1.8 * fade,
			handExtraY = math.sin(math.rad(spinDeg)) * 1.2 * fade,
			smearStrength = fade,
			smearDelta = -55 * sign,
		}
	elseif kind == "Thrust" then
		local wind = {
			weaponAngle = (if direction == "Left" then -90 elseif direction == "Right" then 90 else 15 * sign),
			dx = -1.2 * sign, dy = 0, bodyAngle = -6 * sign, handExtraX = -1.2 * sign, handExtraY = 0, smearStrength = 0, smearDelta = 0,
		}
		local lunge = {
			weaponAngle = (if direction == "Left" then -90 elseif direction == "Right" then 90 else (if direction == "Up" then 0 else 180)),
			dx = 2.6 * sign, dy = if direction == "Down" then 1.6 elseif direction == "Up" then -1.4 else 0,
			bodyAngle = 12 * sign, handExtraX = 2.8 * sign,
			handExtraY = if direction == "Down" then 1.2 elseif direction == "Up" then -1.6 else -0.4,
			smearStrength = 1, smearDelta = -22 * sign,
		}
		if progress < 0.20 then
			return blendPose(idle, wind, easeOut(progress / 0.20))
		elseif progress < 0.62 then
			return blendPose(wind, lunge, easeOut((progress - 0.20) / 0.42))
		else
			return blendPose(lunge, idle, easeInOut((progress - 0.62) / 0.38))
		end
	elseif kind == "Roar" then
		local peak = { weaponAngle = 0, dx = 0, dy = -2.2, bodyAngle = -4 * sign, handExtraX = 0, handExtraY = -4.2, smearStrength = 0, smearDelta = 0 }
		if progress < 0.26 then
			return blendPose(idle, peak, easeOut(progress / 0.26))
		elseif progress < 0.72 then
			local pulse = math.sin((progress - 0.26) * 24) * 0.55
			peak.dy = -2.0 + pulse
			peak.handExtraY = -4.0 + pulse
			return peak
		else
			return blendPose(peak, idle, easeInOut((progress - 0.72) / 0.28))
		end
	elseif kind == "StaffChannel" then
		local raise = { weaponAngle = -10 * sign, dx = 0, dy = -1.2, bodyAngle = -3 * sign, handExtraX = 0.6 * sign, handExtraY = -3.4, smearStrength = 0, smearDelta = 0 }
		if progress < 0.22 then
			return blendPose(idle, raise, easeOut(progress / 0.22))
		elseif progress < 0.78 then
			local wave = math.sin((progress - 0.22) * 26)
			raise.dy = -1.1 + wave * 0.45
			raise.weaponAngle = -10 * sign + wave * 8
			return raise
		else
			return blendPose(raise, idle, easeInOut((progress - 0.78) / 0.22))
		end
	elseif kind == "StaffSlam" then
		local high = { weaponAngle = 0, dx = -0.3 * sign, dy = -1.8, bodyAngle = -4 * sign, handExtraX = 0, handExtraY = -4.4, smearStrength = 0, smearDelta = 0 }
		local slam = { weaponAngle = 22 * sign, dx = 0.9 * sign, dy = 1.2, bodyAngle = 7 * sign, handExtraX = 1.2 * sign, handExtraY = 1.5, smearStrength = 0, smearDelta = 0 }
		if progress < 0.36 then
			return blendPose(idle, high, easeOut(progress / 0.36))
		elseif progress < 0.56 then
			return blendPose(high, slam, easeOut((progress - 0.36) / 0.20))
		else
			return blendPose(slam, idle, easeInOut((progress - 0.56) / 0.44))
		end
	end

	local useKind = if kind == "StaffCast" then "Staff" else weaponKind
	local windMove = BODY_WINDUP[useKind][direction]
	local strikeMove = BODY_STRIKE[useKind][direction]
	local windAngle = WINDUP_ANGLES[useKind][direction]
	local strikeAngle = STRIKE_ANGLES[useKind][direction]
	if mirror and animProfile and animProfile.MirrorAlternate then
		windAngle, strikeAngle = strikeAngle * 0.85, windAngle * 1.15
	end
	local windup = {
		weaponAngle = windAngle, dx = windMove[1], dy = windMove[2], bodyAngle = windMove[3],
		handExtraX = 0, handExtraY = if useKind == "Staff" then -1.2 else -0.6, smearStrength = 0, smearDelta = 0,
	}
	local strike = {
		weaponAngle = strikeAngle, dx = strikeMove[1], dy = strikeMove[2], bodyAngle = strikeMove[3],
		handExtraX = if useKind == "Staff" then 1.4 * sign else 0.8 * sign,
		handExtraY = if useKind == "Staff" then -0.5 else 0.4,
		smearStrength = if useKind == "Sword" then 1 else 0,
		smearDelta = (windAngle - strikeAngle) * 0.45,
	}
	if progress < 0.22 then
		return blendPose(idle, windup, easeOut(progress / 0.22))
	elseif progress < 0.50 then
		return blendPose(windup, strike, easeOut((progress - 0.22) / 0.28))
	else
		return blendPose(strike, idle, easeInOut(math.min(1, (progress - 0.50) / 0.50)))
	end
end

local function colorToU32(color: Color3, alpha: number?): number
	local r = math.floor(math.clamp(color.R, 0, 1) * 255 + 0.5)
	local g = math.floor(math.clamp(color.G, 0, 1) * 255 + 0.5)
	local b = math.floor(math.clamp(color.B, 0, 1) * 255 + 0.5)
	local a = math.floor(math.clamp(alpha or 1, 0, 1) * 255 + 0.5)
	return a * 16777216 + b * 65536 + g * 256 + r
end

local function blendHitFlash(colorU32: number, flashAmount: number): number
	if flashAmount <= 0.01 or colorU32 == 0 then
		return colorU32
	end
	local r = bit32.band(colorU32, 0xFF) / 255
	local g = bit32.band(bit32.rshift(colorU32, 8), 0xFF) / 255
	local b = bit32.band(bit32.rshift(colorU32, 16), 0xFF) / 255
	local nr = r + (1.0 - r) * flashAmount
	local ng = g + (0.28 - g) * flashAmount
	local nb = b + (0.28 - b) * flashAmount
	return colorToU32(Color3.new(nr, ng, nb))
end

local weaponGridCache: { [string]: any } = {}
local function getWeaponGrid(weapon: any): (any, any)
	local spec = weapon.Sprite16 or weapon
	if not spec or not spec.Rows then
		return nil, nil
	end
	local cached = weaponGridCache[weapon.Id]
	if cached then
		return cached, spec
	end
	local rows = spec.Rows
	local height = #rows
	local width = #rows[1]
	local colors = table.create(width * height, 0)
	for y = 0, height - 1 do
		local row = rows[y + 1]
		for x = 0, width - 1 do
			local ch = string.sub(row, x + 1, x + 1)
			local color = weapon.Palette[ch]
			if color then
				colors[y * width + x + 1] = colorToU32(color)
			end
		end
	end
	cached = { width = width, height = height, colors = colors }
	weaponGridCache[weapon.Id] = cached
	return cached, spec
end

local bodyCache: { [any]: any } = {}
local function getFrameColors(sprite: any, direction: string, frameIndex: number): { number }
	local byDir = bodyCache[sprite]
	if not byDir then
		byDir = {}
		bodyCache[sprite] = byDir
	end
	local byFrame = byDir[direction]
	if not byFrame then
		byFrame = {}
		byDir[direction] = byFrame
	end
	local colors = byFrame[frameIndex]
	if colors then
		return colors
	end

	colors = table.create(16 * 24, 0)
	local frames = sprite.Frames[direction]
	local rects = frames and frames[frameIndex + 1]
	if rects then
		local scaleX = sprite.GridWidth / 16
		local scaleY = sprite.GridHeight / 24
		local palette = sprite.Palette
		for _, rect in rects do
			local x = math.floor(rect[1] / scaleX + 0.5)
			local y = math.floor(rect[2] / scaleY + 0.5)
			local x2 = math.floor((rect[1] + rect[3]) / scaleX + 0.5)
			local y2 = math.floor((rect[2] + rect[4]) / scaleY + 0.5)
			local color3 = palette[rect[5]]
			if color3 then
				local u32 = colorToU32(color3)
				for yy = math.max(0, y), math.min(23, y2 - 1) do
					local rowBase = yy * 16
					for xx = math.max(0, x), math.min(15, x2 - 1) do
						colors[rowBase + xx + 1] = u32
					end
				end
			end
		end
	end
	byFrame[frameIndex] = colors
	return colors
end

local paperdollLayerCache: { [any]: any } = {}
local function getPaperdollLayer(armor: any, direction: string, frameIndex: number): { number }?
	local key = direction .. "_" .. tostring(frameIndex)
	local byKey = paperdollLayerCache[armor]
	if not byKey then
		byKey = {}
		paperdollLayerCache[armor] = byKey
	end
	local cached = byKey[key]
	if cached ~= nil then
		return cached or nil
	end
	local block = armor.Paperdoll16
	local dirFrames = block and block[direction]
	local entry = dirFrames and dirFrames[frameIndex + 1]
	if type(entry) == "number" then
		entry = dirFrames[entry]
	end
	local palette = armor.Palette
	if type(entry) ~= "table" or not palette then
		byKey[key] = false
		return nil
	end
	local colors = table.create(16 * 24, 0)
	local firstByte = string.byte("a")
	local x0, y0, tw, th, data = entry[1], entry[2], entry[3], entry[4], entry[5]
	if type(data) == "string" and tw > 0 and th > 0 then
		for ly = 0, th - 1 do
			local dy = y0 + ly
			if dy >= 0 and dy < 24 then
				local rowBase = dy * 16
				local srcBase = ly * tw
				for lx = 0, tw - 1 do
					local dx = x0 + lx
					if dx >= 0 and dx < 16 then
						local ch = string.sub(data, srcBase + lx + 1, srcBase + lx + 1)
						if ch ~= "." and ch ~= "" then
							local c3 = palette[string.byte(ch) - firstByte + 1]
							if c3 then
								colors[rowBase + dx + 1] = colorToU32(c3)
							end
						end
					end
				end
			end
		end
	end
	byKey[key] = colors
	return colors
end

-- Opción A: oculta el cabello sobrante de la raza antes de dibujar un yelmo cerrado.
local function hideHairForFullHelm(colors: { number }, direction: string, frameIndex: number)
	local bob = if (frameIndex % 2 == 1) then 1 else 0
	for y = 0, 6 + bob do
		local rowBase = y * 16
		for x = 0, 15 do
			colors[rowBase + x + 1] = 0
		end
	end
	if direction == "Down" then
		for y = 7 + bob, 8 + bob do
			local rowBase = y * 16
			for _, x in ipairs({ 0, 1, 2, 13, 14, 15 }) do
				colors[rowBase + x + 1] = 0
			end
		end
	elseif direction == "Up" then
		local rowBase = (7 + bob) * 16
		for x = 0, 15 do
			colors[rowBase + x + 1] = 0
		end
	end
end

local outfitCache: { [any]: any } = {}
local function getOutfitColors(sprite: any, armorEntries: { any }?, direction: string, frameIndex: number): { number }
	local base = getFrameColors(sprite, direction, frameIndex)
	if not armorEntries or #armorEntries == 0 then
		return base
	end
	local cacheKey = direction .. "_" .. tostring(frameIndex)
	local bySprite = outfitCache[armorEntries]
	if not bySprite then
		bySprite = {}
		outfitCache[armorEntries] = bySprite
	end
	local byKey = bySprite[sprite]
	if not byKey then
		byKey = {}
		bySprite[sprite] = byKey
	end
	local cached = byKey[cacheKey]
	if cached then
		return cached
	end

	local colors = table.clone(base)
	for _, entry in ipairs(armorEntries) do
		local armor = entry.sprite
		if armor and armor.HideHair then
			hideHairForFullHelm(colors, direction, frameIndex)
			break
		end
	end

	for _, entry in ipairs(armorEntries) do
		local armor = entry.sprite
		if armor then
			local layer = getPaperdollLayer(armor, direction, frameIndex)
			if layer then
				for i = 1, 16 * 24 do
					local px = layer[i]
					if px ~= 0 then
						colors[i] = px
					end
				end
			end
		end
	end

	byKey[cacheKey] = colors
	return colors
end

local function putPixel(buf: buffer, canvasW: number, canvasH: number, x: number, y: number, colorU32: number)
	local ix = math.floor(x)
	local iy = math.floor(y)
	if ix >= 0 and ix < canvasW and iy >= 0 and iy < canvasH then
		buffer.writeu32(buf, (iy * canvasW + ix) * 4, colorU32)
	end
end

local CHAR_CORNERS = { { 0, 0 }, { 16, 0 }, { 0, 24 }, { 16, 24 } }

local function drawBody(buf: buffer, canvasW: number, canvasH: number, ox: number, oy: number, colors: { number }, dx: number, dy: number, bodyAngleDeg: number, hitFlash: number)
	if dx == 0 and dy == 0 and bodyAngleDeg == 0 and hitFlash <= 0.01 then
		for y = 0, 23 do
			local py = oy + y
			if py >= 0 and py < canvasH then
				local srcRow = y * 16
				local dstRow = py * canvasW + ox
				for x = 0, 15 do
					local px = ox + x
					if px >= 0 and px < canvasW then
						local color = colors[srcRow + x + 1]
						if color ~= 0 then
							buffer.writeu32(buf, (dstRow + x) * 4, color)
						end
					end
				end
			end
		end
		return
	end

	local ang = math.rad(bodyAngleDeg)
	local ca, sa = math.cos(ang), math.sin(ang)
	local originX = ox + CHAR_PIVOT_X + dx
	local originY = oy + CHAR_PIVOT_Y + dy

	local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge
	for _, corner in CHAR_CORNERS do
		local vx = corner[1] - CHAR_PIVOT_X
		local vy = corner[2] - CHAR_PIVOT_Y
		local cx = originX + vx * ca - vy * sa
		local cy = originY + vx * sa + vy * ca
		if cx < minX then minX = cx end
		if cx > maxX then maxX = cx end
		if cy < minY then minY = cy end
		if cy > maxY then maxY = cy end
	end

	local x0 = math.max(0, math.floor(minX) - 1)
	local x1 = math.min(canvasW - 1, math.ceil(maxX) + 1)
	local y0 = math.max(0, math.floor(minY) - 1)
	local y1 = math.min(canvasH - 1, math.ceil(maxY) + 1)

	for py = y0, y1 do
		for px = x0, x1 do
			local dcx = px + 0.5 - originX
			local dcy = py + 0.5 - originY
			local lx = dcx * ca + dcy * sa + CHAR_PIVOT_X
			local ly = -dcx * sa + dcy * ca + CHAR_PIVOT_Y
			local sx = math.floor(lx)
			local sy = math.floor(ly)
			if sx >= 0 and sx < 16 and sy >= 0 and sy < 24 then
				local color = colors[sy * 16 + sx + 1]
				if color ~= 0 then
					buffer.writeu32(buf, (py * canvasW + px) * 4, blendHitFlash(color, hitFlash))
				end
			end
		end
	end
end

-- Dibuja los pixeles reales de la mano/guante POR ENCIMA de la empuñadura del arma.
local function drawHandGripCap(buf: buffer, canvasW: number, canvasH: number, ox: number, oy: number, colors: { number }, anchorX: number, anchorY: number, hitFlash: number)
	local gx0 = math.floor(anchorX + 0.5) - 1
	local gy0 = math.floor(anchorY + 0.5) - 1
	for yy = gy0, gy0 + 1 do
		if yy >= 0 and yy < 24 then
			local rowBase = yy * 16
			for xx = gx0, gx0 + 1 do
				if xx >= 0 and xx < 16 then
					local color = colors[rowBase + xx + 1]
					if color ~= 0 then
						putPixel(buf, canvasW, canvasH, ox + xx, oy + yy, blendHitFlash(color, hitFlash))
					end
				end
			end
		end
	end
end

local function drawWeaponSmear(buf: buffer, handX: number, handY: number, tipDist: number, currentAngleRad: number, smearDeltaDeg: number, smearColor: Color3, strength: number)
	if strength <= 0.08 or math.abs(smearDeltaDeg) < 4 then
		return
	end
	local steps = 10
	local deltaRad = math.rad(smearDeltaDeg)
	for i = 1, steps do
		local frac = i / steps
		local ang = currentAngleRad + deltaRad * frac
		local ux = math.sin(ang)
		local uy = -math.cos(ang)
		local fade = (1 - frac * 0.78) * strength
		local col = colorToU32(smearColor, math.clamp(fade * 0.9, 0.25, 0.95))
		for r = math.max(2, tipDist - 3.2), tipDist, 1.0 do
			putPixel(buf, CANVAS_W, CANVAS_H, handX + ux * r, handY + uy * r, col)
		end
	end
end

local function drawTipGlow(buf: buffer, tipX: number, tipY: number, glowColor: Color3, intensity: number)
	if intensity <= 0.05 then
		return
	end
	local core = colorToU32(Color3.new(
		math.min(1, glowColor.R + 0.35),
		math.min(1, glowColor.G + 0.35),
		math.min(1, glowColor.B + 0.35)
	))
	local halo = colorToU32(glowColor, math.clamp(intensity * 0.85, 0.3, 0.95))
	putPixel(buf, CANVAS_W, CANVAS_H, tipX, tipY, core)
	putPixel(buf, CANVAS_W, CANVAS_H, tipX + 1, tipY, halo)
	putPixel(buf, CANVAS_W, CANVAS_H, tipX - 1, tipY, halo)
	putPixel(buf, CANVAS_W, CANVAS_H, tipX, tipY + 1, halo)
	putPixel(buf, CANVAS_W, CANVAS_H, tipX, tipY - 1, halo)
	if intensity > 0.55 then
		putPixel(buf, CANVAS_W, CANVAS_H, tipX + 1, tipY + 1, halo)
		putPixel(buf, CANVAS_W, CANVAS_H, tipX - 1, tipY - 1, halo)
		putPixel(buf, CANVAS_W, CANVAS_H, tipX + 1, tipY - 1, halo)
		putPixel(buf, CANVAS_W, CANVAS_H, tipX - 1, tipY + 1, halo)
		putPixel(buf, CANVAS_W, CANVAS_H, tipX + 2, tipY, halo)
		putPixel(buf, CANVAS_W, CANVAS_H, tipX - 2, tipY, halo)
		putPixel(buf, CANVAS_W, CANVAS_H, tipX, tipY + 2, halo)
		putPixel(buf, CANVAS_W, CANVAS_H, tipX, tipY - 2, halo)
	end
end

local function drawWeapon(buf: buffer, canvasW: number, canvasH: number, grid: any, spec: any, destX: number, destY: number, angleRad: number)
	if not grid or not spec then
		return
	end
	local ca, sa = math.cos(angleRad), math.sin(angleRad)
	local w, h = grid.width, grid.height
	local pivotX, pivotY = spec.PivotX, spec.PivotY

	local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge
	for _, corner in { { 0, 0 }, { w, 0 }, { 0, h }, { w, h } } do
		local vx = corner[1] - pivotX
		local vy = corner[2] - pivotY
		local cx = destX + vx * ca - vy * sa
		local cy = destY + vx * sa + vy * ca
		if cx < minX then minX = cx end
		if cx > maxX then maxX = cx end
		if cy < minY then minY = cy end
		if cy > maxY then maxY = cy end
	end

	local x0 = math.max(0, math.floor(minX) - 1)
	local x1 = math.min(canvasW - 1, math.ceil(maxX) + 1)
	local y0 = math.max(0, math.floor(minY) - 1)
	local y1 = math.min(canvasH - 1, math.ceil(maxY) + 1)
	local colors = grid.colors

	for py = y0, y1 do
		for px = x0, x1 do
			local dcx = px + 0.5 - destX
			local dcy = py + 0.5 - destY
			local lx = dcx * ca + dcy * sa + pivotX
			local ly = -dcx * sa + dcy * ca + pivotY
			local sx = math.floor(lx)
			local sy = math.floor(ly)
			if sx >= 0 and sx < w and sy >= 0 and sy < h then
				local color = colors[sy * w + sx + 1]
				if color ~= 0 then
					buffer.writeu32(buf, (py * canvasW + px) * 4, color)
				end
			end
		end
	end
end

local function getOverlayGui(): ScreenGui?
	local playerGui = Players.LocalPlayer and Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return nil
	end
	local gui = playerGui:FindFirstChild("CharacterOverlayGui")
	if not gui then
		local newGui = Instance.new("ScreenGui")
		newGui.Name = "CharacterOverlayGui"
		newGui.ResetOnSpawn = false
		newGui.IgnoreGuiInset = true
		newGui.DisplayOrder = -5
		newGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		newGui.Parent = playerGui
		gui = newGui
	end
	return gui :: ScreenGui
end

function CharacterRig.create(billboard: BillboardGui, createOverlay: boolean?): any
	local pixelStuds = Config.Sprite.Width / 16
	billboard.Size = UDim2.fromScale(CANVAS_W * pixelStuds, CANVAS_H * pixelStuds)
	local charCenterY = CHAR_OY + 12
	local shiftStuds = (charCenterY - CANVAS_H * 0.5) * pixelStuds
	billboard.StudsOffset = Vector3.new(0, 0.2 + shiftStuds, 0)

	local state = {
		billboard = billboard,
		buffer = buffer.create(CANVAS_W * CANVAS_H * 4),
		bufferSize = CANVAS_W * CANVAS_H * 4,
		canvasWorldWidth = CANVAS_W * pixelStuds,
		canvasWorldHeight = CANVAS_H * pixelStuds,
		editable = nil,
		label = nil,
		overlay = nil,
	}

	local ok, editable = pcall(function()
		return AssetService:CreateEditableImage({ Size = Vector2.new(CANVAS_W, CANVAS_H) })
	end)
	if not ok or not editable then
		warn("[CharacterRig] No se pudo crear la imagen editable del personaje")
		return state
	end

	local label = Instance.new("ImageLabel")
	label.Name = "RigCanvas"
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.ImageContent = Content.fromObject(editable)
	label.ResampleMode = Enum.ResamplerMode.Pixelated
	label.Parent = billboard

	state.editable = editable
	state.label = label

	if createOverlay ~= false then
		local overlayGui = getOverlayGui()
		if overlayGui then
			local overlay = Instance.new("ImageLabel")
			overlay.Name = "CharacterOverlay"
			overlay.AnchorPoint = Vector2.new(0.5, 0.5)
			overlay.Position = UDim2.fromOffset(0, 0)
			overlay.Size = UDim2.fromOffset(1, 1)
			overlay.BackgroundTransparency = 1
			overlay.BorderSizePixel = 0
			overlay.ImageContent = Content.fromObject(editable)
			overlay.ResampleMode = Enum.ResamplerMode.Pixelated
			overlay.Visible = false
			overlay.Parent = overlayGui
			state.overlay = overlay
		end
	end

	billboard.Destroying:Connect(function()
		if state.overlay then
			state.overlay:Destroy()
			state.overlay = nil
		end
		state.editable = nil
	end)

	return state
end

function CharacterRig.createPreview(parent: Instance): any
	local state = {
		buffer = buffer.create(PREVIEW_W * PREVIEW_H * 4),
		bufferSize = PREVIEW_W * PREVIEW_H * 4,
		editable = nil,
		label = nil,
	}
	local ok, editable = pcall(function()
		return AssetService:CreateEditableImage({ Size = Vector2.new(PREVIEW_W, PREVIEW_H) })
	end)
	if not ok or not editable then
		warn("[CharacterRig] No se pudo crear la vista previa editable del inventario")
		return state
	end
	local label = Instance.new("ImageLabel")
	label.Name = "PreviewRigCanvas"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.ImageContent = Content.fromObject(editable)
	label.ResampleMode = Enum.ResamplerMode.Pixelated
	label.ZIndex = 2
	label.Parent = parent

	state.editable = editable
	state.label = label
	return state
end

function CharacterRig.renderPreview(state: any, info: any)
	if not state or not state.editable or not info or not info.sprite then
		return
	end
	local buf = state.buffer
	buffer.fill(buf, 0, 0, state.bufferSize)

	local direction = info.direction or "Down"
	local frame = info.frame or 0
	local weapon = if info.weaponId then Weapons.get(info.weaponId) else nil
	local colors = getOutfitColors(info.sprite, info.armorSprites, direction, frame)

	local raceAnchors = HAND_ANCHORS[info.raceId or "Humano"] or HAND_ANCHORS.Humano
	local anchor = raceAnchors[direction] or raceAnchors.Down
	local handX = PREVIEW_OX + anchor[1]
	local handY = PREVIEW_OY + anchor[2]

	local grid, spec = nil, nil
	local weaponRad = 0
	if weapon then
		grid, spec = getWeaponGrid(weapon)
		local idleAngles = IDLE_ANGLES[weapon.Kind] or IDLE_ANGLES.Sword
		weaponRad = math.rad((idleAngles[direction] or -15) - (weapon.BaseAngle or 0))
	end

	if weapon and grid and direction == "Up" then
		drawWeapon(buf, PREVIEW_W, PREVIEW_H, grid, spec, handX, handY, weaponRad)
	end

	drawBody(buf, PREVIEW_W, PREVIEW_H, PREVIEW_OX, PREVIEW_OY, colors, 0, 0, 0, 0)

	if weapon and grid and direction ~= "Up" then
		drawWeapon(buf, PREVIEW_W, PREVIEW_H, grid, spec, handX, handY, weaponRad)
		drawHandGripCap(buf, PREVIEW_W, PREVIEW_H, PREVIEW_OX, PREVIEW_OY, colors, anchor[1], anchor[2], 0)
	end

	state.editable:WritePixelsBuffer(Vector2.zero, Vector2.new(PREVIEW_W, PREVIEW_H), buf)
end

function CharacterRig.setOverlay(state: any, root: BasePart?, visible: boolean, camera: Camera?)
	local overlay = state and state.overlay
	if not overlay then
		return
	end
	local function hideOverlay()
		if overlay.Visible then
			overlay.Visible = false
		end
		if state.billboard and state.billboard.Enabled == false then
			state.billboard.Enabled = true
		end
	end
	if not visible or not root or not camera then
		hideOverlay()
		return
	end

	local center = root.Position + state.billboard.StudsOffset
	local cf = camera.CFrame
	local depth = (center - cf.Position):Dot(cf.LookVector)
	if depth <= 0.1 then
		hideOverlay()
		return
	end
	local screenPos, onScreen = camera:WorldToViewportPoint(center)
	if not onScreen then
		hideOverlay()
		return
	end
	local viewport = camera.ViewportSize
	local focal = (viewport.Y * 0.5) / math.tan(math.rad(camera.FieldOfView) * 0.5)
	local pxPerStud = focal / depth
	overlay.Size = UDim2.fromOffset(state.canvasWorldWidth * pxPerStud, state.canvasWorldHeight * pxPerStud)
	overlay.Position = UDim2.fromOffset(screenPos.X, screenPos.Y)
	overlay.Visible = true
	if state.billboard and state.billboard.Enabled then
		state.billboard.Enabled = false
	end
end

local function applyOccluders(state: any, buf: buffer, info: any)
	local occluders = info.occluders
	if not occluders or #occluders == 0 then
		return
	end
	local root = info.root
	local camera = info.camera
	if not root or not camera then
		return
	end
	local center = root.Position + state.billboard.StudsOffset
	local cf = camera.CFrame
	local depth = (center - cf.Position):Dot(cf.LookVector)
	if depth <= 0.1 then
		return
	end
	local viewport = camera.ViewportSize
	if viewport.Y <= 0 then
		return
	end
	local focal = (viewport.Y * 0.5) / math.tan(math.rad(camera.FieldOfView) * 0.5)
	local pxPerStud = focal / depth
	local centerScreen, onScreen = camera:WorldToViewportPoint(center)
	if not onScreen then
		return
	end
	local feetScreen, feetOnScreen = camera:WorldToViewportPoint(root.Position - Vector3.new(0, 3, 0))
	if not feetOnScreen then
		return
	end
	local overlayWidth = state.canvasWorldWidth * pxPerStud
	local overlayHeight = state.canvasWorldHeight * pxPerStud
	if overlayWidth <= 0 or overlayHeight <= 0 then
		return
	end
	local scaleToCanvasX = CANVAS_W / overlayWidth
	local scaleToCanvasY = CANVAS_H / overlayHeight
	local halfW, halfH = CANVAS_W * 0.5, CANVAS_H * 0.5
	for _, occ in ipairs(occluders) do
		if occ.groundY > feetScreen.Y then
			local poly = occ.poly
			local count = #poly
			local canvasPoly = table.create(count)
			local minCX, maxCX = math.huge, -math.huge
			local minCY, maxCY = math.huge, -math.huge
			for i = 1, count do
				local p = poly[i]
				local cx = (p.X - centerScreen.X) * scaleToCanvasX + halfW
				local cy = (p.Y - centerScreen.Y) * scaleToCanvasY + halfH
				canvasPoly[i] = Vector2.new(cx, cy)
				if cx < minCX then minCX = cx end
				if cx > maxCX then maxCX = cx end
				if cy < minCY then minCY = cy end
				if cy > maxCY then maxCY = cy end
			end
			local x0 = math.max(0, math.floor(minCX))
			local x1 = math.min(CANVAS_W - 1, math.floor(maxCX))
			local y0 = math.max(0, math.floor(minCY))
			local y1 = math.min(CANVAS_H - 1, math.floor(maxCY))
			for py = y0, y1 do
				local sy = py + 0.5
				for px = x0, x1 do
					local offset = (py * CANVAS_W + px) * 4
					if buffer.readu32(buf, offset) ~= 0 then
						local sx = px + 0.5
						local inside = false
						local j = count
						for i = 1, count do
							local a = canvasPoly[i]
							local b = canvasPoly[j]
							if ((a.Y > sy) ~= (b.Y > sy))
								and (sx < (b.X - a.X) * (sy - a.Y) / (b.Y - a.Y) + a.X) then
								inside = not inside
							end
							j = i
						end
						if inside then
							buffer.writeu32(buf, offset, 0)
						end
					end
				end
			end
		end
	end
end

function CharacterRig.render(state: any, info: any)
	if not state.editable then
		return
	end
	local buf = state.buffer
	buffer.fill(buf, 0, 0, state.bufferSize)

	local direction = info.direction
	local frame = info.frame or 0
	local weapon = if info.weaponId then Weapons.get(info.weaponId) else nil
	local animProfile = if info.animProfileId then AbilityAnimations.get(info.animProfileId) else nil

	local pose = computePose(weapon and weapon.Kind or "Sword", direction, info.attackProgress, animProfile, info.mirror)
	local colors = getOutfitColors(info.sprite, info.armorSprites, direction, frame)
	local hitFlash = info.hitFlash or 0

	local grid, spec = nil, nil
	local handX, handY, weaponRad = 0, 0, 0
	local anchor = { 0, 0 }
	if weapon then
		grid, spec = getWeaponGrid(weapon)
		local raceAnchors = HAND_ANCHORS[info.raceId or "Humano"] or HAND_ANCHORS.Humano
		anchor = raceAnchors[direction] or raceAnchors.Down
		local bobY = WALK_HAND_BOB[(frame % 4) + 1] or 0
		local bodyRad = math.rad(pose.bodyAngle)
		local bca, bsa = math.cos(bodyRad), math.sin(bodyRad)
		local vx = anchor[1] - CHAR_PIVOT_X
		local vy = (anchor[2] + bobY) - CHAR_PIVOT_Y
		handX = CHAR_OX + CHAR_PIVOT_X + pose.dx + vx * bca - vy * bsa + (pose.handExtraX or 0)
		handY = CHAR_OY + CHAR_PIVOT_Y + pose.dy + vx * bsa + vy * bca + (pose.handExtraY or 0)
		weaponRad = math.rad(pose.weaponAngle + pose.bodyAngle - (weapon.BaseAngle or 0))
	end

	local weaponBehind = (weapon ~= nil and grid ~= nil and direction == "Up" and info.attackProgress == nil)
	if weaponBehind then
		drawWeapon(buf, CANVAS_W, CANVAS_H, grid, spec, handX, handY, weaponRad)
	end

	drawBody(buf, CANVAS_W, CANVAS_H, CHAR_OX, CHAR_OY, colors, pose.dx, pose.dy, pose.bodyAngle, hitFlash)

	if weapon and grid and not weaponBehind then
		if pose.smearStrength and pose.smearStrength > 0.1 and animProfile and animProfile.SmearColor then
			local tipDist = math.sqrt(((spec.TipX or spec.PivotX) - spec.PivotX) ^ 2 + ((spec.TipY or 1) - spec.PivotY) ^ 2)
			drawWeaponSmear(buf, handX, handY, tipDist, weaponRad, pose.smearDelta or 0, animProfile.SmearColor, pose.smearStrength)
		end

		drawWeapon(buf, CANVAS_W, CANVAS_H, grid, spec, handX, handY, weaponRad)

		if info.attackProgress == nil then
			drawHandGripCap(buf, CANVAS_W, CANVAS_H, CHAR_OX, CHAR_OY, colors, anchor[1], anchor[2], hitFlash)
		end

		if info.attackProgress and animProfile then
			local glowColor = animProfile.TipGlowColor or weapon.GlowColor
			local phase = animProfile.TipGlowPhase
			if glowColor and phase and info.attackProgress >= phase[1] and info.attackProgress <= phase[2] then
				local norm = (info.attackProgress - phase[1]) / math.max(0.01, phase[2] - phase[1])
				local intensity = math.sin(norm * math.pi)
				local wca, wsa = math.cos(weaponRad), math.sin(weaponRad)
				local tvx = (spec.TipX or spec.PivotX) - spec.PivotX
				local tvy = (spec.TipY or 1.5) - spec.PivotY
				local tipX = handX + tvx * wca - tvy * wsa
				local tipY = handY + tvx * wsa + tvy * wca
				drawTipGlow(buf, tipX, tipY, glowColor, intensity)
			end
		end
	end

	applyOccluders(state, buf, info)
	state.editable:WritePixelsBuffer(Vector2.zero, Vector2.new(CANVAS_W, CANVAS_H), buf)
end

return CharacterRig
