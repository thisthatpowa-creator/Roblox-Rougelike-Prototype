-- Emberfall Saves: a Studio plugin that keeps Emberfall's saved run and run list on this
-- computer, so they are still there after a play test ends and Studio is closed.
--
-- Only needed in Studio, for the place file, which cannot reach a Roblox DataStore because
-- it is not published. A published game saves to a DataStore and never uses this.
--
-- It acts only while a play test of Emberfall is running: it puts a BindableFunction called
-- EmberfallSaves in ServerStorage, which the game's Store module reads and writes through.
-- The data is kept with plugin:SetSetting, under keys that start "emberfall_".
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

if RunService:IsEdit() or not RunService:IsServer() then
	return
end

-- Only in Emberfall, and not in its automated test, which keeps its own saves apart.
local shared = ReplicatedStorage:WaitForChild("Shared", 5)
if not (shared and shared:FindFirstChild("Config") and shared:FindFirstChild("Gear")) then
	return
end
if ServerStorage:FindFirstChild("EmberfallSelfTest") then
	return
end

local PREFIX = "emberfall_"

local bridge = Instance.new("BindableFunction")
bridge.Name = "EmberfallSaves"
bridge.OnInvoke = function(action, key, value)
	if typeof(key) ~= "string" or string.sub(key, 1, #PREFIX) ~= PREFIX then
		return false
	end
	if action == "get" then
		return plugin:GetSetting(key)
	elseif action == "set" then
		plugin:SetSetting(key, value)
		return true
	end
	return false
end
bridge.Parent = ServerStorage
