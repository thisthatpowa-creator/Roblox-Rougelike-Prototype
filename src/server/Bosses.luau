-- The bosses of the boss rounds, and taking players to the arena to face them. Rounds.luau
-- decides when; this decides who and how they fight.
--
-- A boss is an enemy like any other (see Enemies.luau), in the "Boss" zone so that only the
-- players in the arena are hunted. It has a brain of its own: it walks up to the nearest
-- player, picks one of its Attacks (Config.Enemies), shows everyone where it will land
-- while it winds up, and then lands it. Below Config.Bosses.EnrageAt of its health it is
-- enraged and attacks faster. Each boss a run faces is stronger than the one before.
--
-- A player in the arena has the "InBoss" attribute set; Shop.send clears it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(script.Parent.Net)
local PlayerState = require(script.Parent.PlayerState)
local Enemies = require(script.Parent.Enemies)

local Bosses = {}

local ZONE = "Boss"
local THINK_INTERVAL = 0.15
local RING_HEIGHT = 3 -- a player whose feet are higher than this above the floor jumps a Ring
local SPIKE_HEIGHT = 7 -- and this, the spikes or embers of Circles
local SWIPE_HEIGHT = 12
local VOLLEY_COLOR = Color3.fromRGB(255, 176, 70)

local rules = Config.Bosses
local rng = Random.new()
local arena = nil -- { arrive, center, radius, bossAt }; see Town.luau
local current = nil -- the boss being fought, or nil

local function tell(kind, ...)
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("InBoss") == true then
			Net.Feedback:FireClient(player, kind, ...)
		end
	end
end

-- Players in the arena, as { player, root, humanoid }.
local function contenders()
	local found = {}
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("InBoss") == true and PlayerState.modeOf(player) == "Town" then
			local root, humanoid = PlayerState.rootOf(player)
			if root then
				table.insert(found, { player = player, root = root, humanoid = humanoid })
			end
		end
	end
	return found
end

-- How high a player's feet are above the arena floor.
local function feetAboveFloor(entry)
	local feet = entry.root.Position.Y - entry.humanoid.HipHeight - entry.root.Size.Y / 2
	return feet - arena.center.Y
end

local function flatDistance(a, b)
	local offset = a - b
	return Vector3.new(offset.X, 0, offset.Z).Magnitude
end

local function flatDirection(from, to)
	local offset = to - from
	local flat = Vector3.new(offset.X, 0, offset.Z)
	return flat.Magnitude > 0.1 and flat.Unit or Vector3.zAxis
end

-- A point on the arena floor, kept inside its wall.
local function onFloor(position, margin)
	local offset = position - arena.center
	local flat = Vector3.new(offset.X, 0, offset.Z)
	local limit = arena.radius - (margin or 6)
	if flat.Magnitude > limit then
		flat = flat.Unit * limit
	end
	return arena.center + flat
end

-- How many ordinary enemies are about besides the boss.
local function addsOf(boss)
	local count = 0
	for _, e in Enemies.inZone(ZONE) do
		if e ~= boss then
			count += 1
		end
	end
	return count
end

-- Windups and pauses take this share of their usual time.
local function pace(e)
	return e.enraged and rules.EnragedPace or 1
end

local function face(e, toward)
	local position = e.root.Position
	e.root.CFrame = CFrame.lookAt(position, position + flatDirection(position, toward))
end

-- One of the attacks the boss could use now, picked by weight.
local function choose(e, distance, now)
	if e.forced then
		local name = e.forced
		e.forced = nil
		e.wasForced = true
		return name, e.def.Attacks[name]
	end

	local options, total = {}, 0
	for name, attack in e.def.Attacks do
		local usable = distance <= attack.Range and now >= (e.cooldowns[name] or 0)
		if attack.Type == "Summon" and addsOf(e) >= attack.MaxAdds then
			usable = false
		end
		if usable then
			table.insert(options, name)
			total += attack.Weight
		end
	end
	table.sort(options)

	local roll = rng:NextNumber(0, total)
	for _, name in options do
		roll -= e.def.Attacks[name].Weight
		if roll <= 0 then
			return name, e.def.Attacks[name]
		end
	end
	return nil, nil
end

-- Starts an attack: the boss stops, turns, glows, and shows where the blow will land.
local function begin(e, name, attack, targetRoot, now)
	local windup = attack.Windup * pace(e)
	e.phase = "windup"
	e.phaseEnd = now + windup
	e.cooldowns[name] = now + (attack.Cooldown or 0)
	e.humanoid.WalkSpeed = 0
	e.humanoid:MoveTo(e.root.Position)
	e.highlight.Enabled = true
	face(e, targetRoot.Position)

	local move = { name = name, def = attack, target = targetRoot, forced = e.wasForced }
	e.wasForced = nil
	e.move = move
	if attack.Type == "Ring" then
		move.center = Vector3.new(e.root.Position.X, arena.center.Y, e.root.Position.Z)
		Net.Feedback:FireAllClients("BossTell", "Ring", e.kind, move.center, attack.Radius, windup)
	elseif attack.Type == "Circles" then
		-- One under the target, the rest scattered round it.
		local first = onFloor(Vector3.new(targetRoot.Position.X, 0, targetRoot.Position.Z), attack.Radius)
		move.spots = { first }
		for _ = 2, attack.Count do
			local angle = rng:NextNumber(0, math.pi * 2)
			local reach = rng:NextNumber(attack.Radius * 1.5, attack.Radius * 3)
			table.insert(move.spots, onFloor(first + Vector3.new(math.cos(angle), 0, math.sin(angle)) * reach, attack.Radius))
		end
		Net.Feedback:FireAllClients("BossTell", "Circles", e.kind, move.spots, attack.Radius, windup)
	else
		local under = Vector3.new(e.root.Position.X, arena.center.Y, e.root.Position.Z)
		Net.Feedback:FireAllClients("BossTell", attack.Type, e.kind, under, attack.Radius or 0, windup)
	end
end

-- What the last attack did, player by player, for the automated test.
local landed = {}

-- Notes how close a player was to where an attack landed, and whether it hit.
local function note(entry, distance, result)
	table.insert(landed, string.format("%s %.1f studs off, feet %.1f up: %s", entry.player.Name, distance, feetAboveFloor(entry), result))
end

-- Hits a player for an attack. Returns what PlayerState made of it.
local function strike(entry, damage, from)
	return PlayerState.damage(entry.player, damage, flatDirection(from, entry.root.Position))
end

-- Lands the attack that was wound up.
local function release(e, now)
	local move = e.move
	local attack = move.def
	local damage = math.round(e.damage * (attack.Damage or 1))
	e.highlight.Enabled = false
	e.phase = "recover"
	e.phaseEnd = now + attack.Recover * pace(e)
	-- An attack the test asked for is followed by none of the boss's own choosing.
	e.attackReady = move.forced and math.huge or e.phaseEnd
	e.move = nil
	table.clear(landed)
	landed.name = move.name

	if attack.Type == "Swipe" then
		local look = e.root.CFrame.LookVector
		Enemies.lunge(e, Vector3.new(look.X, 0, look.Z).Unit * attack.Lunge, 0.18)
		task.delay(0.12, function()
			if e.dead then
				return
			end
			local at = e.root.Position
			Net.Feedback:FireAllClients("BossBlast", "Swipe", e.kind, at, attack.Radius)
			for _, entry in contenders() do
				local distance = flatDistance(entry.root.Position, at)
				local result = "out of reach"
				if distance <= attack.Radius and math.abs(entry.root.Position.Y - at.Y) < SWIPE_HEIGHT then
					result = strike(entry, damage, at)
					-- A parried swipe staggers the boss: the one opening a guard makes.
					if result == "parry" then
						Enemies.stagger(e, Config.Guard.EnemyStagger)
					end
				end
				note(entry, distance, result)
			end
		end)
	elseif attack.Type == "Ring" then
		Net.Feedback:FireAllClients("BossBlast", "Ring", e.kind, move.center, attack.Radius)
		for _, entry in contenders() do
			local distance = flatDistance(entry.root.Position, move.center)
			local result = "out of reach"
			if distance <= attack.Radius then
				result = feetAboveFloor(entry) < RING_HEIGHT and strike(entry, damage, move.center) or "jumped it"
			end
			note(entry, distance, result)
		end
	elseif attack.Type == "Circles" then
		Net.Feedback:FireAllClients("BossBlast", "Circles", e.kind, move.spots, attack.Radius)
		for _, entry in contenders() do
			-- One hit, however many circles a player stands in.
			local nearest, closest = nil, math.huge
			for _, spot in move.spots do
				local distance = flatDistance(entry.root.Position, spot)
				if distance < closest then
					nearest, closest = spot, distance
				end
			end
			local result = "out of reach"
			if nearest and closest <= attack.Radius then
				result = feetAboveFloor(entry) < SPIKE_HEIGHT and strike(entry, damage, nearest) or "above it"
			end
			note(entry, closest, result)
		end
	elseif attack.Type == "Volley" then
		local look = e.root.CFrame.LookVector
		local from = e.root.Position + Vector3.new(look.X, 0, look.Z).Unit * 4
		local aim = move.target.Parent and (move.target.Position - from).Unit or look
		Net.Feedback:FireAllClients("BossBlast", "Volley", e.kind, from, 4)
		for index = 1, attack.Count do
			local turn = attack.Count > 1 and ((index - 1) / (attack.Count - 1) - 0.5) * attack.Spread or 0
			local direction = CFrame.Angles(0, math.rad(turn), 0):VectorToWorldSpace(aim)
			Enemies.shoot(e, from, direction, damage, VOLLEY_COLOR)
		end
	elseif attack.Type == "Summon" then
		Net.Feedback:FireAllClients("BossBlast", "Summon", e.kind, e.root.Position, 10)
		for index = 1, attack.Count do
			local angle = (index / attack.Count) * math.pi * 2 + rng:NextNumber(-0.4, 0.4)
			local spot = onFloor(e.root.Position + Vector3.new(math.cos(angle), 0, math.sin(angle)) * 11, 8)
			Enemies.spawn(attack.Kind, spot + Vector3.new(0, Enemies.rideHeight(attack.Kind) + 1, 0), { level = e.level, zone = ZONE })
		end
	end
end

-- Every boss's brain, run by Enemies.luau in place of the usual hunting.
local function think(e, now)
	if e.phase == "windup" then
		if now >= e.phaseEnd then
			release(e, now)
		end
		return
	elseif e.phase == "recover" then
		if now >= e.phaseEnd then
			e.phase = "hunt"
		end
		return
	end
	if now < e.nextThink then
		return
	end
	e.nextThink = now + THINK_INTERVAL

	if not e.enraged and e.hp <= e.maxHP * rules.EnrageAt then
		e.enraged = true
		tell("BossEnraged", e.def.DisplayName)
	end

	local humanoid = e.humanoid
	local targetRoot = Enemies.nearestTarget(e.root.Position, ZONE)
	if not targetRoot then
		humanoid:MoveTo(e.root.Position)
		return
	end
	local distance = flatDistance(targetRoot.Position, e.root.Position)

	if now >= e.attackReady then
		local name, attack = choose(e, distance, now)
		if name then
			begin(e, name, attack, targetRoot, now)
			return
		end
	end

	-- Close in. The Great Lantern keeps a little way off, for its volleys.
	humanoid.WalkSpeed = e.def.WalkSpeed * (e.enraged and 1.25 or 1)
	local keepAway = e.def.KeepAway
	if keepAway and distance < keepAway then
		humanoid:MoveTo(onFloor(e.root.Position - flatDirection(e.root.Position, targetRoot.Position) * 12))
	elseif distance > (keepAway and 26 or 8) then
		humanoid:MoveTo(targetRoot.Position)
	else
		humanoid:MoveTo(e.root.Position)
	end
end

for kind, def in Config.Enemies do
	if def.Boss then
		Enemies.brains[kind] = think
	end
end

-- Who a run faces in its boss fight number `fights` + 1: each in turn from Config.Bosses.Order.
function Bosses.kindFor(fights)
	return rules.Order[fights % #rules.Order + 1]
end

-- How much stronger than usual a boss is, when this many have been fought before it.
-- Returns the multipliers for its HP (and XP and gold) and for its damage.
function Bosses.strength(fights)
	return 1 + rules.HealthPerFight * fights, 1 + rules.DamagePerFight * fights
end

-- Takes a player to the arena. index: their place in the line, so a group does not stack.
function Bosses.bring(player, index)
	player:SetAttribute("InBoss", true)
	local root = PlayerState.rootOf(player)
	if root then
		local side = ((index or 1) - 1) * 6
		root.Parent:PivotTo(arena.arrive * CFrame.new(side, 0, 0))
		root.AssemblyLinearVelocity = Vector3.zero
	end
end

-- Where a player is put back in the arena (after falling, say).
function Bosses.arrival()
	return arena.arrive
end

-- The boss appears in the middle of the arena.
function Bosses.spawn(kind, level, fights)
	local health, power = Bosses.strength(fights)
	local position = arena.bossAt + Vector3.new(0, Enemies.rideHeight(kind) + 1, 0)
	current = Enemies.spawn(kind, position, { level = level, zone = ZONE, health = health, power = power })
	current.fights = fights
	tell("BossStart", Config.Enemies[kind].DisplayName)
	return current
end

function Bosses.current()
	return current
end

-- Takes the boss and anything it summoned away, quietly.
function Bosses.clear()
	Enemies.clearZone(ZONE)
	current = nil
end

-- For testing: what the last attack did, to each player in the arena.
function Bosses.lastLanded()
	return string.format("%s: %s", tostring(landed.name), #landed > 0 and table.concat(landed, "; ") or "nobody in the arena")
end

-- For testing: takes away whatever the boss has summoned.
function Bosses.clearAdds()
	for _, e in Enemies.inZone(ZONE) do
		if e ~= current then
			Enemies.remove(e)
		end
	end
end

-- For testing: the next attack the boss chooses, at once. After it, the boss attacks no
-- more until another is asked for, so each one can be measured on its own.
function Bosses.force(name)
	if current and not current.dead and current.def.Attacks[name] then
		current.forced = name
		current.attackReady = 0
		current.nextThink = 0
		return true
	end
	return false
end

-- For testing: holds the boss back from attacking for this many seconds.
function Bosses.hold(seconds)
	if current and not current.dead then
		current.attackReady = os.clock() + seconds
	end
end

-- For testing: the boss in one line.
function Bosses.describe()
	local e = current
	if not e then
		return "no boss"
	end
	local def = e.def
	local scaling = Config.Town.Scaling
	local usual = math.round(def.MaxHP * (1 + scaling.HealthPerLevel * (e.level - 1)))
	return string.format(
		"%s lv%d|fight %d|hp %d/%d (%.2fx its usual %d at this level)|damage %d|enraged=%s|dead=%s|adds=%d",
		e.kind, e.level, (e.fights or 0) + 1, e.hp, e.maxHP, e.maxHP / usual, usual, e.damage,
		tostring(e.enraged == true), tostring(e.dead), addsOf(e)
	)
end

-- arenaPlace: { arrive, center, radius, bossAt } from the town builder.
function Bosses.start(arenaPlace)
	arena = arenaPlace
end

return Bosses
