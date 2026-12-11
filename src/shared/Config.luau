--!strict
-- Central tuning configuration for the Arcade Football sandbox.
-- Includes pitch/stadium geometry, grey-textured circular domed dressing room
-- lobby with vibrant Red & Blue team palette, 4-minute 2-half FIFA-clock match
-- (2:00 halves running 00:00 -> 45:00 -> 90:00 at 22.5x), post-goal celebration
-- focus window, skippable goal replay rules, calmer movement & dribbling,
-- time-scaled ball physics, speed-scaled flick-ups, quick-tap knock-on push
-- touches, loose-ball shot/volley pre-loading with W ball-homing, multi-target
-- slide tackle ragdoll launches (5s slide / 2.5s poke cooldowns), and
-- angle-covering dual Goalkeeper AI with capped box rush and wide spread stance.

local Config = {
	GameName = "Roblox_Slop Arcade Football",

	Pitch = {
		Length = 380, -- Z runs from -190 (North/Away Goal) to +190 (South/Home Goal)
		LengthYards = 120, -- Standard 120-yard pitch (380/120 ≈ 3.167 studs/yd)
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

	-- Grey-textured circular domed dressing room lobby + distinct vibrant Red & Blue palette
	Lobby = {
		Center = Vector3.new(0, 120, 700), -- Floor top sits at Y = 120.0
		Radius = 56, -- 112-stud diameter circular room
		WallHeight = 26,
		DomeHeight = 20,
		Segments = 32,
		CenterDaisRadius = 11.5,
		SpawnPos = Vector3.new(0, 123.65, 722),
		RedColor = Color3.fromRGB(224, 46, 56), -- Distinct vibrant matchday crimson-red
		RedAccent = Color3.fromRGB(255, 92, 104), -- Bright vivid red accent trim
		RedFloorTint = Color3.fromRGB(162, 42, 50), -- Distinct rich crimson floor track
		BlueColor = Color3.fromRGB(32, 118, 242), -- Distinct vibrant matchday royal-blue
		BlueAccent = Color3.fromRGB(84, 174, 255), -- Bright vivid sky-blue accent trim
		BlueFloorTint = Color3.fromRGB(34, 92, 176), -- Distinct rich royal-blue floor track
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
		FollowSmoothness = 20,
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

	-- Calmer, weightier overall pace: lower walk/sprint, gentler turning, slightly slower on-ball dribble
	Movement = {
		WalkSpeed = 12.2,
		SprintSpeed = 17.2,
		DribbleSpeedMultiplier = 0.89,
		Acceleration = 64,
		Deceleration = 64,
		TurnResponsiveness = 11.5,
		MaxStamina = 100,
		StaminaDrainPerSec = 18,
		StaminaRegenPerSec = 20,
		StaminaExhaustCooldown = 1.0,
		JumpVelocity = 19.0,
		StandingJumpVelocity = 20.0,
		JumpGravity = 58,
		JumpCooldown = 0.42,
		JumpHorizontalCarry = 0.56,
		JumpMaxHorizontalSpeed = 9.8,
		JumpStandingMaxAirSpeed = 4.0,
		JumpAirControlAccel = 11,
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

	-- Shooting, quick-tap knock-on push touches, loose-ball pre-loading,
	-- speed-scaled flick-up (Space in possession), dribble move, volley, and tackle tuning.
	Actions = {
		ChargeFillTime = 1.15,
		GroundAimPitchDeg = -6,
		MaxAimPitchDeg = 28,
		MinElevation = 0.0,
		MaxElevation = 0.46,

		-- Quick LMB tap while in possession pushes the ball ahead in stride (knock-on)
		KnockOnMaxCharge = 0.16,
		KnockOnCarryMultiplier = 0.58,
		KnockOnSelfLock = 0.45,
		KnockOnCooldown = 0.30,
		KnockOnServerLeadBuffer = 0.055,

		PreloadMaxDistance = 26,
		PreloadLookDot = 0.68,
		FirstTimeQueueWindow = 1.15,

		NormalShot = {
			Range = 8.4,
			MinPower = 22,
			MaxPower = 86,
			BaseLift = 0.14,
			Cooldown = 0.36,
		},

		CurveShot = {
			Range = 8.6,
			MinPower = 26,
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
			ReuseCooldown = 20.0, -- 1 Power Shot every 20 seconds
		},

		-- Speed-scaled flick-up with stronger horizontal speed so the ball stays well ahead of the player
		FlickUp = {
			Range = 7.4,
			MaxGroundBallY = 3.4,
			StandingUpwardVelocity = 13.8,
			RunningUpwardBonus = 1.8,
			StandingForwardVelocity = 4.8,
			MovingForwardMultiplier = 1.42,
			MovingForwardBonus = 5.8,
			MaxForwardVelocity = 30.0,
			ServerLeadBuffer = 0.065,
			Backspin = 6,
			Cooldown = 0.50,
		},

		DribbleMove = {
			SideBurstSpeed = 20,
			ForwardBurstSpeed = 14,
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
			LungeSpeed = 18.5,
			ActiveTime = 0.20,
			RecoveryTime = 0.32,
			Cooldown = 2.5, -- 2.5s cooldown on Standing Tackle / Poke
		},

		SlideTackle = {
			Range = 9.2,
			PlayerHitRange = 7.8, -- Multi-target ragdoll sweep radius
			OpponentHitRange = 10.2,
			DeflectPower = 20,
			Lift = 0.06,
			SlideSpeed = 31,
			SlideDuration = 0.46,
			FallDuration = 0.30,
			StandUpDuration = 0.42,
			Cooldown = 5.0, -- 5.0s cooldown on Slide Tackle
		},

		Launch = {
			HorizontalSpeed = 58,
			UpwardSpeed = 46,
			LandRollDuration = 0.34,
			StandUpDuration = 0.52,
			HighImpactBallSpeed = 66,
			-- Punchy arcade ragdoll launch when hit by a Slide Tackle (clears turf, flies & tumbles)
			TackleHorizontalSpeed = 52,
			TackleUpwardSpeed = 42,
			TackleMinDuration = 1.15,
			TackleDuration = 2.25,
			TackleStandUpDuration = 0.55,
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
		ReturnSpeed = 12,
	},

	-- Dual Goalkeeper AI (one guarding each goal):
	-- Steps out along the goal-to-ball shooting line up to a tight central limit
	-- (MaxRushFromGoal / MaxRushX) while holding a wide "make yourself big" spread
	-- stance so the keeper covers the goal and near post without getting dragged wide.
	Goalkeeper = {
		HomePosition = Vector3.new(0, 3.65, -183.0),
		HomeOffsetFromGoal = 7.0,
		MaxAdvanceFromGoal = 10.5,
		SlowGatherFromGoal = 22.0,
		MaxAdvanceZ = -179.5,
		SlowGatherMaxZ = -168.0,
		SlowGatherMaxSpeed = 42,
		SlowGatherSpeed = 12.2,
		BoxRushTriggerDepth = 56.0, -- Watches attackers entering the penalty box
		BoxRushTriggerHalfW = 63.0, -- Full penalty box half-width
		MaxRushFromGoal = 24.0, -- Steps out just past the 6-yard box centrally, never chases to edge of 18
		WideMaxAdvanceFromGoal = 11.5, -- Pulls back toward near post when attacker drifts wide
		MaxRushX = 16.0, -- Stays strictly inside the ±19 goal posts to protect the net
		LooseBoxGatherDepth = 30.0, -- Only rushes out for loose balls within 30 studs centrally
		LooseBoxGatherHalfW = 24.0,
		RushSpeed = 14.5, -- Briskly claims the angle & closes down central threats
		BoxReturnSpeed = 13.0, -- Hustles back to goal line when threat clears
		RushDiveDist = 7.2, -- Smother dive only when attacker closes right into the goal-mouth zone
		MaxPatrolX = 8.5,
		MaxDiveX = 14.5,
		ShuffleSpeed = 7.4,
		DiveDistance = 8.5,
		MaxAutoDiveDistance = 5.5,
		DiveDuration = 0.68,
		JumpDuration = 0.62,
		LandDuration = 0.40,
		StandUpDuration = 0.52,
		ReturnSpeed = 12.0,
		BodyBlockRadius = 3.2,
		SpreadBlockRadius = 3.85, -- Wider close-range block hitbox when in "make yourself big" spread stance
		SaveReachRadius = 3.4,
		SlowGatherReachRadius = 4.2,
		DiveSaveReachRadius = 3.9,
		JumpSaveReachRadius = 3.9,
		PowerShotReachScale = 0.78,
		PowerShotSpeedThreshold = 82,
		StealRadius = 4.2,
		DiveStealRadius = 4.8,
		CatchMaxSpeed = 46,
		HoldDuration = 1.35,
		ReactionDelay = 0.36,
		CenterJumpReactionDelay = 0.18,
		FastShotExtraDelay = 0.08,
		DiveTriggerDistZ = 42,
		JumpTriggerDistZ = 38,
		AutoDiveWindow = 0.48,
		AutoJumpWindow = 0.48,
		ClearPower = 60,
		ClearUpward = 14.5,
		HalfwayLineZ = 0,
		MinDistributionDist = 28,
	},

	-- 4-minute real-time match (2:00 per half -> accelerated FIFA 90-min clock at 22.5x,
	-- 2.67 real seconds per match minute: 00:00 -> 45:00 in 1ST, 45:00 -> 90:00 in 2ND),
	-- 5s halftime stats/ratings screen, fulltime summary, and skippable goal replays
	Match = {
		HalfDuration = 120, -- 2:00 real seconds per half (4:00 full match)
		HalfMatchMinutes = 45, -- 45 FIFA match minutes per half (90 mins total -> 2.67s/min, 22.5x speed)
		HalftimeDuration = 5.0, -- 5s halftime stats & ratings break before swapping sides
		FulltimeDuration = 15.0, -- Auto-starts next match after 15s (players can Go To Lobby anytime)
		GoalResetDelay = 3.0,
		GoalCelebrationDuration = 4.5, -- Post-goal scorer camera focus & celebration window before Goal Replay
		ReplayBufferSeconds = 4.2,
		ReplayPostGoalSeconds = 1.1,
		ReplayPreStrikeLead = 1.05, -- Trim clip start to ~1.05s before the strike for tight pacing
		ReplaySampleInterval = 0.05, -- 20 Hz server capture
		ReplaySkipThreshold = 0.75, -- 75% of active pitch players skip -> skip replay
		ReplayFlightSpeed = 0.75, -- Mid-flight speed-up (0.75x, never normal 1.0x)
		ReplaySlowSpeed = 0.28, -- Dramatic slow-mo on strike wind-up/contact and net impact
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
