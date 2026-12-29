-- Servidor: inventario (20 huecos), equipo de 6 ranuras (5 armaduras + arma),
-- Forja (+0..+5 con Oro) y venta de objetos. Persistido en ProfileService.
-- Replica atributos visuales (EquippedWeaponId y EquippedArmorIds) en el Player
-- para que todos los clientes dibujen armaduras y armas reales de cada jugador.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Items = require(ReplicatedStorage.Shared.Items)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ProfileService = require(script.Parent.ProfileService)
local EconomyService = require(script.Parent.EconomyService)

local ItemService = {}

local EQUIP_SLOTS = { Helmet = true, Chest = true, Pants = true, Gloves = true, Boots = true, Weapon = true }
local ARMOR_ORDER = { "Pants", "Chest", "Helmet", "Boots", "Gloves" }

local onChangedCallbacks: { (Player, string) -> () } = {}

function ItemService.onChanged(fn: (Player, string) -> ())
	table.insert(onChangedCallbacks, fn)
end

local function notifyChanged(player: Player, reason: string)
	for _, fn in ipairs(onChangedCallbacks) do
		fn(player, reason)
	end
end

local function copyItem(item: any): any
	if not item then
		return nil
	end
	return { uid = item.uid, itemId = item.itemId, level = item.level or 0 }
end

local function syncVisualAttributes(player: Player, profile: any)
	local equipment = profile.equipment or {}
	local weaponItem = equipment.Weapon
	local weaponDef = weaponItem and Items.get(weaponItem.itemId)
	player:SetAttribute("EquippedWeaponId", if weaponDef and weaponDef.WeaponId then weaponDef.WeaponId else "")

	local armorIds = {}
	for _, slotId in ipairs(ARMOR_ORDER) do
		local item = equipment[slotId]
		if item and type(item.itemId) == "string" then
			table.insert(armorIds, item.itemId)
		end
	end
	player:SetAttribute("EquippedArmorIds", table.concat(armorIds, ","))
end

local function sendState(player: Player, event: string, extra: { [string]: any }?)
	if not player.Parent then
		return
	end
	local profile = ProfileService.get(player)
	syncVisualAttributes(player, profile)

	local inventory = {}
	for _, item in ipairs(profile.inventory or {}) do
		table.insert(inventory, copyItem(item))
	end
	local equipment = {}
	for slot, item in pairs(profile.equipment or {}) do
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

function ItemService.grantItem(player: Player, itemId: string, upgradeLevel: number?): any?
	local def = Items.get(itemId)
	if not def then
		return nil
	end
	local profile = ProfileService.get(player)
	profile.inventory = profile.inventory or {}
	if #profile.inventory >= Items.SlotCount then
		return nil
	end
	profile.nextUid = (profile.nextUid or 0) + 1
	local lvl = math.clamp(math.floor(upgradeLevel or 0), 0, Config.Economy.MaxUpgradeLevel)
	local item = { uid = profile.nextUid, itemId = def.Id, level = lvl }
	table.insert(profile.inventory, item)
	ProfileService.markDirty(player)
	sendState(player, "granted", { item = copyItem(item) })
	return item
end

local function findInventoryIndex(profile: any, uid: number): number?
	for index, item in ipairs(profile.inventory or {}) do
		if item.uid == uid then
			return index
		end
	end
	return nil
end

local function findItemAnywhere(profile: any, uid: number): (any?, string?, any?)
	local idx = findInventoryIndex(profile, uid)
	if idx then
		return profile.inventory[idx], "inventory", idx
	end
	for slot, item in pairs(profile.equipment or {}) do
		if item.uid == uid then
			return item, "equipment", slot
		end
	end
	return nil, nil, nil
end

function ItemService.equip(player: Player, uid: any): boolean
	local numericUid = tonumber(uid)
	if not numericUid then
		return false
	end
	local profile = ProfileService.get(player)
	local index = findInventoryIndex(profile, numericUid)
	if not index then
		return false
	end
	local item = profile.inventory[index]
	local def = Items.get(item.itemId)
	if not def or not EQUIP_SLOTS[def.Slot] then
		return false
	end
	local slot = def.Slot
	table.remove(profile.inventory, index)
	profile.equipment = profile.equipment or {}
	local previous = profile.equipment[slot]
	profile.equipment[slot] = item
	if previous then
		table.insert(profile.inventory, previous)
	end
	ProfileService.markDirty(player)
	sendState(player, "equipped", { slot = slot })
	notifyChanged(player, "equipped")
	return true
end

function ItemService.unequip(player: Player, slot: any): boolean
	if type(slot) ~= "string" or not EQUIP_SLOTS[slot] then
		return false
	end
	local profile = ProfileService.get(player)
	profile.equipment = profile.equipment or {}
	local item = profile.equipment[slot]
	if not item then
		return false
	end
	if #profile.inventory >= Items.SlotCount then
		return false
	end
	profile.equipment[slot] = nil
	table.insert(profile.inventory, item)
	ProfileService.markDirty(player)
	sendState(player, "unequipped", { slot = slot })
	notifyChanged(player, "unequipped")
	return true
end

-- Mejora un objeto (+0..+5) gastando Oro validado en el servidor.
function ItemService.upgrade(player: Player, uid: any): boolean
	local numericUid = tonumber(uid)
	if not numericUid then
		return false
	end
	local profile = ProfileService.get(player)
	local item = findItemAnywhere(profile, numericUid)
	if not item then
		return false
	end
	local def = Items.get(item.itemId)
	if not def then
		return false
	end
	local currentLvl = item.level or 0
	if currentLvl >= Config.Economy.MaxUpgradeLevel then
		Remotes.get("CombatFeedback"):FireClient(player, {
			kind = "notice",
			message = def.Name .. " ya está al nivel máximo (+5).",
		})
		return false
	end
	local cost = Items.upgradeCost(def, currentLvl)
	if not EconomyService.spendGold(player, cost, "forge") then
		Remotes.get("CombatFeedback"):FireClient(player, {
			kind = "notice",
			message = string.format("Necesitas %d de oro para mejorar %s.", cost, def.Name),
		})
		return false
	end
	item.level = currentLvl + 1
	ProfileService.markDirty(player)
	sendState(player, "upgraded", { uid = item.uid, level = item.level })
	notifyChanged(player, "upgraded")
	Remotes.get("CombatFeedback"):FireClient(player, {
		kind = "notice",
		message = string.format("¡Forja exitosa! %s +%d", def.Name, item.level),
	})
	return true
end

-- Vende un objeto de la mochila por Oro (no permite vender lo que está equipado).
function ItemService.sell(player: Player, uid: any): boolean
	local numericUid = tonumber(uid)
	if not numericUid then
		return false
	end
	local profile = ProfileService.get(player)
	local index = findInventoryIndex(profile, numericUid)
	if not index then
		return false
	end
	local item = profile.inventory[index]
	local def = Items.get(item.itemId)
	if not def then
		return false
	end
	local goldGain = Items.sellValue(def, item.level or 0)
	table.remove(profile.inventory, index)
	ProfileService.markDirty(player)
	EconomyService.addGold(player, goldGain, "sell_item")
	sendState(player, "sold", { uid = numericUid, gold = goldGain })
	Remotes.get("CombatFeedback"):FireClient(player, {
		kind = "notice",
		message = string.format("Vendido %s por +%d Oro", def.Name, goldGain),
	})
	return true
end

function ItemService.getEquipment(player: Player): any
	return ProfileService.get(player).equipment or {}
end

function ItemService.getInventory(player: Player): { any }
	return ProfileService.get(player).inventory or {}
end

function ItemService.setupPlayer(player: Player)
	sendState(player, "init")
end

function ItemService.start()
	Remotes.get("ItemAction").OnServerEvent:Connect(function(player: Player, action: any, payload: any)
		if action == "request" then
			sendState(player, "sync")
		elseif action == "equip" and type(payload) == "table" then
			ItemService.equip(player, payload.uid)
		elseif action == "unequip" and type(payload) == "table" then
			ItemService.unequip(player, payload.slot)
		elseif action == "upgrade" and type(payload) == "table" then
			ItemService.upgrade(player, payload.uid)
		elseif action == "sell" and type(payload) == "table" then
			ItemService.sell(player, payload.uid)
		end
	end)
end

return ItemService
