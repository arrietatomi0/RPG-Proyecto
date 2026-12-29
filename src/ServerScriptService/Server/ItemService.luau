-- Servidor: inventario (mochila de 20 huecos) y equipo por ranura.
-- Por ahora los objetos son de la sesion (no hay DataStore). El cliente solo
-- manda acciones (equipar / desequipar / pedir estado); el servidor valida.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Shared.Items)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local ItemService = {}

local EQUIP_SLOTS = { Helmet = true, Chest = true, Pants = true, Gloves = true, Boots = true }

-- data[Player] = {
--   inventory = { { uid = number, itemId = string }, ... },
--   equipment = { [slotId] = { uid = number, itemId = string } },
--   nextUid = number,
-- }
local data: { [Player]: any } = {}

local function ensureEntry(player: Player): any
	local entry = data[player]
	if not entry then
		entry = {
			inventory = {},
			equipment = {},
			nextUid = 0,
		}
		data[player] = entry
	end
	return entry
end

local function copyItem(item: any): any
	if not item then
		return nil
	end
	return { uid = item.uid, itemId = item.itemId }
end

local function sendState(player: Player, event: string, extra: { [string]: any }?)
	if not player.Parent then
		return
	end
	local entry = ensureEntry(player)
	local inventory = {}
	for _, item in ipairs(entry.inventory) do
		table.insert(inventory, copyItem(item))
	end
	local equipment = {}
	for slot, item in pairs(entry.equipment) do
		equipment[slot] = copyItem(item)
	end
	local payload: { [string]: any } = {
		event = event,
		inventory = inventory,
		equipment = equipment,
	}
	if extra then
		for key, value in extra do
			payload[key] = value
		end
	end
	Remotes.get("ItemState"):FireClient(player, payload)
end

-- Da un objeto nuevo a la mochila del jugador (si hay hueco). Devuelve la entrada creada.
function ItemService.grantItem(player: Player, itemId: string): any?
	local def = Items.get(itemId)
	if not def then
		return nil
	end
	local entry = ensureEntry(player)
	if #entry.inventory >= Items.SlotCount then
		return nil
	end
	entry.nextUid += 1
	local item = { uid = entry.nextUid, itemId = def.Id }
	table.insert(entry.inventory, item)
	sendState(player, "granted", { item = copyItem(item) })
	return item
end

local function findInventoryIndex(entry: any, uid: number): number?
	for index, item in ipairs(entry.inventory) do
		if item.uid == uid then
			return index
		end
	end
	return nil
end

function ItemService.equip(player: Player, uid: any): boolean
	local numericUid = tonumber(uid)
	if not numericUid then
		return false
	end
	local entry = ensureEntry(player)
	local index = findInventoryIndex(entry, numericUid)
	if not index then
		return false
	end
	local item = entry.inventory[index]
	local def = Items.get(item.itemId)
	if not def or not EQUIP_SLOTS[def.Slot] then
		return false
	end
	local slot = def.Slot
	table.remove(entry.inventory, index)
	local previous = entry.equipment[slot]
	entry.equipment[slot] = item
	if previous then
		-- Si ya habia algo en esa ranura, vuelve a la mochila.
		table.insert(entry.inventory, previous)
	end
	sendState(player, "equipped", { slot = slot })
	return true
end

function ItemService.unequip(player: Player, slot: any): boolean
	if type(slot) ~= "string" or not EQUIP_SLOTS[slot] then
		return false
	end
	local entry = ensureEntry(player)
	local item = entry.equipment[slot]
	if not item then
		return false
	end
	if #entry.inventory >= Items.SlotCount then
		return false
	end
	entry.equipment[slot] = nil
	table.insert(entry.inventory, item)
	sendState(player, "unequipped", { slot = slot })
	return true
end

function ItemService.getEquipment(player: Player): any
	local entry = data[player]
	return if entry then entry.equipment else {}
end

function ItemService.getInventory(player: Player): { any }
	local entry = data[player]
	return if entry then entry.inventory else {}
end

function ItemService.start()
	Remotes.get("ItemAction").OnServerEvent:Connect(function(player: Player, action: any, payload: any)
		if action == "request" then
			sendState(player, "sync")
		elseif action == "equip" then
			if type(payload) == "table" then
				ItemService.equip(player, payload.uid)
			end
		elseif action == "unequip" then
			if type(payload) == "table" then
				ItemService.unequip(player, payload.slot)
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		data[player] = nil
	end)
end

return ItemService
