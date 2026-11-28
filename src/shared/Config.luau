--!strict
-- Central tuning configuration for the Arcade Football sandbox.
-- All proportions are scaled consistently in Roblox studs for a close
-- third-person / first-person Roblox camera with bright cartoon-sports readability.

local Config = {
	GameName = "Roblox_Slop Arcade Football",

	-- Pitch and goal geometry (in studs; pitch top surface sits at Y = 0)
	Pitch = {
		Length = 300, -- Z runs from -150 (Away/Target Goal) to +150 (Home Goal)
		Width = 196, -- X runs from -98 to +98
		ApronPadding = 34,
		LineWidth = 0.95,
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
		Width = 34, -- Substantial opening between posts
		Height = 13.5, -- Clear crossbar height for top-corner shots
		Depth = 11.5, -- Deep visible net behind goal line
		PostThickness = 0.92,
		AwayGoalZ = -150, -- Primary attack target for single-player practice
		HomeGoalZ = 150,
	},

	-- Close Roblox third-person & first-person camera tuning
	Camera = {
		DefaultDistance = 12.5, -- Comfortable close third-person distance behind player
		MinThirdPersonDistance = 7.5,
		MaxThirdPersonDistance = 19.0,
		FirstPersonThreshold = 2.0,
		FocusHeight = 2.15, -- Aims at player's upper body & pitch ahead
		ShoulderOffset = 0.85, -- Subtle right-shoulder offset so player never blocks center aim
		FirstPersonEyeHeight = 2.45, -- Exact eye level on the ~7.0-stud footballer rig
		DefaultPitchDeg = -8, -- Keeps horizon, pitch, ball, and goal visible
		MinPitchDeg = -28, -- Prevents looking straight down
		MaxPitchDeg = 46, -- Allows aiming high for lobs & aerials
		MouseSensitivity = 0.24,
		FollowSmoothness = 18, -- Crisp, low-latency follow smoothing
		FieldOfView = 72,
	},

	-- Player movement and stamina tuning (scaled to ~7.0-stud athletic footballer)
	Movement = {
		WalkSpeed = 24,
		SprintSpeed = 36,
		DribbleSpeedMultiplier = 0.94,
		Acceleration = 115, -- Crisp ground acceleration
		Deceleration = 100, -- Responsive stopping
		TurnResponsiveness = 16,
		MaxStamina = 100,
		StaminaDrainPerSec = 26,
		StaminaRegenPerSec = 24,
		StaminaExhaustCooldown = 1.05,
		JumpPower = 48,
	},

	-- Football physics and explicit possession tuning
	Ball = {
		Radius = 1.25, -- 2.5-stud diameter: classic readable football against a 7-stud player
		SpawnPos = Vector3.new(0, 1.3, 0),
		PlayerKickoffPos = Vector3.new(0, 3.8, 22),
		AirDrag = 0.22,
		GroundDrag = 1.08,
		MagnusStrength = 0.78, -- Visible, controllable curve bend
		SpinDecayAir = 0.30,
		SpinDecayGround = 2.6,

		-- Explicit player possession parameters
		ClaimRange = 5.4, -- Distance to take control of an available ball
		ClaimMaxHeight = 3.8,
		ClaimMaxSpeed = 72,
		PossessionLeadDistance = 3.2, -- Keeps ball right at the player's leading foot
		PossessionFollowRate = 24, -- Smooth, responsive tracking with zero lag
		PossessionDribbleTapInterval = 0.20,
		BodyDeflectRadius = 2.45,
	},

	-- Shooting and skill tuning (Normal & Curve share mouse-look aim via ShotPhysics)
	Actions = {
		NormalShot = {
			Range = 8.2,
			MinPower = 94,
			MaxPower = 152,
			BaseLift = 0.14, -- Driven when aiming flat; scales up/down with mouse pitch
			ChargeLiftBonus = 0.10,
			WindupTime = 0.07,
			Cooldown = 0.36,
		},

		CurveShot = {
			Range = 8.4,
			MinPower = 82,
			MaxPower = 130, -- Slightly slower than normal shot so curve is clear and controllable
			BaseLift = 0.18,
			ChargeLiftBonus = 0.10,
			SpinAmount = 46, -- Tunable Magnus spin rate
			CounterAimOffset = 0.16, -- Slight initial outward angle so curve bends cleanly onto target
			WindupTime = 0.12,
			Cooldown = 0.46,
		},

		RainbowFlick = {
			Range = 7.4,
			MaxGroundBallY = 3.8,
			UpwardVelocity = 40,
			ForwardVelocity = 27,
			Backspin = 20,
			Cooldown = 0.62,
		},

		Volley = {
			Range = 11.0,
			MinBallY = 3.0,
			MaxBallY = 11.5,
			MinPower = 102,
			MaxPower = 154,
			Lift = 0.12,
			RecoveryTime = 0.40,
		},

		BicycleKick = {
			Range = 12.0,
			MinBallY = 4.4,
			MaxBallY = 14.0,
			Power = 158,
			Lift = 0.16,
			RecoveryTime = 0.70,
		},

		StandingTackle = {
			Range = 8.6,
			PokePower = 62,
			Lift = 0.14,
			LungeSpeed = 28,
			ActiveTime = 0.18,
			RecoveryTime = 0.28,
		},

		SlideTackle = {
			Range = 9.0,
			DeflectPower = 76,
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
			HighImpactBallSpeed = 102,
		},
	},

	-- Goalkeeper tuning (guards Away Goal at Z = -150)
	Goalkeeper = {
		HomePosition = Vector3.new(0, 3.8, -143.5),
		DiveDistance = 13.0,
		DiveDuration = 0.46,
		LandDuration = 0.28,
		StandUpDuration = 0.42,
		ReturnSpeed = 22,
		SaveReachRadius = 5.4,
		DiveSaveReachRadius = 6.8,
		ClearPower = 130,
		ClearUpward = 48,
	},

	-- Scoring and reset timings
	Match = {
		GoalResetDelay = 2.6,
	},

	-- Pre-shot opaque white trajectory tracer tuning
	Tracer = {
		PreviewDuration = 0.56, -- Short, readable path that never clutters the pitch
		SegmentCount = 14,
		Thickness = 0.22,
	},
}

return Config
