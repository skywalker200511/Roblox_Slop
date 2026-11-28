--!strict
-- Central tuning configuration for the Arcade Football sandbox.
-- Includes power-scaled ShotError settings, wider frosted-glass trajectory cone,
-- floaty gliding ball physics, snappy turns, hanging rope nets, and high-visibility pitch.

local Config = {
	GameName = "Roblox_Slop Arcade Football",

	-- Expanded pitch and goal geometry (in studs; pitch top surface sits at Y = 0)
	Pitch = {
		Length = 380, -- Z runs from -190 (Away/Target Goal) to +190 (Home Goal)
		Width = 248, -- X runs from -124 to +124
		ApronPadding = 42,
		LineWidth = 1.25,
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
		PostThickness = 1.15, -- Bold, crisp visibility from anywhere on the 380-stud pitch
		AwayGoalZ = -190,
		HomeGoalZ = 190,
	},

	-- Close Roblox third-person & first-person camera tuning + dynamic shot framing
	Camera = {
		DefaultDistance = 12.6,
		MinThirdPersonDistance = 7.5,
		MaxThirdPersonDistance = 19.0,
		FirstPersonThreshold = 2.0,
		FocusHeight = 2.05,
		ShoulderOffset = 0.0, -- Centered directly on the player model (shifts only when curving)
		FirstPersonEyeHeight = 2.38,
		DefaultPitchDeg = -8,
		MinPitchDeg = -28,
		MaxPitchDeg = 46,
		MouseSensitivity = 0.24,
		FollowSmoothness = 26,
		FieldOfView = 72,

		-- Shot zoom-in & curve camera shift/angle
		ShotZoomIn = 2.6,
		PowerShotZoomIn = 3.8,
		ShotFovDelta = -5.5,
		PowerShotFovDelta = -9.5,
		CurveIdleShift = 1.65,
		CurveShootShift = 3.1,
		CurveIdleRollDeg = 2.2,
		CurveShootRollDeg = 5.0,
	},

	-- Crisp, agile arcade player movement and quick pivots (~6.8-stud footballer)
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
		GravityScale = 0.15, -- Floaty low-gravity (~15%) so shots glide smoothly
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
	-- Low power = pinpoint accuracy; max power & Power Shots visibly widen the error cone!
	ShotError = {
		Enabled = true,
		NormalMinDeg = 0.5,
		NormalMaxDeg = 5.2,
		CurveMinDeg = 0.75,
		CurveMaxDeg = 6.0,
		PowerMinDeg = 2.6,
		PowerMaxDeg = 9.0,
		AerialDeg = 3.4,
		VerticalRatio = 0.48, -- Vertical spread is gentler than horizontal so shots stay playable
		SprintPenaltyDeg = 1.35, -- Extra error when firing at full sprint speed
		ChargeExponent = 1.30, -- Smooth curve: controlled up to ~60%, widens steeply near max power
	},

	-- Shooting and skill tuning
	Actions = {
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
			UpwardVelocity = 18.5,
			ForwardVelocity = 22,
			Backspin = 14,
			Cooldown = 0.60,
		},

		Volley = {
			Range = 11.2,
			MinBallY = 2.5,
			MaxBallY = 11.5,
			MinPower = 86,
			MaxPower = 124,
			Lift = 0.16,
			RecoveryTime = 0.38,
		},

		BicycleKick = {
			Range = 12.2,
			MinBallY = 3.8,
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

	-- Wider, frosted-glass-like widening trajectory cone matching ShotError
	Tracer = {
		PreviewDuration = 0.72,
		SegmentCount = 20,
		BaseWidth = 0.90, -- Wide glass base right from the foot
		RibbonHeight = 0.16, -- Sleek glassy slab thickness
		EdgeThickness = 0.11, -- Crisp opaque white boundary edge rails
		GlassTransparency = 0.24, -- Thick, semi-opaque frosted glass look
	},
}

return Config
