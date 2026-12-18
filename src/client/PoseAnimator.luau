-- Writes the character's pose by overriding each joint's Transform every frame:
-- the Locomotion pose as the base, with any clip from Clips.luau blended on top.
-- step() must run from RunService.PreSimulation: that is after Roblox's Animator has
-- written its pose and before the frame is simulated, so these poses win. (Measured in
-- Studio: writes made from PreAnimation, PreRender or Heartbeat are overwritten.)
--
-- Avatars come with one of two joint types, and both are handled here:
--   Motor6D              classic joints (all R6 avatars, older R15 setups)
--   AnimationConstraint  what current R15 avatars spawn with

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Clips = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Clips"))

local PoseAnimator = {}
PoseAnimator.__index = PoseAnimator

local FADE_IN = 0.04
local FADE_OUT = 0.12
local R6_LEG_SCALE = 0.45 -- R6 legs have no knees, so a deep stance would lift the feet
local STANDARD_HIP_HEIGHT = 2 -- leg length of a default R15 avatar; poses are authored for it

local CHANNEL_BY_JOINT = {
	Root = "Root",
	RootJoint = "Root",
	Waist = "Waist",
	Neck = "Neck",
	RightShoulder = "RightArm",
	["Right Shoulder"] = "RightArm",
	LeftShoulder = "LeftArm",
	["Left Shoulder"] = "LeftArm",
	RightElbow = "RightElbow",
	LeftElbow = "LeftElbow",
	RightWrist = "RightWrist",
	LeftWrist = "LeftWrist",
	RightHip = "RightLeg",
	["Right Hip"] = "RightLeg",
	LeftHip = "LeftLeg",
	["Left Hip"] = "LeftLeg",
	RightKnee = "RightKnee",
	LeftKnee = "LeftKnee",
	RightAnkle = "RightAnkle",
	LeftAnkle = "LeftAnkle",
	WeaponGrip = "Grip",
}

-- Roblox's Animator never touches the weapon joint, so nothing resets it for us.
local UNANIMATED = { Grip = true }
local LEGS = { RightLeg = true, LeftLeg = true }

local function compile(clip)
	local tracks = {}
	for _, key in clip.keys do
		for channel, value in key do
			if channel ~= "t" and channel ~= "ease" then
				tracks[channel] = tracks[channel] or {}
				table.insert(tracks[channel], {
					t = key.t,
					ease = key.ease,
					x = math.rad(value[1]),
					y = math.rad(value[2]),
					z = math.rad(value[3]),
					lift = value[4] or 0,
				})
			end
		end
	end
	clip.tracks = tracks
end

for _, clip in Clips do
	compile(clip)
end

local function applyEase(alpha, ease)
	if ease == "out" then
		return 1 - (1 - alpha) ^ 3
	elseif ease == "linear" then
		return alpha
	end
	return alpha * alpha * (3 - 2 * alpha)
end

-- Returns the track's rotation (radians) and lift (studs) at the given time.
local function sample(track, time)
	local first = track[1]
	if time <= first.t then
		return first.x, first.y, first.z, first.lift
	end

	for index = 1, #track - 1 do
		local from, to = track[index], track[index + 1]
		if time <= to.t then
			local alpha = applyEase((time - from.t) / (to.t - from.t), to.ease)
			return from.x + (to.x - from.x) * alpha,
				from.y + (to.y - from.y) * alpha,
				from.z + (to.z - from.z) * alpha,
				from.lift + (to.lift - from.lift) * alpha
		end
	end

	local last = track[#track]
	return last.x, last.y, last.z, last.lift
end

local function isJoint(instance)
	return instance:IsA("Motor6D") or instance:IsA("AnimationConstraint")
end

-- How the joint's own axes sit inside its parent part, or nil while it is still being set up.
local function frameOf(instance)
	if instance:IsA("Motor6D") then
		return instance.C0.Rotation
	end
	local attachment = instance.Attachment0
	return attachment and attachment.CFrame.Rotation or nil
end

-- CFrame.fromOrientation applies z, then x, then y. Conjugating by the joint's frame
-- expresses the pose in the parent part's space, so one pose fits every rig.
local function toTransform(joint, x, y, z, lift)
	return joint.frameInverse * CFrame.new(0, lift, 0) * CFrame.fromOrientation(x, y, z) * joint.frame
end

function PoseAnimator.new(character)
	local self = setmetatable({
		character = character,
		humanoid = character:FindFirstChildOfClass("Humanoid"),
		joints = {},
		clip = nil,
		time = 0,
		fadeIn = 0,
		fading = nil,
		hold = false,
		frozen = false,
	}, PoseAnimator)

	for _, descendant in character:GetDescendants() do
		self:_bind(descendant)
	end
	self.added = character.DescendantAdded:Connect(function(descendant)
		self:_bind(descendant)
	end)
	self.removing = character.DescendantRemoving:Connect(function(descendant)
		self:_unbind(descendant)
	end)
	return self
end

function PoseAnimator:_bind(instance, ignore)
	if instance == ignore or not isJoint(instance) then
		return
	end
	local channel = CHANNEL_BY_JOINT[instance.Name]
	if channel then
		self.joints[channel] = { instance = instance }
	end
end

-- Roblox swaps joints while an avatar loads; when ours goes, look for its replacement.
function PoseAnimator:_unbind(instance)
	local channel = CHANNEL_BY_JOINT[instance.Name]
	local joint = channel and self.joints[channel]
	if joint and joint.instance == instance then
		self.joints[channel] = nil
		for _, descendant in self.character:GetDescendants() do
			if CHANNEL_BY_JOINT[descendant.Name] == channel then
				self:_bind(descendant, instance)
			end
		end
	end
end

-- Describes what is being posed, for the startup log line.
function PoseAnimator:describe()
	local counts = {}
	local total = 0
	for _, joint in self.joints do
		local className = joint.instance.ClassName
		counts[className] = (counts[className] or 0) + 1
		total += 1
	end

	local parts = {}
	for className, count in counts do
		table.insert(parts, count .. " " .. className)
	end
	table.sort(parts)
	return total .. " joints (" .. table.concat(parts, ", ") .. ")"
end

function PoseAnimator:play(name, hold)
	local clip = Clips[name]
	if not clip then
		warn("PoseAnimator: no clip named " .. tostring(name))
		return
	end
	self.clip = clip
	self.time = 0
	self.fadeIn = 0
	self.fading = nil
	self.hold = hold == true
	self.frozen = false
end

-- Shows one frozen moment of a clip until stop() is called. Used by the test gallery.
function PoseAnimator:freeze(name, time)
	self:play(name, true)
	self.time = time
	self.fadeIn = FADE_IN
	self.frozen = true
end

-- Starts fading out whatever clip is playing.
function PoseAnimator:stop()
	if self.clip and not self.fading then
		self.fading = 0
	end
end

-- Moves the clip forward and returns how strongly it should show (0 when none is playing).
function PoseAnimator:_advance(poseDt, realDt)
	if not self.clip then
		return 0
	end

	if not self.frozen then
		self.time += poseDt
	end
	if not self.fading and not self.hold and self.time >= self.clip.duration then
		self.fading = 0
	end

	if self.fading then
		self.fading += realDt
		local weight = 1 - self.fading / FADE_OUT
		if weight <= 0 then
			self.clip = nil
			return 0
		end
		return weight
	end

	self.fadeIn += realDt
	return math.min(1, self.fadeIn / FADE_IN)
end

-- Returns the clip's rotation (radians) and lift (studs) for a channel, or nil if the
-- clip leaves that channel alone.
function PoseAnimator:_clipPose(channel, mergeWaist)
	local tracks = self.clip.tracks
	local track = tracks[channel]
	local waistTrack = mergeWaist and tracks.Waist or nil
	if not track and not waistTrack then
		return nil
	end

	local x, y, z, lift = 0, 0, 0, 0
	if track then
		x, y, z, lift = sample(track, self.time)
	end
	if waistTrack then
		local waistX, waistY, waistZ = sample(waistTrack, self.time)
		x, y, z = x + waistX, y + waistY, z + waistZ
	end
	return x, y, z, lift
end

-- Crouches and hops are authored in studs for default-length legs; this fits them to
-- the avatar, so a short avatar doesn't sink into the floor.
function PoseAnimator:_liftScale()
	local humanoid = self.humanoid
	if humanoid and humanoid.RigType == Enum.HumanoidRigType.R15 then
		return math.clamp(humanoid.HipHeight / STANDARD_HIP_HEIGHT, 0.3, 1.6)
	end
	return 1
end

-- poseDt freezes during hit-stop and zips; realDt keeps fades moving.
-- base is a Locomotion pose, or nil to leave Roblox's own animation showing.
function PoseAnimator:step(poseDt, realDt, base)
	local weight = self:_advance(poseDt, realDt)
	local hasWaist = self.joints.Waist ~= nil
	local hasKnees = self.joints.RightKnee ~= nil
	local liftScale = self:_liftScale()

	for channel, joint in self.joints do
		if not joint.frame then
			local frame = frameOf(joint.instance)
			if not frame then
				continue
			end
			joint.frame = frame
			joint.frameInverse = frame:Inverse()
		end

		-- R6 bodies have no waist, so its motion is added to the root joint.
		local mergeWaist = channel == "Root" and not hasWaist
		local pose = base and base[channel]
		local lift = 0
		local under

		if pose then
			local x, y, z = pose[1], pose[2], pose[3]
			if mergeWaist and base.Waist then
				x, y, z = x + base.Waist[1], y + base.Waist[2], z + base.Waist[3]
			end
			if LEGS[channel] and not hasKnees then
				x, z = x * R6_LEG_SCALE, z * R6_LEG_SCALE
			end
			if hasKnees then
				lift = (pose[4] or 0) * liftScale
			end
			under = toTransform(joint, math.rad(x), math.rad(y), math.rad(z), lift)
		elseif UNANIMATED[channel] then
			under = CFrame.identity
		else
			under = joint.instance.Transform
		end

		local result = under
		if weight > 0 then
			local x, y, z, clipLift = self:_clipPose(channel, mergeWaist)
			if x then
				result = under:Lerp(toTransform(joint, x, y, z, lift + clipLift * liftScale), weight)
			end
		end
		joint.instance.Transform = result
	end
end

function PoseAnimator:destroy()
	self.added:Disconnect()
	self.removing:Disconnect()
end

return PoseAnimator
