-- Everything a run earns: level, XP, kills, rounds cleared, gold and time alive.
-- It is all stored in player attributes (Level, XP, XPToNext, Kills, RoundsCleared, Gold,
-- RunTime, Attack, MaxMP, BossFights), which the interface reads directly. "InBoss" says
-- the player is in the boss arena.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Leveling = require(ReplicatedStorage.Shared.Leveling)
local PlayerState = require(script.Parent.PlayerState)

local Progress = {}

local elapsed = {} -- player -> seconds alive this run, with fractions

function Progress.levelOf(player)
	return player:GetAttribute("Level") or 1
end

-- Pushes the current level's numbers onto the player. refill also restores HP and MP.
local function apply(player, refill)
	local level = Progress.levelOf(player)
	player:SetAttribute("XPToNext", Leveling.xpToNext(level))
	player:SetAttribute("Attack", Leveling.attack(level))
	player:SetAttribute("MaxMP", Leveling.maxMagic(level))
	if refill then
		player:SetAttribute("MP", Leveling.maxMagic(level))
	end

	local _, humanoid = PlayerState.rootOf(player)
	if humanoid then
		humanoid.MaxHealth = Leveling.maxHealth(level)
		if refill then
			humanoid.Health = humanoid.MaxHealth
		end
	end
end

-- A fresh run: level 1 with nothing earned.
function Progress.reset(player)
	elapsed[player] = 0
	player:SetAttribute("Level", 1)
	player:SetAttribute("XP", 0)
	player:SetAttribute("Kills", 0)
	player:SetAttribute("RoundsCleared", 0)
	player:SetAttribute("Round", 0)
	player:SetAttribute("EnemiesLeft", 0)
	player:SetAttribute("Gold", 0)
	player:SetAttribute("RunTime", 0)
	player:SetAttribute("InShop", false)
	player:SetAttribute("InBoss", false)
	player:SetAttribute("BossFights", 0)
	apply(player, true)
end

-- Puts a saved run's progress back (see Saves.luau).
function Progress.resume(player, saved)
	local seconds = tonumber(saved.seconds) or 0
	elapsed[player] = seconds
	player:SetAttribute("Level", math.clamp(math.floor(tonumber(saved.level) or 1), 1, Config.Leveling.MaxLevel))
	player:SetAttribute("XP", tonumber(saved.xp) or 0)
	player:SetAttribute("Kills", tonumber(saved.kills) or 0)
	player:SetAttribute("RoundsCleared", tonumber(saved.rounds) or 0)
	player:SetAttribute("Round", tonumber(saved.round) or 0)
	player:SetAttribute("Gold", tonumber(saved.gold) or 0)
	player:SetAttribute("RunTime", math.floor(seconds))
	player:SetAttribute("BossFights", math.max(0, math.floor(tonumber(saved.bossFights) or 0)))
	apply(player, true)
end

function Progress.forget(player)
	elapsed[player] = nil
end

-- Called for each new character, so it starts with its level's health.
function Progress.outfit(player, humanoid)
	humanoid.MaxHealth = Leveling.maxHealth(Progress.levelOf(player))
	humanoid.Health = humanoid.MaxHealth
end

-- Refills HP and MP, as a level up or arriving at the shop does.
function Progress.restore(player)
	apply(player, true)
end

function Progress.addKill(player)
	player:SetAttribute("Kills", (player:GetAttribute("Kills") or 0) + 1)
end

function Progress.addRound(player)
	player:SetAttribute("RoundsCleared", (player:GetAttribute("RoundsCleared") or 0) + 1)
end

function Progress.goldOf(player)
	return player:GetAttribute("Gold") or 0
end

function Progress.addGold(player, amount)
	player:SetAttribute("Gold", Progress.goldOf(player) + amount)
end

-- Returns true if the player could afford it; the gold is gone if so.
function Progress.spendGold(player, amount)
	local gold = Progress.goldOf(player)
	if gold < amount then
		return false
	end
	player:SetAttribute("Gold", gold - amount)
	return true
end

-- Counts time alive. The attribute only changes once a second.
function Progress.addTime(player, seconds)
	local total = (elapsed[player] or 0) + seconds
	elapsed[player] = total
	if math.floor(total) ~= player:GetAttribute("RunTime") then
		player:SetAttribute("RunTime", math.floor(total))
	end
end

-- The run so far, as the leaderboard stores it.
function Progress.summary(player)
	return {
		level = Progress.levelOf(player),
		kills = player:GetAttribute("Kills") or 0,
		rounds = player:GetAttribute("RoundsCleared") or 0,
		seconds = math.floor(elapsed[player] or 0),
	}
end

function Progress.addXP(player, amount)
	-- Only a living player in town earns XP.
	if PlayerState.modeOf(player) ~= "Town" or not PlayerState.rootOf(player) then
		return
	end

	local level = Progress.levelOf(player)
	local xp = (player:GetAttribute("XP") or 0) + amount
	local gained = 0
	while level < Config.Leveling.MaxLevel and xp >= Leveling.xpToNext(level) do
		xp -= Leveling.xpToNext(level)
		level += 1
		gained += 1
	end
	if level >= Config.Leveling.MaxLevel then
		xp = 0
	end

	player:SetAttribute("XP", xp)
	if gained > 0 then
		player:SetAttribute("Level", level)
		apply(player, Config.Leveling.RefillOnLevelUp)
	end
end

return Progress
