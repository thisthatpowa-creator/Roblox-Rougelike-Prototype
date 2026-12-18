-- Which skills a player has right now. The server keeps three attributes on each player:
--   GearOwned     ids of every item found this run, in the order they were found
--   GearEquipped  ids of the items equipped, in the order they were equipped
--   GearSlots     how many items can be equipped
-- Both sides read them through this module, so the client only ever shows what the
-- server will actually allow. In the Training Arena the player owns every item and has
-- room for them all (see Inventory.kit), so the same rules serve both maps.

local Config = require(script.Parent.Config)

local Gear = {}

Gear.Items = Config.Gear.Items
Gear.ById = {}
for _, item in Gear.Items do
	Gear.ById[item.Id] = item
end

local function list(text)
	local ids = {}
	if typeof(text) == "string" and text ~= "" then
		for _, id in string.split(text, ",") do
			if Gear.ById[id] then
				table.insert(ids, id)
			end
		end
	end
	return ids
end

-- Turns a list of ids into the text stored in an attribute.
function Gear.pack(ids)
	return table.concat(ids, ",")
end

function Gear.owned(player)
	return list(player:GetAttribute("GearOwned"))
end

function Gear.equipped(player)
	return list(player:GetAttribute("GearEquipped"))
end

function Gear.slots(player)
	return player:GetAttribute("GearSlots") or Config.Gear.BaseSlots
end

-- The items the shop has for the player this visit, and the ones of those they have
-- bought: the "ShopItems" and "ShopSold" attributes.
function Gear.onSale(player)
	return list(player:GetAttribute("ShopItems"))
end

function Gear.sold(player)
	return list(player:GetAttribute("ShopSold"))
end

-- Whether a drink is in stock for this player. The shop only has some of them once
-- enough rounds are cleared; the Training Arena's stand has them all.
function Gear.stocked(player, item)
	if not Config.Shop.Prices[item] then
		return false
	end
	if player:GetAttribute("Mode") == "Training" then
		return true
	end
	return (player:GetAttribute("RoundsCleared") or 0) >= (Config.Shop.FromRounds[item] or 0)
end

-- How many slots a run has after clearing this many rounds.
function Gear.slotsAfter(roundsCleared)
	return Config.Gear.BaseSlots + math.floor(roundsCleared / Config.Gear.RoundsPerSlot)
end

-- The combo arts change the same swings, so only one can be equipped at a time. Returns
-- the equipped item that keeps `id` from being equipped, or nil if nothing does.
function Gear.blocker(equipped, id)
	local item = Gear.ById[id]
	if item and item.Combo then
		for _, other in equipped do
			if other ~= id and Gear.ById[other].Combo then
				return Gear.ById[other]
			end
		end
	end
	return nil
end

-- Whether an item found right now would be equipped on the spot: out in the town (in the
-- shop, items are changed by hand), with a slot free. Give an id to ask about that item.
function Gear.equipsNext(player, id)
	local equipped = Gear.equipped(player)
	return Config.Gear.AutoFill
		and player:GetAttribute("InShop") ~= true
		and #equipped < Gear.slots(player)
		and (id == nil or Gear.blocker(equipped, id) == nil)
end

-- The combo art in use, from the item equipped: its name and its Config.Arts entry, or
-- nil for the usual combo.
function Gear.comboArt(player)
	for _, id in Gear.equipped(player) do
		local name = Gear.ById[id].Combo
		if name then
			return name, Config.Arts[name]
		end
	end
	return nil, nil
end

-- A move as this player strikes with it. The combo art in use changes the damage and
-- knockback of the basic combos, and how fast they play (the second value: 1 = as written).
function Gear.strike(player, move)
	local _, art = Gear.comboArt(player)
	if move.art or not art then
		return move, 1
	end
	local hit = table.clone(move)
	hit.damage = move.damage * art.Damage
	hit.knockback = (move.knockback or 0) * (art.Knockback or 1)
	return hit, art.Speed
end

-- Whether an equipped item gives this passive: Wand, Staff, Revive, HealthRegen or
-- MagicRegen.
function Gear.has(player, passive)
	for _, id in Gear.equipped(player) do
		if Gear.ById[id].Passive == passive then
			return true
		end
	end
	return false
end

-- What a spell costs this player to cast.
function Gear.spellCost(player, spell)
	local cost = Config.Spells[spell].Cost
	if Gear.has(player, "Wand") then
		cost = math.max(1, math.round(cost * Config.Arts.Wand.Cost))
	end
	return cost
end

-- How much stronger than usual this player's spells are: 1 = as written in Config.Spells.
function Gear.spellPower(player)
	return Gear.has(player, "Staff") and Config.Arts.Staff.Power or 1
end

-- ability: Dodge, Guard, DoubleJump, Glide, Finisher, AirFinisher, Lance or Scythe.
function Gear.can(player, ability)
	for _, id in Gear.equipped(player) do
		if Gear.ById[id].Ability == ability then
			return true
		end
	end
	return false
end

-- The spells the player can cast, in the order their charms were equipped.
function Gear.spells(player)
	local spells = {}
	for _, id in Gear.equipped(player) do
		local spell = Gear.ById[id].Spell
		if spell and not table.find(spells, spell) then
			table.insert(spells, spell)
		end
	end
	return spells
end

function Gear.knows(player, spell)
	return table.find(Gear.spells(player), spell) ~= nil
end

-- The item that gives an ability or spell, for "you need ..." messages.
function Gear.itemFor(skill)
	for _, item in Gear.Items do
		if item.Ability == skill or item.Spell == skill then
			return item
		end
	end
	return nil
end

return Gear
