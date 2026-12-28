-- Menú de admin para pruebas: dar giros y forzar rarezas.
-- En Studio está disponible para probar; en un juego publicado solo para el creador.
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RaceService = require(script.Parent.RaceService)

local AdminService = {}

local function isAllowed(player: Player): boolean
	return RunService:IsStudio() or (game.CreatorId ~= 0 and game.CreatorId == player.UserId)
end

function AdminService.start()
	Remotes.get("AdminAction").OnServerEvent:Connect(function(player: Player, action: any, payload: any)
		if not isAllowed(player) then
			return
		end
		if action == "grant_spins" then
			local amount = tonumber(payload)
			if amount then
				RaceService.grantSpins(player, math.clamp(amount, 1, 1000))
			end
		elseif action == "force_roll" then
			RaceService.forceRoll(player, tostring(payload))
		end
	end)
end

return AdminService
