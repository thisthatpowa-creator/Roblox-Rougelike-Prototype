-- Client entry point: starts the interface and controller, switches between the main
-- menu and play, and routes server feedback.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Gear = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Gear"))
local HUD = require(script.HUD)
local Effects = require(script.Effects)
local Targeting = require(script.Targeting)
local CommandMenu = require(script.CommandMenu)
local Controller = require(script.Controller)
local Menus = require(script.Menus)
local Scenery = require(script.Scenery)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Feedback = Remotes:WaitForChild("Feedback")
local Action = Remotes:WaitForChild("Action")

local player = Players.LocalPlayer

local function currentMode()
	return player:GetAttribute("Mode") or "Menu"
end

-- Shows the right interface for where the player is and which screen, if any, is up.
local function refresh()
	local mode = currentMode()
	local playing = mode ~= "Menu"
	local screenUp = Menus.current() ~= nil

	HUD.setVisible(playing)
	HUD.setProgressVisible(mode == "Town")
	CommandMenu.setEnabled(playing and not screenUp)
	Controller.setBlocked(screenUp)
end

HUD.init()
Controller.start()
Scenery.start()
Menus.init({
	play = function(mode)
		Action:FireServer("Play", mode)
	end,
	continue = function()
		Action:FireServer("Continue")
	end,
	saveAndQuit = function()
		Action:FireServer("SaveAndQuit")
	end,
	restart = function()
		Action:FireServer("Restart")
	end,
	mainMenu = function()
		Action:FireServer("MainMenu")
	end,
	buy = function(item, id)
		Action:FireServer("Buy", item, id)
	end,
	equip = function(id, on)
		Action:FireServer("Equip", id, on)
	end,
	pickGear = function(id)
		Action:FireServer("PickGear", id)
	end,
	canLeave = function()
		return currentMode() ~= "Menu" and Controller.alive()
	end,
	changed = refresh,
})

Controller.onDeath = Menus.showDeath

local function onModeChanged()
	local mode = currentMode()
	HUD.area(nil)
	if mode == "Menu" then
		Menus.showMain()
	else
		Menus.hide()
		if mode ~= "Town" then
			HUD.area(Config.Maps[mode].Name)
		end
	end
	refresh()
end

player:GetAttributeChangedSignal("Mode"):Connect(onModeChanged)
onModeChanged()

-- A new character means play has started again, so any death screen goes away.
player.CharacterAdded:Connect(function()
	if currentMode() ~= "Menu" then
		Menus.hide()
	end
end)

-- Level ups and XP pickups are announced from the attributes the server already sets.
local lastLevel = player:GetAttribute("Level") or 1
player:GetAttributeChangedSignal("Level"):Connect(function()
	local level = player:GetAttribute("Level") or 1
	if level > lastLevel then
		local gained = level - lastLevel
		local rules = Config.Leveling
		HUD.banner("LEVEL " .. level .. "!")
		HUD.notice(string.format(
			"HP +%d    MP +%d    Attack +%d%%",
			rules.HealthPerLevel * gained,
			rules.MagicPerLevel * gained,
			math.round(rules.AttackPerLevel * 100 * gained)
		), 2.4)
		local position = Controller.position()
		if position then
			Effects.levelUp(position)
		end
	end
	lastLevel = level
end)

local lastXP = player:GetAttribute("XP") or 0
player:GetAttributeChangedSignal("XP"):Connect(function()
	local xp = player:GetAttribute("XP") or 0
	if xp > lastXP then
		Effects.xpPickup()
	end
	lastXP = xp
end)

local lastGold = player:GetAttribute("Gold") or 0
player:GetAttributeChangedSignal("Gold"):Connect(function()
	local gold = player:GetAttribute("Gold") or 0
	if gold > lastGold then
		Effects.goldPickup()
	end
	lastGold = gold
end)

-- The name of each town district appears as you walk into it.
task.spawn(function()
	while true do
		task.wait(0.25)
		local position = Controller.position()
		local away = player:GetAttribute("InShop") or player:GetAttribute("InBoss")
		if position and currentMode() == "Town" and not away then
			HUD.area(Scenery.districtAt(position))
		end
	end
end)

-- Arriving in the boss arena.
player:GetAttributeChangedSignal("InBoss"):Connect(function()
	if player:GetAttribute("InBoss") then
		HUD.area(Config.Bosses.Arena)
	end
end)

-- Arriving at the shop.
player:GetAttributeChangedSignal("InShop"):Connect(function()
	if player:GetAttribute("InShop") then
		HUD.area(Config.Shop.Name)
		if Config.Shop.RestoreOnArrival then
			HUD.notice("HP and MP restored", 2.4)
		end
	end
end)

-- Something that happened to the player's own character, shown where they stand.
local function atPlayer(effect)
	local position = Controller.position()
	if position then
		effect(position)
	end
end

local handlers = {
	Hurt = Controller.onHurt,
	Parry = Controller.onParry,
	Healed = Controller.onHealed,
	MagicRestored = Controller.onMagicRestored,
	Lightning = function(positions)
		for _, position in positions do
			Effects.lightning(position)
		end
	end,
	Wave = function(wave)
		if currentMode() == "Training" then
			HUD.banner("WAVE " .. wave)
		end
	end,
	RoundStart = function(round)
		HUD.banner("ROUND " .. round)
	end,
	RoundCleared = function(round)
		HUD.notice("Round " .. round .. " cleared", 1.6)
	end,
	BossSoon = function(round, name, seconds)
		HUD.banner("BOSS ROUND " .. round)
		HUD.notice(name .. " awaits in " .. Config.Bosses.Arena, seconds)
	end,
	BossStart = function(name)
		HUD.banner(string.upper(name))
	end,
	BossTell = Effects.bossTell,
	BossBlast = Effects.bossBlast,
	BossEnraged = function(name)
		HUD.notice(name .. " is enraged!", 2.2)
	end,
	BossDefeated = function(name, seconds)
		HUD.banner("BOSS DEFEATED")
		HUD.notice(string.format("%s is beaten. To the shop in %d seconds", name, seconds), 3)
	end,
	ShopSoon = function(seconds)
		HUD.banner("SHOP TIME")
		HUD.notice(string.format("Gather what is left. Leaving in %d seconds", seconds), 3)
	end,
	-- The server hears every E prompt (shopkeeper, outfitter, chests) and says what opens.
	OpenShop = Menus.showShop,
	OpenGear = Menus.showGear,
	Bought = Effects.purchase,
	RunSaved = function()
		Menus.flash("Run saved. Choose Continue Run to pick it up again.")
	end,
	SaveFailed = function()
		HUD.notice("The run could not be saved. Try the door again", 3)
	end,
	Equipped = Effects.purchase,
	ChestAppeared = function(position)
		local where = Scenery.districtAt(position)
		HUD.notice(where and "Item chest in " .. where or "Item chest appeared", 2.6)
	end,
	BoxBroken = Effects.boxBroken,
	ChestOpened = function(position, kind, amount)
		Effects.chestOpened(position, kind == "Item")
		if amount then
			HUD.notice("The chest held " .. amount .. " gold", 2.2)
		end
	end,
	ChestChoice = Menus.showChoice,
	GearGained = function(id, equipped)
		local item = Gear.ById[id]
		-- Bought at the shop counter: the shop screen already says so, so stay out of its way.
		if item and Menus.current() == "shop" then
			atPlayer(Effects.gearGained)
		elseif item then
			local note = "Equipped and ready to use"
			if not equipped then
				local blocker = Gear.blocker(Gear.equipped(player), id)
				if player:GetAttribute("InShop") then
					note = "In your inventory. Wick the Outfitter can equip it"
				elseif blocker then
					note = "In your inventory. Only one combo art can be equipped: swap at the shop"
				else
					note = "In your inventory. Every slot is full: swap at the shop"
				end
			end
			HUD.banner(string.upper(item.Name))
			HUD.notice(note, 3)
			atPlayer(Effects.gearGained)
		end
	end,
	SlotGained = function(slots, filled)
		local names = {}
		for _, id in filled or {} do
			table.insert(names, Gear.ById[id].Name)
		end
		if #names > 0 then
			HUD.notice(string.format("New equip slot: %s equipped", table.concat(names, ", ")), 3)
		else
			HUD.notice(string.format("New equip slot: %d in all", slots), 2.6)
		end
	end,
	-- Coming back from the shop with a slot left empty fills it.
	AutoEquipped = function(ids)
		local names = {}
		for _, id in ids do
			table.insert(names, Gear.ById[id].Name)
		end
		HUD.notice("Empty slot filled: " .. table.concat(names, ", "), 3)
	end,
	-- The Last Ember saved the player from a blow that would have defeated them, and is gone.
	Revived = function(id, filled)
		local item = Gear.ById[id]
		HUD.banner(item and string.upper(item.Name) or "SAVED")
		local names = {}
		for _, other in filled or {} do
			table.insert(names, Gear.ById[other].Name)
		end
		if currentMode() == "Training" then
			HUD.notice("It saved you. Put it back on at the equipment stand", 3)
		elseif #names > 0 then
			HUD.notice("It saved you, and is used up. Its slot now holds: " .. table.concat(names, ", "), 3.4)
		else
			HUD.notice("It saved you, and is used up", 3)
		end
		atPlayer(Effects.revived)
	end,
	-- The Scythe Art's sweep defeated an enemy: the extra XP it dropped.
	Reaped = function(position, extra)
		Effects.number(position + Vector3.new(0, 2, 0), string.format("+%d XP", extra), false, Effects.XP_COLOR)
	end,
	Cone = Effects.cone,
	Wind = Effects.wind,
	Stopped = function(models, duration)
		for _, model in models do
			Effects.stopped(model, duration)
		end
	end,
	ShieldUp = function(hits)
		atPlayer(Effects.shieldUp)
		HUD.notice(string.format("Shield up: takes %d hits", hits), 1.6)
	end,
	ShieldHit = function()
		atPlayer(Effects.shieldHit)
	end,
	ShieldDown = function(why)
		if why == "broken" then
			atPlayer(Effects.shieldBroken)
			HUD.notice("Shield broken", 1.4)
		else
			HUD.notice("Shield faded", 1.4)
		end
	end,
	EnemyDied = Effects.enemyDied,
	EnemySpawned = Effects.enemySpawned,
	SpellHit = function(model, position, damage)
		Effects.hit(position, false)
		Effects.number(position, damage, false)
		if Targeting.isAlive(model) then
			Effects.flash(model)
			HUD.setTarget(model)
		end
		HUD.addCombo(1)
	end,
}

Feedback.OnClientEvent:Connect(function(kind, ...)
	local handler = handlers[kind]
	if handler then
		handler(...)
	end
end)
