-- Menú de admin para pruebas: dar giros y forzar rarezas.
-- En Studio está disponible para probar; en un juego publicado solo para el creador.
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RaceService = require(script.Parent.RaceService)
local ProgressionService = require(script.Parent.ProgressionService)
local CombatService = require(script.Parent.CombatService)
local WorldService = require(script.Parent.WorldService)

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
		elseif action == "grant_xp" then
			local amount = tonumber(payload)
			if amount then
				ProgressionService.addXp(player, math.clamp(amount, 1, 1000000))
			end
		elseif action == "grant_level" then
			local amount = tonumber(payload) or 1
			ProgressionService.grantLevels(player, math.clamp(amount, 1, 99))
		elseif action == "grant_skill_point" then
			local amount = tonumber(payload) or 1
			ProgressionService.grantSkillPoints(player, math.clamp(amount, 1, 100))
		elseif action == "remove_last_skill" then
			ProgressionService.removeLastSkill(player)
		elseif action == "reset_skills" then
			ProgressionService.resetTree(player)
		elseif action == "set_no_cooldown" then
			local enabled = payload == true
			CombatService.setNoCooldowns(player, enabled)
			Remotes.get("AdminState"):FireClient(player, { noCooldown = enabled })
		elseif action == "travel" then
			WorldService.teleportPlayerToRoom(player, tostring(payload))
		elseif action == "respawn_room" then
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local zone = WorldService.getZone(root.Position)
				local count = WorldService.respawnRoom(zone)
				Remotes.get("CombatFeedback"):FireClient(player, {
					kind = "notice",
					message = string.format("Enemigos de la sala reiniciados: %d", count),
				})
			end
		elseif action == "get_admin_state" then
			Remotes.get("AdminState"):FireClient(player, { noCooldown = CombatService.getNoCooldowns(player) })
		end
	end)
end

return AdminService
