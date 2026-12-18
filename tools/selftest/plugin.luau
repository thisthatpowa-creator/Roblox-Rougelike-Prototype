-- Temporary local plugin: starts a play test automatically, but only in places that
-- carry the EmberfallSelfTest marker. Removed again when the test run finishes.
--
-- During the play test it also stands in for the Emberfall Saves plugin
-- (tools/studio_saves), so saving can be tested across two Studio sessions. It keeps the
-- test's saves in this plugin's own settings, under keys starting "selftest_", well apart
-- from saves of real play.
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

if not RunService:IsEdit() then
	if RunService:IsServer() and ServerStorage:WaitForChild("EmberfallSelfTest", 5) then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "EmberfallSaves"
		bridge.OnInvoke = function(action, key, value)
			if typeof(key) ~= "string" then
				return false
			end
			if action == "get" then
				return plugin:GetSetting("selftest_" .. key)
			elseif action == "set" then
				plugin:SetSetting("selftest_" .. key, value)
				return true
			end
			return false
		end
		bridge.Parent = ServerStorage
	end
	return
end

local marker = game:GetService("ServerStorage"):WaitForChild("EmberfallSelfTest", 5)
if not marker then
	return
end

-- Left behind by an early experiment with plugin settings.
plugin:SetSetting("probe", nil)

print("SELFTEST|plugin|starting")
task.wait(2)
local ok, result = pcall(function()
	return game:GetService("StudioTestService"):ExecutePlayModeAsync("selftest")
end)
print("SELFTEST|plugin|finished|" .. tostring(ok) .. "|" .. tostring(result))
