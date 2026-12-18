-- Where saved data is kept, so that it outlasts the server. Decided once, at start-up:
--
--   "roblox"  A Roblox DataStore. Used in a published game, and in Studio once the place is
--             published and Game Settings > Security > "Enable Studio Access to API
--             Services" is on.
--   "studio"  The Emberfall Saves plugin (tools/studio_saves), which keeps the data in
--             Studio's plugin settings on this computer. For play tests of the place file,
--             which cannot reach a DataStore because it is not published.
--   "memory"  Nowhere: the data lasts only until this server stops.
--
-- Values must be things JSON can hold: tables, strings, numbers and booleans.

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Store = {}

local BRIDGE_NAME = "EmberfallSaves" -- the BindableFunction the Studio plugin provides
local rules = Config.Saves

local kind = nil -- "roblox", "studio" or "memory", once decided
local datastore = nil
local bridge = nil
local memory = {}
local writing = 0

local function decide()
	if game.PlaceId ~= 0 then
		local ok, problem = pcall(function()
			datastore = DataStoreService:GetDataStore(rules.StoreName)
			datastore:GetAsync("emberfall_probe") -- fails here when Studio has no API access
		end)
		if ok then
			kind = "roblox"
			return
		end
		datastore = nil
		warn("Emberfall: the DataStore cannot be reached: " .. tostring(problem))
	end

	local found = ServerStorage:WaitForChild(BRIDGE_NAME, rules.PluginWait)
	if found and found:IsA("BindableFunction") then
		bridge = found
		kind = "studio"
		return
	end
	kind = "memory"
end

task.spawn(function()
	decide()
	print("Emberfall " .. Config.Version .. ": runs are kept in " .. kind)
end)

local function ready()
	while not kind do
		task.wait(0.05)
	end
end

-- "roblox", "studio" or "memory" (see the top of this file). Waits until it is known.
function Store.kind()
	ready()
	return kind
end

-- Returns the value stored under key (nil if none), and whether it could be read.
function Store.get(key)
	ready()
	local ok, value = true, memory[key]
	if kind == "roblox" then
		ok, value = pcall(function()
			return datastore:GetAsync(key)
		end)
	elseif kind == "studio" then
		ok, value = pcall(function()
			return bridge:Invoke("get", key)
		end)
	end
	if not ok then
		warn("Emberfall: could not read " .. key .. ": " .. tostring(value))
		return nil, false
	end
	memory[key] = value
	return value, true
end

-- Stores a value under key; nil removes it. Returns whether it was stored.
function Store.set(key, value)
	ready()
	memory[key] = value
	writing += 1
	local ok, result = true, true
	if kind == "roblox" then
		ok, result = pcall(function()
			if value == nil then
				datastore:RemoveAsync(key)
			else
				datastore:SetAsync(key, value)
			end
			return true
		end)
	elseif kind == "studio" then
		ok, result = pcall(function()
			return bridge:Invoke("set", key, value)
		end)
	end
	writing -= 1
	if not ok or result ~= true then
		warn("Emberfall: could not save " .. key .. ": " .. tostring(result))
		return false
	end
	return true
end

-- Waits a little for any writes still under way. Called as the server shuts down.
function Store.flush()
	local waited = 0
	while writing > 0 and waited < 10 do
		waited += task.wait(0.1)
	end
end

return Store
