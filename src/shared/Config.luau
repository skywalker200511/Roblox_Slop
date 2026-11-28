--!strict
-- Central tuning configuration for the Arcade Football sandbox.
-- Scaled for ~6.8-stud lean athletic footballers, balanced GK, strong ground
-- curve for whipped through balls, mouse-pitch-controlled elevation, upward-biased
-- ShotError, Ctrl camera lock toggle, airborne skill pops, dummy ball possession,
-- and straight end-fading trajectory line.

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

	-- Floaty, gliding football physics + noticeable ground curve for whipped through balls
	Ball = {
		Radius = 0.88,
		SpawnPos = Vector3.new(0, 0.90, 0),
		PlayerKickoffPos = Vector3.new(0, 3.65, 24),
		GravityScale = 0.15,
		AirDrag = 0.06,
		GroundDrag = 0.66, -- Lets curved ground through balls glide smoothly across the pitch
		MagnusStrength = 0.50,
		GroundMagnusMultiplier = 1.75, -- Extra lateral bend on turf for Q/E curved ground passes
		SpinDecayAir = 0.22,
		SpinDecayGround = 0.35, -- Preserves spin on the ground so through balls bend cleanly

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
		VerticalRatio = 0.42,
		UpwardBias = 0.48,
		SprintPenaltyDeg = 1.25,
		ChargeExponent = 1.25,
	},

	-- Shooting and skill tuning.
	-- Elevation (Y component) is driven by mouse look (aimUnit.Y) rather than charge power!
	Actions = {
		ChargeFillTime = 1.05,
		GroundAimPitchDeg = -6,
		MaxAimPitchDeg = 28,
		MinElevation = 0.0,
		MaxElevation = 0.46,

		NormalShot = {
			Range = 8.4,
			MinPower = 76,
			MaxPower = 118,
			BaseLift = 0.14,
			Cooldown = 0.34,
		},

		CurveShot = {
			Range = 8.6,
			MinPower = 68,
			MaxPower = 108,
			BaseLift = 0.15,
			SpinAmount = 26, -- Strong whip for both curling shots and ground through balls
			CounterAimOffset = 0.12,
			Cooldown = 0.40,
		},

		PowerShot = {
			Range = 8.8,
			MinPower = 112,
			MaxPower = 154,
			BaseLift = 0.10,
			SpinAmount = 16,
			CounterAimOffset = 0.06,
			Cooldown = 0.48,
		},

		RainbowFlick = {
			Range = 7.4,
			MaxGroundBallY = 3.4,
			UpwardVelocity = 14.5,
			ForwardVelocity = 20,
			Backspin = 12,
			Cooldown = 0.60,
		},

		Volley = {
			Range = 11.2,
			MinBallY = 1.7,
			MaxBallY = 11.5,
			MinPower = 86,
			MaxPower = 124,
			Lift = 0.14,
			RecoveryTime = 0.38,
		},

		BicycleKick = {
			Range = 12.2,
			MinBallY = 2.8,
			MaxBallY = 13.5,
			Power = 132,
			Lift = 0.16,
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
			UpwardSpeed = 30,
			LandRollDuration = 0.32,
			StandUpDuration = 0.42,
			HighImpactBallSpeed = 84,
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
		ReturnSpeed = 18,
	},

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

	Tracer = {
		PreviewDuration = 0.56,
		SegmentCount = 20,
		Thickness = 0.22,
		StartTransparency = 0,
		EndTransparency = 0.85,
	},
}

return Config
