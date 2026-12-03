--!strict
-- Central tuning configuration for the Arcade Football sandbox.
-- Includes pitch/stadium geometry, circular domed dressing room lobby geometry,
-- 5-minute 2-half match, post-goal celebration focus window, skippable goal
-- replay rules (yards + 3-phase slow/0.75x/slow), calmer movement & dribbling,
-- time-scaled ball physics, speed-scaled flick-ups, quick-tap knock-on push
-- touches, loose-ball shot/volley pre-loading with W ball-homing, balanced
-- action cooldowns (20s Power Shot, 3s Slide Tackle, 1.5s Poke), and dual GK AI.

local Config = {
	GameName = "Roblox_Slop Arcade Football",

	Pitch = {
		Length = 380, -- Z runs from -190 (North/Away Goal) to +190 (South/Home Goal)
		LengthYards = 120, -- Standard 120-yard pitch (380/120 ≈ 3.167 studs/yd: Pen spot = 12 yds, Box = 18 yds, Halfway = 60 yds)
		Width = 248, -- X runs from -124 to +124
		ApronPadding = 42,
		LineWidth = 1.1,
		CenterCircleRadius = 26,
		PenaltyBoxWidth = 114,
		PenaltyBoxDepth = 50,
		GoalBoxWidth = 54,
		GoalBoxDepth = 18,
		PenaltySpotOffset = 34,
		CornerArcRadius = 5.5,
	},

	Goal = {
		Width = 38,
		Height = 14.5,
		Depth = 12.5,
		PostThickness = 0.65,
		AwayGoalZ = -190,
		HomeGoalZ = 190,
	},

	-- Circular Domed Dressing Room Lobby (elevated cleanly above the stadium at Y = 120)
	-- Uses a soft, lighter Red & Blue team palette paired with clean white dressing room walls
	Lobby = {
		Center = Vector3.new(0, 120, 0),
		Radius = 56,
		WallHeight = 26,
		DomeHeight = 20,
		Segments = 32,
		CenterDaisRadius = 11.5,
		SpawnPos = Vector3.new(0, 123.65, 22),
		RedColor = Color3.fromRGB(224, 96, 102), -- Soft light coral-crimson red
		RedAccent = Color3.fromRGB(246, 152, 156),
		RedFloorTint = Color3.fromRGB(248, 226, 228),
		BlueColor = Color3.fromRGB(88, 156, 232), -- Soft light sky-cerulean blue
		BlueAccent = Color3.fromRGB(148, 198, 248),
		BlueFloorTint = Color3.fromRGB(222, 236, 250),
	},

	Camera = {
		DefaultDistance = 12.5,
		MinThirdPersonDistance = 6.5,
		MaxThirdPersonDistance = 18.0,
		FirstPersonThreshold = 3.2,
		FocusHeight = 2.55,
		FirstPersonEyeHeight = 2.80,
		ShoulderOffset = 0,
		DefaultPitchDeg = -13,
		MinPitchDeg = -46,
		MaxPitchDeg = 32,
		MouseSensitivity = 0.24,
		FollowSmoothness = 26,
		FieldOfView = 70,
		ShotZoomIn = 2.6,
		PowerShotZoomIn = 3.6,
		ShotFovDelta = -5.5,
		PowerShotFovDelta = -8.5,
		CurveIdleShift = 2.0,
		CurveShootShift = 2.8,
		CurveIdleRollDeg = 3.0,
		CurveShootRollDeg = 5.0,
	},

	-- Deliberate, calmer footballer movement + crisp vertical jump (one-footed in motion, two-footed standing)
	Movement = {
		WalkSpeed = 12.6,
		SprintSpeed = 19.6,
		DribbleSpeedMultiplier = 0.94,
		Acceleration = 78,
		Deceleration = 74,
		TurnResponsiveness = 15,
		MaxStamina = 100,
		StaminaDrainPerSec = 20,
		StaminaRegenPerSec = 22,
		StaminaExhaustCooldown = 1.6,
		JumpVelocity = 19.0,
		StandingJumpVelocity = 20.0,
		JumpGravity = 58,
		JumpCooldown = 0.42,
		JumpHorizontalCarry = 0.56,
		JumpMaxHorizontalSpeed = 9.8,
		JumpStandingMaxAirSpeed = 4.0,
		JumpAirControlAccel = 11,
	},

	-- Time-scaled gliding football (~0.84x speed + 0.706x effective gravity preserves exact range & arc height)
	Ball = {
		Radius = 1.05,
		SpawnPos = Vector3.new(0, 1.05, 0),
		PlayerKickoffPos = Vector3.new(0, 3.65, 24),

		GravityScale = 0.438,
		MagnusStrength = 0.48,
		AirDrag = 0.044,
		GroundDrag = 1.24,
		SpinDecayAir = 0.22,
		SpinDecayGround = 2.1,

		ClaimRange = 3.85,
		ClaimMaxHeight = 2.35,
		ClaimMaxSpeed = 115,
		BodyDeflectRadius = 2.3,

		TrapMinHeight = 1.35,
		TrapChestMinHeight = 3.65,
		TrapMaxHeight = 6.20,
		TrapRange = 4.3,
		TrapMaxSpeed = 118,

		FootLeadForward = 2.35,
		FootSideOffset = 0.28,
		DribbleTapInterval = 0.25,
	},

	Actions = {
		ChargeFillTime = 1.15,
		PreloadMaxDistance = 26.0,
		PreloadLookDot = 0.68,
		FirstTimeQueueWindow = 1.15,

		-- Quick LMB tap (short hold <= 0.16s) while possessing pushes the ball ahead in full stride
		KnockOnMaxCharge = 0.16,
		KnockOnMinSpeed = 24.0,
		KnockOnSpeedBonus = 13.5,
		KnockOnCarryScale = 1.20,
		KnockOnLift = 0.02,
		KnockOnSelfLock = 0.45,
		KnockOnCooldown = 0.30,

		NormalShot = {
			Range = 6.5,
			MinPower = 49,
			MaxPower = 85,
			BaseLift = 0.17,
			ChargeLiftBonus = 0.14,
			PitchLiftScale = 0.90,
			SpinAmount = 9,
			Cooldown = 0.36,
		},

		CurveShot = {
			Range = 6.5,
			MinPower = 48,
			MaxPower = 81,
			BaseLift = 0.19,
			ChargeLiftBonus = 0.14,
			PitchLiftScale = 0.88,
			SpinAmount = 42,
			CounterAimOffset = 0.25,
			Cooldown = 0.42,
		},

		PowerShot = {
			Range = 6.8,
			MinPower = 79,
			MaxPower = 119,
			BaseLift = 0.16,
			ChargeLiftBonus = 0.12,
			PitchLiftScale = 0.86,
			SpinAmount = 12,
			CounterAimOffset = 0.06,
			Cooldown = 0.50,
			ReuseCooldown = 20.0, -- 1 Power Shot every 20 seconds
		},

		-- Speed-scaled flick-up with stronger horizontal speed so the ball stays well ahead of the player
		FlickUp = {
			Range = 6.2,
			MaxGroundBallY = 2.6,
			StandingForwardSpeed = 7.6,
			ForwardCarryScale = 1.15,
			ForwardExtraBoost = 5.2,
			StandingUpwardSpeed = 24.5,
			SpeedUpwardBonus = 0.24,
			MaxUpwardSpeed = 30.0,
			Backspin = 11.0,
			Cooldown = 0.50,
		},

		DribbleMove = {
			Range = 6.2,
			SidePush = 17.5,
			ForwardPush = 22.0,
			Lift = 0.05,
			Cooldown = 0.42,
		},

		Volley = {
			Range = 7.2,
			MinBallY = 2.35,
			MaxBallY = 7.8,
			MinPower = 69,
			MaxPower = 97,
			BaseLift = 0.11,
			PitchLiftScale = 0.78,
			SpinAmount = 18,
			RecoveryTime = 0.42,
		},

		BicycleKick = {
			Range = 7.2,
			MinBallY = 3.2,
			MaxBallY = 8.4,
			Power = 94,
			BaseLift = 0.15,
			PitchLiftScale = 0.82,
			SpinAmount = 22,
			RecoveryTime = 0.65,
		},

		StandingTackle = {
			Range = 6.5,
			PokePower = 26,
			Lift = 0.16,
			LungeSpeed = 18.5,
			ActiveTime = 0.20,
			RecoveryTime = 0.32,
			Cooldown = 1.5, -- 1.5s cooldown on Standing Tackle / Poke
		},

		SlideTackle = {
			Range = 7.5,
			DeflectPower = 35,
			Lift = 0.20,
			SlideSpeed = 24.5,
			SlideDuration = 0.46,
			FallDuration = 0.30,
			StandUpDuration = 0.42,
			Cooldown = 3.0, -- 3.0s cooldown on Slide Tackle
		},

		Launch = {
			HorizontalSpeed = 24,
			UpwardSpeed = 14,
			HighImpactBallSpeed = 88,
			LandRollDuration = 0.58,
			StandUpDuration = 0.48,
		},
	},

	Opponent = {
		HomePosition = Vector3.new(0, 3.65, -72),
		DribbleSpeed = 10.5,
		ReturnSpeed = 11.0,
	},

	-- Dual Goalkeeper AI (one guarding each goal; launches to farthest teammate capped at halfway line Z = 0)
	Goalkeeper = {
		HomePosition = Vector3.new(0, 3.65, -183.0),
		HomeOffsetFromGoal = 7.0,
		MaxAdvanceFromGoal = 10.5,
		SlowGatherFromGoal = 22.0,
		MaxAdvanceZ = -179.5,
		SlowGatherMaxZ = -168.0,
		SlowGatherMaxSpeed = 42,
		SlowGatherSpeed = 12.2,
		SlowGatherReachRadius = 4.2,
		MaxPatrolX = 8.5,
		MaxDiveX = 11.0,
		MaxAutoDiveDistance = 5.5,
		ShuffleSpeed = 6.8,
		DiveDistance = 7.5,
		DiveDuration = 0.42,
		JumpDuration = 0.44,
		LandDuration = 0.38,
		StandUpDuration = 0.44,
		ReturnSpeed = 9.0,
		SaveReachRadius = 3.2,
		BodyBlockRadius = 3.2,
		DiveSaveReachRadius = 4.0,
		JumpSaveReachRadius = 3.9,
		PowerShotSpeedThreshold = 82,
		PowerShotReachScale = 0.78,
		StealRadius = 3.6,
		DiveStealRadius = 4.5,
		CatchMaxSpeed = 46,
		HoldDuration = 1.35,
		ReactionDelay = 0.36,
		CenterJumpReactionDelay = 0.18,
		FastShotExtraDelay = 0.08,
		DiveTriggerDistZ = 42,
		JumpTriggerDistZ = 38,
		AutoDiveWindow = 0.48,
		AutoJumpWindow = 0.48,
		ClearPower = 60,
		ClearUpward = 14.5,
		HalfwayLineZ = 0,
		MinDistributionDist = 28,
	},

	-- 5-minute playable match (2:30 per half), 5s halftime stats/ratings screen,
	-- fulltime summary screen, post-goal celebration window, and skippable cinematic goal replays
	Match = {
		HalfDuration = 150, -- 2:30 per half (5:00 total)
		HalftimeDuration = 5.0, -- 5s halftime stats & ratings break before swapping sides
		FulltimeDuration = 15.0, -- Auto-starts next match after 15s (players can Go To Lobby anytime)
		GoalResetDelay = 3.0,
		GoalCelebrationDuration = 4.5, -- Post-goal scorer camera focus & celebration window before Goal Replay
		ReplayBufferSeconds = 4.2,
		ReplayPostGoalSeconds = 1.1,
		ReplayPreStrikeLead = 1.05, -- Trim clip start to ~1.05s before the strike for tight pacing
		ReplaySampleInterval = 0.05, -- 20 Hz server capture
		ReplaySkipThreshold = 0.75, -- 75% of active pitch players skip -> skip replay
		ReplayFlightSpeed = 0.75, -- Mid-flight speed-up (0.75x, never normal 1.0x)
		ReplaySlowSpeed = 0.28, -- Dramatic slow-mo on strike wind-up/contact and net impact
	},

	Tracer = {
		SegmentCount = 26,
		PreviewDuration = 0.88,
		Thickness = 0.26,
		StartTransparency = 0.14,
		EndTransparency = 0.82,
	},
}

return Config
