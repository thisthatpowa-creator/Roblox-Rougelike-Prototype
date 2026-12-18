-- Item chests that turn up around the town during a run. Walk up to one and press E to
-- open it.
--
-- A chest offers a choice of a few items the player does not have yet; the one they pick
-- goes into their inventory (see Inventory.luau). While the choice is on screen nothing
-- can hurt them. (Gold comes from the boxes in Boxes.luau.)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(script.Parent.Net)
local PlayerState = require(script.Parent.PlayerState)
local Pickups = require(script.Parent.Pickups)
local Inventory = require(script.Parent.Inventory)

local Chests = {}

local LOOKS = {
	Item = {
		name = "Item Chest",
		scale = 1.3,
		body = Color3.fromRGB(52, 62, 132),
		lid = Color3.fromRGB(70, 84, 170),
		trim = Color3.fromRGB(214, 224, 255),
		glow = Color3.fromRGB(120, 170, 255),
	},
}

local CHECK_INTERVAL = 0.5
local REACH = 20 -- how close the server needs a player to be before it believes the prompt
local OPEN_ANGLE = math.rad(100)
local LINGER = 2.5 -- seconds an opened chest stays before it is cleared away

local rules = Config.Chests
local rng = Random.new()
local points = {}
local active = {} -- chests waiting to be opened
local choosing = {} -- player -> the item ids their open chest is offering
local nextAt = 0
local lastStep = 0

local folder = Instance.new("Folder")
folder.Name = "Chests"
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

-- position: the point on the ground the chest stands on.
local function build(kind, position)
	local look = LOOKS[kind]
	local s = look.scale
	local base = CFrame.new(position) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)

	local model = Instance.new("Model")
	model.Name = kind .. "Chest"

	local body = block(model, "Body", Vector3.new(4.6, 2.4, 3) * s, base * CFrame.new(0, 1.2 * s, 0), look.body, Enum.Material.WoodPlanks)
	for _, x in { -1.5, 1.5 } do
		block(model, "Band", Vector3.new(0.5, 2.5, 3.1) * s, base * CFrame.new(x * s, 1.2 * s, 0), look.trim, Enum.Material.Metal)
	end
	block(model, "Lock", Vector3.new(0.8, 0.9, 0.3) * s, base * CFrame.new(0, 2.1 * s, -1.6 * s), look.glow, Enum.Material.Neon)

	-- The lid turns about its back edge when the chest is opened.
	local hinge = base * CFrame.new(0, 2.4 * s, 1.5 * s)
	local lidOffset = CFrame.new(0, 0.55 * s, -1.5 * s)
	local lid = block(model, "Lid", Vector3.new(4.6, 1.1, 3) * s, hinge * lidOffset, look.lid, Enum.Material.WoodPlanks)

	-- A column of light, so a chest can be seen from across the town.
	local beam = block(model, "Beam", Vector3.new(80, 0.8, 0.8), CFrame.new(position + Vector3.new(0, 43, 0)) * CFrame.Angles(0, 0, math.rad(90)), look.glow, Enum.Material.Neon)
	beam.Shape = Enum.PartType.Cylinder
	beam.Transparency = 0.6
	beam.CastShadow = false

	local light = Instance.new("PointLight")
	light.Color = look.glow
	light.Range = 18
	light.Brightness = 2
	light.Parent = body

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ChestPrompt"
	prompt.ObjectText = look.name
	prompt.ActionText = "Open"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 13
	prompt.RequiresLineOfSight = false
	prompt.Parent = body

	model.PrimaryPart = body
	model.Parent = folder

	return {
		kind = kind,
		model = model,
		lid = lid,
		beam = beam,
		prompt = prompt,
		hinge = hinge,
		lidOffset = lidOffset,
		position = position,
		expires = os.clock() + rules.Lifetime,
		opened = false,
	}
end

local function spill(chest, player, amount, coins)
	Pickups.scatter("Gold", chest.position + Vector3.new(0, 3.5, 0), amount, coins)
	Net.Feedback:FireClient(player, "ChestOpened", chest.position, "Gold", amount)
end

local function forgetChest(chest)
	local index = table.find(active, chest)
	if index then
		table.remove(active, index)
	end
end

-- Opens a chest for a player. Returns true if it opened.
local function open(chest, player)
	if chest.opened or choosing[player] or PlayerState.modeOf(player) ~= "Town" then
		return false
	end
	local root = PlayerState.rootOf(player)
	if not root or (root.Position - chest.position).Magnitude > REACH then
		return false
	end

	chest.opened = true
	chest.prompt.Enabled = false
	chest.lid.CFrame = chest.hinge * CFrame.Angles(OPEN_ANGLE, 0, 0) * chest.lidOffset
	chest.beam:Destroy()
	forgetChest(chest)

	local ids = Inventory.offer(player, rules.Choices)
	if #ids > 0 then
		choosing[player] = ids
		PlayerState.setSafe(player, true)
		Net.Feedback:FireClient(player, "ChestOpened", chest.position, "Item")
		Net.Feedback:FireClient(player, "ChestChoice", ids)
	else
		spill(chest, player, rules.GoldIfNothingLeft, 6)
	end

	task.delay(LINGER, function()
		chest.model:Destroy()
	end)
	return true
end

local function place(kind, position)
	local chest = build(kind, position)
	chest.prompt.Triggered:Connect(function(player)
		open(chest, player)
	end)
	table.insert(active, chest)
	return chest
end

-- The ground under a point, so a chest never floats or sinks.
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
				table.insert(found, { player = player, root = root })
			end
		end
	end
	return found
end

-- A spot with no chest on it already and nobody standing close by.
local function choosePoint(fighting)
	local free = {}
	for index, point in points do
		local clear = true
		for _, chest in active do
			if chest.point == index then
				clear = false
			end
		end
		for _, entry in fighting do
			if (entry.root.Position - point).Magnitude < rules.MinDistance then
				clear = false
			end
		end
		if clear then
			table.insert(free, index)
		end
	end
	return #free > 0 and free[rng:NextInteger(1, #free)] or nil
end

local function someoneNeedsItems(fighting)
	for _, entry in fighting do
		if not Inventory.complete(entry.player) then
			return true
		end
	end
	return false
end

local function step(now)
	local dt = now - lastStep
	lastStep = now

	local fighting = fighters()
	if #fighting == 0 then
		-- Nobody is out in the town (they are in the shop, or gone), so the clocks rest.
		nextAt += dt
		for _, chest in active do
			chest.expires += dt
		end
		return
	end

	for index = #active, 1, -1 do
		local chest = active[index]
		if now >= chest.expires then
			table.remove(active, index)
			chest.model:Destroy()
		end
	end

	if now < nextAt or #active >= rules.MaxAtOnce then
		return
	end
	nextAt = now + rng:NextNumber(rules.Interval[1], rules.Interval[2])

	-- With every item found, there is nothing left for a chest to hold.
	local index = someoneNeedsItems(fighting) and choosePoint(fighting) or nil
	if not index then
		return
	end

	local spot = points[index] + Vector3.new(rng:NextNumber(-3, 3), 0, rng:NextNumber(-3, 3))
	local chest = place("Item", groundAt(spot))
	chest.point = index
	for _, entry in fighting do
		Net.Feedback:FireClient(entry.player, "ChestAppeared", chest.position, chest.kind)
	end
end

-- Clears every chest away and starts the wait for the first one again. Called when a
-- new run starts in an empty town.
function Chests.reset()
	for _, chest in active do
		chest.model:Destroy()
	end
	table.clear(active)
	nextAt = os.clock() + rules.FirstDelay
end

-- Drops whatever choice a player had open: they died, left, or started again.
function Chests.forget(player)
	if choosing[player] then
		choosing[player] = nil
		PlayerState.setSafe(player, false)
	end
end

function Chests.count(kind)
	local found = 0
	for _, chest in active do
		if not kind or chest.kind == kind then
			found += 1
		end
	end
	return found
end

-- Whether a chest is standing at a spawn point, so a box is not put on top of it.
function Chests.at(index)
	for _, chest in active do
		if chest.point == index then
			return true
		end
	end
	return false
end

-- For testing: puts a chest of the given kind a few studs in front of a player.
function Chests.placeNear(player, kind, distance)
	local root = PlayerState.rootOf(player)
	if not root or not LOOKS[kind] then
		return nil
	end
	local look = root.CFrame.LookVector
	local spot = root.Position + Vector3.new(look.X, 0, look.Z).Unit * distance
	return place(kind, groundAt(spot)).position
end

-- For testing: opens the closest chest exactly as its prompt would.
function Chests.openNearest(player)
	local root = PlayerState.rootOf(player)
	local best, bestDistance = nil, math.huge
	for _, chest in active do
		local distance = root and (root.Position - chest.position).Magnitude or math.huge
		if distance < bestDistance then
			best, bestDistance = chest, distance
		end
	end
	return best ~= nil and open(best, player)
end

-- spawnPoints: places a chest may appear. worldFolders: the solid scenery, for finding the ground.
function Chests.start(spawnPoints, worldFolders)
	points = spawnPoints
	worldParams.FilterDescendantsInstances = worldFolders
	lastStep = os.clock()
	nextAt = lastStep + rules.FirstDelay

	Net.Action.OnServerEvent:Connect(function(player, kind, id)
		if kind ~= "PickGear" then
			return
		end
		local ids = choosing[player]
		if not ids or typeof(id) ~= "string" or not table.find(ids, id) then
			return
		end
		choosing[player] = nil
		PlayerState.setSafe(player, false, rules.ChoiceGrace)
		local granted, equipped = Inventory.grant(player, id)
		if granted then
			Net.Feedback:FireClient(player, "GearGained", id, equipped)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(CHECK_INTERVAL)
			step(os.clock())
		end
	end)
end

return Chests
