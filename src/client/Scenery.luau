-- Scenery that only needs to happen on your own screen: turning the mill's sails, and
-- working out which district of the town you are standing in.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Scenery = {}

local SPIN_TAG = "EmberfallSpin"

local spinning = {}

local function track(model)
	if model:IsA("Model") then
		spinning[model] = { pivot = model:GetPivot(), speed = model:GetAttribute("SpinSpeed") or 20 }
	end
end

-- The name of the town district at a world position, or nil outside all of them.
function Scenery.districtAt(position)
	local offset = position - Config.Town.Origin
	for _, district in Config.Town.Districts do
		if offset.X >= district[2] and offset.X <= district[3] and offset.Z >= district[4] and offset.Z <= district[5] then
			return district[1]
		end
	end
	return nil
end

function Scenery.start()
	for _, model in CollectionService:GetTagged(SPIN_TAG) do
		track(model)
	end
	CollectionService:GetInstanceAddedSignal(SPIN_TAG):Connect(track)
	CollectionService:GetInstanceRemovedSignal(SPIN_TAG):Connect(function(model)
		spinning[model] = nil
	end)

	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		for model, spin in spinning do
			model:PivotTo(spin.pivot * CFrame.Angles(0, 0, math.rad(now * spin.speed)))
		end
	end)
end

return Scenery
