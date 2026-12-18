-- Server entry point: builds both maps, sets players up, and starts the enemies.

local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Gear = require(ReplicatedStorage.Shared.Gear)
local Net = require(script.Net)
local Arena = require(script.Arena)
local Town = require(script.Town)
local Weapon = require(script.Weapon)
local PlayerState = require(script.PlayerState)
local Progress = require(script.Progress)
local Projectiles = require(script.Projectiles)
local Enemies = require(script.Enemies)
local Combat = require(script.Combat)
local Pickups = require(script.Pickups)
local Inventory = require(script.Inventory)
local Chests = require(script.Chests)
local Boxes = require(script.Boxes)
local Store = require(script.Store)
local Runs = require(script.Runs)
local Saves = require(script.Saves)
local Shop = require(script.Shop)
local Bosses = require(script.Bosses)
local Rounds = require(script.Rounds)
local Session = require(script.Session)

local PLAYER_GROUP = "Players"
local ENEMY_GROUP = "Enemies"
local FALL_LIMIT = -120 -- a character below this height has fallen out of a map

Workspace.Gravity = Config.World.Gravity

-- Characters appear when a map is chosen on the main menu, not when the player joins.
Players.CharacterAutoLoads = false

-- Enemies pass through players and each other, so lunges never snag on bodies.
PhysicsService:RegisterCollisionGroup(PLAYER_GROUP)
PhysicsService:RegisterCollisionGroup(ENEMY_GROUP)
PhysicsService:CollisionGroupSetCollidable(PLAYER_GROUP, ENEMY_GROUP, false)
PhysicsService:CollisionGroupSetCollidable(ENEMY_GROUP, ENEMY_GROUP, false)

local scenery = { Arena.build(), Town.build() }
Projectiles.setWorld(scenery)
Enemies.setWorld(scenery)
Pickups.setWorld(scenery)
Combat.start()
Session.start({
	Training = Arena.spawn,
	Town = Town.spawn,
	ShopYard = Town.shop.spawn,
})
Bosses.start(Town.bossArena)
Shop.onSaveDoor = Session.saveAndQuit
Session.onSaveFailed = Shop.toYard
-- Writes still under way get a moment to finish when the server shuts down.
game:BindToClose(Store.flush)

-- A player about to be defeated is saved by the Last Ember, if one is equipped. It is
-- used up, and out in the town its slot takes the next item waiting.
PlayerState.onLethal = function(player)
	local id, filled = Inventory.spend(player, "Revive")
	if not id then
		return false
	end
	Net.Feedback:FireClient(player, "Revived", id, filled)
	return true
end

local function assignGroup(instance)
	if instance:IsA("BasePart") then
		instance.CollisionGroup = PLAYER_GROUP
	end
end

local function onCharacter(player, character)
	PlayerState.reset(player)

	local humanoid = character:WaitForChild("Humanoid")
	Progress.outfit(player, humanoid)
	humanoid.WalkSpeed = Config.Player.WalkSpeed
	humanoid.UseJumpPower = false
	humanoid.JumpHeight = Config.Player.JumpHeight

	for _, descendant in character:GetDescendants() do
		assignGroup(descendant)
	end
	character.DescendantAdded:Connect(assignGroup)

	Weapon.attach(character, humanoid)

	-- A death in town ends the run: it goes on the leaderboard, and any save of it is gone.
	humanoid.Died:Once(function()
		if PlayerState.modeOf(player) == "Town" then
			Runs.record(player, Progress.summary(player))
			Saves.clear(player)
		end
	end)
end

local function onPlayer(player)
	player:SetAttribute("Mode", "Menu")
	Progress.reset(player)
	Inventory.reset(player)
	PlayerState.reset(player)
	Runs.load(player)
	Saves.load(player)

	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)

	-- A character that spawned before this script could turn auto-loading off.
	if player.Character then
		player.Character:Destroy()
		player.Character = nil
	end
end

Players.PlayerAdded:Connect(onPlayer)
Players.PlayerRemoving:Connect(function(player)
	PlayerState.remove(player)
	Progress.forget(player)
	Session.forget(player)
end)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayer, player)
end

task.spawn(function()
	while true do
		local dt = task.wait(0.25)
		for _, player in Players:GetPlayers() do
			-- MP comes back by itself; the Moonwick Lantern adds to that.
			if PlayerState.get(player) then
				local bonus = Gear.has(player, "MagicRegen") and Config.Keepsakes.MagicRegen.PerSecond or 0
				PlayerState.addMagic(player, (Config.Player.MagicRegenPerSecond + bonus) * dt)
			end

			-- HP only does with the Hearthglow Locket.
			local root, humanoid = PlayerState.rootOf(player)
			if root and Gear.has(player, "HealthRegen") then
				PlayerState.heal(player, humanoid.MaxHealth * Config.Keepsakes.HealthRegen.PerSecond * dt)
			end

			-- Falling out of a map is a defeat, unless the Last Ember brings you back.
			if root and root.Position.Y < FALL_LIMIT then
				if PlayerState.rescue(player) then
					if Shop.has(player) then
						Shop.toYard(player)
					elseif player:GetAttribute("InBoss") == true then
						root.Parent:PivotTo(Bosses.arrival())
						root.AssemblyLinearVelocity = Vector3.zero
					else
						local back = PlayerState.modeOf(player) == "Town" and Town.spawn or Arena.spawn
						root.Parent:PivotTo(back.CFrame + Vector3.new(0, 5, 0))
						root.AssemblyLinearVelocity = Vector3.zero
					end
				else
					humanoid.Health = 0
				end
			end

			-- The run clock counts time alive in town. It rests while you are in the shop
			-- or choosing from an item chest.
			local resting = Shop.has(player) or player:GetAttribute("Choosing") == true
			if root and PlayerState.modeOf(player) == "Town" and not resting then
				Progress.addTime(player, dt)
			end
		end
	end
end)

-- The training arena: either the practice dummies or, if switched on, enemy waves.
local function spawnWave(wave)
	local rng = Random.new()
	local count = math.min(Config.Waves.FirstCount + wave - 1, Config.Waves.MaxAlive)
	for index = 1, count do
		local kind = index % Config.Waves.WispEvery == 0 and "Wisp" or "Brambling"
		local angle = rng:NextNumber(0, math.pi * 2)
		local radius = rng:NextNumber(38, 62)
		Enemies.spawn(kind, Vector3.new(math.cos(angle) * radius, 5, math.sin(angle) * radius))
	end
end

local function runWaves()
	local wave = 0
	while true do
		repeat
			task.wait(0.5)
		until #PlayerState.liveRoots("Training") > 0

		task.wait(Config.Waves.Intermission)
		wave += 1
		Net.Feedback:FireAllClients("Wave", wave)
		spawnWave(wave)

		repeat
			task.wait(0.5)
		until #Enemies.inZone("Training") == 0
	end
end

if Config.Waves.Enabled then
	task.spawn(runWaves)
else
	for _, placement in Config.Dummies.Placements do
		Enemies.spawn(placement.kind, placement.position)
	end
end

Shop.start(Town.shop, Arena.stands)
Inventory.start()
Chests.start(Town.spawnPoints, scenery)
Boxes.start(Town.spawnPoints, scenery)
Rounds.start(Town.spawnPoints)
