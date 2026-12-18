-- Handles everything clients ask for. The client decides what looks like a hit so that
-- combat feels instant; the server checks it is plausible and applies the result.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Gear = require(ReplicatedStorage.Shared.Gear)
local Moves = require(ReplicatedStorage.Shared.Moves)
local Net = require(script.Parent.Net)
local PlayerState = require(script.Parent.PlayerState)
local Projectiles = require(script.Parent.Projectiles)
local Enemies = require(script.Parent.Enemies)
local Boxes = require(script.Parent.Boxes)

local Combat = {}

local FIRE_COLOR = Color3.fromRGB(255, 130, 50)
local COOLDOWN_SLACK = 0.9 -- accepts slightly early requests caused by network jitter

local handlers = {}

function handlers.Hit(player, state, setName, step, hits)
	if typeof(setName) ~= "string" or typeof(step) ~= "number" or typeof(hits) ~= "table" then
		return
	end

	local set = Moves[setName]
	local move = set and set[step]
	if not move then
		return
	end
	if move.needs and not Gear.can(player, move.needs) then
		return
	end

	local root = PlayerState.rootOf(player)
	if not root then
		return
	end

	local now = os.clock()
	if now - state.lastHit < Config.Combat.MinHitInterval then
		return
	end

	-- The combo art in use changes a basic swing's damage. The Lance and Scythe arts are
	-- moves of their own, each with a cooldown.
	local hit = Gear.strike(player, move)
	local art = move.art and Config.Arts[setName] or nil
	if art then
		if now < (state.artReady[setName] or 0) then
			return
		end
		state.artReady[setName] = now + art.Cooldown * COOLDOWN_SLACK
		if art.XPBonus then
			hit = table.clone(hit)
			hit.xpBonus = art.XPBonus
			hit.bonusOrbs = art.BonusOrbs
		end
	end
	state.lastHit = now

	local origin = root.Position
	local reach = move.range + Config.Combat.HitRangeTolerance
	local landed = 0

	for _, model in hits do
		if landed >= Config.Combat.MaxTargetsPerHit then
			break
		end
		local enemy = typeof(model) == "Instance" and Enemies.fromModel(model) or nil
		if enemy and (enemy.root.Position - origin).Magnitude <= reach then
			Enemies.applyHit(enemy, player, hit, origin)
			landed += 1
		end

		-- A box of gold breaks at the first blow.
		local box = typeof(model) == "Instance" and Boxes.fromModel(model) or nil
		if box and (box.middle - origin).Magnitude <= reach then
			Boxes.smash(box, player)
		end
	end

	if landed > 0 then
		PlayerState.addMagic(player, Config.Player.MagicPerHit * landed)
	end
end

function handlers.Dodge(player, state)
	local now = os.clock()
	if now < state.dodgeReady or not Gear.can(player, "Dodge") then
		return
	end
	state.dodgeReady = now + Config.Dodge.Cooldown * COOLDOWN_SLACK
	state.invulnerableUntil = math.max(state.invulnerableUntil, now + Config.Dodge.InvulnerableTime)
end

function handlers.Guard(player, state)
	local now = os.clock()
	if now < state.guardReady or not Gear.can(player, "Guard") then
		return
	end
	state.guardReady = now + Config.Guard.Cooldown * COOLDOWN_SLACK
	state.guardUntil = now + Config.Guard.Window
end

local function enemyFrom(target)
	return typeof(target) == "Instance" and Enemies.fromModel(target) or nil
end

-- from: where the blow came from, which decides which way the enemy is pushed.
-- power: how much stronger than usual the caster's spells are (the Staff Art; 1 = as usual).
local function strikeEnemy(player, enemy, def, from, power)
	local model = enemy.model
	local at = enemy.root.Position
	local dealt = Enemies.applyHit(enemy, player, {
		damage = def.Damage * power,
		knockback = def.Knockback,
		launch = def.Launch,
		stagger = def.Stagger,
	}, from)
	Net.Feedback:FireClient(player, "SpellHit", model, at, dealt)
end

local function boltHits(player, def, power)
	return function(projectile, enemyRoot)
		local enemy = Enemies.fromModel(enemyRoot.Parent)
		if enemy then
			strikeEnemy(player, enemy, def, projectile.part.Position, power)
		end
		return true
	end
end

-- Where a cone spell starts and points: at the target if there is one, otherwise the
-- way the caster is facing.
local function aimFrom(root, target)
	local origin = root.Position
	local look = root.CFrame.LookVector
	local direction = Vector3.new(look.X, 0, look.Z)

	local aimed = enemyFrom(target)
	if aimed and not aimed.dead then
		local to = aimed.root.Position - origin
		local flat = Vector3.new(to.X, 0, to.Z)
		if flat.Magnitude > 0.5 then
			direction = flat
		end
	end
	return origin, direction.Magnitude > 0.01 and direction.Unit or Vector3.zAxis
end

-- Every caster is given: the player, their root part, the spell's Config.Spells entry,
-- the enemy model the client aimed at (or nil), and the caster's spell power.

local function castFire(player, root, def, target, power)
	local locked = enemyFrom(target)
	local look = root.CFrame.LookVector

	Projectiles.spawn({
		position = root.Position + look * 3 + Vector3.new(0, 1.5, 0),
		velocity = look * def.Speed,
		turnRate = def.TurnRate,
		color = FIRE_COLOR,
		size = 2,
		lifetime = def.Lifetime,
		hitRadius = 5,
		hitsWorld = true,
		homeTo = function()
			return locked and not locked.dead and locked.root or nil
		end,
		targets = Enemies.liveRoots,
		onHit = boltHits(player, def, power),
	})
end

local function castBlizzard(player, root, def, target, power)
	local origin, direction = aimFrom(root, target)
	Net.Feedback:FireAllClients("Cone", "Blizzard", origin, direction, def.Range, def.Angle)
	for _, enemy in Enemies.inCone(origin, direction, def.Range, def.Angle) do
		strikeEnemy(player, enemy, def, origin, power)
	end
	Boxes.smashInCone(player, origin, direction, def.Range, def.Angle)
end

local function castWind(player, root, def, _, power)
	local origin = root.Position
	Net.Feedback:FireAllClients("Wind", origin, def.Radius)
	for _, enemy in Enemies.within(origin, def.Radius) do
		strikeEnemy(player, enemy, def, origin, power)
	end
	Boxes.smashWithin(player, origin, def.Radius)
end

local function castThunder(player, root, def, target, power)
	local aimed = enemyFrom(target)
	local ahead = root.Position + root.CFrame.LookVector * def.ForwardOffset
	local last = aimed and aimed.root.Position or ahead

	task.delay(def.Delay, function()
		-- The bolt follows its target. With no target it lands a little way ahead.
		local center = aimed and not aimed.dead and aimed.root.Position or last
		local struck = {}
		for _, enemy in Enemies.within(center, def.Radius) do
			local position = enemy.root.Position
			table.insert(struck, position)
			strikeEnemy(player, enemy, def, position, power)
		end
		if #struck == 0 then
			struck[1] = center
		end
		Boxes.smashWithin(player, center, def.Radius)
		Net.Feedback:FireAllClients("Lightning", struck)
	end)
end

local function castStop(_, root, def, target, power)
	local origin, direction = aimFrom(root, target)
	Net.Feedback:FireAllClients("Cone", "Stop", origin, direction, def.Range, def.Angle)

	local duration = def.Duration * power
	local frozen = {}
	for _, enemy in Enemies.inCone(origin, direction, def.Range, def.Angle) do
		Enemies.stop(enemy, duration)
		table.insert(frozen, enemy.model)
	end
	if #frozen > 0 then
		Net.Feedback:FireAllClients("Stopped", frozen, duration)
	end
end

local function castDefend(player, _, def, _, power)
	-- A stronger bubble is one that takes more hits.
	local hits = def.Hits + (power > 1 and Config.Arts.Staff.ShieldHits or 0)
	PlayerState.raiseShield(player, hits, def.Duration)
	Net.Feedback:FireClient(player, "ShieldUp", hits)
end

local function castCure(player, _, def, _, power)
	local amount = math.round(def.Amount * power)
	PlayerState.heal(player, amount)
	Net.Feedback:FireClient(player, "Healed", amount)
end

local CASTERS = {
	Fire = castFire,
	Blizzard = castBlizzard,
	Wind = castWind,
	Thunder = castThunder,
	Stop = castStop,
	Defend = castDefend,
	Cure = castCure,
}

function handlers.Cast(player, state, spell, target)
	local caster = typeof(spell) == "string" and CASTERS[spell] or nil
	if not caster or not Gear.knows(player, spell) then
		return
	end

	local root, humanoid = PlayerState.rootOf(player)
	if not root then
		return
	end

	-- The Wand Art lowers the cost; the Staff Art raises the power.
	local def = Config.Spells[spell]
	local cost = Gear.spellCost(player, spell)
	local now = os.clock()
	if now < (state.spellReady[spell] or 0) or PlayerState.getMagic(player) < cost then
		return
	end
	if def.Amount and humanoid.Health >= humanoid.MaxHealth then
		return
	end

	state.spellReady[spell] = now + def.Cooldown * COOLDOWN_SLACK
	PlayerState.addMagic(player, -cost)
	caster(player, root, def, target, Gear.spellPower(player))
end

function handlers.UseItem(player, state, item)
	local def = typeof(item) == "string" and Config.Items[item] or nil
	if not def then
		return
	end

	local root, humanoid = PlayerState.rootOf(player)
	if not root or PlayerState.getItemCount(player, item) <= 0 then
		return
	end

	local now = os.clock()
	if now < (state.itemReady[item] or 0) then
		return
	end

	-- A drink is only used if it would restore something. The Elixir restores both.
	local health, magic = humanoid.Health, PlayerState.getMagic(player)
	local wantsHealth = def.Heals ~= nil and health < humanoid.MaxHealth
	local wantsMagic = def.Magic ~= nil and magic < PlayerState.maxMagic(player)
	if not wantsHealth and not wantsMagic then
		return
	end

	state.itemReady[item] = now + def.Cooldown * COOLDOWN_SLACK
	PlayerState.takeItem(player, item)

	if wantsHealth then
		PlayerState.heal(player, def.Heals)
		Net.Feedback:FireClient(player, "Healed", humanoid.Health - health)
	end
	if wantsMagic then
		PlayerState.addMagic(player, def.Magic)
		Net.Feedback:FireClient(player, "MagicRestored", PlayerState.getMagic(player) - magic)
	end
end

function Combat.start()
	Net.Action.OnServerEvent:Connect(function(player, kind, ...)
		local handler = typeof(kind) == "string" and handlers[kind] or nil
		local state = PlayerState.get(player)
		if handler and state then
			handler(player, state, ...)
		end
	end)
end

return Combat
