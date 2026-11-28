--!strict
-- Central tuning configuration for the Arcade Football test sandbox.
-- Adjust these values to fine-tune movement feel, shot power, curve strength,
-- tackle ranges, recovery durations, and goalkeeper responsiveness.

local Config = {
	GameName = "Roblox_Slop Arcade Football",

	-- Pitch and goal geometry (in studs; pitch top surface sits at Y = 0)
	Pitch = {
		Length = 240, -- Z runs from -120 (Away/Target Goal) to +120 (Home Goal)
		Width = 156, -- X runs from -78 to +78
		ApronPadding = 28,
		LineWidth = 0.75,
		CenterCircleRadius = 22,
		PenaltyBoxWidth = 84,
		PenaltyBoxDepth = 36,
		GoalBoxWidth = 44,
		GoalBoxDepth = 14,
		PenaltySpotDistance = 24,
		PenaltyArcRadius = 20,
		CornerArcRadius = 4.5,
	},

	Goal = {
		Width = 26, -- Opening between posts
		Height = 10.5, -- Opening under crossbar
		Depth = 9.5, -- Net depth behind goal line
		PostThickness = 0.7,
		AwayGoalZ = -120, -- Primary attack target for single-player practice
		HomeGoalZ = 120,
	},

	-- Player movement and stamina tuning
	Movement = {
		WalkSpeed = 20,
		SprintSpeed = 31,
		DribbleSpeedMultiplier = 0.92,
		Acceleration = 95, -- Studs/sec^2 ground responsiveness
		Deceleration = 85, -- Studs/sec^2 crisp stop
		TurnResponsiveness = 14, -- Higher = snappier facing turn
		MaxStamina = 100,
		StaminaDrainPerSec = 28,
		StaminaRegenPerSec = 22,
		StaminaExhaustCooldown = 1.15, -- Brief pause before sprinting again after hitting 0
		JumpPower = 44,
	},

	-- Football physics and natural dribbling
	Ball = {
		Radius = 1.15,
		SpawnPos = Vector3.new(0, 1.2, 0),
		PlayerKickoffPos = Vector3.new(0, 3.3, 18),
		AirDrag = 0.24, -- Velocity damping in flight
		GroundDrag = 1.15, -- Rolling resistance on grass
		MagnusStrength = 0.72, -- Lateral bend acceleration from spin
		SpinDecayAir = 0.35,
		SpinDecayGround = 2.8,
		DribbleRange = 4.5, -- Distance within which player naturally nudges ball
		DribbleMaxBallHeight = 2.5,
		DribbleLeadDistance = 3.0, -- Target distance ahead of player while dribbling
		DribbleTouchInterval = 0.17, -- Cadence of gentle dribble touches
		DribbleSpeedFactor = 1.12,
		BodyDeflectRadius = 2.15,
	},

	-- Shooting and skill tuning
	Actions = {
		-- Normal Shot (LMB)
		NormalShot = {
			Range = 6.8,
			MinPower = 78,
			MaxPower = 128,
			BaseLift = 0.16,
			ChargeLiftBonus = 0.14,
			GoalAssistStrength = 0.32, -- Gentle assist when aiming near target goal
			WindupTime = 0.09,
			Cooldown = 0.38,
		},

		-- Curve Shot (RMB or E)
		CurveShot = {
			Range = 7.0,
			MinPower = 66,
			MaxPower = 106, -- Slightly less raw speed than normal shot for readable bend
			BaseLift = 0.22,
			ChargeLiftBonus = 0.12,
			SpinAmount = 42, -- Tunable Magnus bend strength
			WindupTime = 0.15,
			Cooldown = 0.48,
		},

		-- Rainbow Flick (R)
		RainbowFlick = {
			Range = 6.2,
			MaxGroundBallY = 3.2,
			UpwardVelocity = 35,
			ForwardVelocity = 23,
			Backspin = 18,
			Cooldown = 0.65,
		},

		-- Airborne Volley (LMB when airborne)
		Volley = {
			Range = 9.4,
			MinBallY = 2.7,
			MaxBallY = 9.8,
			MinPower = 86,
			MaxPower = 132,
			Lift = 0.14,
			RecoveryTime = 0.42,
		},

		-- Overhead Bicycle Kick (LMB when ball is high/overhead/back-to-goal)
		BicycleKick = {
			Range = 10.2,
			MinBallY = 4.0,
			MaxBallY = 12.2,
			Power = 134,
			Lift = 0.18,
			RecoveryTime = 0.72,
		},

		-- Standing Tackle / Poke (F)
		StandingTackle = {
			Range = 7.4,
			PokePower = 54,
			Lift = 0.14,
			LungeSpeed = 24,
			ActiveTime = 0.18,
			RecoveryTime = 0.30,
		},

		-- Slide Tackle (C)
		SlideTackle = {
			Range = 7.8,
			DeflectPower = 66,
			Lift = 0.16,
			SlideSpeed = 42,
			SlideDuration = 0.40,
			FallDuration = 0.26,
			StandUpDuration = 0.38,
		},

		-- Launch / Knockback reaction (X test action or heavy collision)
		Launch = {
			HorizontalSpeed = 36,
			UpwardSpeed = 28,
			LandRollDuration = 0.32,
			StandUpDuration = 0.42,
			HighImpactBallSpeed = 88, -- Fast clearance hitting player triggers brief launch
		},
	},

	-- Goalkeeper tuning (guards Away Goal at Z = -120 by default)
	Goalkeeper = {
		HomePosition = Vector3.new(0, 3.3, -114.5),
		DiveDistance = 10.2,
		DiveDuration = 0.46,
		LandDuration = 0.28,
		StandUpDuration = 0.42,
		ReturnSpeed = 18,
		SaveReachRadius = 4.6,
		DiveSaveReachRadius = 5.6,
		ClearPower = 108,
		ClearUpward = 44,
		ClearPickupRadius = 46, -- Pulls ball in penalty area during solo testing if needed
	},

	-- Scoring and reset timings
	Match = {
		GoalResetDelay = 2.6,
		MissResetHintDelay = 2.0,
	},
}

return Config
