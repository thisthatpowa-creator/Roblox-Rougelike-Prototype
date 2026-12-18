-- Where each player is: on the main menu, or playing on one of the maps.
--
-- Characters no longer spawn by themselves. A player gets one when they pick a map on the
-- main menu, continue a saved run, or restart after dying, and loses it when they go back
-- to the menu. The "Mode" attribute on the player ("Menu", "Town" or "Training") tells the
-- client which screen to show.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(script.Parent.Net)
local PlayerState = require(script.Parent.PlayerState)
local Progress = require(script.Parent.Progress)
local Enemies = require(script.Parent.Enemies)
local Pickups = require(script.Parent.Pickups)
local Inventory = require(script.Parent.Inventory)
local Chests = require(script.Parent.Chests)
local Boxes = require(script.Parent.Boxes)
local Rounds = require(script.Parent.Rounds)
local Saves = require(script.Parent.Saves)

local Session = {}

local spawns = {} -- map name -> SpawnLocation, plus ShopYard for continued runs
local loading = {} -- players whose character is being built right now
local saving = {} -- players whose run is being saved right now

local function townIsEmpty()
	for _, player in Players:GetPlayers() do
		if PlayerState.modeOf(player) == "Town" and PlayerState.rootOf(player) then
			return false
		end
	end
	return true
end

-- With nobody fighting there, the town goes back to how a new run should find it.
local function tidyTown()
	if townIsEmpty() then
		Enemies.clearZone("Town")
		Pickups.clear()
		Chests.reset()
		Boxes.reset()
		Rounds.reset()
	end
end

-- Back to a run's starting point: level 1, nothing earned, no items.
local function wipe(player)
	Chests.forget(player)
	Progress.reset(player)
	Inventory.reset(player)
end

-- Starts the player on a map at level 1, or, given a saved run (see Saves.luau), picks
-- that run up again in the shop yard.
function Session.enter(player, mode, saved)
	if loading[player] or not spawns[mode] then
		return
	end
	loading[player] = true

	if mode == "Town" then
		tidyTown()
	end

	player:SetAttribute("Mode", mode)
	wipe(player)
	if mode == "Training" then
		Inventory.kit(player) -- every item, with the skills equipped
	end
	player.RespawnLocation = spawns[mode]

	if saved then
		Progress.resume(player, saved)
		Inventory.restore(player, saved)
		-- In the shop before the character even exists, so no round starts around them.
		player:SetAttribute("InShop", true)
		if townIsEmpty() then
			Rounds.resume(tonumber(saved.round) or 0)
		end
		player.RespawnLocation = spawns.ShopYard
	end

	local ok, problem = pcall(function()
		player:LoadCharacterAsync()
	end)
	if not ok then
		warn("Emberfall: could not spawn " .. player.Name .. ": " .. tostring(problem))
	elseif saved then
		-- A new character starts with the usual potions and ethers; put the saved ones back.
		for item, count in saved.items or {} do
			PlayerState.setItemCount(player, item, count)
		end
	end
	loading[player] = nil
end

function Session.toMenu(player)
	if loading[player] then
		return
	end

	player:SetAttribute("Mode", "Menu")
	local character = player.Character
	if character then
		player.Character = nil
		character:Destroy()
	end
	wipe(player)
	tidyTown()
end

-- Saves the run of a player in the shop yard, then takes them to the main menu.
-- Called by the save door and by "Save and Quit" on the M prompt.
function Session.saveAndQuit(player)
	if loading[player] or saving[player] or player:GetAttribute("InShop") ~= true then
		return
	end
	if PlayerState.modeOf(player) ~= "Town" or not PlayerState.rootOf(player) then
		return
	end

	saving[player] = true
	local ok = Saves.write(player)
	saving[player] = nil

	if ok then
		Net.Feedback:FireClient(player, "RunSaved")
		Session.toMenu(player)
	else
		Net.Feedback:FireClient(player, "SaveFailed")
		if Session.onSaveFailed then
			Session.onSaveFailed(player)
		end
	end
end

-- Set by the server entry point: what to do with a player whose save did not work.
Session.onSaveFailed = nil

function Session.forget(player)
	loading[player] = nil
	saving[player] = nil
	Chests.forget(player)
	task.defer(tidyTown)
end

-- mapSpawns: map name -> SpawnLocation, for every map on the menu, and ShopYard: where a
-- continued run starts.
function Session.start(mapSpawns)
	spawns = mapSpawns

	Net.Action.OnServerEvent:Connect(function(player, kind, argument)
		local mode = PlayerState.modeOf(player)
		if kind == "Play" then
			if mode == "Menu" and typeof(argument) == "string" and Config.Maps[argument] then
				if argument == "Town" then
					Saves.clear(player) -- a new run replaces the saved one; the menu asked first
				end
				Session.enter(player, argument)
			end
		elseif kind == "Continue" then
			local saved = mode == "Menu" and Saves.get(player) or nil
			if saved then
				Session.enter(player, "Town", saved)
			end
		elseif kind == "Restart" then
			-- Only once the current character is dead.
			if mode ~= "Menu" and not PlayerState.rootOf(player) then
				if mode == "Town" then
					Saves.clear(player)
				end
				Session.enter(player, mode)
			end
		elseif kind == "MainMenu" then
			Session.toMenu(player)
		elseif kind == "SaveAndQuit" then
			Session.saveAndQuit(player)
		end
	end)
end

return Session
