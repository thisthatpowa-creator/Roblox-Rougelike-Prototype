-- The shop yard: taking players there, selling them things to drink and a couple of items
-- a visit, and bringing them back when they walk through the door. The "InShop" attribute
-- on a player says they are there; "ShopItems" lists the items on sale to them this visit
-- and "ShopSold" the ones they have bought (see Inventory.luau).
--
-- The Training Arena has two stands of its own, run from here too: one hands out every
-- drink for nothing, the other opens the equip screen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Gear = require(ReplicatedStorage.Shared.Gear)
local Net = require(script.Parent.Net)
local PlayerState = require(script.Parent.PlayerState)
local Progress = require(script.Parent.Progress)
local Inventory = require(script.Parent.Inventory)

local Shop = {}

local DOOR_CHECK = 0.15 -- seconds between looks at who is standing in the doorway

local place = nil -- where things are; see Town.shop

function Shop.has(player)
	return player:GetAttribute("InShop") == true
end

local function move(player, cframe)
	local root = PlayerState.rootOf(player)
	if root then
		root.Parent:PivotTo(cframe)
		root.AssemblyLinearVelocity = Vector3.zero
	end
end

-- Takes a living player to the yard.
function Shop.send(player)
	if not PlayerState.rootOf(player) then
		return
	end
	player:SetAttribute("InShop", true)
	player:SetAttribute("InBoss", false) -- after a boss, players come here from the arena
	if Config.Shop.RestoreOnArrival then
		Progress.restore(player)
	end

	-- This visit's items: ones the player does not have yet, picked at random.
	Inventory.setShop(player, Inventory.offer(player, Config.Shop.ItemCount), {})

	move(player, place.arrive)
end

-- Brings a player back to the town square. Any slot left empty is filled on the way out.
function Shop.leave(player)
	player:SetAttribute("InShop", false)
	move(player, place.back)
	local filled = Inventory.fill(player)
	if #filled > 0 then
		Net.Feedback:FireClient(player, "AutoEquipped", filled)
	end
end

local function inside(position, low, high)
	return position.X >= low.X and position.X <= high.X
		and position.Y >= low.Y and position.Y <= high.Y
		and position.Z >= low.Z and position.Z <= high.Z
end

-- One of this visit's items. It goes into the inventory; Wick the Outfitter can equip it.
local function buyGear(player, id)
	local onSale, sold = Inventory.shopItems(player), Inventory.shopSold(player)
	if typeof(id) ~= "string" or not table.find(onSale, id) or table.find(sold, id) then
		return
	end
	if Inventory.owns(player, id) then
		return
	end
	if Progress.spendGold(player, Config.Shop.ItemPrice) then
		table.insert(sold, id)
		Inventory.setShop(player, onSale, sold)
		Inventory.grant(player, id)
		Net.Feedback:FireClient(player, "Bought", "Gear")
		Net.Feedback:FireClient(player, "GearGained", id, false)
	end
end

local function inTraining(player)
	return PlayerState.modeOf(player) == "Training"
end

-- item: a drink's name, or "Gear" with the id of one of this visit's items.
local function buy(player, item, id)
	if not PlayerState.rootOf(player) then
		return
	end
	if item == "Gear" then
		if Shop.has(player) then
			buyGear(player, id)
		end
		return
	end

	local training = inTraining(player)
	if typeof(item) ~= "string" or not (Shop.has(player) or training) or not Gear.stocked(player, item) then
		return
	end
	if PlayerState.getItemCount(player, item) >= Config.Items[item].Max then
		return
	end
	-- Everything at the Training Arena's stand is free.
	if training or Progress.spendGold(player, Config.Shop.Prices[item]) then
		player:SetAttribute("Item_" .. item, PlayerState.getItemCount(player, item) + 1)
		Net.Feedback:FireClient(player, "Bought", item)
	end
end

-- Set by the server entry point: called when a player walks into the save door.
Shop.onSaveDoor = nil

-- Puts a player back in the middle of the yard (after a save that did not work).
function Shop.toYard(player)
	move(player, place.arrive)
end

-- shopPlace: { arrive, back, doorMin, doorMax, saveMin, saveMax, shopPrompt, gearPrompt }
-- from the town builder. stands: { shopPrompt, gearPrompt } from the arena builder.
function Shop.start(shopPlace, stands)
	place = shopPlace

	-- Pressing E beside the shopkeeper or the outfitter opens their screen.
	for prompt, screen in { [place.shopPrompt] = "OpenShop", [place.gearPrompt] = "OpenGear" } do
		prompt.Triggered:Connect(function(player)
			if Shop.has(player) then
				Net.Feedback:FireClient(player, screen)
			end
		end)
	end
	-- And the same beside the two stands in the Training Arena.
	for prompt, screen in { [stands.shopPrompt] = "OpenShop", [stands.gearPrompt] = "OpenGear" } do
		prompt.Triggered:Connect(function(player)
			if inTraining(player) and PlayerState.rootOf(player) then
				Net.Feedback:FireClient(player, screen)
			end
		end)
	end

	Net.Action.OnServerEvent:Connect(function(player, kind, item, id)
		if kind == "Buy" then
			buy(player, item, id)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(DOOR_CHECK)
			for _, player in Players:GetPlayers() do
				if Shop.has(player) then
					local root = PlayerState.rootOf(player)
					if root and inside(root.Position, place.doorMin, place.doorMax) then
						Shop.leave(player)
					elseif root and Shop.onSaveDoor and inside(root.Position, place.saveMin, place.saveMax) then
						task.spawn(Shop.onSaveDoor, player)
					end
				end
			end
		end
	end)
end

return Shop
