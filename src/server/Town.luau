-- Builds Kindlewick Town at runtime: a compact hub of small districts joined by short
-- passages, with slopes, a sunken canal and rooftops to climb and glide between.
--
-- Everything is placed in town coordinates (+X east, +Z south, the square's paving at
-- height 0) and shifted by Config.Town.Origin, so the whole town can be moved in one edit.
--
--                    Millcrest (high ground, the mill)      The Overlook
--        Coopers' Yard -- Tinker's Alley -- Hearth Square -- Quayside -- Sluice Canal
--                                            Gate Road ------ Wharf Lane ----'

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local Town = {}

local ORIGIN = Config.Town.Origin

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local PLASTER = { rgb(240, 226, 196), rgb(232, 206, 170), rgb(216, 196, 178), rgb(228, 216, 206), rgb(206, 198, 172) }
local ROOFS = { rgb(58, 112, 128), rgb(160, 74, 58), rgb(84, 94, 126), rgb(124, 82, 112) }
local CLOTH = { rgb(206, 74, 62), rgb(66, 142, 170), rgb(236, 180, 70), rgb(116, 162, 92) }
local TIMBER = rgb(92, 62, 44)
local WOOD = rgb(146, 104, 66)
local STONE = rgb(160, 150, 138)
local DARK_STONE = rgb(108, 100, 100)
local COBBLE = rgb(150, 138, 126)
local PAVING = rgb(206, 188, 154)
local DIRT = rgb(176, 150, 110)
local GRASS = rgb(112, 152, 84)
local LEAF = rgb(86, 140, 72)
local WATER = rgb(64, 150, 196)
local IRON = rgb(58, 56, 66)
local GLOW = rgb(255, 214, 140)
local WINDOW_LIGHT = rgb(214, 160, 92) -- dimmer than the lamps, so a wall of windows does not glare
local WALL = rgb(178, 168, 154)
local DARK_GLASS = rgb(72, 92, 122)
local EMBER = rgb(255, 150, 60)
local SAVE_BLUE = rgb(90, 170, 255)
local HAY = rgb(226, 196, 104)

-- Where enemies may appear: { x, ground height, z }.
local SPAWN_POINTS = {
	{ -36, 0, -40 }, { 36, 0, -40 }, { -36, 0, 40 }, { 36, 0, 40 }, { 0, 0, -44 },
	{ 0, 0, 100 }, { -38, 0, 146 }, { 38, 0, 146 }, { 96, 0, 148 },
	{ -90, 0, 0 }, { -150, 0, -22 }, { -150, 0, 24 }, { -182, 0, -4 },
	{ -180, 14, -150 }, { -120, 14, -170 }, { -50, 14, -158 }, { 50, 14, -158 }, { 0, 14, -150 },
	{ 150, 14, -180 }, { 140, 14, -100 },
	{ 98, 0, -44 }, { 98, 0, 44 },
	{ 134, -8, -22 }, { 134, -8, 24 }, { 128, -8, 62 },
	{ 181, -8, -30 }, { 181, -8, 30 },
}

-- { x0, x1, z0, z1 } is the footprint. faces lists the sides (n, s, e, w) that get windows,
-- door is the side with the entrance, and span limits both to part of that side.
local BUILDINGS = {
	-- North of the square, either side of Chandlers' Rise
	{ -60, -16, -86, -60, h = 21, roof = "gable", ridge = "x", faces = "se", door = "s" },
	{ -60, -16, -130, -86, h = 19, roof = "flat" },
	{ 16, 60, -86, -60, h = 23, roof = "gable", ridge = "x", faces = "sw", door = "s" },
	{ 16, 60, -130, -86, h = 18, roof = "flat" },
	{ 60, 112, -130, -70, h = 25, roof = "gable", ridge = "x", faces = "s", span = { 84, 112 } },
	-- West of the square and along Tinker's Alley
	{ -100, -60, -60, -10, h = 18, roof = "flat", faces = "es", door = "e" },
	{ -100, -60, 10, 60, h = 22, roof = "gable", ridge = "z", faces = "en", door = "e" },
	{ -120, -100, -60, -10, h = 24, roof = "gable", ridge = "z", faces = "sw" },
	{ -120, -100, 10, 60, h = 16, roof = "flat", faces = "nw" },
	-- Between the alley, the yard and Millcrest
	{ -120, -60, -130, -60, h = 24, roof = "gable", ridge = "z" },
	{ -170, -120, -130, -90, h = 17, roof = "flat" },
	{ -170, -120, -90, -50, h = 20, roof = "gable", ridge = "x", faces = "s", door = "s" },
	{ -205, -190, -130, -50, h = 22, roof = "flat" },
	-- South of the yard and the far south-west
	{ -205, -160, 50, 100, h = 20, roof = "gable", ridge = "x", faces = "n", door = "n" },
	{ -160, -120, 50, 100, h = 16, roof = "flat", faces = "n" },
	{ -120, -60, 60, 130, h = 21, roof = "gable", ridge = "z" },
	{ -205, -120, 100, 130, h = 15, roof = "flat" },
	{ -130, -60, 130, 175, h = 22, roof = "gable", ridge = "z", faces = "e", door = "e", span = { 130, 154 } },
	{ -205, -130, 130, 175, h = 17, roof = "flat" },
	-- Gate Road
	{ -60, -18, 60, 95, h = 19, roof = "gable", ridge = "x", faces = "ne", door = "n" },
	{ -60, -18, 95, 130, h = 16, roof = "flat", faces = "es", door = "e" },
	{ 18, 60, 60, 95, h = 17, roof = "flat", faces = "nw", door = "n" },
	{ 18, 60, 95, 130, h = 22, roof = "gable", ridge = "z", faces = "ws", door = "w" },
	-- East of the square, with the arch between them
	{ 60, 84, -70, -14, h = 21, roof = "gable", ridge = "z", faces = "we", door = "w" },
	{ 60, 84, 14, 70, h = 18, roof = "flat", faces = "we", door = "w" },
	{ 60, 84, -14, 14, base = 12, h = 11, roof = "gable", ridge = "z", faces = "we" },
	-- Quayside, the canal and Wharf Lane
	{ 60, 112, 70, 136, h = 20, roof = "gable", ridge = "x", faces = "ns", door = "n", span = { 84, 112 } },
	{ 60, 144, 160, 175, h = 18, roof = "flat", faces = "n" },
	{ 144, 205, 130, 175, h = 22, roof = "gable", ridge = "z", faces = "w", door = "w", span = { 130, 160 } },
	{ 144, 205, 70, 130, base = -8, h = 28, roof = "flat", faces = "n", span = { 144, 190 } },
	{ 190, 205, -70, -25, base = -8, h = 24, roof = "gable", ridge = "z", faces = "w", door = "w" },
	{ 190, 205, -25, 20, base = -8, h = 29, roof = "flat", faces = "w", door = "w" },
	{ 190, 205, 20, 70, base = -8, h = 22, roof = "gable", ridge = "z", faces = "w", door = "w" },
	-- Millcrest cottages
	{ -140, -100, -222, -198, base = 14, h = 13, roof = "gable", ridge = "x", faces = "s", door = "s" },
	{ 70, 115, -222, -196, base = 14, h = 15, roof = "gable", ridge = "x", faces = "s", door = "s" },
}

local folder = nil
local shift = Vector3.zero -- moves everything being built; the shop yard uses it
local rng = Random.new(11) -- a fixed seed, so the town looks the same every time

-- Part helpers -------------------------------------------------------------------------

local function at(x, y, z)
	return ORIGIN + shift + Vector3.new(x, y, z)
end

local function finish(part, name, color, material)
	part.Name = name
	part.Color = color
	part.Material = material or Enum.Material.Plaster
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = folder
	return part
end

-- A block given by its extents rather than its centre, which keeps neighbours lined up.
local function box(name, x0, x1, y0, y1, z0, z1, color, material)
	local part = Instance.new("Part")
	part.Size = Vector3.new(x1 - x0, y1 - y0, z1 - z0)
	part.Position = at((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
	return finish(part, name, color, material)
end

-- Decoration only: nothing bumps into it and spells pass through.
local function ghost(part)
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	return part
end

local function detail(name, x0, x1, y0, y1, z0, z1, color, material)
	local part = ghost(box(name, x0, x1, y0, y1, z0, z1, color, material))
	part.CastShadow = false
	return part
end

-- A solid slope. rise is the compass direction in which it climbs.
local RISE_YAW = { s = 0, n = math.pi, e = math.pi / 2, w = -math.pi / 2 }

local function ramp(name, x0, x1, z0, z1, yLow, yHigh, rise, color, material)
	local sideways = rise == "e" or rise == "w"
	local wedge = Instance.new("WedgePart")
	wedge.Size = Vector3.new(sideways and z1 - z0 or x1 - x0, yHigh - yLow, sideways and x1 - x0 or z1 - z0)
	wedge.CFrame = CFrame.new(at((x0 + x1) / 2, (yLow + yHigh) / 2, (z0 + z1) / 2)) * CFrame.Angles(0, RISE_YAW[rise], 0)
	return finish(wedge, name, color, material)
end

-- An upright cylinder.
local function disc(name, x, z, y0, y1, radius, color, material)
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Cylinder
	part.Size = Vector3.new(y1 - y0, radius * 2, radius * 2)
	part.CFrame = CFrame.new(at(x, (y0 + y1) / 2, z)) * CFrame.Angles(0, 0, math.rad(90))
	return finish(part, name, color, material)
end

local function ball(name, x, y, z, diameter, color, material)
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * diameter
	part.Position = at(x, y, z)
	return finish(part, name, color, material)
end

local function glow(part, range, color)
	local light = Instance.new("PointLight")
	light.Color = color or GLOW
	light.Range = range
	light.Brightness = 1.4
	light.Parent = part
end

local function pick(list)
	return list[rng:NextInteger(1, #list)]
end

-- Buildings ----------------------------------------------------------------------------

local function gableRoof(x0, x1, z0, z1, top, ridge, color)
	local over = 1.6
	local material = Enum.Material.Slate
	if ridge == "x" then
		local middle = (z0 + z1) / 2
		local rise = math.clamp((z1 - z0) * 0.3, 6, 12)
		ramp("Roof", x0 - over, x1 + over, z0 - over, middle, top, top + rise, "s", color, material)
		ramp("Roof", x0 - over, x1 + over, middle, z1 + over, top, top + rise, "n", color, material)
		box("Ridge", x0 - over, x1 + over, top + rise - 0.4, top + rise + 0.5, middle - 0.6, middle + 0.6, TIMBER, Enum.Material.Wood)
		return rise
	end

	local middle = (x0 + x1) / 2
	local rise = math.clamp((x1 - x0) * 0.3, 6, 12)
	ramp("Roof", x0 - over, middle, z0 - over, z1 + over, top, top + rise, "e", color, material)
	ramp("Roof", middle, x1 + over, z0 - over, z1 + over, top, top + rise, "w", color, material)
	box("Ridge", middle - 0.6, middle + 0.6, top + rise - 0.4, top + rise + 0.5, z0 - over, z1 + over, TIMBER, Enum.Material.Wood)
	return rise
end

-- Puts a slab on one side of a building: width along the wall, sticking out by `out`.
local function onFace(make, b, side, along, y0, y1, width, out, name, color, material)
	local half = width / 2
	if side == "s" then
		return make(name, along - half, along + half, y0, y1, b.z1 - 0.2, b.z1 + out, color, material)
	elseif side == "n" then
		return make(name, along - half, along + half, y0, y1, b.z0 - out, b.z0 + 0.2, color, material)
	elseif side == "e" then
		return make(name, b.x1 - 0.2, b.x1 + out, y0, y1, along - half, along + half, color, material)
	end
	return make(name, b.x0 - out, b.x0 + 0.2, y0, y1, along - half, along + half, color, material)
end

local function addWindow(b, side, along, y)
	onFace(detail, b, side, along, y - 2.3, y + 2.3, 3.6, 0.25, "WindowFrame", TIMBER, Enum.Material.Wood)
	if rng:NextNumber() < 0.7 then
		onFace(detail, b, side, along, y - 1.9, y + 1.9, 2.8, 0.4, "Window", WINDOW_LIGHT, Enum.Material.Neon)
	else
		onFace(detail, b, side, along, y - 1.9, y + 1.9, 2.8, 0.4, "Window", DARK_GLASS, Enum.Material.SmoothPlastic)
	end
end

local function addDoor(b, side, along)
	onFace(detail, b, side, along, b.base, b.base + 8.4, 5.8, 0.3, "DoorFrame", TIMBER, Enum.Material.Wood)
	onFace(detail, b, side, along, b.base, b.base + 7.6, 4.4, 0.5, "Door", pick(CLOTH), Enum.Material.WoodPlanks)
	-- The awning is solid: it is a step up toward the rooftops.
	onFace(box, b, side, along, b.base + 9.6, b.base + 10.1, 10, 4.6, "Awning", pick(CLOTH), Enum.Material.Fabric)
	local lantern = onFace(detail, b, side, along + 4.4, b.base + 6, b.base + 7.4, 1, 1, "DoorLantern", GLOW, Enum.Material.Neon)
	glow(lantern, 16)
end

local function addFace(b, side, spec)
	local a0, a1 = b.x0, b.x1
	if side == "e" or side == "w" then
		a0, a1 = b.z0, b.z1
	end
	if spec.span then
		a0, a1 = spec.span[1], spec.span[2]
	end

	local columns = math.max(1, math.floor((a1 - a0) / 10))
	local spacing = (a1 - a0) / columns
	local doorColumn = spec.door == side and math.ceil(columns / 2) or 0

	for row = 1, 3 do
		local y = b.base + 5.5 + (row - 1) * 8.7
		if y + 2.3 > b.top - 1.2 then
			break
		end
		for column = 1, columns do
			local along = a0 + spacing * (column - 0.5)
			if row == 1 and column == doorColumn then
				addDoor(b, side, along)
			else
				addWindow(b, side, along, y)
			end
		end
	end
end

local function building(spec)
	local b = { x0 = spec[1], x1 = spec[2], z0 = spec[3], z1 = spec[4], base = spec.base or 0 }
	b.top = b.base + spec.h

	box("Wall", b.x0, b.x1, b.base, b.top, b.z0, b.z1, pick(PLASTER), Enum.Material.Plaster)
	box("Footing", b.x0 - 0.4, b.x1 + 0.4, b.base, b.base + 2.2, b.z0 - 0.4, b.z1 + 0.4, STONE, Enum.Material.Cobblestone)
	box("Beam", b.x0 - 0.3, b.x1 + 0.3, b.top - 1, b.top, b.z0 - 0.3, b.z1 + 0.3, TIMBER, Enum.Material.Wood)
	if spec.h > 14 then
		box("Beam", b.x0 - 0.3, b.x1 + 0.3, b.base + 9.9, b.base + 10.6, b.z0 - 0.3, b.z1 + 0.3, TIMBER, Enum.Material.Wood)
	end
	for _, corner in { { b.x0, b.z0 }, { b.x1, b.z0 }, { b.x0, b.z1 }, { b.x1, b.z1 } } do
		box("Post", corner[1] - 0.6, corner[1] + 0.6, b.base, b.top, corner[2] - 0.6, corner[2] + 0.6, TIMBER, Enum.Material.Wood)
	end

	if spec.roof == "gable" then
		local rise = gableRoof(b.x0, b.x1, b.z0, b.z1, b.top, spec.ridge, pick(ROOFS))
		-- A chimney a quarter of the way along the ridge.
		local cx = spec.ridge == "x" and b.x0 + (b.x1 - b.x0) * 0.25 or (b.x0 + b.x1) / 2 + 3
		local cz = spec.ridge == "x" and (b.z0 + b.z1) / 2 + 3 or b.z0 + (b.z1 - b.z0) * 0.25
		box("Chimney", cx - 1.6, cx + 1.6, b.top, b.top + rise + 3, cz - 1.6, cz + 1.6, DARK_STONE, Enum.Material.Brick)
	else
		box("Cornice", b.x0 - 0.9, b.x1 + 0.9, b.top, b.top + 0.9, b.z0 - 0.9, b.z1 + 0.9, STONE, Enum.Material.Concrete)
		local cx, cz = rng:NextNumber(b.x0 + 6, b.x1 - 6), rng:NextNumber(b.z0 + 6, b.z1 - 6)
		box("RoofCrate", cx - 2, cx + 2, b.top + 0.9, b.top + 4.9, cz - 2, cz + 2, WOOD, Enum.Material.WoodPlanks)
	end

	for side in string.gmatch(spec.faces or "", ".") do
		addFace(b, side, spec)
	end
end

-- Props --------------------------------------------------------------------------------

local function lamp(x, y, z)
	box("LampPost", x - 0.35, x + 0.35, y, y + 11, z - 0.35, z + 0.35, IRON, Enum.Material.Metal)
	local lantern = detail("Lantern", x - 0.9, x + 0.9, y + 11, y + 13, z - 0.9, z + 0.9, GLOW, Enum.Material.Neon)
	glow(lantern, 28)
	detail("LampCap", x - 1.3, x + 1.3, y + 13, y + 13.5, z - 1.3, z + 1.3, IRON, Enum.Material.Metal)
end

local function crate(x, y, z, size)
	local half = (size or 5) / 2
	return box("Crate", x - half, x + half, y, y + half * 2, z - half, z + half, WOOD, Enum.Material.WoodPlanks)
end

local function barrel(x, y, z)
	disc("Barrel", x, z, y, y + 4, 1.6, TIMBER, Enum.Material.WoodPlanks)
end

local function tree(x, y, z)
	box("Planter", x - 3, x + 3, y, y + 1.4, z - 3, z + 3, STONE, Enum.Material.Cobblestone)
	box("Trunk", x - 0.8, x + 0.8, y + 1.4, y + 9, z - 0.8, z + 0.8, TIMBER, Enum.Material.Wood)
	ghost(ball("Leaves", x, y + 12, z, 11, LEAF, Enum.Material.Grass))
	ghost(ball("Leaves", x + 2.5, y + 15.5, z - 1.5, 7.5, GRASS, Enum.Material.Grass))
end

-- A market stall: a counter with a cloth roof you can land on.
local function stall(x, y, z, color)
	box("StallCounter", x - 5, x + 5, y, y + 3, z - 2, z + 2, WOOD, Enum.Material.WoodPlanks)
	for _, side in { -4.6, 4.6 } do
		box("StallPost", x + side - 0.3, x + side + 0.3, y + 3, y + 8.4, z + 1.2, z + 1.8, TIMBER, Enum.Material.Wood)
	end
	box("StallRoof", x - 6, x + 6, y + 8.4, y + 9, z - 3.4, z + 2.6, color, Enum.Material.Fabric)
end

-- A rope of small lanterns between two points.
local function lanternString(x0, y0, z0, x1, y1, z1, count)
	local from, to = at(x0, y0, z0), at(x1, y1, z1)
	local rope = Instance.new("Part")
	rope.Size = Vector3.new(0.15, 0.15, (to - from).Magnitude)
	rope.CFrame = CFrame.lookAt((from + to) / 2, to)
	ghost(finish(rope, "LanternRope", IRON, Enum.Material.Fabric)).CastShadow = false

	for index = 1, count do
		local position = from:Lerp(to, index / (count + 1)) - Vector3.new(0, 0.8, 0)
		local lantern = Instance.new("Part")
		lantern.Shape = Enum.PartType.Ball
		lantern.Size = Vector3.one * 1.2
		lantern.Position = position
		ghost(finish(lantern, "StringLantern", CLOTH[(index - 1) % #CLOTH + 1], Enum.Material.Neon)).CastShadow = false
	end
end

-- Districts ----------------------------------------------------------------------------

local function addGround()
	box("MainGround", -205, 112, -30, 0, -130, 175, COBBLE, Enum.Material.Cobblestone)
	box("WharfGround", 112, 205, -30, 0, 130, 175, COBBLE, Enum.Material.Cobblestone)
	box("Plateau", -205, 205, -30, 14, -225, -130, GRASS, Enum.Material.Grass)
	box("Overlook", 112, 205, -30, 14, -130, -70, STONE, Enum.Material.Pavement)
	box("WestQuay", 112, 144, -30, -8, -70, 130, STONE, Enum.Material.Pavement)
	box("EastQuay", 172, 205, -30, -8, -70, 70, STONE, Enum.Material.Pavement)
	box("CanalBed", 144, 172, -30, -14, -70, 70, DARK_STONE, Enum.Material.Slate)
	box("WarehouseFooting", 144, 205, -30, -8, 70, 130, DARK_STONE, Enum.Material.Slate)

	local water = detail("Water", 144, 172, -14, -10.4, -70, 70, WATER, Enum.Material.SmoothPlastic)
	water.Transparency = 0.4
	water.Reflectance = 0.15

	-- Thin surfaces that give each district its own floor.
	box("SquarePaving", -60, 60, 0, 0.2, -60, 60, PAVING, Enum.Material.Pavement)
	box("YardDirt", -200, -120, 0, 0.2, -50, 50, DIRT, Enum.Material.Sand)
	box("MillPath", -16, 16, 14, 14.2, -164, -130, COBBLE, Enum.Material.Cobblestone)
	ghost(disc("MillRound", 0, -192, 14, 14.2, 30, COBBLE, Enum.Material.Cobblestone))
	ghost(disc("HearthRing", 0, 0, 0.2, 0.3, 26, rgb(226, 150, 92), Enum.Material.Pavement))

	-- Slopes between the levels.
	ramp("RiseRamp", -16, 16, -130, -70, 0, 14, "n", COBBLE, Enum.Material.Cobblestone)
	ramp("YardRamp", -190, -170, -130, -60, 0, 14, "n", COBBLE, Enum.Material.Cobblestone)
	box("QuayLanding", 112, 124, -8, 0, -10, 10, STONE, Enum.Material.Pavement)
	ramp("QuayRampNorth", 112, 124, -50, -10, -8, 0, "s", STONE, Enum.Material.Pavement)
	ramp("QuayRampSouth", 112, 124, 10, 50, -8, 0, "n", STONE, Enum.Material.Pavement)
	ramp("WharfRamp", 112, 144, 80, 130, -8, 0, "s", COBBLE, Enum.Material.Cobblestone)

	-- Ways out of the water, for you and for anything that falls in after you.
	ramp("SlipWest", 144, 152, 4, 28, -14, -8, "s", DARK_STONE, Enum.Material.Slate)
	box("SlipWestTop", 144, 152, -14, -8, 28, 36, DARK_STONE, Enum.Material.Slate)
	ramp("SlipEast", 164, 172, -28, -4, -14, -8, "n", DARK_STONE, Enum.Material.Slate)
	box("SlipEastTop", 164, 172, -14, -8, -36, -28, DARK_STONE, Enum.Material.Slate)
end

local function addSquare()
	-- The Great Hearth: the landmark in the middle of town.
	disc("HearthStep", 0, 0, 0.2, 1.2, 15, STONE, Enum.Material.Cobblestone)
	disc("HearthBase", 0, 0, 1.2, 3.6, 11, DARK_STONE, Enum.Material.Cobblestone)
	disc("HearthStem", 0, 0, 3.6, 9, 4.5, STONE, Enum.Material.Cobblestone)
	disc("HearthBowl", 0, 0, 9, 11.5, 8.5, IRON, Enum.Material.Metal)
	local flame = ghost(ball("HearthFlame", 0, 14, 0, 9, rgb(236, 84, 24), Enum.Material.Neon))
	flame.CastShadow = false
	glow(flame, 60, EMBER)
	ghost(ball("HearthFlame", 0.6, 18, -0.4, 6, rgb(246, 128, 36), Enum.Material.Neon)).CastShadow = false
	ghost(ball("HearthFlame", -0.3, 21.2, 0.3, 3.4, rgb(255, 190, 80), Enum.Material.Neon)).CastShadow = false

	for _, corner in { { 1, 1 }, { -1, 1 }, { -1, -1 }, { 1, -1 } } do
		tree(corner[1] * 50, 0.2, corner[2] * 50)
		lamp(corner[1] * 22, 0.2, corner[2] * 22)
		lanternString(corner[1] * 6, 11.8, corner[2] * 6, corner[1] * 58, 19, corner[2] * 58, 9)
	end

	stall(-30, 0.2, -52, CLOTH[1])
	stall(40, 0.2, -50, CLOTH[2])
	stall(-30, 0.2, 54, CLOTH[3])
	box("Bench", -22, -16, 0.2, 1.8, 13, 15, WOOD, Enum.Material.WoodPlanks)
	box("Bench", 16, 22, 0.2, 1.8, 13, 15, WOOD, Enum.Material.WoodPlanks)

	-- A stack of crates against the east wall: the easy way up to the rooftops.
	crate(56.5, 0.2, 30, 6)
	crate(56.5, 6.2, 30, 5)
	crate(56, 0.2, 24.5, 4)
end

local function addRiseAndAlley()
	lamp(-13, 0, -64)
	lamp(13, 0, -64)
	lanternString(-16, 22, -82, 16, 22, -82, 6)
	lanternString(-16, 25, -100, 16, 25, -100, 6)
	lanternString(-16, 28, -118, 16, 28, -118, 6)

	lanternString(-74, 15, -10, -74, 15, 10, 4)
	lanternString(-90, 15, -10, -90, 15, 10, 4)
	lanternString(-106, 15, -10, -106, 15, 10, 4)
	box("AlleyAwning", -88, -76, 9, 9.5, 5.4, 10, CLOTH[1], Enum.Material.Fabric)
	box("AlleyAwning", -104, -92, 11.5, 12, -10, -5.4, CLOTH[2], Enum.Material.Fabric)
	crate(-114, 0, 6.5, 5)
	crate(-108.5, 0, 7, 4)
	barrel(-64, 0, -7.6)
	barrel(-67.4, 0, -7.8)
end

local function addYard()
	box("YardWall", -205, -200, 0, 30, -50, 50, WALL, Enum.Material.Brick)
	-- A loading deck with a crane arm.
	box("Deck", -198, -176, 0, 3, 22, 46, WOOD, Enum.Material.WoodPlanks)
	box("CranePost", -196.5, -195, 3, 24, 23.5, 25, TIMBER, Enum.Material.Wood)
	box("CraneArm", -196.5, -178, 22, 23.2, 23.6, 24.9, TIMBER, Enum.Material.Wood)
	detail("CraneRope", -179.2, -179, 12, 22, 24.1, 24.3, IRON, Enum.Material.Fabric)
	crate(-179.1, 8, 24.2, 4)
	crate(-190, 3, 38, 5)
	crate(-183, 3, 40, 4)
	for index = 0, 3 do
		barrel(-140 + index * 3.6, 0.2, -45)
	end
	barrel(-138.2, 4.2, -45)
	crate(-126, 0.2, 42, 6)
	crate(-126, 6.2, 42, 5)
	crate(-133, 0.2, 43, 4)
	lamp(-162, 0.2, -46)
	lamp(-162, 0.2, 46)
	lamp(-124, 0.2, 14)
end

local function addGate()
	box("TownWallSouth", -210, 210, -30, 30, 175, 180, WALL, Enum.Material.Brick)
	box("TownWallCap", -211, 211, 30, 31.5, 174, 181, DARK_STONE, Enum.Material.Cobblestone)
	for _, side in { -1, 1 } do
		local x0, x1 = math.min(side * 12, side * 24), math.max(side * 12, side * 24)
		box("GateTower", x0, x1, 0, 36, 172, 184, STONE, Enum.Material.Brick)
		box("GateTowerCap", x0 - 1, x1 + 1, 36, 38, 171, 185, DARK_STONE, Enum.Material.Cobblestone)
		gableRoof(x0 - 1, x1 + 1, 171, 185, 38, "z", ROOFS[1])

		-- A ramp up each side to the wall walk.
		local low, high = side * 14, side * 54
		ramp("WallRamp", math.min(low, high), math.max(low, high), 155, 165, 0, 18, side > 0 and "e" or "w", STONE, Enum.Material.Cobblestone)
		box("WallLanding", math.min(high, side * 60), math.max(high, side * 60), 0, 18, 155, 165, STONE, Enum.Material.Cobblestone)
		box("WallWalk", math.min(low, side * 60), math.max(low, side * 60), 0, 18, 165, 175, STONE, Enum.Material.Cobblestone)
		lamp(side * 15, 0, 70)
		lamp(side * 15, 0, 112)
	end
	box("GateDeck", -14, 14, 16.5, 18, 165, 175, WOOD, Enum.Material.WoodPlanks)
	box("GateDoor", -12, 12, 0, 17, 176, 178, TIMBER, Enum.Material.WoodPlanks)
	box("GateLintel", -12, 12, 17, 24, 174.5, 180, STONE, Enum.Material.Brick)
	for index = -2, 2 do
		detail("GateBand", index * 4.6 - 0.3, index * 4.6 + 0.3, 0, 17, 175.7, 176.1, IRON, Enum.Material.Metal)
	end
	crate(52, 0, 139, 5)
	crate(-52, 0, 138, 5)
	barrel(-47, 0, 134)
end

local function addCanal()
	-- Railings along the upper quay, open only at the landing.
	box("QuayRail", 110.8, 112, 0, 3, -70, -10, STONE, Enum.Material.Cobblestone)
	box("QuayRail", 110.8, 112, 0, 3, 10, 70, STONE, Enum.Material.Cobblestone)
	box("LandingRail", 123, 124, 0, 3, -10, 10, STONE, Enum.Material.Cobblestone)
	lamp(108, 0, -30)
	lamp(108, 0, 30)
	box("Bench", 87, 89, 0, 1.6, -43, -37, WOOD, Enum.Material.WoodPlanks)
	box("Bench", 87, 89, 0, 1.6, 37, 43, WOOD, Enum.Material.WoodPlanks)
	local archLantern = detail("ArchLantern", 71, 73, 9.6, 11.6, -1, 1, GLOW, Enum.Material.Neon)
	glow(archLantern, 30)

	for _, z in { -46, 46 } do
		box("Bridge", 142, 174, -9.5, -8, z - 6, z + 6, WOOD, Enum.Material.WoodPlanks)
		box("BridgeRail", 144, 172, -8, -5.6, z - 6, z - 5.2, TIMBER, Enum.Material.Wood)
		box("BridgeRail", 144, 172, -8, -5.6, z + 5.2, z + 6, TIMBER, Enum.Material.Wood)
		lamp(141, -8, z - 7.5)
		lamp(175, -8, z + 7.5)
	end

	-- Boats to hop across.
	box("Boat", 155, 160, -11.2, -9.6, -16, -4, WOOD, Enum.Material.WoodPlanks)
	box("Boat", 148, 153, -11.2, -9.6, 56, 67, pick(CLOTH), Enum.Material.WoodPlanks)
	detail("SluiceArch", 151, 165, -14, -6, 69.4, 70.4, IRON, Enum.Material.Metal)
	detail("SluiceArch", 151, 165, -14, -6, -70.4, -69.4, IRON, Enum.Material.Metal)

	barrel(140.5, -8, -62)
	barrel(137, -8, -64)
	crate(116, -8, 64, 5)
	crate(186, -8, 2, 5)
	crate(186, -3, 2, 4)
	barrel(176, -8, 62)
	crate(128, 0, 152, 5)
	lamp(100, 0, 138)
end

local function addMillcrest()
	-- The mill, on the far side of the rise where the whole town can see it.
	disc("MillTower", 0, -192, 14, 30, 15, PLASTER[1], Enum.Material.Plaster)
	disc("MillTower", 0, -192, 30, 44, 13, PLASTER[1], Enum.Material.Plaster)
	disc("MillTower", 0, -192, 44, 56, 11, PLASTER[1], Enum.Material.Plaster)
	disc("MillBand", 0, -192, 29.4, 30.6, 15.4, TIMBER, Enum.Material.Wood)
	disc("MillBand", 0, -192, 43.4, 44.6, 13.4, TIMBER, Enum.Material.Wood)
	disc("MillCapRim", 0, -192, 56, 58, 12.5, TIMBER, Enum.Material.Wood)
	ball("MillCap", 0, 57, -192, 23, ROOFS[2], Enum.Material.Slate)
	detail("MillDoor", -3, 3, 14, 22, -177.6, -176.8, TIMBER, Enum.Material.WoodPlanks)
	detail("MillWindow", -1.6, 1.6, 34, 38, -179.4, -178.8, WINDOW_LIGHT, Enum.Material.Neon)
	detail("MillAxle", -1, 1, 51, 53, -182, -175, IRON, Enum.Material.Metal)

	-- The sails are turned on each player's own screen (see the client's Scenery module).
	local sails = Instance.new("Model")
	sails.Name = "MillSails"
	local hub = CFrame.new(at(0, 52, -174.6))
	for quarter = 0, 3 do
		local arm = hub * CFrame.Angles(0, 0, math.rad(quarter * 90 + 20))
		local spar = Instance.new("Part")
		spar.Size = Vector3.new(1, 29, 1)
		spar.CFrame = arm * CFrame.new(0, 14.5, 0)
		local cloth = Instance.new("Part")
		cloth.Size = Vector3.new(5.5, 21, 0.4)
		cloth.CFrame = arm * CFrame.new(3, 17.5, 0)
		for _, part in { spar, cloth } do
			ghost(finish(part, "Sail", part == spar and TIMBER or PLASTER[4], Enum.Material.Fabric))
			part.Parent = sails
		end
	end
	sails.WorldPivot = hub
	sails:SetAttribute("SpinSpeed", 24) -- degrees per second
	sails.Parent = folder
	CollectionService:AddTag(sails, "EmberfallSpin")

	-- An orchard on the western half.
	for _, spot in { { -195, -200 }, { -170, -202 }, { -150, -186 }, { -195, -172 }, { -138, -150 }, { -100, -178 }, { -76, -206 } } do
		tree(spot[1], 14, spot[2])
	end
	for _, spot in { { 126, -206 }, { 180, -158 }, { 190, -208 }, { 104, -160 } } do
		tree(spot[1], 14, spot[2])
	end
	box("HayBale", 20, 26, 14, 18, -168, -164, HAY, Enum.Material.Grass)
	box("HayBale", 22, 28, 14, 18, -174, -170, HAY, Enum.Material.Grass)
	box("HayBale", 22, 27, 18, 21.5, -171, -166.5, HAY, Enum.Material.Grass)
	box("Cart", -34, -24, 14, 16.6, -168, -162, WOOD, Enum.Material.WoodPlanks)
	lamp(-18, 14, -136)
	lamp(18, 14, -136)
	lamp(60, 14, -190)
	lamp(-60, 14, -190)

	-- The Overlook: a ledge above the canal, a long glide from anywhere below.
	box("OverlookWall", 112, 205, 14, 16.4, -71.4, -70, STONE, Enum.Material.Cobblestone)
	for _, corner in { { 176, -98 }, { 196, -98 }, { 176, -78 }, { 196, -78 } } do
		box("LookoutPost", corner[1] - 0.6, corner[1] + 0.6, 14, 24, corner[2] - 0.6, corner[2] + 0.6, TIMBER, Enum.Material.Wood)
	end
	box("LookoutFloor", 175, 197, 14, 14.6, -99, -77, WOOD, Enum.Material.WoodPlanks)
	gableRoof(175, 197, -99, -77, 24, "x", ROOFS[3])
	lamp(118, 14, -76)
	lamp(150, 14, -124)
end

local function addBoundary()
	-- The visible town wall. It is taller where the ground is.
	box("TownWallNorth", -210, 210, -30, 44, -230, -225, WALL, Enum.Material.Brick)
	box("TownWallCap", -211, 211, 44, 45.5, -231, -224, DARK_STONE, Enum.Material.Cobblestone)
	for _, x in { -210, 205 } do
		box("TownWallSide", x, x + 5, -30, 44, -230, -130, WALL, Enum.Material.Brick)
		box("TownWallSide", x, x + 5, -30, 30, -130, 180, WALL, Enum.Material.Brick)
		box("TownWallCap", x - 1, x + 6, 44, 45.5, -231, -130, DARK_STONE, Enum.Material.Cobblestone)
		box("TownWallCap", x - 1, x + 6, 30, 31.5, -130, 181, DARK_STONE, Enum.Material.Cobblestone)
	end

	-- Invisible walls above it, so a glide cannot leave town.
	local barriers = {
		{ -206, -205, -225, 175 },
		{ 205, 206, -225, 175 },
		{ -205, 205, -226, -225 },
		{ -205, 205, 175, 176 },
	}
	for _, edge in barriers do
		local barrier = box("Barrier", edge[1], edge[2], -30, 260, edge[3], edge[4], DARK_STONE)
		barrier.Transparency = 1
		barrier.CanQuery = false
		barrier.CastShadow = false
	end

	-- Countryside beyond the wall, so the rooftops look out on something. Each field
	-- stays under 2048 studs a side, the largest a part can be.
	local outside = {
		{ -1000, 1000, -1000, -230, 8 },
		{ -1000, 1000, 180, 1000, -3 },
		{ -1000, -210, -230, 180, -3 },
		{ 210, 1000, -230, 180, -3 },
	}
	for _, field in outside do
		box("Countryside", field[1], field[2], field[5] - 6, field[5], field[3], field[4], GRASS, Enum.Material.Grass)
	end
	for _, hill in { { -470, -130, -360, 330 }, { 380, -150, -470, 380 }, { 520, -120, 260, 300 }, { -520, -140, 300, 340 }, { 0, -170, 560, 420 } } do
		ball("Hill", hill[1], hill[2], hill[3], hill[4], LEAF, Enum.Material.Grass)
	end
end

-- The shop yard -------------------------------------------------------------------------

-- Words painted on one face of a board, so they read properly from any angle.
local function painted(part, text, face)
	local surface = Instance.new("SurfaceGui")
	surface.Face = face
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.PixelsPerStud = 40
	surface.LightInfluence = 0 -- as bright in shade as in sun
	surface.Parent = part

	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(0.92, 0.8)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = rgb(250, 244, 232)
	label.TextStrokeTransparency = 0.3
	label.Text = text
	label.Parent = surface
end

-- A small figure built from blocks, with a prompt to talk to them.
-- look = { robe, hat, prompt, name, action }.
local function keeper(x, y, z, look)
	local skin = rgb(236, 192, 152)
	local body = box("KeeperBody", x - 1.4, x + 1.4, y, y + 3.7, z - 0.9, z + 0.9, look.robe, Enum.Material.Fabric)
	detail("KeeperApron", x - 1.1, x + 1.1, y + 0.5, y + 3.2, z + 0.9, z + 1.1, PLASTER[1], Enum.Material.Fabric)
	for _, side in { -1, 1 } do
		box("KeeperArm", x + side * 1.4, x + side * 2, y + 1.5, y + 3.5, z - 0.4, z + 0.5, look.robe, Enum.Material.Fabric)
		ghost(ball("KeeperEye", x + side * 0.45, y + 4.95, z + 1.02, 0.32, IRON, Enum.Material.SmoothPlastic))
	end
	ball("KeeperHead", x, y + 4.8, z, 2.3, skin, Enum.Material.SmoothPlastic)
	disc("KeeperHatBrim", x, z, y + 5.6, y + 5.9, 1.9, look.hat, Enum.Material.Fabric)
	disc("KeeperHat", x, z, y + 5.9, y + 7.2, 1.1, look.hat, Enum.Material.Fabric)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = look.prompt
	prompt.ObjectText = look.name
	prompt.ActionText = look.action
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 16
	prompt.RequiresLineOfSight = false
	prompt.Parent = body
	return prompt
end

-- A walled yard of its own, far from the town: the shop, somewhere to sit, and the door
-- back. Coordinates in here are measured from the middle of the yard.
local function addShop()
	shift = Config.Town.ShopOffset

	box("ShopGround", -50, 50, -30, 0, -45, 45, COBBLE, Enum.Material.Cobblestone)
	box("ShopPaving", -45, 45, 0, 0.2, -40, 40, PAVING, Enum.Material.Pavement)
	ghost(disc("ShopRound", 0, 10, 0.2, 0.3, 16, rgb(226, 150, 92), Enum.Material.Pavement))

	-- Walls all round, with a doorway in the south side and one in the west. Invisible
	-- walls continue upward so the yard cannot be left by jumping.
	local walls = {
		{ -50, 50, -45, -40, 0 },
		{ -50, -45, -40, -7, 0 },
		{ -50, -45, 7, 40, 0 },
		{ -50, -45, -7, 7, 15 },
		{ 45, 50, -40, 40, 0 },
		{ -50, -7, 40, 45, 0 },
		{ 7, 50, 40, 45, 0 },
		{ -7, 7, 40, 45, 15 },
	}
	for _, wall in walls do
		box("ShopWall", wall[1], wall[2], wall[5], 26, wall[3], wall[4], WALL, Enum.Material.Brick)
		local barrier = box("Barrier", wall[1], wall[2], 26, 160, wall[3], wall[4], DARK_STONE)
		barrier.Transparency = 1
		barrier.CanQuery = false
		barrier.CastShadow = false
	end

	-- The door back to town: walk into the light.
	box("DoorPost", -8.2, -7, 0, 16.2, 39.4, 45.6, TIMBER, Enum.Material.Wood)
	box("DoorPost", 7, 8.2, 0, 16.2, 39.4, 45.6, TIMBER, Enum.Material.Wood)
	box("DoorLintel", -8.2, 8.2, 15, 16.2, 39.4, 45.6, TIMBER, Enum.Material.Wood)
	local door = box("ShopDoor", -7, 7, 0, 15, 43.6, 44.6, EMBER, Enum.Material.Neon)
	door.Transparency = 0.3
	door.CastShadow = false
	glow(door, 30, EMBER)
	-- North is -Z, a part's Front face; south is +Z, its Back face.
	painted(detail("DoorSign", -11, 11, 17.2, 20.8, 39, 39.5, TIMBER, Enum.Material.Wood), "Back to " .. Config.Maps.Town.Name, Enum.NormalId.Front)

	-- The save door, in the west wall: walk into the blue light to save the run and go to
	-- the main menu. East is +X, a part's Right face.
	box("DoorPost", -50.6, -44.4, 0, 16.2, -8.2, -7, TIMBER, Enum.Material.Wood)
	box("DoorPost", -50.6, -44.4, 0, 16.2, 7, 8.2, TIMBER, Enum.Material.Wood)
	box("DoorLintel", -50.6, -44.4, 15, 16.2, -8.2, 8.2, TIMBER, Enum.Material.Wood)
	local saveDoor = box("SaveDoor", -49.6, -48.6, 0, 15, -7, 7, SAVE_BLUE, Enum.Material.Neon)
	saveDoor.Transparency = 0.3
	saveDoor.CastShadow = false
	glow(saveDoor, 30, SAVE_BLUE)
	painted(detail("SaveDoorSign", -44.5, -44, 17.2, 20.8, -11, 11, TIMBER, Enum.Material.Wood), "Save and Quit to Menu", Enum.NormalId.Right)

	-- The shop itself, with its counter out front.
	building({ -30, 30, -40, -24, h = 18, roof = "gable", ridge = "x", faces = "s" })
	box("Counter", -11, 11, 0.2, 3.6, -16, -13, WOOD, Enum.Material.WoodPlanks)
	box("CounterTop", -11.6, 11.6, 3.6, 4.1, -16.6, -12.4, TIMBER, Enum.Material.Wood)
	box("ShopAwning", -14, 14, 11, 11.6, -24, -11, CLOTH[1], Enum.Material.Fabric)
	for _, side in { -13.2, 13.2 } do
		box("AwningPost", side - 0.4, side + 0.4, 0.2, 11, -12, -11.2, TIMBER, Enum.Material.Wood)
	end
	for index = 0, 2 do
		ghost(ball("PotionOnShow", -7 + index * 1.6, 4.75, -14.5, 1.1, rgb(120, 255, 130), Enum.Material.Neon))
		ghost(ball("EtherOnShow", 3.8 + index * 1.6, 4.75, -14.5, 1.1, rgb(70, 214, 200), Enum.Material.Neon))
	end
	painted(detail("ShopSign", -12, 12, 12.4, 16, -11.4, -11, TIMBER, Enum.Material.Wood), string.upper(Config.Shop.Name), Enum.NormalId.Back)
	local shopPrompt = keeper(0, 0.2, -19.5, {
		robe = rgb(98, 72, 124),
		hat = TIMBER,
		prompt = "ShopPrompt",
		name = Config.Shop.Keeper,
		action = "Shop",
	})

	-- The outfitter's corner, east of the counter: this is where found items are equipped.
	detail("OutfitRug", 21, 39, 0.2, 0.35, -17, -3, CLOTH[4], Enum.Material.Fabric)
	box("OutfitTable", 24, 36, 0.2, 3.2, -8, -5.4, WOOD, Enum.Material.WoodPlanks)
	box("OutfitRackPost", 23.4, 24, 0.2, 10, -15.6, -15, TIMBER, Enum.Material.Wood)
	box("OutfitRackPost", 36, 36.6, 0.2, 10, -15.6, -15, TIMBER, Enum.Material.Wood)
	box("OutfitRackBar", 23.4, 36.6, 9.4, 10, -15.6, -15, TIMBER, Enum.Material.Wood)
	local charmColors = { rgb(255, 130, 50), rgb(150, 225, 255), rgb(170, 240, 190), rgb(226, 214, 255), rgb(190, 150, 240), rgb(120, 200, 255), rgb(120, 255, 130) }
	for index, color in charmColors do
		local along = 24.6 + (index - 1) * 1.8
		detail("CharmCord", along - 0.06, along + 0.06, 8.2, 9.4, -15.36, -15.24, IRON, Enum.Material.Fabric)
		ghost(ball("CharmOnShow", along, 7.8, -15.3, 0.9, color, Enum.Material.Neon)).CastShadow = false
	end
	for index = 0, 3 do
		ghost(ball("CharmOnTable", 26 + index * 2.6, 3.65, -6.7, 0.8, charmColors[index * 2 + 1], Enum.Material.Neon)).CastShadow = false
	end
	painted(detail("OutfitSign", 23, 37, 10.6, 13.4, -15.5, -15.1, TIMBER, Enum.Material.Wood), "EQUIP ITEMS", Enum.NormalId.Back)
	local gearPrompt = keeper(30, 0.2, -11.5, {
		robe = rgb(54, 110, 116),
		hat = rgb(150, 62, 52),
		prompt = "GearPrompt",
		name = Config.Shop.Outfitter,
		action = "Equip",
	})

	-- Somewhere to rest.
	disc("RestStone", -24, 16, 0.2, 1.6, 5, DARK_STONE, Enum.Material.Cobblestone)
	local fire = ghost(ball("RestFire", -24, 3, 16, 4, rgb(236, 84, 24), Enum.Material.Neon))
	fire.CastShadow = false
	glow(fire, 34, EMBER)
	box("Bench", -34, -32, 0.2, 1.8, 12, 20, WOOD, Enum.Material.WoodPlanks)
	box("Bench", -28, -20, 0.2, 1.8, 24, 26, WOOD, Enum.Material.WoodPlanks)
	stall(26, 0.2, 18, CLOTH[2])
	crate(36, 0.2, 30, 5)
	barrel(31, 0.2, 31)
	for _, corner in { { -38, 32 }, { 38, -32 }, { -38, -32 } } do
		tree(corner[1], 0.2, corner[2])
	end
	lamp(-18, 0.2, -8)
	lamp(18, 0.2, -8)
	lamp(-12, 0.2, 34)
	lamp(12, 0.2, 34)
	lanternString(-45, 21, -6, 45, 21, 24, 11)
	lanternString(-45, 21, 24, 45, 21, -6, 11)

	local arrive = CFrame.lookAt(at(0, 4, 12), at(0, 4, -20))
	local doorMin, doorMax = at(-7, -1, 38.5), at(7, 16, 43.6)
	local saveMin, saveMax = at(-48.6, -1, -7), at(-43.5, 16, 7)

	-- Where a continued run starts: in the yard, facing the counter.
	local yardSpawn = Instance.new("SpawnLocation")
	yardSpawn.Size = Vector3.new(6, 0.2, 6)
	yardSpawn.Position = at(0, 0.3, 12)
	yardSpawn.Neutral = true
	yardSpawn.Duration = 0
	yardSpawn.CanCollide = false
	yardSpawn.CanQuery = false
	yardSpawn.Transparency = 1
	finish(yardSpawn, "ShopYardSpawn", PAVING, Enum.Material.Pavement)
	shift = Vector3.zero

	Town.shop = {
		arrive = arrive,
		doorMin = doorMin,
		doorMax = doorMax,
		saveMin = saveMin,
		saveMax = saveMax,
		spawn = yardSpawn,
		back = CFrame.lookAt(at(0, 4, 38), at(0, 4, 0)), -- the town's own spawn point
		shopPrompt = shopPrompt,
		gearPrompt = gearPrompt,
	}
end

-- The boss arena -------------------------------------------------------------------------

-- A block standing round the arena's middle, `distance` out at `angle`, facing in: its width
-- runs along the ring and its depth across it.
local function ringBlock(name, angle, distance, width, depth, y0, y1, color, material)
	local part = Instance.new("Part")
	part.Size = Vector3.new(width, y1 - y0, depth)
	local spot = at(math.sin(angle) * distance, (y0 + y1) / 2, math.cos(angle) * distance)
	part.CFrame = CFrame.lookAt(spot, at(0, (y0 + y1) / 2, 0))
	return finish(part, name, color, material)
end

-- The Cinder Ring: a round arena of its own, far from the town, where bosses are fought.
-- A flat floor (nothing to hide behind or get stuck on), a wall all round with braziers on
-- pillars, and invisible walls above it so it cannot be glided out of.
local function addBossArena()
	shift = Config.Bosses.Offset
	local radius = 64
	local ash = rgb(76, 68, 70)
	local scorch = rgb(126, 62, 46)

	disc("ArenaOutskirts", 0, 0, -12, -0.4, 260, rgb(92, 82, 74), Enum.Material.Ground)
	disc("ArenaFloor", 0, 0, -12, 0, radius + 6, DARK_STONE, Enum.Material.Slate)
	-- Rings worn into the floor.
	ghost(disc("ArenaRing", 0, 0, 0, 0.1, 44, scorch, Enum.Material.Slate))
	ghost(disc("ArenaRing", 0, 0, 0, 0.12, 41.5, DARK_STONE, Enum.Material.Slate))
	ghost(disc("ArenaRing", 0, 0, 0, 0.14, 13, scorch, Enum.Material.Slate))
	ghost(disc("ArenaRing", 0, 0, 0, 0.16, 11, DARK_STONE, Enum.Material.Slate))

	local count = 36
	local width = 2 * math.pi * (radius + 2) / count + 0.8
	for index = 1, count do
		local angle = (index / count) * math.pi * 2
		ringBlock("ArenaWall", angle, radius + 2, width, 4, 0, 18, STONE, Enum.Material.Cobblestone)
		ringBlock("ArenaWallCap", angle, radius + 2, width, 5, 18, 19.4, DARK_STONE, Enum.Material.Cobblestone)
		local barrier = ringBlock("Barrier", angle, radius + 2, width, 4, 19.4, 170, DARK_STONE)
		barrier.Transparency = 1
		barrier.CanQuery = false
		barrier.CastShadow = false
	end

	-- Eight pillars inside the wall, each with a brazier.
	for index = 1, 8 do
		local angle = (index / 8) * math.pi * 2 + math.pi / 8
		local x, z = math.sin(angle) * (radius - 5), math.cos(angle) * (radius - 5)
		disc("ArenaPillar", x, z, 0, 14, 2.2, ash, Enum.Material.Cobblestone)
		disc("ArenaBrazier", x, z, 14, 15.8, 3.2, IRON, Enum.Material.Metal)
		local fire = ghost(ball("ArenaFire", x, 17.2, z, 3.8, rgb(255, 120, 40), Enum.Material.Neon))
		fire.CastShadow = false
		glow(fire, 44, EMBER)
	end
	-- Banners on the wall between the pillars.
	for index = 1, 8 do
		local angle = (index / 8) * math.pi * 2
		local cloth = ghost(ringBlock("ArenaBanner", angle, radius - 0.3, 5, 0.3, 6, 16.5, scorch, Enum.Material.Fabric))
		cloth.CastShadow = false
		ghost(ringBlock("ArenaBannerBar", angle, radius - 0.5, 6.4, 0.5, 16.5, 17.1, IRON, Enum.Material.Metal)).CastShadow = false
	end

	-- Players come in at the south edge, facing the middle; the boss appears north of it.
	Town.bossArena = {
		arrive = CFrame.lookAt(at(0, 4, 44), at(0, 4, 0)),
		center = at(0, 0, 0),
		radius = radius,
		bossAt = at(0, 0, -14),
	}
	shift = Vector3.zero
end

function Town.build()
	folder = Instance.new("Folder")
	folder.Name = "Town"
	folder.Parent = Workspace

	addGround()
	for _, spec in BUILDINGS do
		building(spec)
	end
	addSquare()
	addRiseAndAlley()
	addYard()
	addGate()
	addCanal()
	addMillcrest()
	addBoundary()
	addShop()
	addBossArena()

	local spawnPad = Instance.new("SpawnLocation")
	spawnPad.Size = Vector3.new(12, 0.3, 12)
	spawnPad.Position = at(0, 0.35, 38)
	spawnPad.Neutral = true
	spawnPad.Duration = 0
	spawnPad.CanCollide = false
	finish(spawnPad, "Spawn", rgb(232, 164, 100), Enum.Material.Pavement)

	Town.folder = folder
	Town.spawn = spawnPad
	Town.spawnPoints = {}
	for _, point in SPAWN_POINTS do
		table.insert(Town.spawnPoints, at(point[1], point[2], point[3]))
	end
	return folder
end

return Town
