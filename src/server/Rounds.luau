-- Runs the town's rounds. Each round is a set number of enemies, created at the player's
-- level, arriving in small groups nearby. Defeat them all to clear the round; after a
-- pause the next, larger one begins. Every few rounds the players are taken to the shop,
-- and the rounds wait until they walk back.
--
-- Every Config.Bosses.Every rounds is a boss round instead: the players are taken to the
-- arena and face one boss (see Bosses.luau). Beating it clears the round, and from there
-- they go to the shop.
--
-- Each town player's "Round" and "EnemiesLeft" attributes follow along for the interface.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(script.Parent.Net)
local PlayerState = require(script.Parent.PlayerState)
local Progress = require(script.Parent.Progress)
local Enemies = require(script.Parent.Enemies)
local Inventory = require(script.Parent.Inventory)
local Shop = require(script.Parent.Shop)
local Bosses = require(script.Parent.Bosses)

local Rounds = {}

local ZONE = "Town"
local CHECK_INTERVAL = 0.25
local FALL_LIMIT = 80 -- anything this far below the square has fallen out of the world

local rules = Config.Town.Rounds
local rng = Random.new()
local points = {}

-- idle: nobody is playing. waiting: a pause before the next round. fighting: a round is on.
-- toShop: the last round before the shop is cleared and the trip is counting down.
-- shop: players are in the yard.
-- toBoss: a boss round is announced. arena: the players are there, waiting for the boss.
-- boss: the boss fight is on.
local phase = "idle"
local pending = nil -- the boss about to be faced: { kind, level, fights }
local phaseEnds = 0
local round = 0
local toSpawn = 0
local nextGroupAt = 0
local lastAlive = 0
local lastDefeat = 0

-- Living players in town, as { player, root, level }. Those in the shop are listed
-- separately, because enemies must never be sent after them.
local function townPlayers()
	local fighting, shopping = {}, {}
	for _, player in Players:GetPlayers() do
		if PlayerState.modeOf(player) == ZONE then
			local root = PlayerState.rootOf(player)
			if root then
				local entry = { player = player, root = root, level = Progress.levelOf(player) }
				table.insert(Shop.has(player) and shopping or fighting, entry)
			end
		end
	end
	return fighting, shopping
end

local function tell(listeners, kind, ...)
	for _, entry in listeners do
		Net.Feedback:FireClient(entry.player, kind, ...)
	end
end

local function nearestDistance(position, fighting)
	local best = math.huge
	for _, entry in fighting do
		best = math.min(best, (entry.root.Position - position).Magnitude)
	end
	return best
end

-- One of the few closest spawn points that is not on top of anybody.
local function choosePoint(hunter, fighting)
	local near = {}
	for _, point in points do
		local distance = (point - hunter.root.Position).Magnitude
		if distance <= rules.MaxDistance and nearestDistance(point, fighting) >= rules.MinDistance then
			table.insert(near, { point = point, distance = distance })
		end
	end
	if #near == 0 then
		return nil
	end
	table.sort(near, function(a, b)
		return a.distance < b.distance
	end)
	return near[rng:NextInteger(1, math.min(4, #near))].point
end

local function chooseKind(level)
	local total = 0
	for _, entry in Config.Town.Roster do
		if level >= entry.FromLevel then
			total += entry.Weight
		end
	end

	local roll = rng:NextNumber(0, total)
	for _, entry in Config.Town.Roster do
		if level >= entry.FromLevel then
			roll -= entry.Weight
			if roll <= 0 then
				return entry.Kind
			end
		end
	end
	return Config.Town.Roster[1].Kind
end

local function sizeOf(number)
	return math.min(rules.MaxCount, rules.StartCount + math.floor((number - 1) * rules.CountPerRound))
end

-- A boss round: it is announced, and a few seconds later the players are in the arena.
-- The boss is the next in turn for the run that has fought the most of them, at the level
-- of the highest-level player.
local function beginBoss(now, fighting)
	local fights, level = 0, 1
	for _, entry in fighting do
		fights = math.max(fights, entry.player:GetAttribute("BossFights") or 0)
		level = math.max(level, entry.level)
	end
	pending = { kind = Bosses.kindFor(fights), level = level, fights = fights }
	toSpawn = 0
	phase = "toBoss"
	phaseEnds = now + Config.Bosses.Warning
	tell(fighting, "BossSoon", round, Config.Enemies[pending.kind].DisplayName, Config.Bosses.Warning)
end

-- The boss is beaten: the round is cleared, and the players go to the shop from the arena.
local function finishBoss(now, fighting, boss)
	local name = boss and boss.def.DisplayName or "The boss"
	Bosses.clear() -- anything it summoned goes with it
	for _, entry in fighting do
		Progress.addRound(entry.player)
		local slots, filled = Inventory.updateSlots(entry.player)
		if slots then
			Net.Feedback:FireClient(entry.player, "SlotGained", slots, filled)
		end
	end
	tell(fighting, "BossDefeated", name, Config.Shop.Delay)
	phase = "toShop"
	phaseEnds = now + Config.Shop.Delay
end

local function beginRound(now, fighting)
	round += 1
	if Config.Bosses.Every > 0 and round % Config.Bosses.Every == 0 then
		beginBoss(now, fighting)
		return
	end
	toSpawn = sizeOf(round)
	phase = "fighting"
	nextGroupAt = now
	lastAlive = 0
	lastDefeat = now
	tell(fighting, "RoundStart", round)
end

-- Sends an enemy back into the queue, to arrive again near the players.
local function recall(e)
	Enemies.remove(e)
	toSpawn += 1
end

local function fight(now, fighting)
	local alive = Enemies.inZone(ZONE)

	-- Enemies that fell out of the world or were left far behind come back nearer.
	for _, e in alive do
		local position = e.root.Position
		local fell = position.Y < Config.Town.Origin.Y - FALL_LIMIT
		if fell or nearestDistance(position, fighting) > rules.DespawnDistance then
			recall(e)
		end
	end

	-- So do all of them, if none has been defeated for a long while: a round can never
	-- be stuck on an enemy that cannot reach anyone.
	local count = #Enemies.inZone(ZONE)
	if count < lastAlive then
		lastDefeat = now
	end
	if count > 0 and now - lastDefeat > rules.StallTime then
		for _, e in Enemies.inZone(ZONE) do
			recall(e)
		end
		lastDefeat = now
		count = 0
	end

	if toSpawn > 0 and count < rules.MaxAlive and now >= nextGroupAt then
		nextGroupAt = now + rules.GroupInterval
		local hunter = fighting[rng:NextInteger(1, #fighting)]
		local point = choosePoint(hunter, fighting)
		if point then
			for _ = 1, math.min(rules.GroupSize, toSpawn, rules.MaxAlive - count) do
				local kind = chooseKind(hunter.level)
				local scatter = Vector3.new(rng:NextNumber(-5, 5), Enemies.rideHeight(kind) + 1.5, rng:NextNumber(-5, 5))
				Enemies.spawn(kind, point + scatter, { level = hunter.level, zone = ZONE })
				toSpawn -= 1
				count += 1
			end
		end
	end
	lastAlive = count

	if toSpawn == 0 and count == 0 then
		for _, entry in fighting do
			Progress.addRound(entry.player)
			-- Clearing enough rounds earns another equip slot, which an item may fill at once.
			local slots, filled = Inventory.updateSlots(entry.player)
			if slots then
				Net.Feedback:FireClient(entry.player, "SlotGained", slots, filled)
			end
		end
		tell(fighting, "RoundCleared", round)

		if round % Config.Shop.Every == 0 then
			phase = "toShop"
			phaseEnds = now + Config.Shop.Delay
			tell(fighting, "ShopSoon", Config.Shop.Delay)
		else
			phase = "waiting"
			phaseEnds = now + rules.Intermission
		end
	end
end

local function step(now)
	local fighting, shopping = townPlayers()
	if #fighting + #shopping == 0 then
		return -- everyone is dead or gone; Rounds.reset runs when a new run starts
	end

	if phase == "idle" then
		phase = "waiting"
		phaseEnds = now + rules.FirstDelay
	elseif phase == "waiting" then
		if #fighting > 0 and now >= phaseEnds then
			beginRound(now, fighting)
		end
	elseif phase == "fighting" then
		if #fighting > 0 then
			fight(now, fighting)
		end
	elseif phase == "toShop" then
		if now >= phaseEnds then
			for _, entry in fighting do
				Shop.send(entry.player)
			end
			phase = "shop"
		end
	elseif phase == "shop" then
		if #shopping == 0 then
			phase = "waiting"
			phaseEnds = now + Config.Shop.ReturnDelay
		end
	elseif phase == "toBoss" then
		if #fighting > 0 and now >= phaseEnds then
			for index, entry in fighting do
				entry.player:SetAttribute("BossFights", pending.fights + 1)
				Bosses.bring(entry.player, index)
			end
			phase = "arena"
			phaseEnds = now + Config.Bosses.EntryDelay
		end
	elseif phase == "arena" then
		if #fighting > 0 and now >= phaseEnds then
			Bosses.spawn(pending.kind, pending.level, pending.fights)
			phase = "boss"
		end
	elseif phase == "boss" then
		local boss = Bosses.current()
		if #fighting > 0 and (not boss or boss.dead) then
			finishBoss(now, fighting, boss)
		end
	end

	local left = 0
	if phase == "fighting" then
		left = toSpawn + #Enemies.inZone(ZONE)
	elseif phase == "boss" then
		left = #Enemies.inZone("Boss")
	end
	for _, list in { fighting, shopping } do
		for _, entry in list do
			entry.player:SetAttribute("Round", round)
			entry.player:SetAttribute("EnemiesLeft", left)
		end
	end
end

-- Back to before round 1. Called when a new run starts in an empty town.
function Rounds.reset()
	Bosses.clear()
	pending = nil
	phase = "idle"
	round = 0
	toSpawn = 0
end

-- Picks a saved run up: the players are in the shop yard after the given round, and the
-- next one begins when they walk back into town.
function Rounds.resume(number)
	Enemies.clearZone(ZONE)
	Bosses.clear()
	round = number
	toSpawn = 0
	phase = "shop"
end

-- Clears the town and makes the given round the next one. For testing late rounds.
function Rounds.skipTo(number)
	Enemies.clearZone(ZONE)
	Bosses.clear()
	round = number - 1
	toSpawn = 0
	phase = "waiting"
	phaseEnds = os.clock() + 1
end

-- Clears the town and keeps it empty: the next round waits this many seconds. For testing
-- things that enemies would get in the way of.
function Rounds.hold(seconds)
	Enemies.clearZone(ZONE)
	Bosses.clear()
	toSpawn = 0
	phase = "waiting"
	phaseEnds = os.clock() + seconds
end

function Rounds.describe()
	return string.format("phase=%s round=%d waiting to arrive=%d", phase, round, toSpawn)
end

function Rounds.start(spawnPoints)
	points = spawnPoints
	task.spawn(function()
		while true do
			task.wait(CHECK_INTERVAL)
			step(os.clock())
		end
	end)
end

return Rounds
