-- Builds the test arena at runtime: open floor for combos, raised platforms
-- for double-jump and glide testing, an invisible boundary, and two stands behind the
-- spawn pad: one to change your items, one to stock up on things to drink.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local Arena = {}

local STONE = Color3.fromRGB(198, 180, 152)
local DARK_STONE = Color3.fromRGB(120, 104, 96)
local TEAL = Color3.fromRGB(46, 154, 150)
local EMBER = Color3.fromRGB(255, 150, 60)

local WOOD = Color3.fromRGB(150, 104, 62)
local TIMBER = Color3.fromRGB(92, 62, 44)
local SKIN = Color3.fromRGB(236, 192, 152)
local CREAM = Color3.fromRGB(240, 228, 204)
local IRON = Color3.fromRGB(52, 50, 58)

local FLOOR_SIZE = 240
local BARRIER_HEIGHT = 200
local STAND_Z = 96 -- the stands are south of the spawn pad, facing it

local function block(parent, name, size, position, color, material)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Position = position
	part.Color = color
	part.Material = material or Enum.Material.Slate
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function setLighting()
	Lighting.ClockTime = 16.6
	Lighting.Brightness = 2.4
	Lighting.Ambient = Color3.fromRGB(70, 62, 78)
	Lighting.OutdoorAmbient = Color3.fromRGB(122, 108, 120)

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.28
	atmosphere.Offset = 0.2
	atmosphere.Color = Color3.fromRGB(255, 214, 180)
	atmosphere.Decay = Color3.fromRGB(150, 110, 130)
	atmosphere.Glare = 0.4
	atmosphere.Haze = 1.4
	atmosphere.Parent = Lighting

	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.5
	bloom.Size = 28
	bloom.Threshold = 1.6
	bloom.Parent = Lighting

	local grade = Instance.new("ColorCorrectionEffect")
	grade.Saturation = 0.12
	grade.Contrast = 0.06
	grade.Parent = Lighting
end

local function addBoundary(folder)
	local half = FLOOR_SIZE / 2
	local walls = {
		{ Vector3.new(FLOOR_SIZE + 8, 8, 4), Vector3.new(0, 4, half + 2) },
		{ Vector3.new(FLOOR_SIZE + 8, 8, 4), Vector3.new(0, 4, -half - 2) },
		{ Vector3.new(4, 8, FLOOR_SIZE + 8), Vector3.new(half + 2, 4, 0) },
		{ Vector3.new(4, 8, FLOOR_SIZE + 8), Vector3.new(-half - 2, 4, 0) },
	}
	for index, wall in walls do
		local size, position = wall[1], wall[2]
		block(folder, "Wall" .. index, size, position, DARK_STONE)

		local barrier = block(
			folder,
			"Barrier" .. index,
			Vector3.new(size.X, BARRIER_HEIGHT, size.Z),
			Vector3.new(position.X, BARRIER_HEIGHT / 2, position.Z),
			DARK_STONE
		)
		barrier.Transparency = 1
		barrier.CastShadow = false
	end
end

local function addPlatforms(folder)
	-- Four corner plateaus at alternating heights.
	for index, corner in { { 1, 1 }, { -1, 1 }, { -1, -1 }, { 1, -1 } } do
		local height = index % 2 == 1 and 12 or 22
		local x, z = corner[1] * 82, corner[2] * 82
		block(folder, "Plateau" .. index, Vector3.new(34, height, 34), Vector3.new(x, height / 2, z), STONE)
		block(folder, "PlateauTrim" .. index, Vector3.new(36, 1, 36), Vector3.new(x, height - 0.5, z), TEAL, Enum.Material.Marble)
	end

	-- A rising set of stepping stones toward one plateau.
	for step = 1, 5 do
		block(
			folder,
			"Step" .. step,
			Vector3.new(11, 1.5, 11),
			Vector3.new(14 + step * 9, 3 + step * 3.2, 54 + step * 2),
			STONE
		)
	end

	-- Pillars give the camera and the player something to move around.
	for index, spot in { { 42, 0 }, { -42, 0 }, { 0, -42 } } do
		local x, z = spot[1], spot[2]
		block(folder, "Pillar" .. index, Vector3.new(8, 30, 8), Vector3.new(x, 15, z), DARK_STONE)
		local cap = block(folder, "PillarCap" .. index, Vector3.new(10, 1.2, 10), Vector3.new(x, 30.6, z), EMBER, Enum.Material.Neon)
		cap.CastShadow = false
	end
end

-- A ball or an upright disc, for the figures at the stands.
local function round(parent, name, shape, size, position, color, material)
	local part = block(parent, name, size, position, color, material)
	part.Shape = shape
	if shape == Enum.PartType.Cylinder then
		part.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	end
	return part
end

-- Words painted on the north face of a board.
local function painted(board, text)
	local surface = Instance.new("SurfaceGui")
	surface.Face = Enum.NormalId.Front -- north is -Z, a part's Front face
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.PixelsPerStud = 40
	surface.LightInfluence = 0
	surface.Parent = board

	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(0.92, 0.8)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(250, 244, 232)
	label.TextStrokeTransparency = 0.3
	label.Text = text
	label.Parent = surface
end

-- A stand: a small figure behind a table, under a sign, with a prompt to talk to them.
-- They face north, toward the spawn pad. look = { robe, hat, sign, prompt, name, action,
-- wares = colors of the things laid out on the table }. Returns the prompt.
local function addStand(folder, x, look)
	local z = STAND_Z

	block(folder, "StandRug", Vector3.new(16, 0.15, 12), Vector3.new(x, 0.08, z - 1), look.robe, Enum.Material.Fabric).CanCollide = false
	block(folder, "StandTable", Vector3.new(11, 3, 2.4), Vector3.new(x, 1.5, z - 4), WOOD, Enum.Material.WoodPlanks)
	block(folder, "StandTableTop", Vector3.new(11.8, 0.4, 3.2), Vector3.new(x, 3.2, z - 4), TIMBER, Enum.Material.Wood)
	for index, color in look.wares do
		local ware = round(folder, "StandWare", Enum.PartType.Ball, Vector3.one * 1, Vector3.new(x - 4.2 + (index - 1) * 1.7, 3.9, z - 4), color, Enum.Material.Neon)
		ware.CanCollide = false
		ware.CastShadow = false
	end

	for _, side in { -6.4, 6.4 } do
		block(folder, "StandPost", Vector3.new(0.7, 12, 0.7), Vector3.new(x + side, 6, z + 2.6), TIMBER, Enum.Material.Wood)
	end
	painted(block(folder, "StandSign", Vector3.new(13.5, 3.2, 0.5), Vector3.new(x, 10.4, z + 2.6), TIMBER, Enum.Material.Wood), look.sign)

	local body = block(folder, "KeeperBody", Vector3.new(2.8, 3.7, 1.8), Vector3.new(x, 1.85, z), look.robe, Enum.Material.Fabric)
	block(folder, "KeeperApron", Vector3.new(2.2, 2.7, 0.2), Vector3.new(x, 1.85, z - 1), CREAM, Enum.Material.Fabric).CanCollide = false
	for _, side in { -1, 1 } do
		block(folder, "KeeperArm", Vector3.new(0.6, 2, 0.9), Vector3.new(x + side * 1.7, 2.5, z), look.robe, Enum.Material.Fabric)
		round(folder, "KeeperEye", Enum.PartType.Ball, Vector3.one * 0.32, Vector3.new(x + side * 0.45, 4.95, z - 1.02), IRON, Enum.Material.SmoothPlastic).CanCollide = false
	end
	round(folder, "KeeperHead", Enum.PartType.Ball, Vector3.one * 2.3, Vector3.new(x, 4.8, z), SKIN, Enum.Material.SmoothPlastic)
	round(folder, "KeeperHatBrim", Enum.PartType.Cylinder, Vector3.new(0.3, 3.8, 3.8), Vector3.new(x, 5.75, z), look.hat, Enum.Material.Fabric)
	round(folder, "KeeperHat", Enum.PartType.Cylinder, Vector3.new(1.3, 2.2, 2.2), Vector3.new(x, 6.55, z), look.hat, Enum.Material.Fabric)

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

function Arena.build()
	local folder = Instance.new("Folder")
	folder.Name = "Arena"
	folder.Parent = Workspace

	block(folder, "Floor", Vector3.new(FLOOR_SIZE, 6, FLOOR_SIZE), Vector3.new(0, -3, 0), STONE)

	local medallion = Instance.new("Part")
	medallion.Name = "Medallion"
	medallion.Shape = Enum.PartType.Cylinder
	medallion.Size = Vector3.new(0.2, 64, 64)
	medallion.CFrame = CFrame.new(0, 0.02, 0) * CFrame.Angles(0, 0, math.rad(90))
	medallion.Color = TEAL
	medallion.Material = Enum.Material.Marble
	medallion.Anchored = true
	medallion.CanCollide = false
	medallion.CanQuery = false
	medallion.Parent = folder

	local spawnPad = Instance.new("SpawnLocation")
	spawnPad.Name = "Spawn"
	spawnPad.Size = Vector3.new(14, 0.3, 14)
	spawnPad.Position = Vector3.new(0, 0.05, 44)
	spawnPad.Color = EMBER
	spawnPad.Material = Enum.Material.Neon
	spawnPad.Anchored = true
	spawnPad.Neutral = true
	spawnPad.Duration = 0
	spawnPad.Parent = folder

	addBoundary(folder)
	addPlatforms(folder)
	setLighting()

	-- The two stands (see Shop.luau for what their prompts open).
	Arena.stands = {
		gearPrompt = addStand(folder, -16, {
			robe = Color3.fromRGB(54, 110, 116),
			hat = Color3.fromRGB(150, 62, 52),
			sign = "EQUIPMENT",
			prompt = "GearPrompt",
			name = Config.Training.Outfitter,
			action = "Change items",
			wares = { Color3.fromRGB(255, 130, 50), Color3.fromRGB(150, 225, 255), Color3.fromRGB(170, 240, 190), Color3.fromRGB(226, 214, 255), Color3.fromRGB(190, 150, 240), Color3.fromRGB(120, 200, 255) },
		}),
		shopPrompt = addStand(folder, 16, {
			robe = Color3.fromRGB(98, 72, 124),
			hat = TIMBER,
			sign = "SUPPLIES",
			prompt = "ShopPrompt",
			name = Config.Training.Keeper,
			action = "Stock up",
			wares = { Color3.fromRGB(120, 255, 130), Color3.fromRGB(120, 255, 130), Color3.fromRGB(70, 214, 200), Color3.fromRGB(70, 214, 200), Color3.fromRGB(255, 226, 140), Color3.fromRGB(255, 226, 140) },
		}),
	}

	Arena.folder = folder
	Arena.spawn = spawnPad
	return folder
end

return Arena
