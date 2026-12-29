-- Reproductor ligero de sonido del cliente (lee IDs configurables en Config.Audio).
-- Nunca lanza errores si un ID está vacío; soporta silenciado desde el HUD.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")

local Config = require(ReplicatedStorage.Shared.Config)

local AudioController = {}

local muted = false

function AudioController.setMuted(value: boolean)
	muted = value == true
end

function AudioController.isMuted(): boolean
	return muted
end

function AudioController.play(soundKey: string, pitchJitter: number?)
	if muted then
		return
	end
	local audioCfg = Config.Audio
	if not audioCfg or type(audioCfg.Sounds) ~= "table" then
		return
	end
	local assetId = audioCfg.Sounds[soundKey]
	if type(assetId) ~= "string" or assetId == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = assetId
	sound.Volume = audioCfg.MasterVolume or 0.45
	if pitchJitter and pitchJitter > 0 then
		sound.PlaybackSpeed = 1 + (math.random() * 2 - 1) * pitchJitter
	end
	sound.Parent = SoundService
	sound:Play()
	Debris:AddItem(sound, 4)
end

return AudioController
