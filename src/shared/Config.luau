--!strict
-- Central tuning configuration for the Arcade Football sandbox.
-- Includes pitch/stadium geometry, grey-textured circular domed dressing room
-- lobby with vibrant Red & Blue team palette, 4-minute 2-half FIFA-clock match
-- (2:00 halves running 00:00 -> 45:00 -> 90:00 at 22.5x), post-goal celebration
-- focus window, skippable goal replay rules, calmer movement & dribbling,
-- time-scaled ball physics, speed-scaled flick-ups, quick-tap knock-on push
-- touches, loose-ball shot/volley pre-loading with W ball-homing, multi-target
-- slide tackle ragdoll launches (5s slide / 2.5s poke cooldowns), and dual GK AI.

local Config = {
	GameName = "Roblox_Slop Arcade Football",

	Pitch = {
		Length = 380, -- Z runs from -190 (North/Away Goal) to +190 (South/Home Goal)
		LengthYards = 120, -- Standard 120-yard pitch (380/120 ≈ 3.167 studs/yd)
		Width = 248, -- X runs from -124 to +124
		ApronPadding = 42,
		LineWidth = 1.1,
		CenterCircleRadius = 29,
		PenaltyBoxWidth = 110,
		PenaltyBoxDepth = 52,
		GoalBoxWidth = 52,
		GoalBoxDepth = 18,
		PenaltySpotDistance = 36,
	},

	Goal = {
		Width = 38,
		Height = 14.5,
		Depth = 11.5,
		PostThickness = 0.96,
		AwayGoalZ = -190,
		HomeGoalZ = 190,
	},

	-- Grey-textured circular domed dressing room lobby (elevated cleanly above the stadium)
	-- with vibrant, high-contrast Red and Blue team identity colors.
	Lobby = {
		Center = Vector3.new(0, 120, 700),
		SpawnPos = Vector3.new(0, 123.65, 712),
		Radius = 56,
		WallHeight = 25,
		DomeHeight = 21,
		WallSegments = 32,
		RedColor = Color3.fromRGB(238, 38, 54),
		RedAccent = Color3.fromRGB(255, 114, 126),
		BlueColor = Color3.fromRGB(26, 128, 255),
		BlueAccent = Color3.fromRGB(108, 198, 255),
	},

	Camera = {
		DefaultDistance = 12.2,
		MinDistance = 0.5,
		MinThirdPersonDistance = 5.5,
		MaxThirdPersonDistance = 19.0,
		FirstPersonThreshold = 2.0,
		FocusHeight = 2.05,
		ShoulderOffset = 0.0,
		FirstPersonEyeHeight = 2.38,
		DefaultPitchDeg = -8,
		MinPitchDeg = -28,
		MaxPitchDeg = 46,
		MouseSensitivity = 0.24,
		FollowSmoothness = 26,
		FieldOfView = 72,

		ShotZoomIn = 2.6,
		PowerShotZoomIn = 3.8,
		ShotFovDelta = -5.5,
		PowerShotFovDelta = -9.5,
		CurveIdleShift = 1.65,
		CurveShootShift = 3.1,
		CurveIdleRollDeg = 2.2,
		CurveShootRollDeg = 5.0,
	},

	-- Calmer, weighty football movement with natural stride & off-ball jumping
	Movement = {
		WalkSpeed = 12.2,
		SprintSpeed = 17.2,
		DribbleSpeedMultiplier = 0.89,
		Acceleration = 68,
		Deceleration = 62,
		TurnResponsiveness = 12.5,
		MaxStamina = 100,
		StaminaDrainPerSec = 17,
		StaminaRegenPerSec = 20,
		StaminaExhaustCooldown = 1.0,
		JumpPower = 48,
		JumpVelocity = 19.0,
		StandingJumpVelocity = 20.0,
		JumpGravity = 58,
		JumpCooldown = 0.42,
		JumpHorizontalCarry = 0.56,
		JumpMaxHorizontalSpeed = 9.8,
		JumpStandingMaxAirSpeed = 4.0,
		JumpAirControlAccel = 11,
	},

	-- Time-scaled ball physics + height-aware Foot / Knee / Chest control
	Ball = {
		Radius = 0.88,
		SpawnPos = Vector3.new(0, 0.90, 0),
		PlayerKickoffPos = Vector3.new(0, 3.65, 24),
		GravityScale = 0.08,
		AirDrag = 0.044,
		GroundDrag = 0.48,
		MagnusStrength = 0.50,
		GroundMagnusMultiplier = 1.75,
		SpinDecayAir = 0.16,
		SpinDecayGround = 0.25,

		ClaimRange = 6.0,
		AerialClaimRange = 5.4,
		ClaimMaxHeight = 6.4,
		KneeControlMinHeight = 2.05,
		ChestControlMinHeight = 3.75,
		ClaimMaxSpeed = 80,
		FootLeadForward = 2.08,
		FootSideOffset = 0.45,
		PossessionLeadDistance = 2.25,
		PossessionFollowRate = 18,
		PossessionDribbleTapInterval = 0.34,
		BodyDeflectRadius = 2.2,
	},

	ShotError = {
		Enabled = true,
		NormalMinDeg = 0.45,
		NormalMaxDeg = 2.4,
		CurveMinDeg = 0.6,
		CurveMaxDeg = 2.9,
		PowerMinDeg = 1.5,
		PowerMaxDeg = 5.2,
		VolleyMinDeg = 1.1,
		VolleyMaxDeg = 3.6,
		BicycleDeg = 4.2,
		SprintPenaltyDeg = 1.1,
		ChargeExponent = 1.25,
	},

	Actions = {
		ChargeFillTime = 1.15,
		GroundAimPitchDeg = -6,
		MaxAimPitchDeg = 28,
		MinElevation = 0.0,
		MaxElevation = 0.46,

		KnockOnMaxCharge = 0.16,
		KnockOnCarryMultiplier = 0.58,
		KnockOnSelfLock = 0.45,
		KnockOnCooldown = 0.30,
		KnockOnServerLeadBuffer = 0.055,

		PreloadMaxDistance = 26,
		PreloadLookDot = 0.68,
		FirstTimeQueueWindow = 1.15,

		NormalShot = {
			Range = 8.4,
			MinPower = 22,
			MaxPower = 86,
			BaseLift = 0.14,
			Cooldown = 0.36,
		},

		CurveShot = {
			Range = 8.6,
			MinPower = 26,
			MaxPower = 78,
			BaseLift = 0.15,
			SpinAmount = 19,
			CounterAimOffset = 0.12,
			Cooldown = 0.42,
		},

		PowerShot = {
			Range = 8.8,
			MinPower = 82,
			MaxPower = 112,
			BaseLift = 0.10,
			SpinAmount = 9.5,
			CounterAimOffset = 0.05,
			Cooldown = 0.50,
			ReuseCooldown = 20.0,
		},

		FlickUp = {
			Range = 7.4,
			MaxGroundBallY = 3.4,
			StandingUpwardVelocity = 13.8,
			RunningUpwardBonus = 1.8,
			StandingForwardVelocity = 2.4,
			MovingForwardMultiplier = 1.24,
			MovingForwardBonus = 3.2,
			MaxForwardVelocity = 27.0,
			ServerLeadBuffer = 0.065,
			Backspin = 6,
			Cooldown = 0.50,
		},

		DribbleMove = {
			BurstSpeed = 28,
			Duration = 0.24,
			Cooldown = 0.42,
			BallForwardSnap = 2.7,
			BallSideSnap = 1.4,
		},

		Volley = {
			Range = 8.6,
			MinBallY = 2.4,
			MaxBallY = 12.0,
			MinPower = 62,
			MaxPower = 90,
			Lift = 0.11,
			RecoveryTime = 0.38,
		},

		BicycleKick = {
			Range = 8.8,
			MinBallY = 3.6,
			MaxBallY = 14.0,
			Power = 96,
			Lift = 0.13,
			RecoveryTime = 0.68,
		},

		StandingTackle = {
			Range = 8.8,
			OpponentHitRange = 9.5,
			PokePower = 14,
			Lift = 0.04,
			LungeSpeed = 21,
			ActiveTime = 0.20,
			RecoveryTime = 0.30,
			Cooldown = 2.5,
		},

		SlideTackle = {
			Range = 9.2,
			PlayerHitRange = 7.8, -- Multi-target ragdoll sweep radius
			OpponentHitRange = 10.2,
			DeflectPower = 20,
			Lift = 0.06,
			SlideSpeed = 36,
			SlideDuration = 0.44,
			FallDuration = 0.28,
			StandUpDuration = 0.40,
			Cooldown = 5.0,
		},

		Launch = {
			HighImpactBallSpeed = 88,
			HorizontalSpeed = 38,
			UpwardSpeed = 24,
			StandUpDuration = 0.56,
			-- Lighter arcade ragdoll pop when hit by a Slide Tackle
			TackleHorizontalSpeed = 24,
			TackleUpwardSpeed = 16.5,
			TackleDuration = 1.35,
			TackleStandUpDuration = 0.48,
		},
	},

	Opponent = {
		HomePosition = Vector3.new(-26, 3.65, -24),
		StandingKnockDistance = 7.5,
		SlideLaunchDistance = 17.0,
		SlideLaunchHeight = 5.4,
		FallDuration = 0.34,
		LaunchDuration = 0.58,
		LandRollDuration = 0.42,
		StandUpDuration = 0.44,
		ReturnDelay = 0.65,
		ReturnSpeed = 12,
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
		MaxPatrolX = 8.5,
		MaxDiveX = 11.0,
		ShuffleSpeed = 6.8,
		DiveDistance = 8.5,
		MaxAutoDiveDistance = 5.5,
		DiveDuration = 0.68,
		JumpDuration = 0.62,
		LandDuration = 0.40,
		StandUpDuration = 0.52,
		ReturnSpeed = 12,
		BodyBlockRadius = 3.2,
		SaveReachRadius = 3.4,
		SlowGatherReachRadius = 4.2,
		DiveSaveReachRadius = 3.9,
		JumpSaveReachRadius = 3.9,
		PowerShotReachScale = 0.78,
		PowerShotSpeedThreshold = 82,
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

	-- 4-minute real-time match (2:00 per half -> accelerated FIFA 90-min clock at 22.5x,
	-- 2.67 real seconds per match minute: 00:00 -> 45:00 in 1ST, 45:00 -> 90:00 in 2ND),
	-- 5s halftime stats/ratings screen, fulltime summary, and skippable goal replays
	Match = {
		HalfDuration = 120, -- 2:00 real seconds per half (4:00 full match)
		HalfMatchMinutes = 45, -- 45 FIFA match minutes per half (90 mins total -> 2.67s/min, 22.5x speed)
		HalftimeDuration = 5.0, -- 5s halftime stats & ratings break before swapping sides
		FulltimeDuration = 15.0, -- Auto-starts next match after 15s (players can Go To Lobby anytime)
		GoalResetDelay = 3.0,
		GoalCelebrationDuration = 4.5, -- Post-goal scorer celebration focus window before Goal Replay
		ReplayBufferSeconds = 4.2,
		ReplayPostGoalSeconds = 1.1,
		ReplaySampleInterval = 0.05, -- 20 Hz server capture
		ReplaySkipThreshold = 0.75, -- 75% of active pitch players skip -> skip replay
	},

	Tracer = {
		PreviewDuration = 0.76,
		SegmentCount = 22,
		Thickness = 0.22,
		StartTransparency = 0.34,
		EndTransparency = 0.88,
	},
}

return Config
