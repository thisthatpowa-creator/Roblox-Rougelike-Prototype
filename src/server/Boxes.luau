-- Boxes of gold that turn up around the town during a run. Any attack breaks one open:
-- a swing, the Lance or Scythe, or a spell that covers an area. Its gold spills out as
-- coins, which are picked up by walking over them like any others.
--
-- Each box is tagged "Breakable". The client looks for that tag when it works out what a
-- swing hit, and reports the box along with any enemies (see Combat.luau).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(script.Parent.Net)
local PlayerState = require(script.Parent.PlayerState)
local Pickups = require(script.Parent.Pickups)
local Chests = require(script.Parent.Chests)

local Boxes = {}

local TAG = "Breakable"
local CHECK_INTERVAL = 0.5
local SIZE = 3.4
local CONE_HEIGHT = 12 -- how far above or below the caster a cone spell still reaches a box
local WOOD = Color3.fromRGB(184, 132, 78)
local PLANK = Color3.fromRGB(128, 86, 50)
local BAND = Color3.fromRGB(255, 200, 70)

local rules = Config.Boxes
local rng = Random.new()
local points = {}
local active = {} -- model -> box
local nextAt = 0
local lastStep = 0

local folder = Instance.new("Folder")
folder.Name = "Boxes"
folder.Parent = Workspace

local worldParams = RaycastParams.new()
worldParams.FilterType = Enum.RaycastFilterType.Include

local function block(model, name, size, cframe, color, material)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = model
	return part
end

-- position: the point on the ground the box stands on.
local function build(position)
	local base = CFrame.new(position) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	local middle = base * CFrame.new(0, SIZE / 2, 0)
	local half = SIZE / 2

	local model = Instance.new("Model")
	model.Name = "GoldBox"

	local body = block(model, "Body", Vector3.one * SIZE, middle, WOOD, Enum.Material.WoodPlanks)
	-- A frame of darker planks along the upright edges, and round the top and bottom.
	for _, x in { -half, half } do
		for _, z in { -half, half } do
			block(model, "Post", Vector3.new(0.5, SIZE + 0.2, 0.5), middle * CFrame.new(x, 0, z), PLANK, Enum.Material.Wood)
		end
	end
	for _, y in { -half, half } do
		block(model, "Rim", Vector3.new(SIZE + 0.3, 0.4, SIZE + 0.3), middle * CFrame.new(0, y, 0), PLANK, Enum.Material.Wood)
	end
	-- A glowing gold band and a coin mark on the lid, so it reads as worth breaking even
	-- in the shade of a wall.
	block(model, "Band", Vector3.new(SIZE + 0.16, 0.8, SIZE + 0.16), middle, BAND, Enum.Material.Neon).CastShadow = false
	local coin = block(model, "Coin", Vector3.new(0.2, 1.6, 1.6), middle * CFrame.new(0, half + 0.25, 0) * CFrame.Angles(0, 0, math.rad(90)), BAND, Enum.Material.Neon)
	coin.Shape = Enum.PartType.Cylinder
	coin.CastShadow = false

	local light = Instance.new("PointLight")
	light.Color = BAND
	light.Range = 16
	light.Brightness = 2
	light.Parent = body

	model.PrimaryPart = body
	CollectionService:AddTag(model, TAG)
	model.Parent = folder

	local box = { model = model, position = position, middle = middle.Position }
	active[model] = box
	return box
end

local function rollGold()
	local total = 0
	for _, prize in rules.Gold do
		total += prize.Chance
	end
	local roll = rng:NextNumber(0, total)
	for _, prize in rules.Gold do
		roll -= prize.Chance
		if roll <= 0 then
			return prize
		end
	end
	return rules.Gold[1]
end

-- The box a reported hit landed on, or nil.
function Boxes.fromModel(model)
	return active[model]
end

-- Breaks a box open for a player. Returns the gold it held.
function Boxes.smash(box, player)
	if not active[box.model] then
		return 0
	end
	active[box.model] = nil
	CollectionService:RemoveTag(box.model, TAG)
	box.model:Destroy()

	local prize = rollGold()
	Pickups.scatter("Gold", box.middle + Vector3.new(0, 1.5, 0), prize.Amount, prize.Coins)
	Net.Feedback:FireAllClients("BoxBroken", box.middle, prize.Amount, player)
	return prize.Amount
end

-- Breaks every box within reach of a point: for spells that cover an area.
function Boxes.smashWithin(player, position, radius)
	for _, box in active do
		if (box.middle - position).Magnitude <= radius then
			Boxes.smash(box, player)
		end
	end
end

-- Breaks every box in front of a point: within `range` of it, inside a cone `angle` degrees wide.
function Boxes.smashInCone(player, origin, direction, range, angle)
	local forward = Vector3.new(direction.X, 0, direction.Z)
	forward = forward.Magnitude > 0.01 and forward.Unit or Vector3.zAxis
	local minimumDot = math.cos(math.rad(angle / 2))

	for _, box in active do
		local offset = box.middle - origin
		local flat = Vector3.new(offset.X, 0, offset.Z)
		local inReach = flat.Magnitude <= range and math.abs(offset.Y) <= CONE_HEIGHT
		if inReach and (flat.Magnitude < 3 or forward:Dot(flat.Unit) >= minimumDot) then
			Boxes.smash(box, player)
		end
	end
end

-- The ground under a point, so a box never floats or sinks.
local function groundAt(position)
	local hit = Workspace:Raycast(position + Vector3.new(0, 8, 0), Vector3.new(0, -24, 0), worldParams)
	return hit and hit.Position or position
end

-- Living players in town who are not in the shop yard or the boss arena.
local function fighters()
	local found = {}
	for _, player in Players:GetPlayers() do
		local away = player:GetAttribute("InShop") == true or player:GetAttribute("InBoss") == true
		if PlayerState.modeOf(player) == "Town" and not away then
			local root = PlayerState.rootOf(player)
			if root then
				table.insert(found, root)
			end
		end
	end
	return found
end

function Boxes.count()
	local found = 0
	for _ in active do
		found += 1
	end
	return found
end

-- A spawn point with no box or chest on it and nobody standing close by.
local function choosePoint(fighting)
	local free = {}
	for index, point in points do
		local clear = not Chests.at(index)
		for _, box in active do
			if box.point == index then
				clear = false
			end
		end
		for _, root in fighting do
			if (root.Position - point).Magnitude < rules.MinDistance then
				clear = false
			end
		end
		if clear then
			table.insert(free, index)
		end
	end
	return #free > 0 and free[rng:NextInteger(1, #free)] or nil
end

local function step(now)
	local dt = now - lastStep
	lastStep = now

	local fighting = fighters()
	if #fighting == 0 then
		nextAt += dt -- nobody is out in the town, so the clock rests
		return
	end
	if now < nextAt or Boxes.count() >= rules.MaxAtOnce then
		return
	end
	nextAt = now + rng:NextNumber(rules.Interval[1], rules.Interval[2])

	local index = choosePoint(fighting)
	if index then
		local spot = points[index] + Vector3.new(rng:NextNumber(-4, 4), 0, rng:NextNumber(-4, 4))
		build(groundAt(spot)).point = index
	end
end

-- Clears every box away and starts the wait for the first one again. Called when a new
-- run starts in an empty town.
function Boxes.reset()
	for model in active do
		model:Destroy()
	end
	table.clear(active)
	nextAt = os.clock() + rules.FirstDelay
end

-- For testing: how many times each gold amount comes up in `count` rolls, as text.
function Boxes.sampleGold(count)
	local tally = {}
	for _ = 1, count do
		local amount = rollGold().Amount
		tally[amount] = (tally[amount] or 0) + 1
	end
	local parts = {}
	for _, prize in rules.Gold do
		table.insert(parts, string.format("%d gold %.1f%%", prize.Amount, (tally[prize.Amount] or 0) / count * 100))
	end
	return table.concat(parts, ", ")
end

-- For testing: puts a box a few studs in front of a player. Returns where it stands.
function Boxes.placeNear(player, distance)
	local root = PlayerState.rootOf(player)
	if not root then
		return nil
	end
	local look = root.CFrame.LookVector
	local spot = root.Position + Vector3.new(look.X, 0, look.Z).Unit * distance
	return build(groundAt(spot)).position
end

-- spawnPoints: places a box may appear. worldFolders: the solid scenery, for finding the ground.
function Boxes.start(spawnPoints, worldFolders)
	points = spawnPoints
	worldParams.FilterDescendantsInstances = worldFolders
	lastStep = os.clock()
	nextAt = lastStep + rules.FirstDelay

	task.spawn(function()
		while true do
			task.wait(CHECK_INTERVAL)
			step(os.clock())
		end
	end)
end

return Boxes
