-- The level formulas, in one place so the server and the interface always agree.

local Config = require(script.Parent.Config)

local Leveling = {}

local rules = Config.Leveling

-- XP needed to go from this level to the next.
function Leveling.xpToNext(level)
	return math.round(rules.FirstLevelXP * level ^ rules.Growth)
end

function Leveling.maxHealth(level)
	return Config.Player.MaxHealth + rules.HealthPerLevel * (level - 1)
end

function Leveling.maxMagic(level)
	return Config.Player.MaxMagic + rules.MagicPerLevel * (level - 1)
end

-- Damage multiplier: 1 at level 1.
function Leveling.attack(level)
	return 1 + rules.AttackPerLevel * (level - 1)
end

-- A level 1 value grown for an enemy of the given level.
function Leveling.scaled(base, perLevel, level)
	return math.round(base * (1 + perLevel * (level - 1)))
end

return Leveling
