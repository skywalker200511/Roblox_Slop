--!strict
-- Central tuning configuration for the Arcade Football sandbox.
-- Scaled for ~6.8-stud lean athletic footballers, balanced GK, subtle upward
-- error on blasts, Ctrl camera lock toggle, airborne skill pops, dummy ball
-- possession for tackle practice, and straight end-fading trajectory line.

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

	-- Crisp, agile arcade player movement scaled for ~6.8-stud footballers
	Movement = {
		WalkSpeed = 26,
		SprintSpeed = 40,
		DribbleSpeedMultiplier = 0.95,
		Acceleration = 220,
		Deceleration = 190,
		TurnResponsiveness = 34,
		MaxStamina = 100,
		StaminaDrainPerSec = 24,
		StaminaRegenPerSec = 25,
		StaminaExhaustCooldown = 1.0,
		JumpPower = 48,
	},

	-- Floaty, gliding football physics & tight foot-attached possession
	Ball = {
		Radius = 0.88,
		SpawnPos = Vector3.new(0, 0.90, 0),
		PlayerKickoffPos = Vector3.new(0, 3.65, 24),
		GravityScale = 0.15,
		AirDrag = 0.06,
		GroundDrag = 0.80,
		MagnusStrength = 0.46,
		SpinDecayAir = 0.24,
		SpinDecayGround = 2.4,

		ClaimRange = 5.4,
		ClaimMaxHeight = 3.4,
		ClaimMaxSpeed = 68,
		FootLeadForward = 2.08,
		FootSideOffset = 0.45,
		PossessionDribbleTapInterval = 0.20,
		BodyDeflectRadius = 2.2,
	},

	-- Power-scaled shot accuracy error settings (degrees of max half-angle spread).
	-- Horizontal error spreads left/right; vertical error adds a slight upward nudge on blasts.
	ShotError = {
		Enabled = true,
		NormalMinDeg = 0.4,
		NormalMaxDeg = 4.6,
		CurveMinDeg = 0.65,
		CurveMaxDeg = 5.4,
		PowerMinDeg = 2.4,
		PowerMaxDeg = 8.4,
		AerialDeg = 3.0,
		VerticalRatio = 0.42, -- Subtle vertical spread so shots only lift slightly upward
		UpwardBias = 0.48, -- Gentle upward bias on vertical error (not a huge sky-rocket)
		SprintPenaltyDeg = 1.25,
		ChargeExponent = 1.25,
	},

	-- Shooting and skill tuning
	Actions = {
		ChargeFillTime = 1.05,

		NormalShot = {
			Range = 8.4,
			MinPower = 76,
			MaxPower = 118,
			BaseLift = 0.23,
			ChargeLiftBonus = 0.08,
			Cooldown = 0.34,
		},

		CurveShot = {
			Range = 8.6,
			MinPower = 70,
			MaxPower = 106,
			BaseLift = 0.23,
			ChargeLiftBonus = 0.08,
			SpinAmount = 21,
			CounterAimOffset = 0.095,
			Cooldown = 0.40,
		},

		PowerShot = {
			Range = 8.8,
			MinPower = 112,
			MaxPower = 154,
			BaseLift = 0.15,
			ChargeLiftBonus = 0.06,
			SpinAmount = 13,
			CounterAimOffset = 0.05,
			Cooldown = 0.48,
		},

		RainbowFlick = {
			Range = 7.4,
			MaxGroundBallY = 3.4,
			UpwardVelocity = 14.5, -- Crisp lob over the head without floating into orbit at 0.15 gravity
			ForwardVelocity = 20,
			Backspin = 12,
			Cooldown = 0.60,
		},

		Volley = {
			Range = 11.2,
			MinBallY = 1.7, -- Accessible height for skill-lifted & lofted balls
			MaxBallY = 11.5,
			MinPower = 86,
			MaxPower = 124,
			Lift = 0.16,
			RecoveryTime = 0.38,
		},

		BicycleKick = {
			Range = 12.2,
			MinBallY = 2.8, -- Easier to trigger off Rainbow Flick / lofted balls
			MaxBallY = 13.5,
			Power = 132,
			Lift = 0.18,
			RecoveryTime = 0.68,
		},

		StandingTackle = {
			Range = 8.8,
			OpponentHitRange = 9.5,
			PokePower = 52,
			Lift = 0.12,
			LungeSpeed = 28,
			ActiveTime = 0.18,
			RecoveryTime = 0.28,
		},

		SlideTackle = {
			Range = 9.2,
			OpponentHitRange = 10.2,
			DeflectPower = 64,
			Lift = 0.14,
			SlideSpeed = 50,
			SlideDuration = 0.42,
			FallDuration = 0.26,
			StandUpDuration = 0.38,
		},

		Launch = {
			HorizontalSpeed = 42,
			UpwardSpeed = 32,
			LandRollDuration = 0.32,
			StandUpDuration = 0.42,
			HighImpactBallSpeed = 84,
		},
	},

	-- Practice tackle opponent dummy (can now receive passes & hold the ball for tackle testing)
	Opponent = {
		HomePosition = Vector3.new(26, 3.65, -48),
		ClaimRange = 5.6,
		FootLeadForward = 2.1,
		HoldDuration = 4.0,
		StandingKnockDistance = 6.5,
		SlideLaunchDistance = 16.0,
		SlideLaunchHeight = 6.2,
		FallDuration = 0.55,
		LaunchDuration = 0.58,
		LandRollDuration = 0.36,
		StandUpDuration = 0.45,
		ReturnDelay = 0.45,
		ReturnSpeed = 18,
	},

	-- Goalkeeper tuning (guards Away Goal at Z = -190)
	Goalkeeper = {
		HomePosition = Vector3.new(0, 3.65, -183.0),
		DiveDistance = 15.0,
		DiveDuration = 0.46,
		LandDuration = 0.28,
		StandUpDuration = 0.42,
		ReturnSpeed = 24,
		SaveReachRadius = 5.4,
		DiveSaveReachRadius = 6.8,
		ClearPower = 84,
		ClearUpward = 20,
	},

	Match = {
		GoalResetDelay = 3.0,
	},

	-- Straight, solid-feeling opaque trajectory line with constant thickness and end-fade
	Tracer = {
		PreviewDuration = 0.46,
		SegmentCount = 18,
		Thickness = 0.18,
		StartTransparency = 0,
		EndTransparency = 0.88,
	},
}

return Config
