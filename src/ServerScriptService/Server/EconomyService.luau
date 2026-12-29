-- Servidor: dueño de la economía (Oro), recompensas y gastos validados.
-- El oro se persiste dentro de ProfileService y se sincroniza al cliente con EconomyState.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ProfileService = require(script.Parent.ProfileService)

local EconomyService = {}

function EconomyService.getGold(player: Player): number
	local profile = ProfileService.get(player)
	return profile.gold or 0
end

function EconomyService.sendState(player: Player, event: string?, delta: number?)
	if not player.Parent then
		return
	end
	local profile = ProfileService.get(player)
	Remotes.get("EconomyState"):FireClient(player, {
		event = event or "sync",
		gold = profile.gold or 0,
		spinCost = Config.Economy.SpinGoldCost,
		delta = delta,
	})
end

function EconomyService.addGold(player: Player, amount: number, reason: string?): number
	local gain = math.floor(math.max(0, amount))
	if gain <= 0 then
		return 0
	end
	local profile = ProfileService.get(player)
	profile.gold = (profile.gold or 0) + gain
	ProfileService.markDirty(player)
	EconomyService.sendState(player, reason or "earned", gain)
	return gain
end

function EconomyService.spendGold(player: Player, amount: number, reason: string?): boolean
	local cost = math.floor(math.max(0, amount))
	if cost <= 0 then
		return true
	end
	local profile = ProfileService.get(player)
	if (profile.gold or 0) < cost then
		return false
	end
	profile.gold -= cost
	ProfileService.markDirty(player)
	EconomyService.sendState(player, reason or "spent", -cost)
	return true
end

function EconomyService.setupPlayer(player: Player)
	EconomyService.sendState(player, "init")
end

return EconomyService
