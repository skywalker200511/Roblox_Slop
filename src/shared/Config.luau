--!strict
-- Central tuning configuration for the Arcade Football sandbox.
-- Scaled for ~6.8-stud lean athletic footballers with realistic walk/sprint
-- speeds, weighty acceleration/pivots, time-scaled ball speed + gravity + drag,
-- height-aware ball trapping (foot, knee/thigh, and chest control), natural
-- vertical off-ball jumps, speed-scaled on-ball flick-ups (Space), loose-ball
-- shot/volley pre-loading, controlled tackle knockback, balanced GK AI, ground
-- through-ball curve, and mouse-pitch elevation.

local Config = {
	GameName = "Roblox_Slop Arcade Football",

	Pitch = {
		Length = 380, -- Z runs from -190 (Away/Target Goal) to +190 (Home Goal)
		Width = 248, -- X runs from -124 to +124
		ApronPadding = 42,
		LineWidth = 1.1,
		CenterCircleRadius = 34,
		PenaltyBoxWidth = 126,
		PenaltyBoxDepth = 56,
		GoalBoxWidth = 64,
		GoalBoxDepth = 22,
		PenaltySpotDistance = 38,
		PenaltyArcRadius = 28,
		CornerArcRadius = 7.0,
	},

	Goal = {
		Width = 38,
		Height = 14.5,
		Depth = 12.5,
		PostThickness = 0.96,
		AwayGoalZ = -190,
		HomeGoalZ = 190,
	},

	-- Close third-person & first-person camera framed for ~6.8-stud footballers
	Camera = {
		DefaultDistance = 12.6,
		MinThirdPersonDistance = 7.5,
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

	-- Toned-down sprint speed & vertical, athletic off-ball jump arc
	Movement = {
		WalkSpeed = 14.0,
		SprintSpeed = 19.5,
		DribbleSpeedMultiplier = 0.94,
		Acceleration = 86,
		Deceleration = 84,
		TurnResponsiveness = 18,
		MaxStamina = 100,
		StaminaDrainPerSec = 20,
		StaminaRegenPerSec = 22,
		StaminaExhaustCooldown = 1.0,
		JumpVelocity = 20.5,
		StandingJumpVelocity = 21.5,
		JumpGravity = 64,
		JumpCooldown = 0.38,
		JumpHorizontalCarry = 0.56,
		JumpMaxHorizontalSpeed = 11.2,
		JumpStandingMaxAirSpeed = 4.5,
		JumpAirControlAccel = 14,
	},

	-- Time-scaled ball physics (~0.72x speed, ~0.52x gravity, ~0.72x drag/spin decay)
	-- + height-aware Foot / Knee / Chest control up to a realistic speed cap.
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
		PossessionDribbleTapInterval = 0.22,
		BodyDeflectRadius = 2.3,
	},

	-- Power-scaled shot accuracy error settings (degrees of max half-angle spread).
	ShotError = {
		Enabled = true,
		NormalMinDeg = 0.4,
		NormalMaxDeg = 4.6,
		CurveMinDeg = 0.65,
		CurveMaxDeg = 5.4,
		PowerMinDeg = 2.4,
		PowerMaxDeg = 8.4,
		AerialDeg = 3.0,
		VerticalRatio = 0.42,
		UpwardBias = 0.48,
		SprintPenaltyDeg = 1.25,
		ChargeExponent = 1.25,
	},

	-- Shooting, loose-ball pre-loading, speed-scaled flick-up (Space in possession),
	-- dribble move, volley, and tackle tuning.
	Actions = {
		ChargeFillTime = 1.15,
		GroundAimPitchDeg = -6,
		MaxAimPitchDeg = 28,
		MinElevation = 0.0,
		MaxElevation = 0.46,

		PreloadMaxDistance = 26,
		PreloadLookDot = 0.68,
		FirstTimeQueueWindow = 1.15,

		NormalShot = {
			Range = 8.4,
			MinPower = 55,
			MaxPower = 86,
			BaseLift = 0.14,
			Cooldown = 0.36,
		},

		CurveShot = {
			Range = 8.6,
			MinPower = 50,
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
			SpinAmount = 12,
			CounterAimOffset = 0.06,
			Cooldown = 0.50,
		},

		-- Speed-scaled flick-up: mostly straight up & slightly forward when standing;
		-- pops high and ahead faster than the player when running so you run onto it.
		FlickUp = {
			Range = 7.4,
			MaxGroundBallY = 3.4,
			StandingUpwardVelocity = 14.2,
			RunningUpwardBonus = 1.6,
			StandingForwardVelocity = 2.4,
			MovingForwardMultiplier = 1.20,
			MovingForwardBonus = 2.6,
			MaxForwardVelocity = 25.5,
			Backspin = 6,
			Cooldown = 0.50,
		},

		DribbleMove = {
			SideBurstSpeed = 24,
			ForwardBurstSpeed = 16,
			Duration = 0.24,
			Cooldown = 0.38,
			BallSideSnap = 1.15,
			BallForwardSnap = 2.35,
		},

		Volley = {
			Range = 12.5,
			MinBallY = 1.6,
			MaxBallY = 13.5,
			MinPower = 62,
			MaxPower = 92,
			Lift = 0.14,
			RecoveryTime = 0.38,
		},

		BicycleKick = {
			Range = 13.5,
			MinBallY = 2.5,
			MaxBallY = 14.5,
			Power = 98,
			Lift = 0.16,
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
		},

		SlideTackle = {
			Range = 9.2,
			OpponentHitRange = 10.2,
			DeflectPower = 20,
			Lift = 0.06,
			SlideSpeed = 36,
			SlideDuration = 0.44,
			FallDuration = 0.28,
			StandUpDuration = 0.40,
		},

		Launch = {
			HorizontalSpeed = 32,
			UpwardSpeed = 26,
			LandRollDuration = 0.34,
			StandUpDuration = 0.44,
			HighImpactBallSpeed = 66,
		},
	},

	Opponent = {
		HomePosition = Vector3.new(26, 3.65, -48),
		ClaimRange = 5.6,
		FootLeadForward = 2.1,
		HoldDuration = 4.0,
		StandingKnockDistance = 6.5,
		SlideLaunchDistance = 16.0,
		SlideLaunchHeight = 6.2,
		FallDuration = 1.05,
		LaunchDuration = 1.55,
		LandRollDuration = 0.36,
		StandUpDuration = 0.45,
		ReturnDelay = 0.45,
		ReturnSpeed = 14,
	},

	-- Slower, beatable Goalkeeper AI:
	-- - Full-height swept body block stops central shots (even Power Shots) from phasing through
	-- - Keeps tighter dive reach & corner space so well-placed corner shots stay scoreable
	Goalkeeper = {
		HomePosition = Vector3.new(0, 3.65, -183.0),
		MaxAdvanceZ = -179.5,
		SlowGatherMaxZ = -168.0,
		SlowGatherMaxSpeed = 42,
		SlowGatherSpeed = 13.5,
		MaxPatrolX = 8.5,
		MaxDiveX = 11.0,
		ShuffleSpeed = 7.5,
		DiveDistance = 8.5,
		MaxAutoDiveDistance = 5.5,
		DiveDuration = 0.68,
		JumpDuration = 0.62,
		LandDuration = 0.40,
		StandUpDuration = 0.52,
		ReturnSpeed = 12,
		BodyBlockRadius = 3.2, -- Full-height feet-to-head body/glove block (never shrunk by PowerShotReachScale)
		SaveReachRadius = 3.4,
		SlowGatherReachRadius = 4.2,
		DiveSaveReachRadius = 3.9,
		JumpSaveReachRadius = 3.9,
		PowerShotReachScale = 0.78, -- Applies only to outstretched dive fingertips, not central body blocks
		PowerShotSpeedThreshold = 82,
		StealRadius = 3.6,
		DiveStealRadius = 4.5,
		CatchMaxSpeed = 46,
		HoldDuration = 1.45,
		ReactionDelay = 0.36,
		CenterJumpReactionDelay = 0.18, -- Quick reflex hop for central shots straight over the keeper's head
		FastShotExtraDelay = 0.08,
		DiveTriggerDistZ = 42,
		JumpTriggerDistZ = 38,
		AutoDiveWindow = 0.48,
		AutoJumpWindow = 0.48,
		ClearPower = 60,
		ClearUpward = 14.5,
	},

	Match = {
		GoalResetDelay = 3.0,
	},

	Tracer = {
		PreviewDuration = 0.76,
		SegmentCount = 20,
		Thickness = 0.22,
		StartTransparency = 0,
		EndTransparency = 0.85,
	},
}

return Config
