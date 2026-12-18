-- One system for everything that flies: spell bolts, enemy shots and pickup orbs.
--
-- Projectiles.spawn takes:
--   position, velocity, color, size, lifetime, hitRadius
--   targets()          returns the BaseParts this projectile can hit
--   onHit(p, part)     return true to consume the projectile
--   homeTo()           optional; returns the BasePart to steer toward
--   onExpire()         optional; runs if the lifetime ends before anything is hit
--   turnRate, speed, accel, hitsWorld   optional

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Projectiles = {}

local active = {}
local worldParams = RaycastParams.new()
worldParams.FilterType = Enum.RaycastFilterType.Include

local folder = Instance.new("Folder")
folder.Name = "Projectiles"
folder.Parent = Workspace

-- worldFolders: the folders holding solid scenery, one per map.
function Projectiles.setWorld(worldFolders)
	worldParams.FilterDescendantsInstances = worldFolders
end

function Projectiles.spawn(options)
	local size = options.size or 1.6

	local part = Instance.new("Part")
	part.Name = "Projectile"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * size
	part.Material = Enum.Material.Neon
	part.Color = options.color
	part.CFrame = CFrame.new(options.position)
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false

	local center = Instance.new("Attachment")
	center.Parent = part

	local driver = Instance.new("LinearVelocity")
	driver.Attachment0 = center
	driver.RelativeTo = Enum.ActuatorRelativeTo.World
	driver.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	driver.MaxForce = 1e6
	driver.VectorVelocity = options.velocity
	driver.Parent = part

	local light = Instance.new("PointLight")
	light.Color = options.color
	light.Range = size * 8
	light.Brightness = 2
	light.Parent = part

	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, size * 0.45, 0)
	top.Parent = part
	local bottom = Instance.new("Attachment")
	bottom.Position = Vector3.new(0, -size * 0.45, 0)
	bottom.Parent = part

	local trail = Instance.new("Trail")
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Lifetime = 0.25
	trail.LightEmission = 0.8
	trail.FaceCamera = true
	trail.Color = ColorSequence.new(options.color)
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.Parent = part

	part.Parent = folder
	part:SetNetworkOwner(nil)

	local projectile = {
		part = part,
		driver = driver,
		velocity = options.velocity,
		speed = options.speed or options.velocity.Magnitude,
		accel = options.accel,
		turnRate = options.turnRate or 0,
		homeTo = options.homeTo,
		targets = options.targets,
		onHit = options.onHit,
		onExpire = options.onExpire,
		hitRadius = options.hitRadius or 3.5,
		hitsWorld = options.hitsWorld,
		expires = os.clock() + (options.lifetime or 3),
	}
	table.insert(active, projectile)
	return projectile
end

-- Returns true when the projectile is finished.
local function step(projectile, now, dt)
	if now >= projectile.expires or not projectile.part.Parent then
		if projectile.onExpire then
			projectile.onExpire()
		end
		return true
	end

	local position = projectile.part.Position

	if projectile.accel then
		projectile.speed += projectile.accel * dt
	end

	local target = projectile.homeTo and projectile.homeTo()
	if target then
		local wanted = target.Position - position
		if wanted.Magnitude > 0.1 then
			local direction = projectile.velocity.Unit:Lerp(wanted.Unit, math.min(1, projectile.turnRate * dt))
			if direction.Magnitude < 0.01 then
				direction = wanted
			end
			projectile.velocity = direction.Unit * projectile.speed
			projectile.driver.VectorVelocity = projectile.velocity
		end
	end

	if projectile.hitsWorld and Workspace:Raycast(position, projectile.velocity * dt, worldParams) then
		return true
	end

	for _, candidate in projectile.targets() do
		if candidate.Parent and (candidate.Position - position).Magnitude <= projectile.hitRadius then
			if projectile.onHit(projectile, candidate) then
				return true
			end
			break
		end
	end

	return false
end

RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()
	for index = #active, 1, -1 do
		local projectile = active[index]
		if step(projectile, now, dt) then
			projectile.part:Destroy()
			table.remove(active, index)
		end
	end
end)

return Projectiles
