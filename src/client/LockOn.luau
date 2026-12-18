-- Lock-on target, reticle, camera follow and screen shake.
-- Runs just after Roblox's default camera, so zoom and free-look keep working when unlocked.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Targeting = require(script.Parent.Targeting)

local LockOn = {}

local RETICLE_COLOR = Color3.fromRGB(255, 196, 92)
local SHAKE_DECAY = 7
local CAMERA_RESPONSE = 10

local target = nil
local root = nil
local shake = 0

local reticle = Instance.new("BillboardGui")
reticle.Name = "LockReticle"
reticle.Size = UDim2.fromOffset(72, 72)
reticle.AlwaysOnTop = true
reticle.Enabled = false
reticle.ResetOnSpawn = false

local diamond = Instance.new("Frame")
diamond.AnchorPoint = Vector2.new(0.5, 0.5)
diamond.Position = UDim2.fromScale(0.5, 0.5)
diamond.Size = UDim2.fromOffset(38, 38)
diamond.BackgroundTransparency = 1
diamond.Parent = reticle

local stroke = Instance.new("UIStroke")
stroke.Color = RETICLE_COLOR
stroke.Thickness = 3
stroke.Parent = diamond

reticle.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local function setTarget(model)
	target = model
	local adornee = Targeting.rootOf(model)
	reticle.Adornee = adornee
	reticle.Enabled = adornee ~= nil
end

function LockOn.get()
	return target
end

function LockOn.setRoot(part)
	root = part
	if not part then
		setTarget(nil)
	end
end

function LockOn.toggle()
	if target then
		setTarget(nil)
	elseif root then
		setTarget(Targeting.forLock(root, Workspace.CurrentCamera))
	end
	return target
end

function LockOn.shake(amount)
	shake = math.max(shake, amount)
end

local function follow(camera, targetRoot, dt)
	local focus = root.Position + Vector3.new(0, 2.5, 0)
	local delta = targetRoot.Position - focus
	local flat = Vector3.new(delta.X, 0, delta.Z)
	if flat.Magnitude < 1 then
		return
	end

	local zoom = math.clamp((camera.CFrame.Position - camera.Focus.Position).Magnitude, 12, 40)
	local position = focus - flat.Unit * zoom + Vector3.new(0, zoom * 0.32, 0)
	local desired = CFrame.lookAt(position, focus + delta * 0.35)
	camera.CFrame = camera.CFrame:Lerp(desired, 1 - math.exp(-CAMERA_RESPONSE * dt))
end

local function step(dt)
	if target and not Targeting.isAlive(target) then
		setTarget(root and Targeting.nearest(root, Config.Targeting.AutoRelockRange) or nil)
	end

	local camera = Workspace.CurrentCamera
	local targetRoot = Targeting.rootOf(target)
	if targetRoot and root then
		if (targetRoot.Position - root.Position).Magnitude > Config.Targeting.LockRange then
			setTarget(nil)
		else
			follow(camera, targetRoot, dt)
		end
	end

	if reticle.Enabled then
		diamond.Rotation = 45 + os.clock() * 120
	end

	if shake > 0.01 then
		local offset = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5)
		camera.CFrame += offset * shake * 0.5
		shake *= math.exp(-SHAKE_DECAY * dt)
	end
end

RunService:BindToRenderStep("EmberfallCamera", Enum.RenderPriority.Camera.Value + 1, step)

return LockOn
