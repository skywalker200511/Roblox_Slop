--!strict
-- Central input binding definition for Arcade Football actions.

local InputConfig = {}

export type ActionBinding = {
	KeyCodes: { Enum.KeyCode },
	UserInputTypes: { Enum.UserInputType },
}

local BINDINGS: { [string]: ActionBinding } = {
	NormalShot = {
		KeyCodes = {},
		UserInputTypes = { Enum.UserInputType.MouseButton1 },
	},
	PowerShotMod = {
		KeyCodes = {},
		UserInputTypes = { Enum.UserInputType.MouseButton2 },
	},
	CurveLeftToggle = {
		KeyCodes = { Enum.KeyCode.Q },
		UserInputTypes = {},
	},
	CurveRightToggle = {
		KeyCodes = { Enum.KeyCode.E },
		UserInputTypes = {},
	},
	FlickUp = {
		KeyCodes = { Enum.KeyCode.V },
		UserInputTypes = {},
	},
	DribbleLeft = {
		KeyCodes = { Enum.KeyCode.Z },
		UserInputTypes = {},
	},
	DribbleRight = {
		KeyCodes = { Enum.KeyCode.X },
		UserInputTypes = {},
	},
	Jump = {
		KeyCodes = { Enum.KeyCode.Space },
		UserInputTypes = {},
	},
	StandingTackle = {
		KeyCodes = { Enum.KeyCode.F },
		UserInputTypes = {},
	},
	SlideTackle = {
		KeyCodes = { Enum.KeyCode.C },
		UserInputTypes = {},
	},
	ToggleCamera = {
		KeyCodes = { Enum.KeyCode.R },
		UserInputTypes = {},
	},
	ToggleMouseLock = {
		KeyCodes = { Enum.KeyCode.LeftControl, Enum.KeyCode.RightControl },
		UserInputTypes = {},
	},
	ToggleHelp = {
		KeyCodes = { Enum.KeyCode.H },
		UserInputTypes = {},
	},
	ResetPlay = {
		KeyCodes = { Enum.KeyCode.T },
		UserInputTypes = {},
	},
	GKDiveLeft = {
		KeyCodes = { Enum.KeyCode.One },
		UserInputTypes = {},
	},
	GKDiveRight = {
		KeyCodes = { Enum.KeyCode.Two },
		UserInputTypes = {},
	},
	GKLongBall = {
		KeyCodes = { Enum.KeyCode.Three },
		UserInputTypes = {},
	},
}

function InputConfig.matchesInput(actionName: string, input: InputObject): boolean
	local b = BINDINGS[actionName]
	if not b then
		return false
	end
	for _, kc in b.KeyCodes do
		if input.KeyCode == kc then
			return true
		end
	end
	for _, uit in b.UserInputTypes do
		if input.UserInputType == uit then
			return true
		end
	end
	return false
end

function InputConfig.getBinding(actionName: string): ActionBinding?
	return BINDINGS[actionName]
end

return InputConfig
