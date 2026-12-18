-- The items a player has found this run, and which of them are equipped.
--
-- Items come from item chests (and one a visit from the shopkeeper) and stay in the
-- inventory, which has no size limit. Only equipped items do anything. Out in the town,
-- empty slots fill themselves with items found, so a new item works the moment it is
-- picked up. Swapping items around is done at the shop, by talking to the outfitter.
-- A run starts with a few equip slots and earns more as rounds are cleared. See Gear.luau
-- for the attributes this keeps on each player.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Gear = require(ReplicatedStorage.Shared.Gear)
local Net = require(script.Parent.Net)
local PlayerState = require(script.Parent.PlayerState)

local Inventory = {}

local rng = Random.new()

local function publish(player, owned, equipped)
	player:SetAttribute("GearOwned", Gear.pack(owned))
	player:SetAttribute("GearEquipped", Gear.pack(equipped))
end

-- A fresh run: nothing found, nothing equipped, nothing on sale.
function Inventory.reset(player)
	publish(player, {}, {})
	player:SetAttribute("GearSlots", Config.Gear.BaseSlots)
	player:SetAttribute("ShopItems", "")
	player:SetAttribute("ShopSold", "")
end

-- The Training Arena: every item is yours, with room to equip them all. It starts with
-- the ones that give a skill or a spell equipped, so every move works; the combo arts and
-- the passive items wait at the equipment stand.
function Inventory.kit(player)
	local owned, equipped = {}, {}
	for _, item in Gear.Items do
		table.insert(owned, item.Id)
		if item.Spell or item.Ability then
			table.insert(equipped, item.Id)
		end
	end
	publish(player, owned, equipped)
	player:SetAttribute("GearSlots", #Gear.Items)
end

-- The ids in a list that are real items, each once.
local function items(list)
	local found = {}
	for _, id in typeof(list) == "table" and list or {} do
		if typeof(id) == "string" and Gear.ById[id] and not table.find(found, id) then
			table.insert(found, id)
		end
	end
	return found
end

-- The items the shop has for the player this visit ("ShopItems"), and which of those
-- they have bought ("ShopSold"): two more attributes, each a list of ids.
function Inventory.shopItems(player)
	return items(string.split(player:GetAttribute("ShopItems") or "", ","))
end

function Inventory.shopSold(player)
	return items(string.split(player:GetAttribute("ShopSold") or "", ","))
end

function Inventory.setShop(player, onSale, sold)
	player:SetAttribute("ShopItems", Gear.pack(items(onSale)))
	player:SetAttribute("ShopSold", Gear.pack(items(sold)))
end

-- Puts a saved run's items back (see Saves.luau).
function Inventory.restore(player, saved)
	local owned = {}
	for _, id in saved.owned or {} do
		if Gear.ById[id] and not table.find(owned, id) then
			table.insert(owned, id)
		end
	end
	local slots = math.max(Config.Gear.BaseSlots, math.floor(tonumber(saved.slots) or 0))
	local equipped = {}
	for _, id in saved.equipped or {} do
		local fits = #equipped < slots and not Gear.blocker(equipped, id)
		if table.find(owned, id) and not table.find(equipped, id) and fits then
			table.insert(equipped, id)
		end
	end
	publish(player, owned, equipped)
	player:SetAttribute("GearSlots", slots)

	-- Saves from before the shop sold two items held one, as shopItem and shopItemSold.
	local onSale = saved.shopItems or { saved.shopItem }
	local sold = saved.shopSold or (saved.shopItemSold == true and { saved.shopItem } or {})
	Inventory.setShop(player, onSale, sold)
end

function Inventory.owns(player, id)
	return table.find(Gear.owned(player), id) ~= nil
end

-- Out in the town, fills empty slots with items found but not equipped, oldest first
-- (leaving out a combo art while another is equipped: see Gear.blocker). Does nothing in
-- the shop, where items are changed by hand. Returns the ids it equipped.
function Inventory.fill(player)
	local added = {}
	if not Config.Gear.AutoFill or player:GetAttribute("InShop") == true or PlayerState.modeOf(player) ~= "Town" then
		return added
	end

	local equipped = Gear.equipped(player)
	local slots = Gear.slots(player)
	for _, id in Gear.owned(player) do
		if #equipped >= slots then
			break
		end
		if not table.find(equipped, id) and not Gear.blocker(equipped, id) then
			table.insert(equipped, id)
			table.insert(added, id)
		end
	end
	if #added > 0 then
		publish(player, Gear.owned(player), equipped)
	end
	return added
end

-- Uses up the equipped item that gives a passive (the Last Ember, as it saves its owner).
-- The item is gone from the inventory, and out in the town its slot takes the next item
-- waiting. In the Training Arena it is only taken off, and can be equipped again at the
-- stand. Returns the id of the item used and the ids that filled the slot, or nil if no
-- such item was equipped.
function Inventory.spend(player, passive)
	if not Gear.has(player, passive) then
		return nil, {}
	end

	local equipped = Gear.equipped(player)
	for index, id in equipped do
		if Gear.ById[id].Passive == passive then
			table.remove(equipped, index)
			local owned = Gear.owned(player)
			local at = table.find(owned, id)
			if at and PlayerState.modeOf(player) == "Town" then
				table.remove(owned, at)
			end
			publish(player, owned, equipped)
			return id, Inventory.fill(player)
		end
	end
	return nil, {}
end

-- Adds an item to the inventory and, out in the town with a slot free, equips it.
-- Returns whether the item was new, and whether it was equipped.
function Inventory.grant(player, id)
	if not Gear.ById[id] or Inventory.owns(player, id) then
		return false, false
	end
	local owned = Gear.owned(player)
	table.insert(owned, id)
	publish(player, owned, Gear.equipped(player))
	return true, table.find(Inventory.fill(player), id) ~= nil
end

-- Up to `count` different items the player does not have yet, picked at random.
function Inventory.offer(player, count)
	local missing = {}
	for _, item in Gear.Items do
		if not Inventory.owns(player, item.Id) then
			table.insert(missing, item.Id)
		end
	end

	local picks = {}
	while #picks < count and #missing > 0 do
		table.insert(picks, table.remove(missing, rng:NextInteger(1, #missing)))
	end
	return picks
end

-- Whether anything is left for an item chest to offer.
function Inventory.complete(player)
	return #Gear.owned(player) >= #Gear.Items
end

-- Sets the slot count from the rounds cleared. If it went up, returns the new count and
-- the ids of any items that went straight into the new slot.
function Inventory.updateSlots(player)
	local slots = Gear.slotsAfter(player:GetAttribute("RoundsCleared") or 0)
	if slots > Gear.slots(player) then
		player:SetAttribute("GearSlots", slots)
		return slots, Inventory.fill(player)
	end
	return nil, {}
end

-- Puts an item on or takes it off. Returns true if anything changed.
function Inventory.setEquipped(player, id, on)
	if not Inventory.owns(player, id) then
		return false
	end

	local equipped = Gear.equipped(player)
	local at = table.find(equipped, id)
	if on then
		if at or #equipped >= Gear.slots(player) or Gear.blocker(equipped, id) then
			return false
		end
		table.insert(equipped, id)
	else
		if not at then
			return false
		end
		table.remove(equipped, at)
	end
	publish(player, Gear.owned(player), equipped)
	return true
end

function Inventory.start()
	Net.Action.OnServerEvent:Connect(function(player, kind, id, on)
		if kind ~= "Equip" or typeof(id) ~= "string" or typeof(on) ~= "boolean" then
			return
		end
		-- Items are changed at the outfitter's in the shop yard, or at the equipment stand
		-- in the Training Arena: nowhere else.
		local atStand = player:GetAttribute("InShop") == true or PlayerState.modeOf(player) == "Training"
		if not atStand or not PlayerState.rootOf(player) then
			return
		end
		if Inventory.setEquipped(player, id, on) then
			Net.Feedback:FireClient(player, "Equipped", id, on)
		end
	end)
end

return Inventory
