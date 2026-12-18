-- A run saved partway through, to be continued later from the main menu.
--
-- A run is saved in the shop yard: by walking through the save door, or by choosing
-- "Save and Quit" on the M prompt there. The save holds everything the run has earned, and
-- continuing puts the player back in the shop yard with all of it. It is kept with Store
-- (see Store.luau), so it is still there after leaving the game, until the run ends in
-- defeat or a new run is started.
--
-- The player's "SavedRun" attribute is a short JSON summary for the main menu, or "" for
-- none. "SaveKind" says where saves are kept: "roblox", "studio" or "memory".

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Gear = require(ReplicatedStorage.Shared.Gear)
local PlayerState = require(script.Parent.PlayerState)
local Progress = require(script.Parent.Progress)
local Inventory = require(script.Parent.Inventory)
local Store = require(script.Parent.Store)

local Saves = {}

local saves = {} -- UserId -> the saved run, or false for none
local loading = {} -- UserIds whose save is still being read

local function key(userId)
	return "emberfall_save_" .. userId
end

local function publish(player)
	local data = saves[player.UserId]
	if not data then
		player:SetAttribute("SavedRun", "")
		return
	end
	player:SetAttribute("SavedRun", HttpService:JSONEncode({
		level = data.level,
		rounds = data.rounds,
		kills = data.kills,
		gold = data.gold,
		seconds = data.seconds,
		items = #(data.owned or {}),
	}))
end

local function waitLoaded(userId)
	while loading[userId] do
		task.wait(0.05)
	end
end

-- Called when a player joins: reads their saved run, if any.
function Saves.load(player)
	local userId = player.UserId
	loading[userId] = true
	player:SetAttribute("SavedRun", "")
	task.spawn(function()
		local data, ok = Store.get(key(userId))
		saves[userId] = ok and typeof(data) == "table" and data or false
		loading[userId] = nil
		if player.Parent then
			player:SetAttribute("SaveKind", Store.kind())
			publish(player)
		end
	end)
end

-- Reads the save again, as on joining. For the automated test.
function Saves.reload(player)
	saves[player.UserId] = nil
	Saves.load(player)
end

-- The saved run, or nil.
function Saves.get(player)
	waitLoaded(player.UserId)
	return saves[player.UserId] or nil
end

-- Everything about the run so far.
local function capture(player)
	local run = Progress.summary(player)
	local items = {}
	for _, item in Config.ItemOrder do
		items[item] = PlayerState.getItemCount(player, item)
	end
	return {
		version = 1,
		savedAt = os.time(),
		level = run.level,
		xp = player:GetAttribute("XP") or 0,
		kills = run.kills,
		rounds = run.rounds,
		round = player:GetAttribute("Round") or run.rounds,
		gold = Progress.goldOf(player),
		seconds = run.seconds,
		items = items,
		owned = Gear.owned(player),
		equipped = Gear.equipped(player),
		slots = Gear.slots(player),
		shopItems = Inventory.shopItems(player),
		shopSold = Inventory.shopSold(player),
		bossFights = player:GetAttribute("BossFights") or 0,
	}
end

-- Saves the run as it stands. Returns whether it was stored.
function Saves.write(player)
	local userId = player.UserId
	waitLoaded(userId)
	local data = capture(player)
	if not Store.set(key(userId), data) then
		return false
	end
	saves[userId] = data
	publish(player)
	return true
end

-- Throws the saved run away: it ended in defeat, or a new run began.
function Saves.clear(player)
	local userId = player.UserId
	waitLoaded(userId)
	if not saves[userId] then
		return
	end
	saves[userId] = false
	publish(player)
	task.spawn(Store.set, key(userId), nil)
end

return Saves
