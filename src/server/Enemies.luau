-- Enemy construction, AI and hit reactions.
-- Each enemy is a small model driven by a Humanoid for walking, with a LinearVelocity
-- for knockback and juggling. HP lives in attributes so clients can read it directly.

local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Leveling = require(ReplicatedStorage.Shared.Leveling)
local Net = require(script.Parent.Net)
local PlayerState = require(script.Parent.PlayerState)
local Progress = require(script.Parent.Progress)
local Projectiles = require(script.Parent.Projectiles)
local Pickups = require(script.Parent.Pickups)

local Enemies = {}

local CONE_HEIGHT = 16 -- how far above or below the caster a cone spell reaches
local CONE_NEAR = 5
local FORCE = 1e6
local THINK_INTERVAL = 0.12
local ROOT_SIZE = 2.4

-- Finding a way around buildings.
local PATH_AGENT = { AgentRadius = 2.5, AgentHeight = 5, AgentCanJump = false, WaypointSpacing = 6 }
local PATH_REFRESH = 0.9 -- seconds between new routes while the target keeps moving
local WAYPOINT_REACHED = 3.5
local STUCK_TIME = 0.9
local STUCK_DISTANCE = 1.5

local WARNING_COLOR = Color3.fromRGB(255, 120, 40)
local WISP_SHOT_COLOR = Color3.fromRGB(120, 240, 220)
local REFLECT_COLOR = Color3.fromRGB(255, 170, 70)
local HEALTH_COLOR = Color3.fromRGB(120, 255, 130)
local MAGIC_COLOR = Color3.fromRGB(70, 214, 200) -- teal like the MP bar; blue is XP

local records = {}
local rng = Random.new()
local nextAttackAllowed = 0

local worldParams = RaycastParams.new()
worldParams.FilterType = Enum.RaycastFilterType.Include

-- worldFolders: the folders holding solid scenery, one per map.
function Enemies.setWorld(worldFolders)
	worldParams.FilterDescendantsInstances = worldFolders
end

local folder = Instance.new("Folder")
folder.Name = "Enemies"
folder.Parent = Workspace

local function addPart(model, root, name, size, offset, color, material, shape)
	local part = Instance.new("Part")
	part.Name = name
	if shape then
		part.Shape = shape
	end
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CFrame = root.CFrame * offset

	local weld = Instance.new("Weld")
	weld.Part0 = root
	weld.Part1 = part
	weld.C0 = offset
	weld.Parent = part

	part.Parent = model
	return part
end

local function buildBrambling(model, root)
	local moss = Color3.fromRGB(88, 126, 60)
	local bark = Color3.fromRGB(92, 58, 40)
	local glow = Color3.fromRGB(255, 200, 90)

	addPart(model, root, "Body", Vector3.one * 3.6, CFrame.new(0, 0.4, 0), moss, Enum.Material.Grass, Enum.PartType.Ball)
	addPart(model, root, "EyeL", Vector3.one * 0.6, CFrame.new(-0.72, 0.85, -1.5), glow, Enum.Material.Neon, Enum.PartType.Ball)
	addPart(model, root, "EyeR", Vector3.one * 0.6, CFrame.new(0.72, 0.85, -1.5), glow, Enum.Material.Neon, Enum.PartType.Ball)
	addPart(model, root, "FootL", Vector3.new(0.9, 0.7, 1.3), CFrame.new(-0.85, -1.4, -0.1), bark)
	addPart(model, root, "FootR", Vector3.new(0.9, 0.7, 1.3), CFrame.new(0.85, -1.4, -0.1), bark)

	for index = 1, 7 do
		local angle = (index / 7) * math.pi * 2
		local offset = CFrame.Angles(0, angle, 0) * CFrame.new(0, 1.2, -1.45) * CFrame.Angles(math.rad(-40), 0, 0)
		addPart(model, root, "Thorn" .. index, Vector3.new(0.36, 1.3, 0.36), offset, bark, Enum.Material.Wood)
	end
end

local function buildWisp(model, root)
	local iron = Color3.fromRGB(58, 56, 72)
	local flame = Color3.fromRGB(120, 240, 220)

	addPart(model, root, "Core", Vector3.new(1.7, 2.3, 1.7), CFrame.new(0, 0, 0), flame, Enum.Material.Neon)
	addPart(model, root, "Cap", Vector3.new(2.9, 0.5, 2.9), CFrame.new(0, 1.45, 0), iron, Enum.Material.Metal)
	addPart(model, root, "Base", Vector3.new(2.9, 0.5, 2.9), CFrame.new(0, -1.45, 0), iron, Enum.Material.Metal)
	addPart(model, root, "Hook", Vector3.new(0.4, 1.2, 0.4), CFrame.new(0, 2.2, 0), iron, Enum.Material.Metal)

	for x = -1, 1, 2 do
		for z = -1, 1, 2 do
			addPart(model, root, "Post", Vector3.new(0.3, 2.6, 0.3), CFrame.new(x * 1.2, 0, z * 1.2), iron, Enum.Material.Metal)
		end
	end
end

-- Briarheart: a great mound of bramble with an ember for a heart, crowned with thorns.
local function buildBriarheart(model, root)
	local moss = Color3.fromRGB(64, 92, 46)
	local bark = Color3.fromRGB(70, 44, 32)
	local ember = Color3.fromRGB(255, 120, 40)
	local eye = Color3.fromRGB(255, 220, 120)

	addPart(model, root, "Body", Vector3.one * 3.8, CFrame.new(0, 0.5, 0), moss, Enum.Material.Grass, Enum.PartType.Ball)
	addPart(model, root, "Heart", Vector3.one * 1.2, CFrame.new(0, 0.2, -1.55), ember, Enum.Material.Neon, Enum.PartType.Ball)
	addPart(model, root, "EyeL", Vector3.one * 0.5, CFrame.new(-0.75, 1.25, -1.5), eye, Enum.Material.Neon, Enum.PartType.Ball)
	addPart(model, root, "EyeR", Vector3.one * 0.5, CFrame.new(0.75, 1.25, -1.5), eye, Enum.Material.Neon, Enum.PartType.Ball)
	addPart(model, root, "FootL", Vector3.new(1, 0.7, 1.4), CFrame.new(-0.95, -1.4, -0.1), bark)
	addPart(model, root, "FootR", Vector3.new(1, 0.7, 1.4), CFrame.new(0.95, -1.4, -0.1), bark)
	for _, side in { -1, 1 } do
		local arm = CFrame.new(side * 2, 0.2, -0.3) * CFrame.Angles(math.rad(-20), 0, math.rad(side * 25))
		addPart(model, root, "Root", Vector3.new(0.6, 2.4, 0.6), arm, bark, Enum.Material.Wood)
	end
	-- A crown of long thorns round the top, and shorter ones lower down.
	for index = 1, 10 do
		local angle = (index / 10) * math.pi * 2
		local offset = CFrame.Angles(0, angle, 0) * CFrame.new(0, 1.85, -1) * CFrame.Angles(math.rad(-25), 0, 0)
		addPart(model, root, "Crown" .. index, Vector3.new(0.34, 1.8, 0.34), offset, bark, Enum.Material.Wood)
	end
	for index = 1, 8 do
		local angle = (index / 8 + 0.06) * math.pi * 2
		local offset = CFrame.Angles(0, angle, 0) * CFrame.new(0, 0.3, -1.85) * CFrame.Angles(math.rad(-75), 0, 0)
		addPart(model, root, "Thorn" .. index, Vector3.new(0.3, 1.1, 0.3), offset, bark, Enum.Material.Wood)
	end
end

-- The Great Lantern: an iron lantern as big as a cart, with a fire inside and a ring of
-- smaller flames turning round it.
local function buildGreatLantern(model, root)
	local iron = Color3.fromRGB(46, 42, 54)
	local flame = Color3.fromRGB(255, 128, 40)
	local hot = Color3.fromRGB(255, 226, 150)
	local glass = Color3.fromRGB(150, 96, 52)

	addPart(model, root, "Glass", Vector3.new(2.1, 2.3, 2.1), CFrame.new(0, 0, 0), glass, Enum.Material.Glass).Transparency = 0.45
	addPart(model, root, "Core", Vector3.new(1.1, 1.6, 1.1), CFrame.new(0, -0.2, 0), flame, Enum.Material.Neon)
	addPart(model, root, "Heart", Vector3.one * 0.9, CFrame.new(0, 0, 0), hot, Enum.Material.Neon, Enum.PartType.Ball)
	addPart(model, root, "Cap", Vector3.new(3, 0.5, 3), CFrame.new(0, 1.45, 0), iron, Enum.Material.Metal)
	addPart(model, root, "Roof", Vector3.new(2, 0.6, 2), CFrame.new(0, 1.95, 0), iron, Enum.Material.Metal)
	addPart(model, root, "Base", Vector3.new(3, 0.5, 3), CFrame.new(0, -1.45, 0), iron, Enum.Material.Metal)
	addPart(model, root, "Ring", Vector3.new(2.2, 0.35, 0.35), CFrame.new(0, 2.5, 0), iron, Enum.Material.Metal)
	for x = -1, 1, 2 do
		for z = -1, 1, 2 do
			addPart(model, root, "Post", Vector3.new(0.3, 2.6, 0.3), CFrame.new(x * 1.25, 0, z * 1.25), iron, Enum.Material.Metal)
		end
	end
	for index = 1, 6 do
		local angle = (index / 6) * math.pi * 2
		local offset = CFrame.Angles(0, angle, 0) * CFrame.new(0, -0.2, -2.3)
		addPart(model, root, "Flame" .. index, Vector3.one * 0.55, offset, flame, Enum.Material.Neon, Enum.PartType.Ball)
	end
end

local function buildDummy(model, root, accent, hasPost)
	local straw = Color3.fromRGB(196, 164, 104)
	local wood = Color3.fromRGB(104, 72, 48)

	addPart(model, root, "Torso", Vector3.new(2.6, 3, 1.6), CFrame.new(0, 0.5, 0), straw, Enum.Material.Fabric)
	addPart(model, root, "Crossbar", Vector3.new(6, 0.5, 0.5), CFrame.new(0, 1.2, 0), wood, Enum.Material.Wood)
	addPart(model, root, "Head", Vector3.one * 1.9, CFrame.new(0, 2.9, 0), straw, Enum.Material.Fabric, Enum.PartType.Ball)

	local targetOffset = CFrame.new(0, 0.6, -0.86) * CFrame.Angles(0, math.rad(90), 0)
	addPart(model, root, "Target", Vector3.new(0.12, 1.7, 1.7), targetOffset, accent, Enum.Material.Neon, Enum.PartType.Cylinder)

	if hasPost then
		addPart(model, root, "Post", Vector3.new(0.6, 3.6, 0.6), CFrame.new(0, -1.6, 0), wood, Enum.Material.Wood)
		addPart(model, root, "Base", Vector3.new(3, 0.3, 3), CFrame.new(0, -3.45, 0), wood, Enum.Material.Wood)
	else
		local haloOffset = CFrame.new(0, -1.6, 0) * CFrame.Angles(0, 0, math.rad(90))
		addPart(model, root, "Halo", Vector3.new(0.3, 4.4, 4.4), haloOffset, accent, Enum.Material.Neon, Enum.PartType.Cylinder)
	end
end

local function dummyBuilder(accent, hasPost)
	return function(model, root)
		buildDummy(model, root, accent, hasPost)
	end
end

local BUILDERS = {
	Brambling = { build = buildBrambling, hipHeight = 0.6 },
	Wisp = { build = buildWisp, hipHeight = 6 },
	TrainingDummy = { build = dummyBuilder(Color3.fromRGB(230, 70, 60), true), hipHeight = 2.4 },
	HoverDummy = { build = dummyBuilder(Color3.fromRGB(80, 200, 220), false), hipHeight = 14 },
	SparringDummy = { build = dummyBuilder(Color3.fromRGB(255, 150, 40), true), hipHeight = 2.4 },
	SparringWisp = { build = buildWisp, hipHeight = 6 },
	Briarheart = { build = buildBriarheart, hipHeight = 0.6 },
	-- Low enough that an ordinary swing reaches it.
	GreatLantern = { build = buildGreatLantern, hipHeight = 2.2 },
}

-- Bosses think for themselves: Bosses.luau puts a function here for each, called in
-- place of the usual hunting.
Enemies.brains = {}

local function addNameplate(root, text)
	local plate = Instance.new("BillboardGui")
	plate.Size = UDim2.fromOffset(180, 22)
	plate.StudsOffset = Vector3.new(0, 5.4, 0)
	plate.MaxDistance = 80
	plate.Adornee = root
	plate.Parent = root

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 14
	label.TextColor3 = Color3.fromRGB(250, 244, 232)
	label.TextStrokeTransparency = 0.4
	label.Text = text
	label.Parent = plate
end

local function knock(e, velocity, duration, useY)
	e.driver.MaxAxesForce = useY and Vector3.new(FORCE, FORCE, FORCE) or Vector3.new(FORCE, 0, FORCE)
	e.driver.VectorVelocity = velocity
	e.driver.Enabled = true
	e.knockUntil = os.clock() + duration
	e.holdY = nil
	e.drift = Vector3.zero
end

local function stagger(e, duration)
	e.phase = "hunt"
	e.stuckSince = nil -- standing still while stunned is not being stuck
	e.highlight.Enabled = false
	e.staggerUntil = math.max(e.staggerUntil, os.clock() + duration)
	e.humanoid.WalkSpeed = 0
end

local function builderFor(def, kind)
	return BUILDERS[def.Model or kind]
end

-- How far above the ground an enemy's centre rides.
function Enemies.rideHeight(kind)
	local def = Config.Enemies[kind]
	return (builderFor(def, kind).hipHeight + ROOT_SIZE / 2) * (def.Scale or 1)
end

-- options.level: grows HP, damage and XP (see Config.Town.Scaling). Defaults to 1.
-- options.zone: the map it belongs to, "Training", "Town" or "Boss" (the boss arena). It
-- only hunts players there, and in town it finds its way around buildings.
-- options.health, options.power: multiply its HP (and XP and gold), and its damage.
function Enemies.spawn(kind, position, options)
	local def = Config.Enemies[kind]
	local builder = builderFor(def, kind)
	local scale = def.Scale or 1
	local level = options and options.level or 1
	local zone = options and options.zone or "Training"
	local health = options and options.health or 1
	local power = options and options.power or 1
	local scaling = Config.Town.Scaling
	local maxHP = math.round(Leveling.scaled(def.MaxHP, scaling.HealthPerLevel, level) * health)
	local displayName = def.Dummy and def.DisplayName or string.format("%s  Lv %d", def.DisplayName, level)

	local model = Instance.new("Model")
	model.Name = kind

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.one * ROOT_SIZE
	root.Transparency = 1
	root.CFrame = CFrame.new(position)
	root.CollisionGroup = "Enemies"
	root.Parent = model
	model.PrimaryPart = root

	builder.build(model, root)
	if scale ~= 1 then
		model:ScaleTo(scale)
	end
	if def.Dummy then
		addNameplate(root, def.DisplayName)
	end

	local attachment = Instance.new("Attachment")
	attachment.Name = "KnockAttachment"
	attachment.Parent = root

	local driver = Instance.new("LinearVelocity")
	driver.Name = "KnockDriver"
	driver.Attachment0 = attachment
	driver.RelativeTo = Enum.ActuatorRelativeTo.World
	driver.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	driver.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	driver.MaxAxesForce = Vector3.new(FORCE, FORCE, FORCE)
	driver.Enabled = false
	driver.Parent = root

	local highlight = Instance.new("Highlight")
	highlight.FillColor = WARNING_COLOR
	highlight.OutlineColor = WARNING_COLOR
	highlight.FillTransparency = 0.35
	highlight.OutlineTransparency = 0.1
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Enabled = false
	highlight.Parent = model

	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.HipHeight = builder.hipHeight * scale
	humanoid.WalkSpeed = def.WalkSpeed
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = false
	humanoid.Parent = model

	model:SetAttribute("DisplayName", displayName)
	model:SetAttribute("Level", level)
	model:SetAttribute("MaxHP", maxHP)
	model:SetAttribute("HP", maxHP)

	model.Parent = folder
	root:SetNetworkOwner(nil)

	humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)

	CollectionService:AddTag(model, "Enemy")
	if def.Boss then
		CollectionService:AddTag(model, "Boss") -- the interface shows its health bar
	end

	local angle = rng:NextNumber(0, math.pi * 2)
	records[model] = {
		kind = kind,
		def = def,
		model = model,
		root = root,
		humanoid = humanoid,
		driver = driver,
		highlight = highlight,
		level = level,
		zone = zone,
		maxHP = maxHP,
		hp = maxHP,
		damage = math.round(Leveling.scaled(def.Damage or 0, scaling.DamagePerLevel, level) * power),
		xp = math.round(Leveling.scaled(def.XP or 0, scaling.XPPerLevel, level) * health),
		gold = math.round(Leveling.scaled(def.Gold or 0, scaling.GoldPerLevel, level) * health),
		rideHeight = Enemies.rideHeight(kind),
		navigates = zone == "Town",
		waypoints = nil,
		waypointIndex = 1,
		pathBusy = false,
		nextPathAt = 0,
		stuckSince = nil,
		stuckFrom = position,
		detourUntil = 0,
		dead = false,
		phase = "hunt",
		phaseEnd = 0,
		staggerUntil = 0,
		stopUntil = 0,
		knockUntil = 0,
		holdY = nil,
		drift = Vector3.zero,
		nextThink = 0,
		attackReady = os.clock() + rng:NextNumber(0.6, 1.8),
		surround = Vector3.new(math.cos(angle), 0, math.sin(angle)) * 4,
		strikeTarget = nil,
		home = position,
		lastHit = 0,
		brain = Enemies.brains[kind],
		cooldowns = {}, -- a boss's attacks: name -> when it can be chosen again
	}

	Net.Feedback:FireAllClients("EnemySpawned", position)
	return records[model]
end

function Enemies.fromModel(model)
	return records[model]
end

function Enemies.aliveCount()
	local count = 0
	for _ in records do
		count += 1
	end
	return count
end

-- Every living enemy that belongs to one map.
function Enemies.inZone(zone)
	local found = {}
	for _, e in records do
		if e.zone == zone then
			table.insert(found, e)
		end
	end
	return found
end

-- Takes an enemy away quietly: no drops, no XP, no death effect.
function Enemies.remove(e)
	if e.dead then
		return
	end
	e.dead = true
	CollectionService:RemoveTag(e.model, "Enemy")
	records[e.model] = nil
	e.model:Destroy()
end

function Enemies.clearZone(zone)
	for _, e in Enemies.inZone(zone) do
		Enemies.remove(e)
	end
end

function Enemies.liveRoots()
	local roots = {}
	for _, e in records do
		table.insert(roots, e.root)
	end
	return roots
end

function Enemies.within(position, radius)
	local found = {}
	for _, e in records do
		if (e.root.Position - position).Magnitude <= radius then
			table.insert(found, e)
		end
	end
	return found
end

-- Enemies in front of a point: within `range` of it and inside a cone `angle` degrees wide.
function Enemies.inCone(origin, direction, range, angle)
	local forward = Vector3.new(direction.X, 0, direction.Z)
	forward = forward.Magnitude > 0.01 and forward.Unit or Vector3.zAxis
	local minimumDot = math.cos(math.rad(angle / 2))

	local found = {}
	for _, e in records do
		local offset = e.root.Position - origin
		local flat = Vector3.new(offset.X, 0, offset.Z)
		if flat.Magnitude <= range and math.abs(offset.Y) <= CONE_HEIGHT then
			-- Anything right beside the caster counts, whichever side it is on.
			if flat.Magnitude < CONE_NEAR or forward:Dot(flat.Unit) >= minimumDot then
				table.insert(found, e)
			end
		end
	end
	return found
end

-- Freezes an enemy where it is, even in mid-air. Until the time is up it cannot move or
-- attack, and blows hurt it without pushing it.
function Enemies.stop(e, duration)
	if e.dead then
		return
	end
	if e.def.Boss then
		duration *= Config.Bosses.StopTime
	end
	stagger(e, duration)
	e.stopUntil = math.max(e.stopUntil, os.clock() + duration)
	e.knockUntil = 0
	e.holdY = nil
	e.driver.Enabled = false
	e.root.AssemblyLinearVelocity = Vector3.zero
	e.root.Anchored = true
end

-- A health or magic orb that flies to whoever made the kill.
local function dropOrb(position, killer, color, onCollect)
	local function killerRoot()
		local root = PlayerState.rootOf(killer)
		return root
	end

	Projectiles.spawn({
		position = position + Vector3.new(0, 2, 0),
		velocity = Vector3.new(rng:NextNumber(-12, 12), 28, rng:NextNumber(-12, 12)),
		speed = 30,
		accel = 90,
		turnRate = 6,
		color = color,
		size = 0.9,
		lifetime = 5,
		hitRadius = 4,
		homeTo = killerRoot,
		targets = function()
			local root = killerRoot()
			return root and { root } or {}
		end,
		onHit = function()
			onCollect()
			return true
		end,
	})
end

-- hit: the blow that did it, if there was one. A blow with xpBonus (the Scythe Art's
-- sweep) makes the enemy drop that much more XP, in more orbs.
local function kill(e, killer, hit)
	e.dead = true
	e.model:SetAttribute("HP", 0)
	CollectionService:RemoveTag(e.model, "Enemy")
	records[e.model] = nil

	local position = e.root.Position
	Net.Feedback:FireAllClients("EnemyDied", position)

	if e.def.Dummy then
		task.delay(Config.Dummies.RespawnDelay, function()
			Enemies.spawn(e.kind, e.home, { zone = e.zone })
		end)
	elseif killer then
		Progress.addKill(killer)
		-- XP and gold stay on the ground until somebody walks over to them.
		local xp, orbs = e.xp, Config.Drops.XPOrbs
		if hit and hit.xpBonus and xp > 0 then
			xp = math.round(xp * (1 + hit.xpBonus))
			orbs += hit.bonusOrbs or 0
			Net.Feedback:FireClient(killer, "Reaped", position, xp - e.xp)
		end
		Pickups.scatter("XP", position, xp, orbs)
		Pickups.scatter("Gold", position, e.gold, Config.Drops.GoldCoins)
		if rng:NextNumber() < Config.Drops.HealthChance then
			dropOrb(position, killer, HEALTH_COLOR, function()
				PlayerState.heal(killer, Config.Drops.HealthAmount)
			end)
		end
		if rng:NextNumber() < Config.Drops.MagicChance then
			dropOrb(position, killer, MAGIC_COLOR, function()
				PlayerState.addMagic(killer, Config.Drops.MagicAmount)
			end)
		end
	end

	e.model:Destroy()
end

-- hit = { damage, knockback, launch?, slam?, airHold?, stagger, xpBonus?, bonusOrbs? };
-- origin is where the blow came from.
-- The attacker's level raises the damage. Returns the damage actually dealt.
function Enemies.applyHit(e, attacker, hit, origin)
	if e.dead then
		return 0
	end

	local damage = math.round(hit.damage * (attacker and attacker:GetAttribute("Attack") or 1))
	e.lastHit = os.clock()
	e.hp = math.max(0, e.hp - damage)
	e.model:SetAttribute("HP", e.hp)
	if e.hp <= 0 then
		kill(e, attacker, hit)
		return damage
	end

	-- A boss shrugs blows off: it is not stunned or shoved (only a parry staggers it).
	if e.def.Boss then
		return damage
	end

	stagger(e, hit.stagger)
	if os.clock() < e.stopUntil then
		return damage -- frozen in place: hurt, but not moved
	end

	local delta = e.root.Position - origin
	local flat = Vector3.new(delta.X, 0, delta.Z)
	local direction = flat.Magnitude > 0.1 and flat.Unit or Vector3.zAxis
	local shove = direction * (hit.knockback or 0)

	if hit.slam then
		knock(e, shove + Vector3.new(0, -hit.slam, 0), 0.3, true)
	elseif hit.airHold then
		knock(e, shove, hit.airHold, true)
		e.holdY = origin.Y
		e.drift = shove
	elseif hit.launch then
		knock(e, shove + Vector3.new(0, hit.launch, 0), 0.18, true)
	else
		knock(e, shove, 0.14, false)
	end
	return damage
end

-- The living players an enemy of this zone may go after. Players in the boss arena are
-- in town as far as their map goes, but only the arena's enemies can reach them.
function Enemies.targets(zone)
	local roots = {}
	for _, player in Players:GetPlayers() do
		local mode = PlayerState.modeOf(player)
		local inArena = player:GetAttribute("InBoss") == true
		local here = zone == "Boss" and mode == "Town" and inArena or mode == zone and not inArena
		local root = here and PlayerState.rootOf(player) or nil
		if root then
			table.insert(roots, root)
		end
	end
	return roots
end

function Enemies.nearestTarget(position, zone)
	local best, bestDistance = nil, math.huge
	for _, root in Enemies.targets(zone) do
		local distance = (root.Position - position).Magnitude
		if distance < bestDistance then
			best, bestDistance = root, distance
		end
	end
	return best
end

local function sightBlocked(from, to)
	return Workspace:Raycast(from, to - from, worldParams) ~= nil
end

-- A shot from an enemy, from a point in a direction. damage: defaults to the enemy's own.
-- A parried shot turns round and hits the enemy that fired it.
function Enemies.shoot(e, from, direction, damage, color)
	local def = e.def
	Projectiles.spawn({
		position = from,
		velocity = direction * def.ProjectileSpeed,
		color = color or WISP_SHOT_COLOR,
		size = 1.8,
		lifetime = 4,
		hitRadius = 4,
		hitsWorld = true,
		targets = function()
			return Enemies.targets(e.zone)
		end,
		onHit = function(projectile, hitRoot)
			local player = Players:GetPlayerFromCharacter(hitRoot.Parent)
			if not player then
				return true
			end

			local result = PlayerState.damage(player, damage or e.damage, projectile.velocity.Unit)
			if result ~= "parry" then
				return result == "hit" or result == "blocked" or result == "revived"
			end

			-- A parried shot turns around and hunts whoever fired it.
			projectile.part.Color = REFLECT_COLOR
			projectile.speed *= 1.6
			projectile.velocity = -projectile.velocity.Unit * projectile.speed
			projectile.driver.VectorVelocity = projectile.velocity
			projectile.turnRate = 10
			projectile.expires = os.clock() + 3
			projectile.targets = Enemies.liveRoots
			projectile.homeTo = function()
				return not e.dead and e.root or nil
			end
			projectile.onHit = function(reflected, enemyRoot)
				local victim = records[enemyRoot.Parent]
				if victim then
					Enemies.applyHit(victim, player, {
						damage = def.ReflectDamage,
						knockback = 18,
						stagger = 1.2,
					}, reflected.part.Position)
				end
				return true
			end
			return false
		end,
	})
end

local function fireShot(e, targetRoot)
	local from = e.root.Position + e.root.CFrame.LookVector * 2
	Enemies.shoot(e, from, (targetRoot.Position - from).Unit)
end

local function strikeMelee(e, targetRoot)
	local def = e.def
	local look = e.root.CFrame.LookVector
	local forward = Vector3.new(look.X, 0, look.Z).Unit
	knock(e, forward * def.Lunge, 0.16, false)

	task.delay(0.1, function()
		if e.dead or e.phase ~= "recover" or not targetRoot.Parent then
			return
		end
		if (targetRoot.Position - e.root.Position).Magnitude > def.HitRadius then
			return
		end

		local player = Players:GetPlayerFromCharacter(targetRoot.Parent)
		if player then
			local away = targetRoot.Position - e.root.Position
			local flat = Vector3.new(away.X, 0, away.Z)
			local direction = flat.Magnitude > 0.1 and flat.Unit or forward
			if PlayerState.damage(player, e.damage, direction) == "parry" then
				stagger(e, Config.Guard.EnemyStagger)
				knock(e, -direction * 28, 0.16, false)
			end
		end
	end)
end

local function beginWindup(e, targetRoot, flat, now)
	e.phase = "windup"
	e.stuckSince = nil
	e.phaseEnd = now + e.def.Windup
	e.strikeTarget = targetRoot
	e.humanoid.WalkSpeed = 0
	e.highlight.Enabled = true
	nextAttackAllowed = now + Config.Waves.AttackSpacing

	local position = e.root.Position
	e.root.CFrame = CFrame.lookAt(position, position + flat.Unit)
end

local function strike(e, now)
	e.highlight.Enabled = false
	e.phase = "recover"
	e.phaseEnd = now + e.def.Recover
	e.attackReady = e.phaseEnd

	local targetRoot = e.strikeTarget
	if not targetRoot or not targetRoot.Parent then
		return
	end

	if e.def.Ranged then
		fireShot(e, targetRoot)
	else
		strikeMelee(e, targetRoot)
	end
end

-- The ground under a point, or the point itself when there is none close below.
local function groundBelow(position)
	local hit = Workspace:Raycast(position, Vector3.new(0, -40, 0), worldParams)
	return hit and hit.Position or position
end

Enemies.groundBelow = groundBelow

-- Pushes an enemy along for a moment, as its own lunge.
function Enemies.lunge(e, velocity, duration)
	knock(e, velocity, duration, false)
end

-- Stuns an enemy: it stops what it was doing.
function Enemies.stagger(e, duration)
	stagger(e, duration)
end

local function requestPath(e, goal)
	e.pathBusy = true
	task.spawn(function()
		local start = groundBelow(e.root.Position) + Vector3.new(0, 1, 0)
		local path = PathfindingService:CreatePath(PATH_AGENT)
		local ok = pcall(function()
			path:ComputeAsync(start, goal + Vector3.new(0, 1, 0))
		end)
		if ok and path.Status == Enum.PathStatus.Success then
			e.waypoints = path:GetWaypoints()
			e.waypointIndex = 2 -- the first waypoint is where it already stands
		else
			e.waypoints = nil
		end
		e.pathBusy = false
	end)
end

-- Walks toward a goal near a target. In town this goes around buildings and up the ramps;
-- where the way is clear, or no route exists, it heads straight for the goal.
local function approach(e, goal, target, now)
	local humanoid = e.humanoid
	if not e.navigates then
		humanoid:MoveTo(goal)
		return
	end

	local position = e.root.Position
	local feet = position.Y - e.rideHeight
	local targetGround = groundBelow(target)

	-- Notice when walking straight is getting nowhere, and take a detour for a while.
	if not e.stuckSince or (position - e.stuckFrom).Magnitude > STUCK_DISTANCE then
		e.stuckSince = now
		e.stuckFrom = position
	elseif now - e.stuckSince > STUCK_TIME then
		e.stuckSince = now
		e.detourUntil = now + 4
	end

	local needsRoute = now < e.detourUntil
		or math.abs(targetGround.Y - feet) > 4
		or sightBlocked(position, target)

	if not needsRoute then
		e.waypoints = nil
		humanoid:MoveTo(goal)
		return
	end

	if not e.pathBusy and now >= e.nextPathAt then
		e.nextPathAt = now + PATH_REFRESH
		requestPath(e, targetGround)
	end

	local waypoints = e.waypoints
	if waypoints then
		local waypoint = waypoints[e.waypointIndex]
		while waypoint do
			local gap = waypoint.Position - position
			if Vector3.new(gap.X, 0, gap.Z).Magnitude > WAYPOINT_REACHED then
				break
			end
			e.waypointIndex += 1
			waypoint = waypoints[e.waypointIndex]
		end
		if waypoint then
			humanoid:MoveTo(waypoint.Position)
			return
		end
	end

	humanoid:MoveTo(goal)
end

local function hunt(e, now)
	local def = e.def
	if def.Passive then
		return
	end

	local humanoid = e.humanoid
	local position = e.root.Position

	local targetRoot = Enemies.nearestTarget(position, e.zone)
	if not targetRoot then
		humanoid:MoveTo(position)
		return
	end

	humanoid.WalkSpeed = def.WalkSpeed

	local offset = targetRoot.Position - position
	local flat = Vector3.new(offset.X, 0, offset.Z)
	local distance = flat.Magnitude
	if distance < 0.1 then
		return
	end

	local canAttack = now >= e.attackReady and now >= nextAttackAllowed

	if def.Ranged then
		if distance < def.KeepAway then
			humanoid:MoveTo(position - flat.Unit * 14)
		elseif distance > def.Range or (e.navigates and sightBlocked(position, targetRoot.Position)) then
			-- Too far, or a wall is in the way of the shot.
			approach(e, targetRoot.Position, targetRoot.Position, now)
		elseif canAttack then
			beginWindup(e, targetRoot, flat, now)
		else
			humanoid:MoveTo(position)
		end
	elseif distance <= def.Range and math.abs(offset.Y) < 9 then
		e.stuckSince = nil
		if canAttack then
			beginWindup(e, targetRoot, flat, now)
		else
			humanoid:MoveTo(position)
		end
	else
		-- Approach a spot beside the player so a group spreads out instead of stacking.
		local goal = targetRoot.Position
		if distance > 12 then
			goal += e.surround
		end
		approach(e, goal, targetRoot.Position, now)
	end
end

local function resetDummy(e)
	e.lastHit = 0
	e.hp = e.maxHP
	e.model:SetAttribute("HP", e.hp)
	e.model:PivotTo(CFrame.new(e.home))
	e.root.AssemblyLinearVelocity = Vector3.zero
	Net.Feedback:FireAllClients("EnemySpawned", e.home)
end

local function update(e, now)
	if e.def.Dummy and e.lastHit > 0 and now - e.lastHit > Config.Dummies.ResetDelay then
		resetDummy(e)
	end

	if e.stopUntil > 0 then
		if now < e.stopUntil then
			return
		end
		e.stopUntil = 0
		e.root.Anchored = false
		e.root:SetNetworkOwner(nil)
	end

	if e.knockUntil > 0 then
		if now >= e.knockUntil then
			e.knockUntil = 0
			e.holdY = nil
			e.driver.Enabled = false
		elseif e.holdY then
			local rise = math.clamp((e.holdY - e.root.Position.Y) * 12, -50, 60)
			e.driver.VectorVelocity = Vector3.new(e.drift.X, rise, e.drift.Z)
		end
	end

	if now < e.staggerUntil then
		return
	end

	if e.brain then
		e.brain(e, now)
		return
	end

	if e.phase == "windup" then
		if now >= e.phaseEnd then
			strike(e, now)
		end
	elseif e.phase == "recover" then
		if now >= e.phaseEnd then
			e.phase = "hunt"
		end
	elseif now >= e.nextThink then
		e.nextThink = now + THINK_INTERVAL + rng:NextNumber(0, 0.06)
		hunt(e, now)
	end
end

RunService.Heartbeat:Connect(function()
	local now = os.clock()
	for _, e in records do
		update(e, now)
	end
end)

return Enemies
