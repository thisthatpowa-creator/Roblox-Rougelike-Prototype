-- The record of each player's finished runs, best first, for the main menu.
--
-- The list is sent to the player as JSON in their "Runs" attribute, and kept with Store
-- (see Store.luau), so it is still there after leaving the game.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Store = require(script.Parent.Store)

local Runs = {}

local lists = {} -- UserId -> array of { level, kills, rounds, seconds, latest? }
local loading = {} -- UserIds whose list is still being read

local function key(userId)
	return "emberfall_runs_" .. userId
end

-- More rounds first, then more enemies, then a higher level, then a longer run.
local function better(a, b)
	if a.rounds ~= b.rounds then
		return a.rounds > b.rounds
	elseif a.kills ~= b.kills then
		return a.kills > b.kills
	elseif a.level ~= b.level then
		return a.level > b.level
	end
	return a.seconds > b.seconds
end

local function publish(player)
	player:SetAttribute("Runs", HttpService:JSONEncode(lists[player.UserId] or {}))
end

-- Called when a player joins: reads their list.
function Runs.load(player)
	local userId = player.UserId
	lists[userId] = lists[userId] or {}
	loading[userId] = true
	publish(player)

	task.spawn(function()
		local saved, ok = Store.get(key(userId))
		if ok and typeof(saved) == "table" then
			local list = {}
			for _, run in saved do
				if typeof(run) == "table" and typeof(run.rounds) == "number" then
					run.latest = nil
					table.insert(list, run)
				end
			end
			table.sort(list, better)
			lists[userId] = list
		end
		loading[userId] = nil
		if player.Parent then
			publish(player)
		end
	end)
end

-- Reads the list again, as on joining. For the automated test.
function Runs.reload(player)
	lists[player.UserId] = nil
	Runs.load(player)
end

-- run: { level, kills, rounds, seconds }, as Progress.summary returns.
function Runs.record(player, run)
	local userId = player.UserId
	while loading[userId] do
		task.wait(0.05)
	end
	local list = lists[userId] or {}
	lists[userId] = list

	for _, old in list do
		old.latest = nil
	end
	run.latest = true -- the main menu points out the run that has just ended
	table.insert(list, run)
	table.sort(list, better)
	while #list > Config.Runs.Keep do
		table.remove(list)
	end

	if player.Parent then
		publish(player)
	end
	-- A copy, so later changes to the list cannot reach a write still under way.
	local copy = HttpService:JSONDecode(HttpService:JSONEncode(list))
	task.spawn(Store.set, key(userId), copy)
end

function Runs.count(player)
	return #(lists[player.UserId] or {})
end

return Runs
