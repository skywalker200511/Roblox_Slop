--!strict
-- Central tuning configuration for the Arcade Football sandbox.
-- All proportions are scaled consistently in Roblox studs for a close
-- third-person / first-person Roblox camera with mellow, natural daylight.

local Config = {
	GameName = "Roblox_Slop Arcade Football",

	-- Pitch and goal geometry (in studs; pitch top surface sits at Y = 0)
	Pitch = {
		Length = 300, -- Z runs from -150 (Away/Target Goal) to +150 (Home Goal)
		Width = 196, -- X runs from -98 to +98
		ApronPadding = 34,
		LineWidth = 0.9,
		CenterCircleRadius = 28,
		PenaltyBoxWidth = 104,
		PenaltyBoxDepth = 46,
		GoalBoxWidth = 54,
		GoalBoxDepth = 18,
		PenaltySpotDistance = 32,
		PenaltyArcRadius = 24,
		CornerArcRadius = 6.0,
	},

	Goal = {
		Width = 34,
		Height = 13.5,
		Depth = 11.5,
		PostThickness = 0.88,
		AwayGoalZ = -150,
		HomeGoalZ = 150,
	},

	-- Close Roblox third-person & first-person camera tuning
	Camera = {
		DefaultDistance = 12.2,
		MinThirdPersonDistance = 7.5,
		MaxThirdPersonDistance = 18.5,
		FirstPersonThreshold = 2.0,
		FocusHeight = 2.05,
		ShoulderOffset = 0.82,
		FirstPersonEyeHeight = 2.38,
		DefaultPitchDeg = -8,
		MinPitchDeg = -28,
		MaxPitchDeg = 46,
		MouseSensitivity = 0.24,
		FollowSmoothness = 18,
		FieldOfView = 72,
	},

	-- Player movement and stamina tuning (~6.8-stud lean athletic footballer)
	Movement = {
		WalkSpeed = 24,
		SprintSpeed = 36,
		DribbleSpeedMultiplier = 0.95,
		Acceleration = 120,
		Deceleration = 105,
		TurnResponsiveness = 17,
		MaxStamina = 100,
		StaminaDrainPerSec = 26,
		StaminaRegenPerSec = 24,
		StaminaExhaustCooldown = 1.05,
		JumpPower = 48,
	},

	-- Realistic football size, responsive weight, and tight foot-attached possession
	Ball = {
		Radius = 0.85, -- 1.7-stud diameter: believable football size next to cleats
		SpawnPos = Vector3.new(0, 0.88, 0),
		PlayerKickoffPos = Vector3.new(0, 3.65, 22),
		AirDrag = 0.14, -- Crisp, responsive flight that carries cleanly to the preview endpoint
		GroundDrag = 0.95,
		MagnusStrength = 0.82, -- Smooth, controlled lateral bend
		SpinDecayAir = 0.22,
		SpinDecayGround = 2.5,

		-- Explicit player possession parameters (tight leading-foot tracking)
		ClaimRange = 5.2,
		ClaimMaxHeight = 3.4,
		ClaimMaxSpeed = 76,
		FootLeadForward = 2.05, -- Directly beside the leading foot, never trailing behind
		FootSideOffset = 0.45,
		PossessionDribbleTapInterval = 0.20,
		BodyDeflectRadius = 2.2,
	},

	-- Shooting and skill tuning (Normal & Curve share exact ShotPhysics math)
	Actions = {
		NormalShot = {
			Range = 8.0,
			MinPower = 104,
			MaxPower = 166,
			BaseLift = 0.16,
			ChargeLiftBonus = 0.10,
			Cooldown = 0.34,
		},

		CurveShot = {
			Range = 8.2,
			MinPower = 94,
			MaxPower = 148,
			BaseLift = 0.19,
			ChargeLiftBonus = 0.10,
			SpinAmount = 42, -- Controlled, predictable curve without wobble
			CounterAimOffset = 0.13,
			Cooldown = 0.40,
		},

		RainbowFlick = {
			Range = 7.2,
			MaxGroundBallY = 3.4,
			UpwardVelocity = 40,
			ForwardVelocity = 27,
			Backspin = 18,
			Cooldown = 0.60,
		},

		Volley = {
			Range = 10.8,
			MinBallY = 2.6,
			MaxBallY = 11.2,
			MinPower = 108,
			MaxPower = 164,
			Lift = 0.13,
			RecoveryTime = 0.38,
		},

		BicycleKick = {
			Range = 11.8,
			MinBallY = 4.0,
			MaxBallY = 13.5,
			Power = 168,
			Lift = 0.17,
			RecoveryTime = 0.68,
		},

		StandingTackle = {
			Range = 8.8,
			OpponentHitRange = 9.5,
			PokePower = 66,
			Lift = 0.14,
			LungeSpeed = 28,
			ActiveTime = 0.18,
			RecoveryTime = 0.28,
		},

		SlideTackle = {
			Range = 9.2,
			OpponentHitRange = 10.2,
			DeflectPower = 80,
			Lift = 0.16,
			SlideSpeed = 48,
			SlideDuration = 0.42,
			FallDuration = 0.26,
			StandUpDuration = 0.38,
		},

		Launch = {
			HorizontalSpeed = 42,
			UpwardSpeed = 32,
			LandRollDuration = 0.32,
			StandUpDuration = 0.42,
			HighImpactBallSpeed = 106,
		},
	},

	-- Practice tackle opponent dummy (off-center so it never blocks direct goal shots)
	Opponent = {
		HomePosition = Vector3.new(20, 3.65, -34),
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

	-- Goalkeeper tuning (guards Away Goal at Z = -150)
	Goalkeeper = {
		HomePosition = Vector3.new(0, 3.65, -143.5),
		DiveDistance = 13.0,
		DiveDuration = 0.46,
		LandDuration = 0.28,
		StandUpDuration = 0.42,
		ReturnSpeed = 22,
		SaveReachRadius = 5.2,
		DiveSaveReachRadius = 6.6,
		ClearPower = 134,
		ClearUpward = 48,
	},

	-- Scoring and reset timings
	Match = {
		GoalResetDelay = 2.6,
	},

	-- Subtle, accurate semi-transparent white trajectory guide
	Tracer = {
		PreviewDuration = 0.46, -- Short, readable preview
		SegmentCount = 16,
		Thickness = 0.085, -- Thin and subtle
		Transparency = 0.48,
	},
}

return Config
