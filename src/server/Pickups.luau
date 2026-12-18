-- XP orbs and gold coins that stay where they fall. Nothing is earned until a player
-- walks over to them: close by they drift toward you, and touching one collects it.
-- Left alone, they blink and fade.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local PlayerState = require(script.Parent.PlayerState)
local Progress = require(script.Parent.Progress)

local Pickups = {}

local LOOKS = {
	XP = { color = Color3.fromRGB(28, 70, 255), size = 1.3 }, -- a deep blue; neon washes pale colours toward cyan
	Gold = { color = Color3.fromRGB(255, 196, 50), size = 1.05 },
}

local POP_TIME = 0.45 -- the hop from the fallen enemy to where the pickup comes to rest
local POP_HEIGHT = 4
local HOVER = 1.4 -- how far above the ground it rests
local BLINK_TIME = 5 -- seconds of blinking before it fades

local rules = Config.Drops
local rng = Random.new()
local active = {}

local worldParams = RaycastParams.new()
worldParams.FilterType = Enum.RaycastFilterType.Include

local folder = Instance.new("Folder")
folder.Name = "Pickups"
folder.Parent = Workspace

-- worldFolders: the folders holding solid scenery, one per map.
function Pickups.setWorld(worldFolders)
	worldParams.FilterDescendantsInstances = worldFolders
end

-- A spot on the ground a few studs from where the enemy fell, not inside a wall.
local function restingPlace(origin)
	local angle = rng:NextNumber(0, math.pi * 2)
	local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * rng:NextNumber(2, 5.5)
	local wall = Workspace:Raycast(origin, offset, worldParams)
	if wall then
		offset = offset.Unit * math.max(0, wall.Distance - 1)
	end

	local above = origin + offset + Vector3.new(0, 2, 0)
	local ground = Workspace:Raycast(above, Vector3.new(0, -60, 0), worldParams)
	return (ground and ground.Position or origin - Vector3.new(0, 2, 0)) + Vector3.new(0, HOVER, 0)
end

-- kind is "XP" or "Gold".
function Pickups.drop(kind, origin, amount)
	local look = LOOKS[kind]

	local part = Instance.new("Part")
	part.Name = kind
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * look.size
	part.Material = Enum.Material.Neon
	part.Color = look.color
	part.CFrame = CFrame.new(origin)
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false

	local center = Instance.new("Attachment")
	center.Parent = part

	-- Holds the pickup in the air and moves it; gravity never gets a say.
	local driver = Instance.new("LinearVelocity")
	driver.Attachment0 = center
	driver.RelativeTo = Enum.ActuatorRelativeTo.World
	driver.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	driver.MaxForce = 1e6
	driver.VectorVelocity = Vector3.zero
	driver.Parent = part

	local light = Instance.new("PointLight")
	light.Color = look.color
	light.Range = 7
	light.Brightness = 1.5
	light.Parent = part

	part.Parent = folder
	part:SetNetworkOwner(nil)

	local now = os.clock()
	table.insert(active, {
		part = part,
		driver = driver,
		kind = kind,
		amount = amount,
		origin = origin,
		rest = restingPlace(origin),
		born = now,
		expires = now + rules.PickupLifetime,
	})
end

-- Splits a total across several pickups, so a kill scatters a handful.
function Pickups.scatter(kind, origin, total, pieces)
	if total <= 0 then
		return
	end
	pieces = math.clamp(pieces, 1, total)
	local share = math.floor(total / pieces)
	for index = 1, pieces do
		-- The last one carries whatever the division left over.
		Pickups.drop(kind, origin, index == pieces and total - share * (pieces - 1) or share)
	end
end

function Pickups.count(kind)
	local found = 0
	for _, pickup in active do
		if not kind or pickup.kind == kind then
			found += 1
		end
	end
	return found
end

-- How much XP (or gold) is lying on the ground in all. For testing.
function Pickups.total(kind)
	local sum = 0
	for _, pickup in active do
		if pickup.kind == kind then
			sum += pickup.amount
		end
	end
	return sum
end

function Pickups.clear()
	for _, pickup in active do
		pickup.part:Destroy()
	end
	table.clear(active)
end

local function collect(pickup, player)
	if pickup.kind == "XP" then
		Progress.addXP(player, pickup.amount)
	else
		Progress.addGold(player, pickup.amount)
	end
end

-- The nearest living player in town, and how far away they are.
local function nearestCollector(position, roots)
	local best, bestDistance = nil, math.huge
	for _, root in roots do
		local distance = (root.Position - position).Magnitude
		if distance < bestDistance then
			best, bestDistance = root, distance
		end
	end
	return best, bestDistance
end

-- Returns true when the pickup is finished.
local function step(pickup, now, roots)
	local part = pickup.part
	if now >= pickup.expires or not part.Parent then
		return true
	end

	local position = part.Position
	local age = now - pickup.born

	if age < POP_TIME then
		-- The hop: a straight line to the resting place with an arc on top.
		local progress = age / POP_TIME
		local travel = (pickup.rest - pickup.origin) / POP_TIME
		local arc = math.cos(progress * math.pi) * math.pi * POP_HEIGHT / POP_TIME
		pickup.driver.VectorVelocity = travel + Vector3.new(0, arc, 0)
		return false
	end

	local root, distance = nearestCollector(position, roots)
	if root and distance <= rules.PickupRadius then
		local player = Players:GetPlayerFromCharacter(root.Parent)
		if player then
			collect(pickup, player)
			return true
		end
	end

	if root and distance <= rules.MagnetRadius then
		local speed = 24 + (rules.MagnetRadius - distance) * 9
		pickup.driver.VectorVelocity = (root.Position - position).Unit * speed
	else
		-- Settle at the resting place, or drift back to it if a player walked away.
		local back = pickup.rest - position
		pickup.driver.VectorVelocity = back.Magnitude > 0.2 and back * 6 or Vector3.zero
	end

	local fading = pickup.expires - now < BLINK_TIME and math.floor(now * 6) % 2 == 0
	local transparency = fading and 0.75 or 0
	if part.Transparency ~= transparency then
		part.Transparency = transparency
	end
	return false
end

RunService.Heartbeat:Connect(function()
	if #active == 0 then
		return
	end
	local now = os.clock()
	local roots = PlayerState.liveRoots("Town")
	for index = #active, 1, -1 do
		local pickup = active[index]
		if step(pickup, now, roots) then
			pickup.part:Destroy()
			table.remove(active, index)
		end
	end
end)

return Pickups
