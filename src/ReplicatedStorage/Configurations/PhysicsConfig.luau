--!strict
-- PhysicsConfig: Explicit Newtonian alpine ski & snowboard force parameters (zero artificial thrust)

local PhysicsConfig = {}

PhysicsConfig.Global = {
	Gravity = 118,          -- Tuned alpine gravity (studs/s^2)
	RiderMass = 78,         -- Equivalent skier + gear mass (kg-equiv)
	RideHeight = 3.05,      -- Nominal HRP height above snow plane at athletic stance
	ProbeLength = 8.5,      -- Per-ski raycast range
	SkiHalfSpacing = 0.56,  -- Lateral half-spacing of Left/Right skis (studs)
	ProbeZOffsets = { -2.35, 0.0, 2.35 }, -- Tip, Waist/Binding, Tail along 5.4-stud ski
	-- Per-ski spring-damper suspension (normalized per unit mass: studs/s^2 per stud / per stud/s)
	SuspensionStiffness = 340.0,
	SuspensionDamping = 38.0,
	MaxSuspensionStep = 2.6,
	-- Quadratic aerodynamic drag: a_aero = -CdA * speed * vel (speed emerges purely from forces!)
	AeroDragUpright = 0.0024,
	AeroDragTuck = 0.00105, -- Tucking lowers frontal area by ~56%, zero fake thrust
	AirDrag = 0.006,        -- Free-flight aero drag
	SwitchSpeedFactor = 0.93,
	SwitchControlFactor = 0.88,
	WipeoutDuration = 1.35, -- Short ragdoll tumble followed by automatic recovery
	SpeedToKmh = 1.05,
}

PhysicsConfig.Disciplines = {
	Ski = {
		DisplayName = "Ski",
		SidecutRadius = 26.0,   -- Physical ski sidecut radius (studs) -> R_turn = R_sc / sin(edgeAngle)
		MaxEdgeAngleDeg = 38.0, -- Maximum physical carving edge tilt (degrees)
		EdgeBuildRate = 9.5,    -- Edge roll responsiveness (1/s)
		CarveLateralStiff = 19.0, -- Lateral edge bite stiffness
		SkidLateralStiff = 3.4,   -- Hockey-stop lateral drift damping
		BrakeCoulombMu = 0.82,    -- Snowplow / hockey-stop Coulomb braking friction
		FlatPolePushMaxSpeed = 13.0, -- Pole push ONLY on flat village ground (<4° slope, <13 st/s)
		FlatPolePushAccel = 26.0,
		PopImpulse = 38,
		MaxPopBonus = 20,
		PopChargeRate = 1.6,
		-- Inertial aerial angular dynamics (deg/s and deg/s^2)
		AirYawRate = 485,
		AirPitchRate = 425,
		AirRollRate = 340,
		AirYawAccel = 1850,
		AirPitchAccel = 1650,
		AirRollAccel = 1400,
		AirAngularDamping = 1450,
		AirSteerFactor = 0.18,
		StanceYawOffset = 0,
		MaxLeanDeg = 38,
	},
	Snowboard = {
		DisplayName = "Snowboard",
		SidecutRadius = 24.5,
		MaxEdgeAngleDeg = 42.0,
		EdgeBuildRate = 9.0,
		CarveLateralStiff = 19.5,
		SkidLateralStiff = 3.6,
		BrakeCoulombMu = 0.88,
		FlatPolePushMaxSpeed = 11.0,
		FlatPolePushAccel = 22.0,
		PopImpulse = 40,
		MaxPopBonus = 20,
		PopChargeRate = 1.6,
		AirYawRate = 465,
		AirPitchRate = 430,
		AirRollRate = 350,
		AirYawAccel = 1780,
		AirPitchAccel = 1600,
		AirRollAccel = 1380,
		AirAngularDamping = 1400,
		AirSteerFactor = 0.20,
		StanceYawOffset = 72,
		MaxLeanDeg = 42,
		ToeEdgeBonus = 1.10,
		HeelEdgeBonus = 1.04,
	},
}

-- Physical snow tribology: Coulomb friction mu, viscous shear, and lateral edge grip multiplier
PhysicsConfig.Surfaces = {
	Snow = {
		FrictionMu = 0.022,
		ViscousDrag = 0.004,
		GripMult = 1.0,
		SprayMult = 1.0,
	},
	Powder = {
		FrictionMu = 0.058,
		ViscousDrag = 0.022,
		GripMult = 0.80,
		SprayMult = 2.2,
	},
	Ice = {
		FrictionMu = 0.009,
		ViscousDrag = 0.001,
		GripMult = 0.56,
		SprayMult = 0.35,
	},
	Kicker = {
		FrictionMu = 0.012,
		ViscousDrag = 0.002,
		GripMult = 1.25,
		SprayMult = 0.45,
	},
	Landing = {
		FrictionMu = 0.018,
		ViscousDrag = 0.003,
		GripMult = 1.15,
		SprayMult = 0.9,
	},
	Halfpipe = {
		FrictionMu = 0.011,
		ViscousDrag = 0.002,
		GripMult = 1.35,
		SprayMult = 0.6,
	},
	Wallride = {
		FrictionMu = 0.016,
		ViscousDrag = 0.003,
		GripMult = 1.4,
		SprayMult = 0.3,
	},
	ResortFloor = {
		FrictionMu = 0.14,
		ViscousDrag = 0.03,
		GripMult = 0.7,
		SprayMult = 0.0,
	},
}

PhysicsConfig.Rail = {
	SnapRadius = 4.2,
	MinEntrySpeed = 14,
	RailFriction = 0.028,
	PopOutImpulse = 36,
	BalanceDriftRate = 1.15,
	BalanceRecoverRate = 4.1,
	MaxBalanceOffset = 1.1,
	RideHeightOffset = 2.98,
}

return PhysicsConfig
