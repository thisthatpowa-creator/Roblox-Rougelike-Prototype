-- Combo definitions. The client uses these for timing and hit detection.
-- The server uses its own copy for damage, so clients cannot change the numbers.
--
-- clip        name of the pose clip in Clips.luau
-- duration    total length of the move in seconds
-- hitTime     when the blade connects
-- cancelTime  earliest moment a buffered attack chains into the next move
-- lungeTime   how long the short forward step lasts
-- idleLunge   forward step speed when there is no target to home in on
-- range/arc/height   hit volume: distance, frontal angle in degrees, vertical reach
-- knockback   horizontal enemy shove
-- launch      upward enemy speed
-- slam        downward enemy speed
-- airHold     seconds the enemy is suspended at the attacker's height
-- hangFall    how slowly the player sinks during an air move
-- stagger     seconds the enemy cannot act
-- finisher    ends the combo
-- needs       the ability (see Config.Gear) a player must have for this move; without it
--             the combo ends on the move before
--
-- The Dagger and Greatsword combo arts (Config.Arts) play the Ground and Air moves faster
-- or slower and change their damage; Gear.strike works that out for both sides.

local Moves = {}

Moves.Ground = {
	{
		clip = "Ground1",
		duration = 0.34,
		hitTime = 0.12,
		cancelTime = 0.2,
		lungeTime = 0.11,
		idleLunge = 16,
		range = 11,
		arc = 170,
		height = 9,
		damage = 8,
		knockback = 7,
		stagger = 0.45,
	},
	{
		clip = "Ground2",
		duration = 0.32,
		hitTime = 0.12,
		cancelTime = 0.2,
		lungeTime = 0.11,
		idleLunge = 16,
		range = 11,
		arc = 170,
		height = 9,
		damage = 9,
		knockback = 8,
		stagger = 0.45,
	},
	{
		clip = "Ground3",
		duration = 0.38,
		hitTime = 0.15,
		cancelTime = 0.26,
		lungeTime = 0.13,
		idleLunge = 18,
		range = 12,
		arc = 120,
		height = 12,
		damage = 12,
		knockback = 9,
		stagger = 0.6,
	},
	{
		clip = "Ground4",
		duration = 0.62,
		hitTime = 0.3,
		cancelTime = 0.62,
		lungeTime = 0.2,
		idleLunge = 22,
		range = 15,
		arc = 360,
		height = 11,
		damage = 22,
		knockback = 62,
		launch = 24,
		stagger = 1,
		finisher = true,
		needs = "Finisher",
	},
}

Moves.Air = {
	{
		clip = "Air1",
		duration = 0.34,
		hitTime = 0.12,
		cancelTime = 0.2,
		lungeTime = 0.1,
		idleLunge = 18,
		hangFall = 3,
		range = 11,
		arc = 170,
		height = 11,
		damage = 8,
		knockback = 2,
		airHold = 0.6,
		stagger = 0.65,
	},
	{
		clip = "Air2",
		duration = 0.34,
		hitTime = 0.12,
		cancelTime = 0.2,
		lungeTime = 0.1,
		idleLunge = 18,
		hangFall = 3,
		range = 11,
		arc = 170,
		height = 11,
		damage = 9,
		knockback = 2,
		airHold = 0.6,
		stagger = 0.65,
	},
	{
		clip = "Air3",
		duration = 0.52,
		hitTime = 0.26,
		cancelTime = 0.52,
		lungeTime = 0.14,
		idleLunge = 18,
		hangFall = 6,
		range = 14,
		arc = 220,
		height = 13,
		damage = 20,
		knockback = 40,
		slam = 72,
		stagger = 1,
		finisher = true,
		needs = "AirFinisher",
	},
}

-- The weapon arts with a key of their own: one move each. Their cooldowns, and how far
-- the Lance dashes, are in Config.Arts.
--   art     true: the Dagger and Greatsword combo arts leave this move alone
--   effect  which flourish the client draws when it lands

Moves.Lance = {
	{
		clip = "LanceThrust",
		duration = 0.5,
		hitTime = 0.14,
		cancelTime = 0.5,
		lungeTime = 0.14,
		idleLunge = 110, -- with nothing to aim at, a dash of about 15 studs
		hangFall = 3,
		range = 15,
		arc = 50,
		height = 9,
		damage = 26,
		knockback = 44,
		stagger = 0.9,
		finisher = true,
		art = true,
		effect = "thrust",
		needs = "Lance",
	},
}

Moves.Scythe = {
	{
		clip = "ScytheSweep",
		duration = 0.66,
		hitTime = 0.3,
		cancelTime = 0.66,
		lungeTime = 0.2,
		idleLunge = 14,
		hangFall = 4,
		range = 18,
		arc = 360,
		height = 10,
		damage = 16,
		knockback = 26,
		stagger = 0.8,
		finisher = true,
		art = true,
		effect = "sweep",
		needs = "Scythe",
	},
}

return Moves
