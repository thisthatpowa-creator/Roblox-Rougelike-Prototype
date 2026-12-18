-- Procedural pose clips, so the prototype runs without uploading animation assets.
--
-- Each channel is { x, y, z } in degrees, measured in the parent body part's space:
--   arms and legs:  x = swing forward, y = sweep toward the character's left,
--                   z = lift out to the side (positive for the right limb)
--   Waist and Root: x = lean back (negative leans forward), y = turn left, z = tilt left
--   Grip:           rotates the weapon inside the hand. 0 = blade up when the arm points
--                   forward, -90 = blade extended in line with the arm
--
-- Values interpolate numerically, so Root can pass 360 for full flips and spins.
-- Root takes an optional fourth number: how far to raise the body, in studs, so a roll
-- can turn around the middle of the body instead of the hips.
-- Each key eases in and out by default; ease = "out" snaps then settles, "linear" is even.
-- Channels: Root, Waist, Neck, RightArm, LeftArm, RightElbow, LeftElbow, RightWrist,
--           LeftWrist, RightLeg, LeftLeg, RightKnee, LeftKnee, RightAnkle, LeftAnkle, Grip
-- A channel a clip leaves out keeps showing the current idle, run or jump pose.
-- R6 avatars have no Waist joint, so Waist is added to Root; elbows and knees are skipped.

local Clips = {}

Clips.Ground1 = { -- right-to-left horizontal slash
	duration = 0.34,
	keys = {
		{ t = 0, Root = { -4, -8, 0 }, Waist = { -6, -36, 0 }, RightArm = { 72, -88, 0 }, RightElbow = { 18, 0, 0 }, LeftArm = { -16, 0, -24 }, RightLeg = { -16, 0, 0 }, LeftLeg = { 24, 0, 0 }, Grip = { -84, 0, 0 } },
		{ t = 0.06, Waist = { -6, -44, 0 }, RightArm = { 74, -98, 0 }, Grip = { -84, 0, 0 } },
		{ t = 0.15, ease = "out", Root = { -8, 10, 0 }, Waist = { -8, 44, 0 }, RightArm = { 86, 78, 0 }, RightElbow = { 4, 0, 0 }, LeftArm = { -30, 0, -34 }, Grip = { -94, 0, 0 } },
		{ t = 0.34, Root = { -3, 6, 0 }, Waist = { -3, 22, 0 }, RightArm = { 60, 64, 0 }, RightElbow = { 16, 0, 0 }, LeftArm = { -12, 0, -18 }, RightLeg = { -8, 0, 0 }, LeftLeg = { 12, 0, 0 }, Grip = { -72, 0, 0 } },
	},
}

Clips.Ground2 = { -- left-to-right backhand
	duration = 0.32,
	keys = {
		{ t = 0, Root = { -4, 8, 0 }, Waist = { -6, 40, 0 }, RightArm = { 78, 82, 0 }, RightElbow = { 22, 0, 0 }, LeftArm = { -24, 0, -30 }, RightLeg = { 22, 0, 0 }, LeftLeg = { -18, 0, 0 }, Grip = { -90, 0, 0 } },
		{ t = 0.05, Waist = { -6, 48, 0 }, RightArm = { 78, 92, 0 }, Grip = { -90, 0, 0 } },
		{ t = 0.14, ease = "out", Root = { -8, -10, 0 }, Waist = { -8, -46, 0 }, RightArm = { 88, -90, 0 }, RightElbow = { 4, 0, 0 }, LeftArm = { 18, 0, -14 }, Grip = { -94, 0, 0 } },
		{ t = 0.32, Root = { -3, -6, 0 }, Waist = { -3, -24, 0 }, RightArm = { 56, -86, 0 }, RightElbow = { 18, 0, 0 }, LeftArm = { 6, 0, -14 }, RightLeg = { 12, 0, 0 }, LeftLeg = { -8, 0, 0 }, Grip = { -70, 0, 0 } },
	},
}

Clips.Ground3 = { -- overhead chop
	duration = 0.38,
	keys = {
		{ t = 0, Root = { 8, 0, 0 }, Waist = { 12, 0, 0 }, RightArm = { 178, -12, 0 }, RightElbow = { 30, 0, 0 }, LeftArm = { 60, 0, -14 }, RightLeg = { -20, 0, 0 }, LeftLeg = { 30, 0, 0 }, Grip = { -92, 0, 0 } },
		{ t = 0.07, Root = { 10, 0, 0 }, Waist = { 16, 0, 0 }, RightArm = { 188, -12, 0 }, Grip = { -92, 0, 0 } },
		{ t = 0.17, ease = "out", Root = { -14, 0, 0 }, Waist = { -22, 0, 0 }, RightArm = { 86, -4, 0 }, RightElbow = { 4, 0, 0 }, LeftArm = { -24, 0, -24 }, Grip = { -62, 0, 0 } },
		{ t = 0.38, Root = { -6, 0, 0 }, Waist = { -10, 0, 0 }, RightArm = { 62, -8, 0 }, RightElbow = { 14, 0, 0 }, LeftArm = { -12, 0, -18 }, RightLeg = { -10, 0, 0 }, LeftLeg = { 16, 0, 0 }, Grip = { -52, 0, 0 } },
	},
}

Clips.Ground4 = { -- spinning finisher
	duration = 0.62,
	keys = {
		{ t = 0, Root = { -4, -24, 0 }, Waist = { -6, -30, 0 }, RightArm = { 84, -84, 0 }, RightElbow = { 10, 0, 0 }, LeftArm = { 8, 0, -48 }, RightLeg = { -18, 0, 0 }, LeftLeg = { 26, 0, 0 }, Grip = { -92, 0, 0 } },
		{ t = 0.08, Root = { -4, -36, 0 }, Waist = { -6, -34, 0 }, RightArm = { 84, -92, 0 }, Grip = { -92, 0, 0 } },
		{ t = 0.32, ease = "out", Root = { -10, 372, 0 }, Waist = { -8, 22, 0 }, RightArm = { 88, 34, 0 }, RightElbow = { 0, 0, 0 }, LeftArm = { -20, 0, -60 }, Grip = { -94, 0, 0 } },
		{ t = 0.62, Root = { -3, 360, 0 }, Waist = { -2, 10, 0 }, RightArm = { 54, 22, 0 }, RightElbow = { 16, 0, 0 }, LeftArm = { -8, 0, -22 }, RightLeg = { -8, 0, 0 }, LeftLeg = { 10, 0, 0 }, Grip = { -60, 0, 0 } },
	},
}

Clips.Air1 = { -- descending diagonal
	duration = 0.34,
	keys = {
		{ t = 0, Root = { -10, -8, 0 }, Waist = { -2, -30, 0 }, RightArm = { 138, -62, 0 }, RightElbow = { 22, 0, 0 }, LeftArm = { -20, 0, -40 }, RightLeg = { 30, 0, 0 }, LeftLeg = { -24, 0, 0 }, RightKnee = { -50, 0, 0 }, LeftKnee = { -30, 0, 0 }, Grip = { -90, 0, 0 } },
		{ t = 0.15, ease = "out", Root = { -18, 8, 0 }, Waist = { -14, 34, 0 }, RightArm = { 38, 54, 0 }, RightElbow = { 2, 0, 0 }, LeftArm = { -36, 0, -44 }, Grip = { -94, 0, 0 } },
		{ t = 0.34, Root = { -10, 4, 0 }, Waist = { -6, 16, 0 }, RightArm = { 44, 44, 0 }, RightElbow = { 16, 0, 0 }, LeftArm = { -16, 0, -30 }, RightLeg = { 16, 0, 0 }, LeftLeg = { -10, 0, 0 }, Grip = { -70, 0, 0 } },
	},
}

Clips.Air2 = { -- rising reverse diagonal
	duration = 0.34,
	keys = {
		{ t = 0, Root = { -14, 8, 0 }, Waist = { -10, 32, 0 }, RightArm = { 36, 62, 0 }, RightElbow = { 18, 0, 0 }, LeftArm = { -26, 0, -36 }, RightLeg = { -20, 0, 0 }, LeftLeg = { 32, 0, 0 }, RightKnee = { -30, 0, 0 }, LeftKnee = { -55, 0, 0 }, Grip = { -92, 0, 0 } },
		{ t = 0.15, ease = "out", Root = { -4, -10, 0 }, Waist = { 6, -38, 0 }, RightArm = { 142, -76, 0 }, RightElbow = { 2, 0, 0 }, LeftArm = { -10, 0, -50 }, Grip = { -94, 0, 0 } },
		{ t = 0.34, Root = { -8, -4, 0 }, Waist = { 0, -18, 0 }, RightArm = { 118, -58, 0 }, RightElbow = { 16, 0, 0 }, LeftArm = { -14, 0, -32 }, RightLeg = { -10, 0, 0 }, LeftLeg = { 18, 0, 0 }, Grip = { -70, 0, 0 } },
	},
}

Clips.Air3 = { -- somersault smash
	duration = 0.52,
	keys = {
		{ t = 0, Root = { 18, 0, 0 }, Waist = { 14, 0, 0 }, RightArm = { 182, -6, 0 }, RightElbow = { 26, 0, 0 }, LeftArm = { 40, 0, -30 }, RightLeg = { 34, 0, 0 }, LeftLeg = { 44, 0, 0 }, RightKnee = { -70, 0, 0 }, LeftKnee = { -70, 0, 0 }, Grip = { -92, 0, 0 } },
		{ t = 0.28, ease = "out", Root = { -372, 0, 0 }, Waist = { -24, 0, 0 }, RightArm = { 30, -2, 0 }, RightElbow = { 2, 0, 0 }, LeftArm = { -30, 0, -30 }, RightLeg = { 20, 0, 0 }, LeftLeg = { 28, 0, 0 }, Grip = { -86, 0, 0 } },
		{ t = 0.52, Root = { -360, 0, 0 }, Waist = { -6, 0, 0 }, RightArm = { 20, -4, 0 }, RightElbow = { 14, 0, 0 }, LeftArm = { -10, 0, -22 }, RightLeg = { 8, 0, 0 }, LeftLeg = { 14, 0, 0 }, RightKnee = { -20, 0, 0 }, LeftKnee = { -20, 0, 0 }, Grip = { -64, 0, 0 } },
	},
}

-- The Lance Art. The first pose is held for the whole dash: blade couched at the hip,
-- pointing ahead (the arm sweeps left by as much as the body is turned right). Then the
-- arm locks straight out in a deep lunge. The elbow stays bent through the wind-up: if it
-- straightened before the shoulder rose, the blade would dip through the floor.
Clips.LanceThrust = {
	duration = 0.5,
	keys = {
		{ t = 0, Root = { -6, -16, 0 }, Waist = { -4, -20, 0 }, RightArm = { 14, 36, 8 }, RightElbow = { 96, 0, 0 }, LeftArm = { 66, 30, 0 }, LeftElbow = { 20, 0, 0 }, RightLeg = { -24, 0, 0 }, LeftLeg = { 30, 0, 0 }, RightKnee = { -10, 0, 0 }, LeftKnee = { -30, 0, 0 }, Grip = { -88, 0, 0 } },
		{ t = 0.05, Root = { -6, -20, 0 }, Waist = { -4, -24, 0 }, RightArm = { 10, 44, 8 }, RightElbow = { 96, 0, 0 }, Grip = { -88, 0, 0 } },
		{ t = 0.16, ease = "out", Root = { -14, 10, 0 }, Waist = { -10, 14, 0 }, RightArm = { 120, -22, 0 }, RightElbow = { 0, 0, 0 }, LeftArm = { -50, 0, -30 }, LeftElbow = { 10, 0, 0 }, RightLeg = { 46, 0, 0 }, LeftLeg = { -32, 0, 0 }, RightKnee = { -52, 0, 0 }, LeftKnee = { -6, 0, 0 }, Grip = { -90, 0, 0 } },
		{ t = 0.5, Root = { -6, 6, 0 }, Waist = { -4, 8, 0 }, RightArm = { 94, -12, 0 }, RightElbow = { 10, 0, 0 }, LeftArm = { -22, 0, -20 }, LeftElbow = { 16, 0, 0 }, RightLeg = { 22, 0, 0 }, LeftLeg = { -16, 0, 0 }, RightKnee = { -26, 0, 0 }, LeftKnee = { -4, 0, 0 }, Grip = { -84, 0, 0 } },
	},
}

-- The Scythe Art: a crouch, and one full turn with the blade held wide, at about knee
-- height. Any lower and the tip cuts through the floor.
Clips.ScytheSweep = {
	duration = 0.66,
	keys = {
		{ t = 0, Root = { -6, -40, 0, -0.5 }, Waist = { -6, -30, 0 }, RightArm = { 82, -96, 0 }, RightElbow = { 14, 0, 0 }, LeftArm = { 40, 30, 0 }, LeftElbow = { 40, 0, 0 }, RightLeg = { 46, 0, 0 }, LeftLeg = { 46, 0, 0 }, RightKnee = { -92, 0, 0 }, LeftKnee = { -92, 0, 0 }, Grip = { -90, 0, 0 } },
		{ t = 0.1, Root = { -6, -58, 0, -0.55 }, Waist = { -6, -36, 0 }, RightArm = { 82, -104, 0 }, Grip = { -90, 0, 0 } },
		{ t = 0.36, ease = "out", Root = { -8, 330, 0, -0.55 }, Waist = { -8, 30, 0 }, RightArm = { 84, 40, 0 }, RightElbow = { 0, 0, 0 }, LeftArm = { -10, 0, -70 }, LeftElbow = { 10, 0, 0 }, RightLeg = { 46, 0, 0 }, LeftLeg = { 46, 0, 0 }, RightKnee = { -92, 0, 0 }, LeftKnee = { -92, 0, 0 }, Grip = { -92, 0, 0 } },
		{ t = 0.66, Root = { -3, 360, 0, 0 }, Waist = { -2, 10, 0 }, RightArm = { 50, 24, 0 }, RightElbow = { 16, 0, 0 }, LeftArm = { -8, 0, -22 }, LeftElbow = { 10, 0, 0 }, RightLeg = { -8, 0, 0 }, LeftLeg = { 10, 0, 0 }, RightKnee = { -10, 0, 0 }, LeftKnee = { -10, 0, 0 }, Grip = { -64, 0, 0 } },
	},
}

-- Tucked forward somersault. The sword arm twists so the blade points out to the side,
-- level with the ground: that is the one direction a full body flip never sweeps through
-- the floor, and getting there from the ready stance is a flat turn rather than a dip.
Clips.Roll = {
	duration = 0.36,
	keys = {
		{ t = 0, Root = { 0, 0, 0, -0.3 }, Waist = { -50, 0, 0 }, Neck = { -30, 0, 0 }, RightArm = { 8, -90, 0 }, LeftArm = { 70, 20, 0 }, RightElbow = { 0, 0, 0 }, LeftElbow = { 80, 0, 0 }, RightLeg = { 96, 0, 0 }, LeftLeg = { 96, 0, 0 }, RightKnee = { -120, 0, 0 }, LeftKnee = { -120, 0, 0 }, RightAnkle = { 0, 0, 0 }, LeftAnkle = { 0, 0, 0 }, Grip = { 0, 0, 0 } },
		{ t = 0.16, ease = "linear", Root = { -180, 0, 0, 1.3 } },
		{ t = 0.32, ease = "linear", Root = { -360, 0, 0, -0.3 }, Waist = { -50, 0, 0 }, Neck = { -30, 0, 0 }, RightArm = { 8, -90, 0 }, LeftArm = { 70, 20, 0 }, RightElbow = { 0, 0, 0 }, LeftElbow = { 80, 0, 0 }, RightLeg = { 96, 0, 0 }, LeftLeg = { 96, 0, 0 }, RightKnee = { -120, 0, 0 }, LeftKnee = { -120, 0, 0 }, Grip = { 0, 0, 0 } },
		{ t = 0.36, Root = { -360, 0, 0, -0.3 }, Waist = { -24, 0, 0 }, Neck = { -6, 0, 0 }, RightArm = { 12, -60, 0 }, LeftArm = { 30, 0, -10 }, RightElbow = { 8, 0, 0 }, LeftElbow = { 40, 0, 0 }, RightLeg = { 50, 0, 0 }, LeftLeg = { 50, 0, 0 }, RightKnee = { -70, 0, 0 }, LeftKnee = { -70, 0, 0 }, Grip = { -12, 0, 0 } },
	},
}

Clips.Flip = { -- double jump
	duration = 0.38,
	keys = {
		{ t = 0, Root = { 0, 0, 0 }, RightArm = { 40, 0, 20 }, LeftArm = { 40, 0, -20 }, RightLeg = { 70, 0, 0 }, LeftLeg = { 70, 0, 0 }, RightKnee = { -90, 0, 0 }, LeftKnee = { -90, 0, 0 }, Grip = { -60, 0, 0 } },
		{ t = 0.34, ease = "out", Root = { -360, 0, 0 } },
		{ t = 0.38, Root = { -360, 0, 0 }, RightArm = { 20, 0, 20 }, LeftArm = { 20, 0, -20 }, RightLeg = { 20, 0, 0 }, LeftLeg = { 20, 0, 0 }, RightKnee = { -30, 0, 0 }, LeftKnee = { -30, 0, 0 }, Grip = { -40, 0, 0 } },
	},
}

Clips.AirDash = {
	duration = 0.26,
	keys = {
		{ t = 0, Root = { -50, 0, 0 }, RightArm = { -56, 0, 16 }, LeftArm = { -56, 0, -16 }, RightLeg = { -22, 0, 0 }, LeftLeg = { -30, 0, 0 }, Grip = { -90, 0, 0 } },
		{ t = 0.26, Root = { -36, 0, 0 }, RightArm = { -40, 0, 16 }, LeftArm = { -40, 0, -16 }, RightLeg = { -14, 0, 0 }, LeftLeg = { -20, 0, 0 }, Grip = { -90, 0, 0 } },
	},
}

Clips.Glide = { -- arms spread, held until stopped
	duration = 0.2,
	keys = {
		{ t = 0, Root = { -22, 0, 0 }, RightArm = { 0, 0, 60 }, LeftArm = { 0, 0, -60 }, RightLeg = { -8, 0, 0 }, LeftLeg = { -8, 0, 0 }, Grip = { -60, 0, 0 } },
		{ t = 0.2, Root = { -40, 0, 0 }, RightArm = { 0, 0, 96 }, LeftArm = { 0, 0, -96 }, RightLeg = { -14, 0, 0 }, LeftLeg = { -14, 0, 0 }, Grip = { -90, 0, 0 } },
	},
}

Clips.Guard = {
	duration = 0.5,
	keys = {
		{ t = 0, Waist = { 0, 8, 0 }, RightArm = { 60, 10, 0 }, RightElbow = { 30, 0, 0 }, LeftArm = { 20, 0, -10 }, RightLeg = { -14, 0, 0 }, LeftLeg = { 18, 0, 0 }, Grip = { -30, 0, 0 } },
		{ t = 0.07, ease = "out", Waist = { 4, 20, 0 }, RightArm = { 96, 32, 0 }, RightElbow = { 46, 0, 0 }, LeftArm = { 34, 0, -12 }, Grip = { 0, 0, 0 } },
		{ t = 0.5, Waist = { 2, 14, 0 }, RightArm = { 84, 24, 0 }, RightElbow = { 36, 0, 0 }, LeftArm = { 22, 0, -12 }, RightLeg = { -10, 0, 0 }, LeftLeg = { 12, 0, 0 }, Grip = { -10, 0, 0 } },
	},
}

Clips.Parry = { -- knocks the blow aside after a well-timed guard
	duration = 0.34,
	keys = {
		{ t = 0, Waist = { 4, 20, 0 }, RightArm = { 96, 32, 0 }, RightElbow = { 46, 0, 0 }, LeftArm = { 34, 0, -12 }, Grip = { 0, 0, 0 } },
		{ t = 0.1, ease = "out", Root = { -4, -8, 0 }, Waist = { -6, -34, 0 }, RightArm = { 84, -72, 0 }, RightElbow = { 4, 0, 0 }, LeftArm = { 10, 0, -40 }, Grip = { -88, 0, 0 } },
		{ t = 0.34, Root = { -2, -4, 0 }, Waist = { -3, -16, 0 }, RightArm = { 60, -60, 0 }, RightElbow = { 14, 0, 0 }, LeftArm = { 8, 0, -24 }, Grip = { -70, 0, 0 } },
	},
}

-- Spells release at 0.16 seconds, the moment each of these reaches its full pose.

Clips.CastFire = { -- thrusts the blade at the target
	duration = 0.42,
	keys = {
		{ t = 0, Root = { 2, -10, 0 }, Waist = { 4, -24, 0 }, RightArm = { 30, -20, 14 }, RightElbow = { 80, 0, 0 }, LeftArm = { 60, 20, 0 }, LeftElbow = { 30, 0, 0 }, Grip = { -80, 0, 0 } },
		{ t = 0.16, ease = "out", Root = { -8, 6, 0 }, Waist = { -8, 16, 0 }, RightArm = { 92, 8, 0 }, RightElbow = { 2, 0, 0 }, LeftArm = { -30, 0, -30 }, LeftElbow = { 20, 0, 0 }, Grip = { -92, 0, 0 } },
		{ t = 0.42, Root = { -4, 4, 0 }, Waist = { -4, 8, 0 }, RightArm = { 80, 6, 0 }, RightElbow = { 12, 0, 0 }, LeftArm = { -16, 0, -20 }, LeftElbow = { 20, 0, 0 }, Grip = { -84, 0, 0 } },
	},
}

Clips.CastBlizzard = { -- sweeps the blade across to fan the shards out
	duration = 0.42,
	keys = {
		{ t = 0, Root = { -2, 8, 0 }, Waist = { -4, 30, 0 }, RightArm = { 80, 70, 0 }, RightElbow = { 30, 0, 0 }, LeftArm = { 10, 0, -30 }, Grip = { -90, 0, 0 } },
		{ t = 0.16, ease = "out", Root = { -6, -8, 0 }, Waist = { -6, -30, 0 }, RightArm = { 86, -60, 0 }, RightElbow = { 2, 0, 0 }, LeftArm = { 40, 30, 0 }, Grip = { -92, 0, 0 } },
		{ t = 0.42, Root = { -3, -4, 0 }, Waist = { -3, -14, 0 }, RightArm = { 70, -50, 0 }, RightElbow = { 14, 0, 0 }, LeftArm = { 20, 10, -10 }, Grip = { -80, 0, 0 } },
	},
}

Clips.CastThunder = { -- raises the blade to call the strike down
	duration = 0.42,
	keys = {
		{ t = 0, Root = { -6, 0, 0 }, Waist = { -8, 0, 0 }, Neck = { -6, 0, 0 }, RightArm = { 40, 0, 10 }, RightElbow = { 60, 0, 0 }, LeftArm = { 10, 0, -20 }, Grip = { -60, 0, 0 } },
		{ t = 0.16, ease = "out", Root = { 6, 0, 0 }, Waist = { 8, 0, 0 }, Neck = { 16, 0, 0 }, RightArm = { 172, 0, 6 }, RightElbow = { 2, 0, 0 }, LeftArm = { -10, 0, -50 }, Grip = { -90, 0, 0 } },
		{ t = 0.42, Root = { 3, 0, 0 }, Waist = { 4, 0, 0 }, Neck = { 10, 0, 0 }, RightArm = { 160, 0, 8 }, RightElbow = { 10, 0, 0 }, LeftArm = { -6, 0, -36 }, Grip = { -84, 0, 0 } },
	},
}

Clips.CastCure = { -- holds the blade aloft, free hand to the chest
	duration = 0.42,
	keys = {
		{ t = 0, Waist = { -4, 0, 0 }, Neck = { -4, 0, 0 }, RightArm = { 60, 10, 0 }, RightElbow = { 50, 0, 0 }, LeftArm = { 30, 20, 0 }, LeftElbow = { 60, 0, 0 }, Grip = { -40, 0, 0 } },
		{ t = 0.16, ease = "out", Waist = { 4, 0, 0 }, Neck = { 12, 0, 0 }, RightArm = { 150, 14, 0 }, RightElbow = { 20, 0, 0 }, LeftArm = { 64, 46, 0 }, LeftElbow = { 104, 0, 0 }, Grip = { -70, 0, 0 } },
		{ t = 0.42, Waist = { 2, 0, 0 }, Neck = { 6, 0, 0 }, RightArm = { 136, 12, 0 }, RightElbow = { 24, 0, 0 }, LeftArm = { 56, 40, 0 }, LeftElbow = { 96, 0, 0 }, Grip = { -60, 0, 0 } },
	},
}

Clips.CastWind = { -- one full turn with the blade whirling overhead
	duration = 0.42,
	keys = {
		{ t = 0, Root = { 0, -24, 0 }, Waist = { 2, -18, 0 }, RightArm = { 150, -30, 0 }, RightElbow = { 34, 0, 0 }, LeftArm = { 20, 0, -44 }, RightLeg = { -10, 0, 0 }, LeftLeg = { 14, 0, 0 }, Grip = { -40, 0, 0 } },
		{ t = 0.16, ease = "out", Root = { -4, 190, 0 }, Waist = { 4, 14, 0 }, RightArm = { 164, 20, 0 }, RightElbow = { 8, 0, 0 }, LeftArm = { 0, 0, -78 }, Grip = { -30, 0, 0 } },
		{ t = 0.34, ease = "out", Root = { -2, 366, 0 }, Waist = { 2, 8, 0 }, RightArm = { 150, 16, 0 }, RightElbow = { 14, 0, 0 }, LeftArm = { 4, 0, -50 }, Grip = { -36, 0, 0 } },
		{ t = 0.42, Root = { 0, 360, 0 }, Waist = { 0, 4, 0 }, RightArm = { 120, 10, 0 }, RightElbow = { 20, 0, 0 }, LeftArm = { 6, 0, -30 }, RightLeg = { -6, 0, 0 }, LeftLeg = { 8, 0, 0 }, Grip = { -50, 0, 0 } },
	},
}

Clips.CastStop = { -- free hand thrust out flat, blade held upright at the shoulder
	duration = 0.42,
	keys = {
		{ t = 0, Root = { 0, 10, 0 }, Waist = { -2, 20, 0 }, RightArm = { 20, -10, 14 }, RightElbow = { 50, 0, 0 }, LeftArm = { 40, 10, 0 }, LeftElbow = { 90, 0, 0 }, Grip = { -40, 0, 0 } },
		{ t = 0.16, ease = "out", Root = { -6, -14, 0 }, Waist = { -6, -26, 0 }, RightArm = { 24, -16, 24 }, RightElbow = { 76, 0, 0 }, LeftArm = { 92, 8, 0 }, LeftElbow = { 4, 0, 0 }, RightLeg = { 16, 0, 0 }, LeftLeg = { -14, 0, 0 }, Grip = { -10, 0, 0 } },
		{ t = 0.42, Root = { -3, -8, 0 }, Waist = { -3, -14, 0 }, RightArm = { 22, -12, 20 }, RightElbow = { 66, 0, 0 }, LeftArm = { 80, 6, 0 }, LeftElbow = { 10, 0, 0 }, RightLeg = { 10, 0, 0 }, LeftLeg = { -8, 0, 0 }, Grip = { -18, 0, 0 } },
	},
}

Clips.CastDefend = { -- blade held upright in front in both hands
	duration = 0.42,
	keys = {
		{ t = 0, Waist = { -4, 0, 0 }, RightArm = { 40, 10, 0 }, RightElbow = { 40, 0, 0 }, LeftArm = { 30, -10, 0 }, LeftElbow = { 50, 0, 0 }, Grip = { -30, 0, 0 } },
		{ t = 0.16, ease = "out", Root = { 2, 0, 0 }, Waist = { 4, 0, 0 }, RightArm = { 84, 26, 0 }, RightElbow = { 30, 0, 0 }, LeftArm = { 84, -28, 0 }, LeftElbow = { 36, 0, 0 }, RightLeg = { -12, 0, 0 }, LeftLeg = { 14, 0, 0 }, Grip = { 0, 0, 0 } },
		{ t = 0.42, Root = { 1, 0, 0 }, Waist = { 2, 0, 0 }, RightArm = { 76, 22, 0 }, RightElbow = { 34, 0, 0 }, LeftArm = { 70, -22, 0 }, LeftElbow = { 40, 0, 0 }, RightLeg = { -8, 0, 0 }, LeftLeg = { 10, 0, 0 }, Grip = { -8, 0, 0 } },
	},
}

Clips.Drink = { -- using an item
	duration = 0.5,
	keys = {
		{ t = 0, LeftArm = { 40, 10, 0 }, LeftElbow = { 50, 0, 0 }, Neck = { 0, 0, 0 } },
		{ t = 0.18, ease = "out", LeftArm = { 118, -24, 0 }, LeftElbow = { 96, 0, 0 }, Neck = { 22, 0, 0 } },
		{ t = 0.36, LeftArm = { 122, -24, 0 }, LeftElbow = { 100, 0, 0 }, Neck = { 26, 0, 0 } },
		{ t = 0.5, LeftArm = { 40, 0, -10 }, LeftElbow = { 40, 0, 0 }, Neck = { 4, 0, 0 } },
	},
}

Clips.Flinch = {
	duration = 0.32,
	keys = {
		{ t = 0, Root = { 10, 0, 0 }, Waist = { 22, 0, 0 }, Neck = { 12, 0, 0 }, RightArm = { -10, 0, 28 }, LeftArm = { -10, 0, -28 }, Grip = { -60, 0, 0 } },
		{ t = 0.32, Root = { 4, 0, 0 }, Waist = { 8, 0, 0 }, Neck = { 4, 0, 0 }, RightArm = { 0, 0, 10 }, LeftArm = { 0, 0, -10 }, Grip = { -30, 0, 0 } },
	},
}

return Clips
