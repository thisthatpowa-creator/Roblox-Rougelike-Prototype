-- Every number you are likely to want to tune lives here.
-- Client and server both read this module, so one edit changes both sides.

local Config = {}

Config.Version = "0.13" -- shown on the main menu and at the top of the on-screen controls list
Config.Title = "EMBERFALL"

-- The two places the main menu offers. Both live in the same place file, far apart.
Config.Maps = {
	Town = {
		Name = "Kindlewick Town",
		Blurb = "From level 1, with a sword and a jump. Items you find in chests are ready to use at once.",
	},
	Training = {
		Name = "Training Arena",
		Blurb = "Every skill to start with, stands to change your items and stock up for free, and dummies to practise on.",
	},
}

Config.MapOrder = {
	"Town",
	"Training",
}

Config.Leveling = {
	MaxLevel = 50,
	FirstLevelXP = 30, -- XP needed to go from level 1 to level 2
	Growth = 1.45, -- XP needed for the next level = FirstLevelXP * level ^ Growth
	HealthPerLevel = 12,
	MagicPerLevel = 6,
	AttackPerLevel = 0.1, -- each level adds this much damage: 0.1 = +10% of the base
	RefillOnLevelUp = true, -- a level up restores HP and MP
}

Config.Weapon = {
	FitToAvatar = true, -- size the sword to the avatar's height, so short and tall avatars look alike
	Scale = 1, -- extra multiplier on top of that
}

Config.World = {
	Gravity = 150, -- Roblox default is 196.2; lower feels floatier
}

Config.Player = {
	MaxHealth = 120,
	MaxMagic = 100,
	WalkSpeed = 26,
	JumpHeight = 10,
	MagicRegenPerSecond = 3,
	MagicPerHit = 1.5,
	HurtInvulnerable = 0.7, -- grace period after taking a hit
	HurtStun = 0.3,
	HurtKnockback = 18,
}

Config.Air = {
	DoubleJumpVelocity = 62,
	GlideSpeed = 46,
	GlideFallSpeed = 9,
}

Config.Dodge = {
	RollSpeed = 62,
	RollTime = 0.34,
	AirDashSpeed = 80,
	AirDashTime = 0.22,
	InvulnerableTime = 0.36,
	Cooldown = 0.5,
}

Config.Guard = {
	Window = 0.42, -- a hit landing inside this window is parried
	Cooldown = 0.7,
	EnemyStagger = 1.4,
}

Config.Targeting = {
	SoftRange = 32, -- with the Lance Art, attacks dash to enemies this close, even without lock-on
	NearRange = 12, -- without it, they only turn toward an enemy this close and step in
	LockRange = 110,
	StopDistance = 5, -- how far from the enemy a lunge stops
	ZipThreshold = 7, -- gaps larger than this trigger the high-speed zip
	ZipSpeed = 125,
	MaxZipTime = 0.32,
	AirLiftHeight = 7, -- enemies this far above you turn a ground attack into an air attack
	AutoRelockRange = 45, -- when a locked enemy dies, jump to another this close
}

Config.Combo = {
	ResetWindow = 0.45, -- time after a move ends in which the next hit still chains
	InputBuffer = 0.35,
	FinisherLockout = 0.22,
	HitStop = 0.05,
	FinisherHitStop = 0.1,
}

-- Self = true: cast on yourself, so the character does not turn to face a target.
Config.Spells = {
	-- A bolt that homes in on the target.
	Fire = {
		Clip = "CastFire",
		Cost = 12,
		Cooldown = 0.55,
		Damage = 22,
		Speed = 85,
		TurnRate = 8,
		Lifetime = 2.5,
		Stagger = 0.5,
		Knockback = 14,
	},
	-- A cone of ice: everything in front of you, out to Range, is hit.
	Blizzard = {
		Clip = "CastBlizzard",
		Cost = 14,
		Cooldown = 0.7,
		Damage = 18,
		Range = 34,
		Angle = 70, -- how wide the cone is, in degrees
		Stagger = 0.6,
		Knockback = 10,
	},
	-- A burst of wind around you that throws enemies back and into the air.
	Wind = {
		Clip = "CastWind",
		Self = true,
		Cost = 18,
		Cooldown = 1.2,
		Damage = 14,
		Radius = 22,
		Stagger = 0.9,
		Knockback = 46,
		Launch = 22,
	},
	-- A bolt from above onto the enemy you are targeting.
	Thunder = {
		Clip = "CastThunder",
		Cost = 20,
		Cooldown = 1.1,
		Damage = 34,
		Radius = 6, -- anything standing this close to the target is caught too
		Delay = 0.25,
		ForwardOffset = 16, -- where it lands when there is no target
		Stagger = 1,
		Launch = 20,
	},
	-- A cone that freezes enemies where they stand. It does no damage.
	Stop = {
		Clip = "CastStop",
		Cost = 24,
		Cooldown = 3,
		Range = 34,
		Angle = 80,
		Duration = 4, -- seconds an enemy stays frozen
	},
	-- A bubble that takes the next few hits for you.
	Defend = {
		Clip = "CastDefend",
		Self = true,
		Cost = 22,
		Cooldown = 6,
		Hits = 2, -- the bubble breaks after this many
		Duration = 30, -- and fades by itself after this many seconds
	},
	Cure = {
		Clip = "CastCure",
		Self = true,
		Cost = 30,
		Cooldown = 2,
		Amount = 55,
	},
}

-- The order spells are listed in the Magic menu.
Config.SpellOrder = {
	"Fire",
	"Blizzard",
	"Wind",
	"Thunder",
	"Stop",
	"Defend",
	"Cure",
}

-- Only four spells fit on the shortcut keys; the rest are cast from the Magic menu.
-- When you know more than four, these go on the keys first. Change them in play by
-- opening the Magic menu, moving to a spell and pressing 1, 2, 3 or 4.
Config.Shortcuts = {
	"Fire",
	"Blizzard",
	"Thunder",
	"Cure",
}

-- What the weapon arts in Config.Gear do. The Lance and Scythe attacks themselves (their
-- timing, reach and damage) are in Moves.luau.
Config.Arts = {
	-- Combo arts change every swing of the ground and air combos. Speed 1.4 = 40% faster;
	-- Damage and Knockback multiply the swing's own. Only one combo art can be equipped.
	Dagger = { Speed = 1.4, Damage = 0.75, Knockback = 0.8 },
	Greatsword = { Speed = 0.72, Damage = 1.6, Knockback = 1.3 },

	-- Z: a dash to the enemy you are targeting, ending in a thrust.
	Lance = {
		Cooldown = 2.5,
		Reach = 70, -- how far away it can pick a target
		DashSpeed = 170,
		MaxDashTime = 0.45,
	},
	-- X: a low sweep all the way round.
	Scythe = {
		Cooldown = 3,
		XPBonus = 0.5, -- an enemy the sweep defeats drops this much more XP: 0.5 = +50%
		BonusOrbs = 2, -- and that many more XP orbs, so you can see it
	},

	Wand = { Cost = 0.7 }, -- spells cost this much of their usual MP: 0.7 = 30% off
	Staff = {
		Power = 1.3, -- multiplies spell damage, Cure's healing and how long Stop lasts
		ShieldHits = 1, -- and Defend's bubble takes this many more hits
	},
}

-- What the keepsakes in Config.Gear do.
Config.Keepsakes = {
	-- A blow that would defeat you uses the keepsake up instead.
	Revive = {
		Health = 0.5, -- you are left with this much of your full HP
		Safe = 2.5, -- seconds nothing can hurt you afterwards
	},
	HealthRegen = { PerSecond = 0.015 }, -- of your full HP: 0.015 = 1.5% a second
	MagicRegen = { PerSecond = 3 }, -- extra MP a second, on top of Config.Player.MagicRegenPerSecond
}

-- Items found in item chests. In town you start with none: just a jump, the basic slashes
-- and lock-on. Each item does one thing while it is equipped. While you fight, an item you
-- find goes straight into an empty slot if there is one; swapping items around is done at
-- the shop. In the Training Arena you own every item, start with all the skills equipped,
-- and can change them at the equipment stand.
--   Spell = a Config.Spells name.
--   Ability = one of Dodge, Guard, DoubleJump, Glide, Finisher (the ground combo's last
--     hit), AirFinisher (the air combo's last hit), Lance and Scythe.
--   Combo = a combo art in Config.Arts: Dagger or Greatsword.
--   Passive = always on while equipped: Wand, Staff (Config.Arts), Revive, HealthRegen
--     or MagicRegen (Config.Keepsakes).
Config.Gear = {
	BaseSlots = 3, -- how many items you can equip at the start of a run
	AutoFill = true, -- out in the town, an empty slot takes the next item you have found, so it works at once
	RoundsPerSlot = 5, -- one more slot each time this many rounds are cleared
	Items = {
		{ Id = "FireCharm", Name = "Fire Charm", Kind = "Charm", Spell = "Fire", Text = "Magic: a fire bolt that homes in on the target." },
		{ Id = "BlizzardCharm", Name = "Blizzard Charm", Kind = "Charm", Spell = "Blizzard", Text = "Magic: a cone of ice across everything in front of you." },
		{ Id = "WindCharm", Name = "Wind Charm", Kind = "Charm", Spell = "Wind", Text = "Magic: a burst of wind around you that throws enemies back." },
		{ Id = "ThunderCharm", Name = "Thunder Charm", Kind = "Charm", Spell = "Thunder", Text = "Magic: a bolt from above onto the enemy you target." },
		{ Id = "StopCharm", Name = "Stop Charm", Kind = "Charm", Spell = "Stop", Text = "Magic: a cone that freezes enemies where they stand." },
		{ Id = "DefendCharm", Name = "Defend Charm", Kind = "Charm", Spell = "Defend", Text = "Magic: a bubble that takes the next 2 hits for you." },
		{ Id = "CureCharm", Name = "Cure Charm", Kind = "Charm", Spell = "Cure", Text = "Magic: restores some of your HP." },
		{ Id = "TumblersBoots", Name = "Tumbler's Boots", Kind = "Technique", Ability = "Dodge", Text = "Q: dodge roll on the ground, air dash in the air." },
		{ Id = "WardensBracer", Name = "Warden's Bracer", Kind = "Technique", Ability = "Guard", Text = "F: guard. Time it against a blow to parry." },
		{ Id = "LarkFeather", Name = "Lark Feather", Kind = "Technique", Ability = "DoubleJump", Text = "Space in the air: a second jump." },
		{ Id = "KiteCloak", Name = "Kite Cloak", Kind = "Technique", Ability = "Glide", Text = "Press and hold Space in the air to glide." },
		{ Id = "DuelistsSash", Name = "Duelist's Sash", Kind = "Technique", Ability = "Finisher", Text = "Adds the spinning finisher to the ground combo." },
		{ Id = "SwallowRing", Name = "Swallow Ring", Kind = "Technique", Ability = "AirFinisher", Text = "Adds the somersault smash to the air combo." },
		{ Id = "DaggerArt", Name = "Dagger Art", Kind = "Art", Combo = "Dagger", Text = "Combo art: faster swings that each do less damage." },
		{ Id = "GreatswordArt", Name = "Greatsword Art", Kind = "Art", Combo = "Greatsword", Text = "Combo art: slower swings that each do more damage." },
		{ Id = "LanceArt", Name = "Lance Art", Kind = "Art", Ability = "Lance", Text = "Your attacks dash to enemies. Z: a long dash and thrust." },
		{ Id = "ScytheArt", Name = "Scythe Art", Kind = "Art", Ability = "Scythe", Text = "X: a wide sweep. Enemies it defeats drop more XP." },
		{ Id = "WandArt", Name = "Wand Art", Kind = "Art", Passive = "Wand", Text = "Your spells cost 30% less MP." },
		{ Id = "StaffArt", Name = "Staff Art", Kind = "Art", Passive = "Staff", Text = "Your spells are 30% stronger." },
		{ Id = "LastEmber", Name = "Last Ember", Kind = "Keepsake", Passive = "Revive", Text = "Saves you once from a blow that would defeat you." },
		{ Id = "HearthglowLocket", Name = "Hearthglow Locket", Kind = "Keepsake", Passive = "HealthRegen", Text = "Your HP slowly comes back." },
		{ Id = "MoonwickLantern", Name = "Moonwick Lantern", Kind = "Keepsake", Passive = "MagicRegen", Text = "Your MP comes back twice as fast." },
	},
}

-- Things you drink. Item counts go back to Start at the beginning of each run.
--   Heals = HP restored.  Magic = MP restored.  math.huge = all of it.
local POTION_HEALS, ETHER_MAGIC = 50, 40

Config.Items = {
	Potion = {
		Name = "Potion",
		Clip = "Drink",
		Start = 5,
		Max = 9, -- the most you can carry; the shop will not sell past this
		Heals = POTION_HEALS,
		Cooldown = 0.6,
	},
	Ether = {
		Name = "Ether",
		Clip = "Drink",
		Start = 3,
		Max = 9,
		Magic = ETHER_MAGIC,
		Cooldown = 0.6,
	},
	-- The next three are only sold once enough rounds are cleared: see Config.Shop.FromRounds.
	MegaPotion = {
		Name = "Mega Potion",
		Clip = "Drink",
		Start = 0,
		Max = 9,
		Heals = POTION_HEALS * 2,
		Cooldown = 0.6,
	},
	MegaEther = {
		Name = "Mega Ether",
		Clip = "Drink",
		Start = 0,
		Max = 9,
		Magic = ETHER_MAGIC * 2,
		Cooldown = 0.6,
	},
	Elixir = {
		Name = "Elixir",
		Clip = "Drink",
		Start = 0,
		Max = 5,
		Heals = math.huge,
		Magic = math.huge,
		Cooldown = 0.6,
	},
}

-- The order they are listed in, in the Items menu and at the shop.
Config.ItemOrder = {
	"Potion",
	"Ether",
	"MegaPotion",
	"MegaEther",
	"Elixir",
}

Config.Combat = {
	HitRangeTolerance = 12, -- slack for network lag when the server checks a reported hit
	MinHitInterval = 0.1, -- the server ignores hit reports faster than this
	MaxTargetsPerHit = 8,
}

-- XP and Gold are what a level 1 enemy of that kind drops; Config.Town.Scaling raises both with level.
Config.Enemies = {
	Brambling = {
		DisplayName = "Brambling",
		MaxHP = 40,
		XP = 10,
		Gold = 5,
		WalkSpeed = 17,
		Range = 8,
		HitRadius = 10,
		Windup = 0.55,
		Recover = 1.3,
		Damage = 10,
		Lunge = 48,
	},
	-- A big Brambling: slow, tough and hard-hitting. Shows up once you have a few levels.
	Thornback = {
		DisplayName = "Thornback",
		Model = "Brambling",
		Scale = 1.7,
		MaxHP = 125,
		XP = 34,
		Gold = 18,
		WalkSpeed = 13,
		Range = 11,
		HitRadius = 14,
		Windup = 0.8,
		Recover = 1.6,
		Damage = 18,
		Lunge = 56,
	},
	Wisp = {
		DisplayName = "Lantern Wisp",
		MaxHP = 28,
		XP = 14,
		Gold = 7,
		WalkSpeed = 15,
		Ranged = true,
		Range = 42,
		KeepAway = 16,
		Windup = 0.8,
		Recover = 1.7,
		Damage = 12,
		ProjectileSpeed = 42,
		ReflectDamage = 40,
	},

	-- Bosses: one is fought every Config.Bosses.Every rounds, in the arena. Damage is the
	-- strength of one blow; each attack's own Damage is a share of it. Attack types:
	--   Swipe    a lunge and a blow at anyone within Radius of the boss
	--   Ring     a shockwave out to Radius around the boss: jump over it, or dodge through it
	--   Circles  Count marks on the ground under and around the target, Radius wide, which
	--            erupt when the windup ends: step out of them, or dodge
	--   Volley   Count shots fanned across Spread degrees. A well-timed guard sends one back
	--   Summon   Count ordinary enemies of Kind, while fewer than MaxAdds are about
	-- Range: how close the target must be for the boss to choose it. Weight: how often.
	-- Cooldown: seconds before the same attack can be chosen again.
	Briarheart = {
		DisplayName = "Briarheart",
		Boss = true,
		Scale = 3,
		MaxHP = 600,
		XP = 120,
		Gold = 160,
		WalkSpeed = 12,
		Damage = 20,
		Attacks = {
			Swipe = { Type = "Swipe", Weight = 4, Range = 13, Windup = 0.7, Recover = 1, Damage = 1, Radius = 16, Lunge = 34 },
			Slam = { Type = "Ring", Weight = 3, Range = 22, Windup = 1.2, Recover = 1.3, Damage = 0.9, Radius = 26, Cooldown = 4 },
			Thorns = { Type = "Circles", Weight = 3, Range = 90, Windup = 1.1, Recover = 1.1, Damage = 0.8, Radius = 6, Count = 3, Cooldown = 3 },
			Seedlings = { Type = "Summon", Weight = 2, Range = 90, Windup = 0.9, Recover = 0.8, Kind = "Brambling", Count = 2, MaxAdds = 3, Cooldown = 16 },
		},
	},
	GreatLantern = {
		DisplayName = "Great Lantern",
		Boss = true,
		Scale = 2.6,
		MaxHP = 500,
		XP = 120,
		Gold = 160,
		WalkSpeed = 10,
		KeepAway = 12, -- it drifts back from anyone closer than this
		Damage = 14,
		ProjectileSpeed = 48,
		ReflectDamage = 45,
		Attacks = {
			Volley = { Type = "Volley", Weight = 4, Range = 80, Windup = 0.8, Recover = 1.1, Damage = 1, Count = 5, Spread = 50 },
			Embers = { Type = "Circles", Weight = 3, Range = 90, Windup = 1, Recover = 1.1, Damage = 1.2, Radius = 6, Count = 4, Cooldown = 3 },
			Flare = { Type = "Ring", Weight = 3, Range = 18, Windup = 1.1, Recover = 1.2, Damage = 1.3, Radius = 22, Cooldown = 4 },
			Wicks = { Type = "Summon", Weight = 2, Range = 90, Windup = 0.9, Recover = 0.8, Kind = "Wisp", Count = 2, MaxAdds = 2, Cooldown = 18 },
		},
	},

	-- Dummy = true: heals and returns to its spot when left alone, and respawns when destroyed.
	-- Passive = true: never fights back.
	TrainingDummy = {
		DisplayName = "Training Dummy",
		Dummy = true,
		Passive = true,
		MaxHP = 250,
		WalkSpeed = 0,
	},
	HoverDummy = {
		DisplayName = "Hover Dummy",
		Dummy = true,
		Passive = true,
		MaxHP = 250,
		WalkSpeed = 0,
	},
	SparringDummy = {
		DisplayName = "Sparring Dummy",
		Dummy = true,
		MaxHP = 250,
		WalkSpeed = 0,
		Range = 12,
		HitRadius = 14,
		Windup = 0.7,
		Recover = 1.8,
		Damage = 14,
		Lunge = 0,
	},
	SparringWisp = {
		DisplayName = "Sparring Wisp",
		Dummy = true,
		MaxHP = 120,
		WalkSpeed = 0,
		Ranged = true,
		Range = 34,
		KeepAway = 0,
		Windup = 0.9,
		Recover = 2.2,
		Damage = 12,
		ProjectileSpeed = 42,
		ReflectDamage = 40,
	},
}

Config.Dummies = {
	ResetDelay = 4, -- seconds without being hit before a dummy heals and returns to its spot
	RespawnDelay = 2.5,
	Placements = {
		-- A tight group for testing spin finishers and Thunder.
		{ kind = "TrainingDummy", position = Vector3.new(-21, 6, 12) },
		{ kind = "TrainingDummy", position = Vector3.new(-13, 6, 12) },
		{ kind = "TrainingDummy", position = Vector3.new(-17, 6, 4) },
		-- A lone target for combos and lock-on.
		{ kind = "TrainingDummy", position = Vector3.new(18, 6, 10) },
		-- High up, for air combos and leaping attacks.
		{ kind = "HoverDummy", position = Vector3.new(0, 18, -14) },
		-- These two only act when you walk up to them, for practicing guard, dodge and healing.
		{ kind = "SparringDummy", position = Vector3.new(46, 6, 30) },
		{ kind = "SparringWisp", position = Vector3.new(-56, 9, -34) },
	},
}

Config.Waves = {
	Enabled = false, -- set to true to bring back Bramblings and Wisps instead of dummies
	FirstCount = 3,
	MaxAlive = 10,
	WispEvery = 3, -- every Nth enemy in a wave is a Wisp
	Intermission = 3,
	AttackSpacing = 0.35, -- minimum gap between enemies starting attacks, so swarms stay fair
}

Config.Drops = {
	HealthChance = 0.45,
	MagicChance = 0.6,
	HealthAmount = 12,
	MagicAmount = 14,
	XPOrbs = 3, -- an enemy's XP is split across this many blue orbs
	GoldCoins = 2, -- and its gold across this many coins

	-- XP and gold stay where they fall until you walk over to them.
	PickupLifetime = 40, -- seconds before they fade away
	PickupRadius = 4.5, -- touching distance
	MagnetRadius = 9, -- this close, they drift toward you
}

-- The playable town. Positions here are measured from Origin, with +X east and +Z south.
Config.Town = {
	Origin = Vector3.new(3000, 0, 0), -- far enough that the arena is out of sight

	-- Enemies come in rounds. Defeat every enemy in a round to clear it.
	Rounds = {
		FirstDelay = 2.5, -- seconds after you arrive before round 1
		Intermission = 4, -- seconds of quiet between rounds
		StartCount = 3, -- enemies in round 1
		CountPerRound = 1, -- extra enemies each round after that
		MaxCount = 16,
		MaxAlive = 9, -- the rest of a big round arrives as these are defeated
		GroupSize = 3,
		GroupInterval = 1.3, -- seconds between groups
		MinDistance = 28, -- groups appear at least this far from you
		MaxDistance = 95,
		DespawnDistance = 190, -- enemies left this far behind are brought back nearer
		StallTime = 30, -- if nothing has been defeated for this long, the rest are brought to you
	},

	-- How much stronger an enemy gets for each level above 1 (0.08 = +8% of its level 1 value).
	-- Your own attack grows 10% a level (Config.Leveling), so below that you pull ahead.
	Scaling = {
		HealthPerLevel = 0.08,
		DamagePerLevel = 0.04,
		XPPerLevel = 0.12,
		GoldPerLevel = 0.1,
	},

	-- Which enemies can appear. A higher Weight means more common.
	Roster = {
		{ Kind = "Brambling", FromLevel = 1, Weight = 6 },
		{ Kind = "Wisp", FromLevel = 2, Weight = 3 },
		{ Kind = "Thornback", FromLevel = 4, Weight = 2 },
	},

	-- Named areas, used for the label that appears when you walk into one.
	-- Each is { Name, x0, x1, z0, z1 }; the first match wins.
	Districts = {
		{ "Hearth Square", -60, 60, -60, 60 },
		{ "Chandlers' Rise", -16, 16, -130, -60 },
		{ "The Overlook", 112, 205, -225, -70 },
		{ "Millcrest", -205, 112, -225, -130 },
		{ "Tinker's Alley", -120, -60, -10, 10 },
		{ "Coopers' Yard", -205, -120, -130, 50 },
		{ "Quayside", 60, 124, -70, 70 },
		{ "Sluice Canal", 124, 205, -70, 130 },
		{ "Wharf Lane", 60, 205, 130, 175 },
		{ "Gate Road", -60, 60, 60, 175 },
	},

	-- Where the shop yard is built, measured from Origin. It is its own walled space.
	ShopOffset = Vector3.new(0, 0, 2400),

	-- Where the main menu's camera circles.
	MenuCamera = {
		Focus = Vector3.new(0, 12, -20),
		Radius = 118,
		Height = 62,
		SecondsPerLap = 80,
	},
}

-- Boss rounds. Every so many rounds, instead of a fight in town, the players are taken to
-- an arena of their own and face a boss. Beating it takes them to the shop.
Config.Bosses = {
	Every = 11, -- rounds 11, 22, 33 and so on are boss rounds (0 for none)
	Order = { "Briarheart", "GreatLantern" }, -- who is faced, in turn
	Arena = "The Cinder Ring", -- its name, shown as you arrive
	Offset = Vector3.new(0, 0, -2400), -- where the arena is built, measured from Config.Town.Origin
	Warning = 3, -- seconds between the boss round being announced and being taken there
	EntryDelay = 3, -- seconds in the arena before the boss appears
	-- Each boss is stronger than the last: these are added for every boss fought before it
	-- this run. 0.2 = +20% of its usual HP each time. XP and gold grow with its HP.
	HealthPerFight = 0.2,
	DamagePerFight = 0.1,
	EnrageAt = 0.5, -- below this share of its HP, a boss attacks faster
	EnragedPace = 0.7, -- its windups and pauses take this much of their usual time
	StopTime = 0.3, -- the Stop spell holds a boss for this share of its usual time
}

-- Boxes of gold that turn up around the town during a run. Any attack breaks one open.
Config.Boxes = {
	FirstDelay = 6, -- seconds into a run before the first one
	Interval = { 20, 34 }, -- seconds between boxes appearing: a random time in this range
	MaxAtOnce = 5, -- with this many waiting to be broken, no more appear
	MinDistance = 22, -- boxes appear at least this far from you

	-- What a box holds. Chance is out of the total of all the chances (here, 100).
	Gold = {
		{ Amount = 50, Chance = 55, Coins = 5 },
		{ Amount = 100, Chance = 35, Coins = 6 },
		{ Amount = 500, Chance = 10, Coins = 10 },
	},
}

-- Item chests that appear around the town during a run: press E to open one.
Config.Chests = {
	FirstDelay = 30, -- seconds into a run before the first one
	Interval = { 85, 140 }, -- seconds between chests appearing: a random time in this range
	MaxAtOnce = 2,
	Lifetime = 120, -- an unopened chest is gone after this many seconds
	MinDistance = 26, -- chests appear at least this far from you
	Choices = 3, -- how many items a chest lets you choose from
	ChoiceGrace = 1.5, -- seconds of safety after you have chosen
	GoldIfNothingLeft = 100, -- a chest gives this once you own every item
}

-- The shop: a safe yard you are taken to after every few rounds.
Config.Shop = {
	Every = 5, -- rounds between visits
	Delay = 6, -- seconds after the last round to gather what is left before you are taken there
	ReturnDelay = 3, -- seconds after you walk back through the door before the next round
	RestoreOnArrival = true, -- arriving refills HP and MP
	Name = "Wick & Tallow",
	Keeper = "Tallow the Chandler",
	Outfitter = "Wick the Outfitter", -- equips the items you have found
	ItemCount = 2, -- Tallow also sells this many items per visit, ones you do not have yet
	ItemPrice = 1200, -- for this much each
	Prices = {
		Potion = 40,
		Ether = 60,
		MegaPotion = 90,
		MegaEther = 130,
		Elixir = 300,
	},
	-- How many rounds you must have cleared before Tallow stocks these.
	FromRounds = {
		MegaPotion = 10,
		MegaEther = 10,
		Elixir = 15,
	},
}

-- The two stands in the Training Arena. Everything there is free and always in stock, and
-- the equipment stand lets you put on or take off any item in the game.
Config.Training = {
	Keeper = "Supplies",
	Outfitter = "Equipment",
}

-- The list of past runs on the main menu.
Config.Runs = {
	Keep = 20, -- how many are remembered
	Shown = 6, -- how many the main menu lists
}

-- Where the run list and a saved run are kept, so they outlast the server. See
-- src/server/Store.luau: a Roblox DataStore when the place is published, otherwise the
-- Emberfall Saves plugin in Studio, otherwise nowhere.
Config.Saves = {
	StoreName = "Emberfall_v1", -- the DataStore's name
	PluginWait = 4, -- seconds to look for the Studio plugin when there is no DataStore
}

return Config
