--!strict
-- Central tuning configuration for the Arcade Football sandbox.
-- Scaled for ~9.1-stud athletic players, reactive diving GK AI, power-scaled ShotError,
-- compact frosted-glass trajectory cone, floaty gliding ball physics, and crisp markings.

local Config = {
	GameName = "Roblox_Slop Arcade Football",

	Pitch = {
		Length = 380, -- Z runs from -190 (Away/Target Goal) to +190 (Home Goal)
		Width = 248, -- X runs from -124 to +124
		ApronPadding = 42,
		LineWidth = 1.45,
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
		PostThickness = 1.22,
		AwayGoalZ = -190,
		HomeGoalZ = 190,
	},

	-- Close third-person & first-person camera framed for ~9.1-stud footballers
	Camera = {
		DefaultDistance = 15.5,
		MinThirdPersonDistance = 9.5,
		MaxThirdPersonDistance = 23.0,
		FirstPersonThreshold = 2.5,
		FocusHeight = 2.85,
		ShoulderOffset = 0.0,
		FirstPersonEyeHeight = 3.15,
		DefaultPitchDeg = -8,
		MinPitchDeg = -28,
		MaxPitchDeg = 46,
		MouseSensitivity = 0.24,
		FollowSmoothness = 26,
		FieldOfView = 72,

		ShotZoomIn = 3.0,
		PowerShotZoomIn = 4.4,
		ShotFovDelta = -5.5,
		PowerShotFovDelta = -9.5,
		CurveIdleShift = 2.0,
		CurveShootShift = 3.6,
		CurveIdleRollDeg = 2.2,
		CurveShootRollDeg = 5.0,
	},

	-- Agile arcade player movement scaled for ~9.1-stud footballers
	Movement = {
		WalkSpeed = 29,
		SprintSpeed = 44,
		DribbleSpeedMultiplier = 0.95,
		Acceleration = 240,
		Deceleration = 210,
		TurnResponsiveness = 34,
		MaxStamina = 100,
		StaminaDrainPerSec = 24,
		StaminaRegenPerSec = 25,
		StaminaExhaustCooldown = 1.0,
		JumpPower = 54,
	},

	-- Floaty, gliding football physics & tight foot-attached possession
	Ball = {
		Radius = 0.88,
		SpawnPos = Vector3.new(0, 0.90, 0),
		PlayerKickoffPos = Vector3.new(0, 5.0, 26),
		GravityScale = 0.15,
		AirDrag = 0.06,
		GroundDrag = 0.80,
		MagnusStrength = 0.46,
		SpinDecayAir = 0.24,
		SpinDecayGround = 2.4,

		ClaimRange = 6.2,
		ClaimMaxHeight = 4.2,
		ClaimMaxSpeed = 70,
		FootLeadForward = 2.65,
		FootSideOffset = 0.62,
		PossessionDribbleTapInterval = 0.20,
		BodyDeflectRadius = 2.8,
	},

	-- Power-scaled shot accuracy error settings (degrees of max half-angle spread)
	ShotError = {
		Enabled = true,
		NormalMinDeg = 0.5,
		NormalMaxDeg = 5.2,
		CurveMinDeg = 0.75,
		CurveMaxDeg = 6.0,
		PowerMinDeg = 2.6,
		PowerMaxDeg = 9.0,
		AerialDeg = 3.4,
		VerticalRatio = 0.48,
		SprintPenaltyDeg = 1.35,
		ChargeExponent = 1.30,
	},

	Actions = {
		NormalShot = {
			Range = 9.8,
			MinPower = 76,
			MaxPower = 118,
			BaseLift = 0.23,
			ChargeLiftBonus = 0.08,
			Cooldown = 0.34,
		},

		CurveShot = {
			Range = 10.0,
			MinPower = 70,
			MaxPower = 106,
			BaseLift = 0.23,
			ChargeLiftBonus = 0.08,
			SpinAmount = 21,
			CounterAimOffset = 0.095,
			Cooldown = 0.40,
		},

		PowerShot = {
			Range = 10.2,
			MinPower = 112,
			MaxPower = 154,
			BaseLift = 0.15,
			ChargeLiftBonus = 0.06,
			SpinAmount = 13,
			CounterAimOffset = 0.05,
			Cooldown = 0.48,
		},

		RainbowFlick = {
			Range = 8.4,
			MaxGroundBallY = 4.0,
			UpwardVelocity = 19.5,
			ForwardVelocity = 23,
			Backspin = 14,
			Cooldown = 0.60,
		},

		Volley = {
			Range = 12.6,
			MinBallY = 3.2,
			MaxBallY = 13.0,
			MinPower = 86,
			MaxPower = 124,
			Lift = 0.16,
			RecoveryTime = 0.38,
		},

		BicycleKick = {
			Range = 13.6,
			MinBallY = 4.8,
			MaxBallY = 15.0,
			Power = 132,
			Lift = 0.18,
			RecoveryTime = 0.68,
		},

		StandingTackle = {
			Range = 10.2,
			OpponentHitRange = 11.0,
			PokePower = 54,
			Lift = 0.12,
			LungeSpeed = 32,
			ActiveTime = 0.18,
			RecoveryTime = 0.28,
		},

		SlideTackle = {
			Range = 10.8,
			OpponentHitRange = 12.0,
			DeflectPower = 66,
			Lift = 0.14,
			SlideSpeed = 54,
			SlideDuration = 0.42,
			FallDuration = 0.26,
			StandUpDuration = 0.38,
		},

		Launch = {
			HorizontalSpeed = 44,
			UpwardSpeed = 34,
			LandRollDuration = 0.32,
			StandUpDuration = 0.42,
			HighImpactBallSpeed = 84,
		},
	},

	Opponent = {
		HomePosition = Vector3.new(26, 5.0, -48),
		StandingKnockDistance = 7.5,
		SlideLaunchDistance = 17.5,
		SlideLaunchHeight = 6.8,
		FallDuration = 0.55,
		LaunchDuration = 0.58,
		LandRollDuration = 0.36,
		StandUpDuration = 0.45,
		ReturnDelay = 0.45,
		ReturnSpeed = 20,
	},

	-- Autonomous reactive Goalkeeper tuning (guards Away Goal at Z = -190)
	Goalkeeper = {
		HomePosition = Vector3.new(0, 5.0, -183.0),
		MaxAdvanceZ = -175.5,
		ShuffleSpeed = 19.0,
		DiveDistance = 15.5,
		DiveDuration = 0.44,
		LandDuration = 0.26,
		StandUpDuration = 0.38,
		ReturnSpeed = 26,
		SaveReachRadius = 6.2,
		DiveSaveReachRadius = 8.4,
		ReactionDelay = 0.12,
		AutoDiveWindow = 0.66,
		ClearPower = 86,
		ClearUpward = 20,
	},

	Match = {
		GoalResetDelay = 3.0,
	},

	-- Compact, sleek frosted-glass widening trajectory indicator
	Tracer = {
		PreviewDuration = 0.44,
		SegmentCount = 16,
		BaseWidth = 0.20,
		SpreadVisualScale = 0.16,
		MaxWidth = 2.4,
		RibbonHeight = 0.06,
		EdgeThickness = 0.045,
		GlassTransparency = 0.24,
	},
}

return Config
