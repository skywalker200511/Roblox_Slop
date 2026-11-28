--!strict
-- Central tuning configuration for the Arcade Football sandbox.
-- Scaled for a larger stadium/pitch, smooth gliding low-gravity ball flight,
-- readable shot speeds, Power Shots (LMB+RMB), and dynamic shot camera framing.

local Config = {
	GameName = "Roblox_Slop Arcade Football",

	-- Expanded pitch and goal geometry (in studs; pitch top surface sits at Y = 0)
	Pitch = {
		Length = 380, -- Z runs from -190 (Away/Target Goal) to +190 (Home Goal)
		Width = 248, -- X runs from -124 to +124
		ApronPadding = 42,
		LineWidth = 1.0,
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
		PostThickness = 0.92,
		AwayGoalZ = -190, -- Primary attack target for single-player practice
		HomeGoalZ = 190,
	},

	-- Close Roblox third-person & first-person camera tuning + dynamic shot framing
	Camera = {
		DefaultDistance = 12.6,
		MinThirdPersonDistance = 7.5,
		MaxThirdPersonDistance = 19.0,
		FirstPersonThreshold = 2.0,
		FocusHeight = 2.05,
		ShoulderOffset = 0.80,
		FirstPersonEyeHeight = 2.38,
		DefaultPitchDeg = -8,
		MinPitchDeg = -28,
		MaxPitchDeg = 46,
		MouseSensitivity = 0.24,
		FollowSmoothness = 18,
		FieldOfView = 72,

		-- Shot zoom-in & curve camera shift/angle
		ShotZoomIn = 2.6, -- Smoothly zooms closer while preparing a shot
		PowerShotZoomIn = 3.8, -- Extra cinematic zoom on LMB + RMB Power Shot
		ShotFovDelta = -5.5,
		PowerShotFovDelta = -9.5,
		CurveIdleShift = 1.45, -- Subtle lateral camera shift when Q/E curve is toggled
		CurveShootShift = 2.9, -- Stronger lateral shift in curve direction while shooting
		CurveIdleRollDeg = 2.2, -- Subtle stylish angle when curve is selected
		CurveShootRollDeg = 5.0, -- Pronounced shot angle while charging a curve shot
	},

	-- Player movement and stamina tuning (~6.8-stud lean athletic footballer)
	Movement = {
		WalkSpeed = 26,
		SprintSpeed = 40,
		DribbleSpeedMultiplier = 0.95,
		Acceleration = 125,
		Deceleration = 108,
		TurnResponsiveness = 17,
		MaxStamina = 100,
		StaminaDrainPerSec = 24,
		StaminaRegenPerSec = 25,
		StaminaExhaustCooldown = 1.0,
		JumpPower = 48,
	},

	-- Gliding, lighter football physics & tight foot-attached possession
	Ball = {
		Radius = 0.85, -- 1.7-stud believable football size next to cleats
		SpawnPos = Vector3.new(0, 0.88, 0),
		PlayerKickoffPos = Vector3.new(0, 3.65, 24),
		GravityScale = 0.26, -- Reduces effective gravity to ~26% so shots glide smoothly instead of dropping fast
		AirDrag = 0.08, -- Low air drag for smooth gliding flight
		GroundDrag = 0.82,
		MagnusStrength = 0.88, -- Smooth, visible lateral bend
		SpinDecayAir = 0.16,
		SpinDecayGround = 2.4,

		-- Explicit player possession parameters (tight leading-foot tracking)
		ClaimRange = 5.4,
		ClaimMaxHeight = 3.4,
		ClaimMaxSpeed = 68,
		FootLeadForward = 2.05,
		FootSideOffset = 0.45,
		PossessionDribbleTapInterval = 0.20,
		BodyDeflectRadius = 2.2,
	},

	-- Shooting and skill tuning (slower, gliding readable ball speeds + Power Shot)
	Actions = {
		NormalShot = {
			Range = 8.4,
			MinPower = 60,
			MaxPower = 94,
			BaseLift = 0.20,
			ChargeLiftBonus = 0.08,
			Cooldown = 0.34,
		},

		CurveShot = {
			Range = 8.6,
			MinPower = 54,
			MaxPower = 84, -- Slower gliding speed so the curve arc is dramatic and readable
			BaseLift = 0.22,
			ChargeLiftBonus = 0.08,
			SpinAmount = 34,
			CounterAimOffset = 0.16,
			Cooldown = 0.40,
		},

		-- LMB + RMB together: scorching driven Power Shot
		PowerShot = {
			Range = 8.8,
			MinPower = 92,
			MaxPower = 128,
			BaseLift = 0.14,
			ChargeLiftBonus = 0.06,
			SpinAmount = 22, -- Optional subtle bend if Q/E is also toggled
			CounterAimOffset = 0.08,
			Cooldown = 0.48,
		},

		RainbowFlick = {
			Range = 7.4,
			MaxGroundBallY = 3.4,
			UpwardVelocity = 23, -- Tuned for gliding GravityScale = 0.26 (~6-stud smooth arc)
			ForwardVelocity = 22,
			Backspin = 14,
			Cooldown = 0.60,
		},

		Volley = {
			Range = 11.2,
			MinBallY = 2.5,
			MaxBallY = 11.5,
			MinPower = 72,
			MaxPower = 104,
			Lift = 0.15,
			RecoveryTime = 0.38,
		},

		BicycleKick = {
			Range = 12.2,
			MinBallY = 3.8,
			MaxBallY = 13.5,
			Power = 112,
			Lift = 0.17,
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

	-- Practice tackle opponent dummy (placed off-center in the expanded pitch)
	Opponent = {
		HomePosition = Vector3.new(26, 3.65, -48),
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
		ClearUpward = 25, -- Tuned for gliding GravityScale = 0.26
	},

	-- Scoring and reset timings
	Match = {
		GoalResetDelay = 2.6,
	},

	-- Subtle, accurate semi-transparent white trajectory guide
	Tracer = {
		PreviewDuration = 0.62, -- Matches slower gliding ball so the arc & bend read clearly
		SegmentCount = 18,
		Thickness = 0.085,
		Transparency = 0.48,
	},
}

return Config
