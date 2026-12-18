-- Server half of the automated play test. Ends the test when the client reports it is
-- done (or after a timeout), and answers a few questions only the server can: what the
-- town's enemies really are, and test-only shortcuts such as "make me invulnerable".
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StudioTestService = game:GetService("StudioTestService")
local Workspace = game:GetService("Workspace")

local finished = false
local function finish(summary)
	if finished then
		return
	end
	finished = true
	print("SELFTEST|server|ending|" .. tostring(summary))
	pcall(function()
		StudioTestService:EndTest(summary)
	end)
end

local done = Instance.new("RemoteEvent")
done.Name = "SelfTestDone"
done.OnServerEvent:Connect(function(_, summary)
	finish(summary)
end)
done.Parent = ReplicatedStorage

task.delay(600, function()
	finish("timeout")
end)

-- The game's own modules, shared with the real server script.
local Server = ServerScriptService:WaitForChild("Server")
local PlayerState = require(Server:WaitForChild("PlayerState"))
local Progress = require(Server:WaitForChild("Progress"))
local Enemies = require(Server:WaitForChild("Enemies"))
local Rounds = require(Server:WaitForChild("Rounds"))
local Pickups = require(Server:WaitForChild("Pickups"))
local Runs = require(Server:WaitForChild("Runs"))
local Inventory = require(Server:WaitForChild("Inventory"))
local Bosses = require(Server:WaitForChild("Bosses"))
local Store = require(Server:WaitForChild("Store"))
local Saves = require(Server:WaitForChild("Saves"))
local Chests = require(Server:WaitForChild("Chests"))
local Boxes = require(Server:WaitForChild("Boxes"))

local commands = {}

-- Enemy attacks stop landing, so long measurements are not cut short by dying.
function commands.God(player, on)
	local state = PlayerState.get(player)
	if state then
		state.invulnerableUntil = on and math.huge or 0
	end
	return on
end

function commands.Kill(player)
	local _, humanoid = PlayerState.rootOf(player)
	if humanoid then
		humanoid.Health = 0
	end
	return humanoid ~= nil
end

function commands.GiveXP(player, amount)
	Progress.addXP(player, amount)
	return Progress.levelOf(player)
end

-- What is alive in town, as the server sees it.
function commands.Town(player)
	local root = PlayerState.rootOf(player)
	local lines = {}
	local nearest = math.huge
	for _, e in Enemies.inZone("Town") do
		local distance = root and (e.root.Position - root.Position).Magnitude or -1
		nearest = math.min(nearest, distance)
		table.insert(lines, string.format("%s(lv%d hp%d/%d dmg%d xp%d at %.0f)", e.kind, e.level, e.hp, e.maxHP, e.damage, e.xp, distance))
	end
	table.sort(lines)
	return string.format("%s | count=%d nearest=%.0f | %s", Rounds.describe(), #lines, nearest == math.huge and -1 or nearest, table.concat(lines, " "))
end

function commands.SkipTo(_, round)
	Rounds.skipTo(round)
	return Rounds.describe()
end

function commands.Pickups()
	return string.format("xp=%d gold=%d", Pickups.count("XP"), Pickups.count("Gold"))
end

function commands.Gold(player, amount)
	Progress.addGold(player, amount)
	return Progress.goldOf(player)
end

function commands.RunCount(player)
	return Runs.count(player)
end

-- Defeats the enemy farthest from the player, as if the player had done it from a
-- distance. Returns where it fell and how far away that was.
function commands.DefeatFarthest(player)
	local root = PlayerState.rootOf(player)
	local farthest, distance = nil, -1
	for _, e in Enemies.inZone("Town") do
		local gap = root and (e.root.Position - root.Position).Magnitude or 0
		if gap > distance then
			farthest, distance = e, gap
		end
	end
	if not farthest then
		return nil, -1
	end
	local position = farthest.root.Position
	Enemies.applyHit(farthest, player, { damage = 1e6, knockback = 0, stagger = 0 }, position)
	return position, distance
end

function commands.SpawnNear(player, kind, distance)
	local root = PlayerState.rootOf(player)
	if not root then
		return false
	end
	local look = root.CFrame.LookVector
	local spot = root.Position + Vector3.new(look.X, 0, look.Z).Unit * distance
	Enemies.spawn(kind, spot + Vector3.new(0, Enemies.rideHeight(kind), 0), { level = Progress.levelOf(player), zone = "Town" })
	return true
end

-- Items, chests and the new spells ------------------------------------------------------

function commands.GiveGear(player, id)
	return Inventory.grant(player, id)
end

-- Sets exactly what is equipped, from a comma-separated list of ids.
function commands.SetEquipped(player, list)
	player:SetAttribute("GearEquipped", list)
	return player:GetAttribute("GearEquipped")
end

function commands.PlaceChest(player, kind, distance)
	return Chests.placeNear(player, kind, distance)
end

-- Opens the nearest chest through the same function its E prompt calls.
function commands.OpenChest(player)
	return Chests.openNearest(player)
end

function commands.Chests()
	return string.format("item chests=%d boxes=%d", Chests.count("Item"), Boxes.count())
end

function commands.GoldOdds(_, count)
	return Boxes.sampleGold(count)
end

-- Puts a box of gold a few studs in front of the player.
function commands.PlaceBox(player, distance)
	return Boxes.placeNear(player, distance)
end

function commands.SetRounds(player, count)
	player:SetAttribute("RoundsCleared", count)
	return count
end

function commands.Magic(player)
	PlayerState.addMagic(player, 1000)
	return PlayerState.getMagic(player)
end

-- One enemy blow of the given strength, as PlayerState sees it.
function commands.HitMe(player, amount)
	return PlayerState.damage(player, amount, Vector3.zAxis)
end

-- What the server has let the player do: dodges and guards it accepted, and the shield.
function commands.Accepted(player)
	local state = PlayerState.get(player)
	if not state then
		return "no state"
	end
	return string.format(
		"dodge=%s guard=%s shield=%d mp=%.0f",
		tostring(state.dodgeReady > 0), tostring(state.guardReady > 0), state.shield, PlayerState.getMagic(player)
	)
end

-- How many enemies on a map are frozen by Stop.
function commands.Frozen(_, zone)
	local frozen = 0
	for _, e in Enemies.inZone(zone) do
		if e.root.Anchored then
			frozen += 1
		end
	end
	return frozen
end

-- Weapon arts and keepsakes -------------------------------------------------------------

-- Empties the town of enemies and of what they dropped, and holds the next round off.
function commands.Quiet(_, seconds)
	Rounds.hold(seconds)
	Pickups.clear()
	return Rounds.describe()
end

-- Freezes every enemy in town where it stands, as Stop does. Returns how many there are.
function commands.FreezeAll(_, seconds)
	local count = 0
	for _, e in Enemies.inZone("Town") do
		Enemies.stop(e, seconds)
		count += 1
	end
	return count
end

-- Leaves every enemy in town with at most this much HP. Returns how many there are.
function commands.Weaken(_, hp)
	local count = 0
	for _, e in Enemies.inZone("Town") do
		e.hp = math.min(e.hp, hp)
		e.model:SetAttribute("HP", e.hp)
		count += 1
	end
	return count
end

function commands.XPOnGround()
	return string.format("%d XP in %d orbs", Pickups.total("XP"), Pickups.count("XP"))
end

function commands.SetHealth(player, amount)
	local _, humanoid = PlayerState.rootOf(player)
	if humanoid then
		humanoid.Health = amount
	end
	return humanoid and humanoid.Health
end

function commands.SetMagic(player, amount)
	player:SetAttribute("MP", amount)
	return amount
end

function commands.DropShield(player)
	PlayerState.dropShield(player)
	return true
end

-- HP and MP as the server has them.
function commands.Vitals(player)
	local _, humanoid = PlayerState.rootOf(player)
	return humanoid and humanoid.Health or 0, PlayerState.getMagic(player), humanoid and humanoid.MaxHealth or 0
end

-- Puts the character far below the map, as falling out of the world would.
function commands.Drop(player)
	local root = PlayerState.rootOf(player)
	if root then
		root.Parent:PivotTo(CFrame.new(root.Position.X, -200, root.Position.Z))
	end
	return root ~= nil
end

-- Bosses --------------------------------------------------------------------------------

function commands.Boss()
	return Bosses.describe()
end

function commands.Rounds()
	return Rounds.describe()
end

-- The boss's next attack, chosen now.
function commands.BossAttack(_, name)
	return Bosses.force(name)
end

-- What the boss's last attack did to each player.
function commands.BossLanded()
	return Bosses.lastLanded()
end

function commands.BossClearAdds()
	Bosses.clearAdds()
	return true
end

-- Keeps the boss from attacking for a while.
function commands.BossHold(_, seconds)
	Bosses.hold(seconds)
	return true
end

-- Leaves the boss with this share of its health.
function commands.HurtBoss(_, share)
	local e = Bosses.current()
	if not e or e.dead then
		return false
	end
	e.hp = math.max(1, math.floor(e.maxHP * share))
	e.model:SetAttribute("HP", e.hp)
	return e.hp
end

-- Defeats the boss as if the player had landed the last blow.
function commands.DefeatBoss(player)
	local e = Bosses.current()
	if not e or e.dead then
		return false
	end
	Enemies.applyHit(e, player, { damage = 1e7, knockback = 0, stagger = 0 }, e.root.Position)
	return e.dead
end

-- Where the boss is, and how far it is from the player.
function commands.BossPosition(player)
	local e = Bosses.current()
	local root = PlayerState.rootOf(player)
	if not e or e.dead or not root then
		return nil, -1
	end
	return e.root.Position, (e.root.Position - root.Position).Magnitude
end

-- Saving ------------------------------------------------------------------------------

-- Starts from nothing: no saved run and no run list. (The test's saves are kept apart
-- from real play; see plugin.luau.)
function commands.ClearSaves(player)
	Store.set("emberfall_runs_" .. player.UserId, nil)
	Store.set("emberfall_save_" .. player.UserId, nil)
	Runs.reload(player)
	Saves.reload(player)
	return Store.kind()
end

-- Lets the first of the two saving sessions leave a note for the second.
function commands.Remember(_, name, value)
	return Store.set("emberfall_selftest_" .. name, value)
end

function commands.Recall(_, name)
	return (Store.get("emberfall_selftest_" .. name))
end

function commands.Parts()
	local town = Workspace:FindFirstChild("Town")
	local parts = 0
	if town then
		for _, descendant in town:GetDescendants() do
			if descendant:IsA("BasePart") then
				parts += 1
			end
		end
	end
	return parts
end

local command = Instance.new("RemoteFunction")
command.Name = "SelfTestCommand"
command.OnServerInvoke = function(player, name, ...)
	local handler = commands[name]
	if handler then
		return handler(player, ...)
	end
	return nil
end
command.Parent = ReplicatedStorage
