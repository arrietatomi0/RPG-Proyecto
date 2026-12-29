-- Menú de admin para pruebas: XP, niveles, puntos, giros, oro, equipo, pisos y perfil.
-- En Studio está disponible para probar; en un juego publicado solo para el creador.
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RaceService = require(script.Parent.RaceService)
local ProgressionService = require(script.Parent.ProgressionService)
local CombatService = require(script.Parent.CombatService)
local WorldService = require(script.Parent.WorldService)
local EconomyService = require(script.Parent.EconomyService)
local ItemService = require(script.Parent.ItemService)
local TowerService = require(script.Parent.TowerService)
local ProfileService = require(script.Parent.ProfileService)
local StatsService = require(script.Parent.StatsService)
local QuestService = require(script.Parent.QuestService)
local ClassService = require(script.Parent.ClassService)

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
				RaceService.grantSpins(player, math.clamp(amount, 1, 1000), string.format("ADMIN: +%d giros", math.floor(amount)))
			end
		elseif action == "grant_gold" then
			local amount = tonumber(payload) or 500
			EconomyService.addGold(player, math.clamp(amount, 1, 100000), "admin")
			Remotes.get("CombatFeedback"):FireClient(player, {
				kind = "notice",
				message = string.format("ADMIN: +%d Oro", math.floor(math.clamp(amount, 1, 100000))),
			})
		elseif action == "grant_test_gear" then
			local gear = { "pechera_hierro", "botas_hierro", "casco_hierro", "pantalones_acero", "guanteletes_titan", "mandoble_solar", "baculo_igneo" }
			local added = 0
			for _, id in ipairs(gear) do
				if ItemService.grantItem(player, id) then
					added += 1
				end
			end
			Remotes.get("CombatFeedback"):FireClient(player, {
				kind = "notice",
				message = string.format("ADMIN: +%d objetos añadidos al inventario", added),
			})
		elseif action == "unlock_floors" then
			TowerService.unlockAllFloors(player)
			Remotes.get("CombatFeedback"):FireClient(player, {
				kind = "notice",
				message = "ADMIN: Todos los pisos de la Torre desbloqueados.",
			})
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
			WorldService.teleportPlayerToRoom(player, tostring(payload), true)
		elseif action == "respawn_room" then
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local zone = WorldService.getZone(root.Position)
				local count = WorldService.respawnRoom(zone)
				Remotes.get("CombatFeedback"):FireClient(player, {
					kind = "notice",
					message = string.format("Enemigos del piso reiniciados: %d", count),
				})
			end
		elseif action == "reset_profile" then
			ProfileService.resetProfile(player)
			ClassService.setupPlayer(player)
			RaceService.setupPlayer(player)
			ProgressionService.setupPlayer(player)
			ItemService.setupPlayer(player)
			EconomyService.setupPlayer(player)
			QuestService.setupPlayer(player)
			TowerService.setupPlayer(player)
			StatsService.recompute(player, true)
			WorldService.sendPlayerToLobby(player)
			Remotes.get("CombatFeedback"):FireClient(player, {
				kind = "notice",
				message = "ADMIN: Perfil reiniciado a cero.",
			})
		elseif action == "get_admin_state" then
			Remotes.get("AdminState"):FireClient(player, { noCooldown = CombatService.getNoCooldowns(player) })
		end
	end)
end

return AdminService
