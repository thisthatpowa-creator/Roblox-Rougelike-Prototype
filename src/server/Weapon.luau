-- Builds the Emberbrand, an oversized comb-backed cleaver, out of parts and
-- keeps it in the character's hand. The grip is a Motor6D so the client can pose it.
-- The blade runs along the handle's -Z axis.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Weapon = {}

local STEEL = Color3.fromRGB(205, 214, 224)
local GOLD = Color3.fromRGB(226, 170, 74)
local TEAL = Color3.fromRGB(46, 154, 150)
local LEATHER = Color3.fromRGB(70, 44, 36)
local EMBER = Color3.fromRGB(255, 132, 48)

local CHECK_INTERVAL = 0.25
local STANDARD_ROOT_HEIGHT = 3 -- studs from the floor to the middle of a default avatar's root part

-- The sword is modelled for a default-height avatar; this is how much to scale it for this one.
local function sizeFor(humanoid, root)
	local size = Config.Weapon.Scale
	if Config.Weapon.FitToAvatar and humanoid.RigType == Enum.HumanoidRigType.R15 then
		local rootHeight = humanoid.HipHeight + root.Size.Y / 2
		size *= math.clamp(rootHeight / STANDARD_ROOT_HEIGHT, 0.5, 1.5)
	end
	return size
end

local function configure(part, name, size, color, material)
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.Metal
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = true
end

local function build()
	local model = Instance.new("Model")
	model.Name = "Emberbrand"

	local handle = Instance.new("Part")
	configure(handle, "Handle", Vector3.new(0.28, 0.28, 1.5), LEATHER, Enum.Material.Fabric)
	handle.Parent = model
	model.PrimaryPart = handle

	local function piece(name, size, offset, color, material, shape)
		local part = Instance.new("Part")
		if shape then
			part.Shape = shape
		end
		configure(part, name, size, color, material)
		part.CFrame = handle.CFrame * offset

		local weld = Instance.new("Weld")
		weld.Part0 = handle
		weld.Part1 = part
		weld.C0 = offset
		weld.Parent = part

		part.Parent = model
		return part
	end

	piece("Pommel", Vector3.one * 0.55, CFrame.new(0, 0, 0.95), EMBER, Enum.Material.Neon, Enum.PartType.Ball)
	piece("Guard", Vector3.new(0.42, 2, 0.36), CFrame.new(0, 0.05, -0.8), GOLD)
	piece("Blade", Vector3.new(0.22, 1.25, 4.6), CFrame.new(0, 0, -3.25), STEEL)
	piece("Inlay", Vector3.new(0.27, 0.28, 3.9), CFrame.new(0, -0.15, -3.1), EMBER, Enum.Material.Neon)
	piece("Tip", Vector3.new(0.22, 0.88, 0.88), CFrame.new(0, 0, -5.55) * CFrame.Angles(math.rad(45), 0, 0), STEEL)

	-- The comb of fins along the spine gives the blade its silhouette.
	for index = 0, 3 do
		local fin = CFrame.new(0, 0.86, -1.7 - index * 1.1) * CFrame.Angles(math.rad(-20), 0, 0)
		piece("Fin" .. index, Vector3.new(0.24, 0.62, 0.7), fin, TEAL, Enum.Material.Marble)
	end

	local trailBase = Instance.new("Attachment")
	trailBase.Name = "TrailBase"
	trailBase.Position = Vector3.new(0, 0, -1.3)
	trailBase.Parent = handle

	local trailTip = Instance.new("Attachment")
	trailTip.Name = "TrailTip"
	trailTip.Position = Vector3.new(0, 0, -5.9)
	trailTip.Parent = handle

	local trail = Instance.new("Trail")
	trail.Name = "SwingTrail"
	trail.Attachment0 = trailBase
	trail.Attachment1 = trailTip
	trail.Lifetime = 0.17
	trail.LightEmission = 0.9
	trail.FaceCamera = false
	trail.Color = ColorSequence.new(EMBER, Color3.fromRGB(255, 226, 140))
	trail.Transparency = NumberSequence.new(0.15, 1)
	trail.Enabled = false
	trail.Parent = handle

	-- The joint lives on the weapon, not the hand. Roblox replaces body parts while an
	-- avatar's appearance loads, and destroying the old hand would destroy anything on it.
	local grip = Instance.new("Motor6D")
	grip.Name = "WeaponGrip"
	grip.Part1 = handle
	grip.Parent = handle

	return model, handle, grip
end

-- Keeps the weapon in the hand for this life of the character, including across
-- the body-part swaps that happen after spawning.
function Weapon.attach(character, humanoid)
	local isR15 = humanoid.RigType == Enum.HumanoidRigType.R15
	local handName = isR15 and "RightHand" or "Right Arm"
	local gripOffset = isR15 and CFrame.new(0, -0.15, 0) or CFrame.new(0, -1.05, 0)

	task.spawn(function()
		local model, handle, grip
		local appliedSize = 1

		repeat
			local hand = character:FindFirstChild(handName)
			local root = character:FindFirstChild("HumanoidRootPart")
			if hand and hand:IsA("BasePart") and root then
				if not model or not model.Parent or not grip.Parent then
					if model then
						model:Destroy()
					end
					model, handle, grip = build()
					appliedSize = 1
				end

				-- The avatar's proportions settle a moment after it spawns, so keep checking.
				local size = sizeFor(humanoid, root)
				if math.abs(size - appliedSize) > 0.02 then
					model:ScaleTo(size)
					appliedSize = size
				end
				grip.C0 = gripOffset

				if grip.Part0 ~= hand then
					handle.CFrame = hand.CFrame * gripOffset
					grip.Part0 = hand
				end

				if model.Parent ~= character then
					model.Parent = character
				end
			end

			task.wait(CHECK_INTERVAL)
		until not character.Parent or humanoid.Health <= 0
	end)
end

return Weapon
