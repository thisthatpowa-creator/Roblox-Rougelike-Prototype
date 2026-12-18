-- Decides which enemy an attack, spell or lock-on should go for.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Targeting = {}

function Targeting.rootOf(model)
	return model and model:FindFirstChild("HumanoidRootPart") or nil
end

function Targeting.isAlive(model)
	if not model or not model.Parent then
		return false
	end
	return (model:GetAttribute("HP") or 0) > 0 and Targeting.rootOf(model) ~= nil
end

local function livingEnemies()
	local alive = {}
	for _, model in CollectionService:GetTagged("Enemy") do
		if Targeting.isAlive(model) then
			table.insert(alive, model)
		end
	end
	return alive
end

-- Lock-on target if there is one in reach, otherwise the best enemy nearby,
-- favoring those in the direction the player is pushing the stick.
-- reach: how far away to look; the usual attack range if left out.
function Targeting.forAttack(root, preferredDirection, locked, reach)
	local range = reach or Config.Targeting.SoftRange

	if Targeting.isAlive(locked) and (Targeting.rootOf(locked).Position - root.Position).Magnitude <= range then
		return locked
	end

	local best, bestScore = nil, -math.huge
	for _, model in livingEnemies() do
		local offset = Targeting.rootOf(model).Position - root.Position
		local distance = offset.Magnitude
		if distance <= range then
			local facing = distance > 0.1 and preferredDirection:Dot(offset.Unit) or 1
			if facing > -0.2 or distance < 10 then
				local score = facing * 1.2 - distance / range
				if score > bestScore then
					best, bestScore = model, score
				end
			end
		end
	end
	return best
end

-- Picks whatever is closest to the middle of the screen.
function Targeting.forLock(root, camera)
	local range = Config.Targeting.LockRange
	local view = camera.CFrame

	local best, bestScore = nil, -math.huge
	for _, model in livingEnemies() do
		local position = Targeting.rootOf(model).Position
		if (position - root.Position).Magnitude <= range then
			local offset = position - view.Position
			local score = view.LookVector:Dot(offset.Unit) * 2 - offset.Magnitude / range
			if score > bestScore then
				best, bestScore = model, score
			end
		end
	end
	return best
end

function Targeting.nearest(root, range)
	local best, bestDistance = nil, range
	for _, model in livingEnemies() do
		local distance = (Targeting.rootOf(model).Position - root.Position).Magnitude
		if distance <= bestDistance then
			best, bestDistance = model, distance
		end
	end
	return best
end

-- Every box of gold inside the move's hit volume (see Boxes.luau on the server).
function Targeting.collectBoxes(root, move)
	local boxes = {}
	local origin = root.Position
	local look = root.CFrame.LookVector
	local forward = Vector3.new(look.X, 0, look.Z).Unit
	local minimumDot = math.cos(math.rad(move.arc / 2))

	for _, model in CollectionService:GetTagged("Breakable") do
		local body = model.PrimaryPart
		if body then
			local offset = body.Position - origin
			local flat = Vector3.new(offset.X, 0, offset.Z)
			local inRange = flat.Magnitude <= move.range and math.abs(offset.Y) <= move.height
			if inRange and (flat.Magnitude < 3 or forward:Dot(flat.Unit) >= minimumDot) then
				table.insert(boxes, model)
			end
		end
	end
	return boxes
end

-- Every enemy inside the move's hit volume.
function Targeting.collectHits(root, move)
	local hits = {}
	local origin = root.Position
	local look = root.CFrame.LookVector
	local forward = Vector3.new(look.X, 0, look.Z).Unit
	local minimumDot = math.cos(math.rad(move.arc / 2))

	for _, model in livingEnemies() do
		local offset = Targeting.rootOf(model).Position - origin
		local flat = Vector3.new(offset.X, 0, offset.Z)
		local inRange = flat.Magnitude <= move.range and math.abs(offset.Y) <= move.height
		if inRange and (flat.Magnitude < 1 or forward:Dot(flat.Unit) >= minimumDot) then
			table.insert(hits, model)
		end
	end
	return hits
end

return Targeting
