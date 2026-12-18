-- The always-on body language underneath attacks: a springy ready stance, a low
-- forward-leaning run with the blade trailing, a tucked jump, an open fall and a
-- landing crouch.
--
-- Each pose is channel -> { x, y, z } in degrees, using the same axes as Clips.luau.
-- Root also takes a fourth value: how far to raise or lower the body, in studs.

local Locomotion = {}
Locomotion.__index = Locomotion

local STRIDE_LENGTH = 13 -- studs covered by one full two-step cycle
local FULL_RUN_SPEED = 8 -- speed at which the body has fully settled into the run

local function readyStance(t)
	local breath = math.sin(t * 2.6)
	local sway = math.sin(t * 1.3)
	return {
		Root = { -5, -8 + sway, 0, -0.2 + breath * 0.04 },
		Waist = { -7 + breath * 1.4, 8 - sway, 0 },
		Neck = { 10, 0, 0 },
		RightArm = { 22, 0, 24 + breath * 1.5 },
		RightElbow = { 24, 0, 0 },
		RightWrist = { 0, 0, 0 },
		LeftArm = { 14, 0, -18 - breath * 1.5 },
		LeftElbow = { 32, 0, 0 },
		LeftWrist = { 0, 0, 0 },
		RightLeg = { -1, 0, 8 },
		RightKnee = { -32, 0, 0 },
		RightAnkle = { 30, 0, 0 },
		LeftLeg = { 33, 0, -8 },
		LeftKnee = { -56, 0, 0 },
		LeftAnkle = { 28, 0, 0 },
		Grip = { -38 + breath * 2, 0, 0 },
	}
end

local function running(phase)
	local stride = math.sin(phase)
	local rightTuck = math.max(0, math.cos(phase))
	local leftTuck = math.max(0, -math.cos(phase))
	local bounce = math.abs(stride)
	return {
		Root = { -16, stride * 7, 0, -bounce * 0.3 },
		Waist = { -14, -stride * 12, 0 },
		Neck = { 24, stride * 4, 0 },
		-- The sword arm twists rather than swings back, so going from the ready stance to
		-- the run sweeps the blade around the side instead of down through the floor.
		RightArm = { 10 + stride * 5, -140, 0 },
		RightElbow = { 8, 0, 0 },
		RightWrist = { 0, 0, 0 },
		LeftArm = { 14 + stride * 50, 0, -10 },
		LeftElbow = { 72, 0, 0 },
		LeftWrist = { 0, 0, 0 },
		RightLeg = { 16 + stride * 58, 0, 2 },
		RightKnee = { -26 - rightTuck * 84, 0, 0 },
		RightAnkle = { 14, 0, 0 },
		LeftLeg = { 16 - stride * 58, 0, -2 },
		LeftKnee = { -26 - leftTuck * 84, 0, 0 },
		LeftAnkle = { 14, 0, 0 },
		Grip = { -28 + stride * 4, 0, 0 },
	}
end

local function rising()
	return {
		Root = { -8, 0, 0, 0 },
		Waist = { -6, 6, 0 },
		Neck = { 8, 0, 0 },
		RightArm = { 20, 0, 52 },
		RightElbow = { 14, 0, 0 },
		RightWrist = { 0, 0, 0 },
		LeftArm = { 128, 0, -20 },
		LeftElbow = { 22, 0, 0 },
		LeftWrist = { 0, 0, 0 },
		RightLeg = { -14, 0, 4 },
		RightKnee = { -48, 0, 0 },
		RightAnkle = { -14, 0, 0 },
		LeftLeg = { 62, 0, -4 },
		LeftKnee = { -98, 0, 0 },
		LeftAnkle = { -8, 0, 0 },
		Grip = { -40, 0, 0 },
	}
end

local function falling(t)
	local flutter = math.sin(t * 14)
	return {
		Root = { -2, 0, 0, 0 },
		Waist = { 3, 0, 0 },
		Neck = { -6, 0, 0 },
		RightArm = { 10, 0, 64 + flutter * 3 },
		RightElbow = { 16, 0, 0 },
		RightWrist = { 0, 0, 0 },
		LeftArm = { 4, 0, -60 - flutter * 3 },
		LeftElbow = { 22, 0, 0 },
		LeftWrist = { 0, 0, 0 },
		RightLeg = { 26 + flutter * 3, 0, 4 },
		RightKnee = { -38, 0, 0 },
		RightAnkle = { -12, 0, 0 },
		LeftLeg = { -6 - flutter * 3, 0, -4 },
		LeftKnee = { -30, 0, 0 },
		LeftAnkle = { -12, 0, 0 },
		Grip = { -12, 0, 0 }, -- blade level, so it clears the floor on touchdown
	}
end

local function mix(from, to, alpha)
	return from + (to - from) * alpha
end

local function blend(a, b, alpha)
	if alpha <= 0 then
		return a
	elseif alpha >= 1 then
		return b
	end

	local result = {}
	for channel, from in a do
		local to = b[channel]
		result[channel] = {
			mix(from[1], to[1], alpha),
			mix(from[2], to[2], alpha),
			mix(from[3], to[3], alpha),
			mix(from[4] or 0, to[4] or 0, alpha),
		}
	end
	return result
end

local function addLanding(pose, amount)
	pose.Root[4] = (pose.Root[4] or 0) - 0.5 * amount
	pose.Waist[1] -= 16 * amount
	pose.Grip[1] += 20 * amount -- tip the blade up as the body dips, to keep it off the floor
	for _, side in { "Right", "Left" } do
		pose[side .. "Leg"][1] += 22 * amount
		pose[side .. "Knee"][1] -= 44 * amount
		pose[side .. "Ankle"][1] += 22 * amount
	end
end

local function approach(current, target, rate, dt)
	return current + (target - current) * (1 - math.exp(-rate * dt))
end

function Locomotion.new()
	return setmetatable({
		clock = 0,
		phase = 0,
		run = 0,
		air = 0,
		fall = 0,
		landing = 0,
		wasGrounded = true,
		lastFallSpeed = 0,
	}, Locomotion)
end

function Locomotion:step(dt, speed, grounded, verticalSpeed)
	self.clock += dt
	self.phase += dt * speed / STRIDE_LENGTH * math.pi * 2

	if grounded and not self.wasGrounded then
		self.landing = math.clamp(self.lastFallSpeed / 70, 0.25, 1)
	end
	if not grounded then
		self.lastFallSpeed = math.max(0, -verticalSpeed)
	end
	self.wasGrounded = grounded
	self.landing = math.max(0, self.landing - dt * 6)

	self.run = approach(self.run, math.clamp(speed / FULL_RUN_SPEED, 0, 1), 14, dt)
	self.air = approach(self.air, grounded and 0 or 1, 18, dt)
	self.fall = approach(self.fall, verticalSpeed < 0 and 1 or 0, 10, dt)

	local ground = blend(readyStance(self.clock), running(self.phase), self.run)
	local airborne = blend(rising(), falling(self.clock), self.fall)
	local pose = blend(ground, airborne, self.air)

	if self.landing > 0 then
		addLanding(pose, self.landing)
	end
	return pose
end

return Locomotion
