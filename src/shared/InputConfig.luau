--!strict
-- Centralized action-based input bindings.
-- Includes DisplayOrder & Bindings metadata required by HUDController's Control Guide:
-- - X (On-Ball): Ball Roll skill move
-- - C (On-Ball): Elastico skill move
-- - Space (On-Ball): Flick Up | Space (Off-Ball): Slide Tackle | Space (Lobby): Jump
-- - LMB (On-Ball): Shoot / Power Shot | LMB (Off-Ball): Poke / Standing Tackle
-- - F (Off-Ball): Jump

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
		DisplayKey = "F",
		Description = "Jump (Off-Ball)",
		KeyCodes = { Enum.KeyCode.F },
		UserInputTypes = {},
		GamepadCodes = { Enum.KeyCode.ButtonA },
	},
	NormalShot = {
		Action = "NormalShot",
		Category = "Shooting",
		DisplayKey = "LMB (Hold)",
		Description = "Shoot / Volley / Bicycle",
		KeyCodes = {},
		UserInputTypes = { Enum.UserInputType.MouseButton1 },
		GamepadCodes = { Enum.KeyCode.ButtonB },
	},
	PowerShotMod = {
		Action = "PowerShotMod",
		Category = "Shooting",
		DisplayKey = "LMB + RMB",
		Description = "Power Shot",
		KeyCodes = {},
		UserInputTypes = { Enum.UserInputType.MouseButton2 },
		GamepadCodes = { Enum.KeyCode.ButtonR2 },
	},
	CurveLeftToggle = {
		Action = "CurveLeftToggle",
		Category = "Shooting",
		DisplayKey = "Q",
		Description = "Toggle Left Curve",
		KeyCodes = { Enum.KeyCode.Q },
		UserInputTypes = {},
		GamepadCodes = { Enum.KeyCode.ButtonL1 },
	},
	CurveRightToggle = {
		Action = "CurveRightToggle",
		Category = "Shooting",
		DisplayKey = "E",
		Description = "Toggle Right Curve",
		KeyCodes = { Enum.KeyCode.E },
		UserInputTypes = {},
		GamepadCodes = { Enum.KeyCode.ButtonR1 },
	},
	FlickUp = {
		Action = "FlickUp",
		Category = "Skills",
		DisplayKey = "Space (Ball)",
		Description = "Flick Up",
		KeyCodes = { Enum.KeyCode.Space },
		UserInputTypes = {},
		GamepadCodes = { Enum.KeyCode.ButtonY },
	},
	SkillBallRoll = {
		Action = "SkillBallRoll",
		Category = "Skills",
		DisplayKey = "X",
		Description = "Ball Roll (On-Ball)",
		KeyCodes = { Enum.KeyCode.X },
		UserInputTypes = {},
		GamepadCodes = {},
	},
	SkillElastico = {
		Action = "SkillElastico",
		Category = "Skills",
		DisplayKey = "C",
		Description = "Elastico (On-Ball)",
		KeyCodes = { Enum.KeyCode.C },
		UserInputTypes = {},
		GamepadCodes = {},
	},
	StandingTackle = {
		Action = "StandingTackle",
		Category = "Tackles",
		DisplayKey = "LMB (Off-Ball)",
		Description = "Poke Tackle",
		KeyCodes = {},
		UserInputTypes = {},
		GamepadCodes = { Enum.KeyCode.ButtonX },
	},
	SlideTackle = {
		Action = "SlideTackle",
		Category = "Tackles",
		DisplayKey = "Space (Off-Ball)",
		Description = "Slide Tackle",
		KeyCodes = { Enum.KeyCode.Space },
		UserInputTypes = {},
		GamepadCodes = { Enum.KeyCode.ButtonL2 },
	},
	ToggleCamera = {
		Action = "ToggleCamera",
		Category = "Utility",
		DisplayKey = "V",
		Description = "Switch 3rd / 1st Person",
		KeyCodes = { Enum.KeyCode.V },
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
	ToggleMatchStats = {
		Action = "ToggleMatchStats",
		Category = "Utility",
		DisplayKey = "Tab",
		Description = "Match Stats & Rating",
		KeyCodes = { Enum.KeyCode.Tab },
		UserInputTypes = {},
		GamepadCodes = { Enum.KeyCode.ButtonSelect },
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
	"SkillBallRoll",
	"SkillElastico",
	"StandingTackle",
	"SlideTackle",
	"ToggleCamera",
	"ToggleMouseLock",
	"ToggleMatchStats",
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
