--!strict
-- Central tuning configuration for the Arcade Football sandbox.
-- Scaled for ~6.8-stud lean athletic footballers with deliberate, readable
-- game pace (time-scaled ball speed + gravity + drag so shots travel slower
-- without losing any range or height), generous high-speed ball trapping up
-- to a power-shot cap, ground through-ball curve, and mouse-pitch elevation.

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

	-- Deliberate, weighty arcade player movement (~0.75x previous speed)
	Movement = {
		WalkSpeed = 20,
		SprintSpeed = 30,
		DribbleSpeedMultiplier = 0.94,
		Acceleration = 165,
		Deceleration = 145,
		TurnResponsiveness = 28,
		MaxStamina = 100,
		StaminaDrainPerSec = 20,
		StaminaRegenPerSec = 22,
		StaminaExhaustCooldown = 1.0,
		JumpPower = 44,
	},

	-- Time-scaled ball physics (~0.72x speed, ~0.52x gravity, ~0.72x drag/spin decay):
	-- Ball travels visibly slower & smoother across the pitch while keeping the
	-- exact same range, arc height, and ground through-ball curve!
	Ball = {
		Radius = 0.88,
		SpawnPos = Vector3.new(0, 0.90, 0),
		PlayerKickoffPos = Vector3.new(0, 3.65, 24),
		GravityScale = 0.08, -- 0.15 * 0.72^2 preserves full shot distance & loft
		AirDrag = 0.044,
		GroundDrag = 0.48,
		MagnusStrength = 0.50,
		GroundMagnusMultiplier = 1.75,
		SpinDecayAir = 0.16,
		SpinDecayGround = 0.25,

		-- Responsive high-speed ball gathering up to a realistic cap (80 studs/s):
		-- Cleanly traps fast passes & mid-power strikes, while full power shots (82-112)
		-- and rocket through balls still deflect instead of magnet-sticking.
		ClaimRange = 6.0,
		ClaimMaxHeight = 4.2,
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

	-- Shooting and skill tuning (speeds scaled ~0.72x to pair with GravityScale = 0.08).
	-- Elevation (Y component) is driven by mouse look (aimUnit.Y) rather than charge power.
	Actions = {
		ChargeFillTime = 1.15,
		GroundAimPitchDeg = -6,
		MaxAimPitchDeg = 28,
		MinElevation = 0.0,
		MaxElevation = 0.46,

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
			SpinAmount = 19, -- Scaled by 0.72x so total bend over flight stays identical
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

		RainbowFlick = {
			Range = 7.4,
			MaxGroundBallY = 3.4,
			UpwardVelocity = 10.5,
			ForwardVelocity = 14.5,
			Backspin = 9,
			Cooldown = 0.60,
		},

		Volley = {
			Range = 11.2,
			MinBallY = 1.7,
			MaxBallY = 11.5,
			MinPower = 62,
			MaxPower = 90,
			Lift = 0.14,
			RecoveryTime = 0.38,
		},

		BicycleKick = {
			Range = 12.2,
			MinBallY = 2.8,
			MaxBallY = 13.5,
			Power = 96,
			Lift = 0.16,
			RecoveryTime = 0.68,
		},

		StandingTackle = {
			Range = 8.8,
			OpponentHitRange = 9.5,
			PokePower = 38,
			Lift = 0.12,
			LungeSpeed = 21,
			ActiveTime = 0.20,
			RecoveryTime = 0.30,
		},

		SlideTackle = {
			Range = 9.2,
			OpponentHitRange = 10.2,
			DeflectPower = 48,
			Lift = 0.14,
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

	Goalkeeper = {
		HomePosition = Vector3.new(0, 3.65, -183.0),
		DiveDistance = 15.0,
		DiveDuration = 0.50,
		LandDuration = 0.30,
		StandUpDuration = 0.44,
		ReturnSpeed = 18,
		SaveReachRadius = 5.4,
		DiveSaveReachRadius = 6.8,
		ClearPower = 60,
		ClearUpward = 14.5,
	},

	Match = {
		GoalResetDelay = 3.0,
	},

	Tracer = {
		PreviewDuration = 0.76, -- Extended to match the ~0.72x ball speed so preview length stays identical
		SegmentCount = 20,
		Thickness = 0.22,
		StartTransparency = 0,
		EndTransparency = 0.85,
	},
}

return Config
