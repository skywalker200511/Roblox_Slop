--!strict
-- Centralized action-based input bindings.
-- Includes DisplayOrder & Bindings metadata required by HUDController's Control Guide.

export type ActionBinding = {
	Action: string,
	Category: string,
	DisplayKey: string,
	Description: string,
	KeyCodes: { Enum.KeyCode },
	UserInputTypes: { Enum.UserInputType },
	GamepadCodes: { Enum.KeyCode },
}

local InputConfig = {}

InputConfig.Bindings = {
	Move = {
		Action = "Move",
		Category = "Movement",
		DisplayKey = "W A S D",
		Description = "Move & Dribble",
		KeyCodes = { Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D },
		UserInputTypes = {},
		GamepadCodes = { Enum.KeyCode.Thumbstick1 },
	},
	Sprint = {
		Action = "Sprint",
		Category = "Movement",
		DisplayKey = "Shift",
		Description = "Sprint (Stamina)",
		KeyCodes = { Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift },
		UserInputTypes = {},
		GamepadCodes = { Enum.KeyCode.ButtonL3 },
	},
	Jump = {
		Action = "Jump",
		Category = "Movement",
		DisplayKey = "Space",
		Description = "Jump / Air Contest",
		KeyCodes = { Enum.KeyCode.Space },
		UserInputTypes = {},
		GamepadCodes = { Enum.KeyCode.ButtonA },
	},
	NormalShot = {
		Action = "NormalShot",
		Category = "Shooting & Skills",
		DisplayKey = "LMB (Hold)",
		Description = "Shoot / Volley / Bicycle",
		KeyCodes = {},
		UserInputTypes = { Enum.UserInputType.MouseButton1 },
		GamepadCodes = { Enum.KeyCode.ButtonB },
	},
	PowerShotMod = {
		Action = "PowerShotMod",
		Category = "Shooting & Skills",
		DisplayKey = "LMB + RMB",
		Description = "Power Shot",
		KeyCodes = {},
		UserInputTypes = { Enum.UserInputType.MouseButton2 },
		GamepadCodes = { Enum.KeyCode.ButtonR2 },
	},
	CurveLeftToggle = {
		Action = "CurveLeftToggle",
		Category = "Shooting & Skills",
		DisplayKey = "Q",
		Description = "Toggle Left Curve",
		KeyCodes = { Enum.KeyCode.Q },
		UserInputTypes = {},
		GamepadCodes = { Enum.KeyCode.ButtonL1 },
	},
	CurveRightToggle = {
		Action = "CurveRightToggle",
		Category = "Shooting & Skills",
		DisplayKey = "E",
		Description = "Toggle Right Curve",
		KeyCodes = { Enum.KeyCode.E },
		UserInputTypes = {},
		GamepadCodes = { Enum.KeyCode.ButtonR1 },
	},
	FlickUp = {
		Action = "FlickUp",
		Category = "Shooting & Skills",
		DisplayKey = "V",
		Description = "Flick Up Ball",
		KeyCodes = { Enum.KeyCode.V },
		UserInputTypes = {},
		GamepadCodes = { Enum.KeyCode.ButtonY },
	},
	DribbleLeft = {
		Action = "DribbleLeft",
		Category = "Shooting & Skills",
		DisplayKey = "Z / X",
		Description = "Dribble Cut Left / Right",
		KeyCodes = { Enum.KeyCode.Z },
		UserInputTypes = {},
		GamepadCodes = {},
	},
	DribbleRight = {
		Action = "DribbleRight",
		Category = "Shooting & Skills",
		DisplayKey = "X",
		Description = "Dribble Cut Right",
		KeyCodes = { Enum.KeyCode.X },
		UserInputTypes = {},
		GamepadCodes = {},
	},
	StandingTackle = {
		Action = "StandingTackle",
		Category = "Tackles & Reactions",
		DisplayKey = "F",
		Description = "Standing Tackle (Off-Ball)",
		KeyCodes = { Enum.KeyCode.F },
		UserInputTypes = {},
		GamepadCodes = { Enum.KeyCode.ButtonX },
	},
	SlideTackle = {
		Action = "SlideTackle",
		Category = "Tackles & Reactions",
		DisplayKey = "C",
		Description = "Slide Tackle (Off-Ball)",
		KeyCodes = { Enum.KeyCode.C },
		UserInputTypes = {},
		GamepadCodes = { Enum.KeyCode.ButtonL2 },
	},
	GKDiveLeft = {
		Action = "GKDiveLeft",
		Category = "Goalkeeper Test",
		DisplayKey = "1 / Left",
		Description = "Keeper Dive Left",
		KeyCodes = { Enum.KeyCode.One, Enum.KeyCode.Left },
		UserInputTypes = {},
		GamepadCodes = { Enum.KeyCode.DPadLeft },
	},
	GKDiveRight = {
		Action = "GKDiveRight",
		Category = "Goalkeeper Test",
		DisplayKey = "2 / Right",
		Description = "Keeper Dive Right",
		KeyCodes = { Enum.KeyCode.Two, Enum.KeyCode.Right },
		UserInputTypes = {},
		GamepadCodes = { Enum.KeyCode.DPadRight },
	},
	GKLongBall = {
		Action = "GKLongBall",
		Category = "Goalkeeper Test",
		DisplayKey = "3 / Up",
		Description = "Keeper Long Ball / Clear",
		KeyCodes = { Enum.KeyCode.Three, Enum.KeyCode.Up },
		UserInputTypes = {},
		GamepadCodes = { Enum.KeyCode.DPadUp },
	},
	ResetPlay = {
		Action = "ResetPlay",
		Category = "Utility",
		DisplayKey = "T",
		Description = "Reset Ball & Kickoff",
		KeyCodes = { Enum.KeyCode.T },
		UserInputTypes = {},
		GamepadCodes = { Enum.KeyCode.ButtonSelect },
	},
	ToggleCamera = {
		Action = "ToggleCamera",
		Category = "Utility",
		DisplayKey = "R",
		Description = "Switch 3rd / 1st Person",
		KeyCodes = { Enum.KeyCode.R },
		UserInputTypes = {},
		GamepadCodes = { Enum.KeyCode.ButtonR3 },
	},
	ToggleMouseLock = {
		Action = "ToggleMouseLock",
		Category = "Utility",
		DisplayKey = "Ctrl",
		Description = "Lock / Free Mouse",
		KeyCodes = { Enum.KeyCode.LeftControl, Enum.KeyCode.RightControl },
		UserInputTypes = {},
		GamepadCodes = {},
	},
	ToggleHelp = {
		Action = "ToggleHelp",
		Category = "Utility",
		DisplayKey = "H",
		Description = "Show / Hide Controls",
		KeyCodes = { Enum.KeyCode.H },
		UserInputTypes = {},
		GamepadCodes = {},
	},
}

InputConfig.DisplayOrder = {
	"Move",
	"Sprint",
	"Jump",
	"NormalShot",
	"PowerShotMod",
	"CurveLeftToggle",
	"CurveRightToggle",
	"FlickUp",
	"DribbleLeft",
	"StandingTackle",
	"SlideTackle",
	"GKDiveLeft",
	"GKDiveRight",
	"GKLongBall",
	"ResetPlay",
	"ToggleCamera",
	"ToggleMouseLock",
	"ToggleHelp",
}

function InputConfig.matchesInput(actionName: string, input: InputObject): boolean
	local binding = (InputConfig.Bindings :: any)[actionName]
	if not binding then
		return false
	end

	for _, keyCode in binding.KeyCodes do
		if input.KeyCode == keyCode then
			return true
		end
	end

	for _, inputType in binding.UserInputTypes do
		if input.UserInputType == inputType then
			return true
		end
	end

	for _, padCode in binding.GamepadCodes do
		if input.KeyCode == padCode then
			return true
		end
	end

	return false
end

function InputConfig.getBinding(actionName: string): ActionBinding?
	return (InputConfig.Bindings :: any)[actionName]
end

return InputConfig
