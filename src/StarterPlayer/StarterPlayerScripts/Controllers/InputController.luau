--!strict
-- InputController: Unified Keyboard, Gamepad & Mobile Touch input state + UI hotkey callbacks

local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")

local InputController = {}

export type InputState = {
	Steer: number,     -- -1 (Left) .. +1 (Right)
	Throttle: number,  -- +1 (Tuck/Forward), -1 (Brake/Back)
	Tuck: boolean,
	JumpHeld: boolean,
	JumpJustPressed: boolean,
	JumpJustReleased: boolean,
	ActiveGrabKey: string?, -- "Q" | "E" | "F" | "Z" | "X"
	SwitchPressed: boolean,
}

local virtual = {
	Steer = 0,
	Throttle = 0,
	Tuck = false,
	JumpHeld = false,
	GrabKey = nil :: string?,
}

local prevJumpHeld = false
local callbacks: { [string]: { () -> () } } = {}
local initialized = false

function InputController.OnAction(actionName: string, fn: () -> ())
	if not callbacks[actionName] then
		callbacks[actionName] = {}
	end
	table.insert(callbacks[actionName], fn)
end

local function emitAction(actionName: string)
	local list = callbacks[actionName]
	if list then
		for _, fn in ipairs(list) do
			task.spawn(fn)
		end
	end
end

function InputController.SetVirtualSteer(val: number)
	virtual.Steer = math.clamp(val, -1, 1)
end

function InputController.SetVirtualThrottle(val: number)
	virtual.Throttle = math.clamp(val, -1, 1)
end

function InputController.SetVirtualTuck(active: boolean)
	virtual.Tuck = active
end

function InputController.SetVirtualJump(held: boolean)
	virtual.JumpHeld = held
end

function InputController.SetVirtualGrab(key: string?)
	virtual.GrabKey = key
end

function InputController.TriggerAction(actionName: string)
	emitAction(actionName)
end

function InputController.Init()
	if initialized then return end
	initialized = true

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then return end
		local kc = input.KeyCode
		if kc == Enum.KeyCode.C or kc == Enum.KeyCode.ButtonL1 then
			emitAction("ToggleStance")
		elseif kc == Enum.KeyCode.B then
			emitAction("ToggleDiscipline")
		elseif kc == Enum.KeyCode.V or kc == Enum.KeyCode.ButtonR3 then
			emitAction("CycleCamera")
		elseif kc == Enum.KeyCode.T then
			emitAction("ResetToDropIn")
		elseif kc == Enum.KeyCode.M then
			emitAction("ToggleMap")
		elseif kc == Enum.KeyCode.G then
			emitAction("ToggleEquipment")
		elseif kc == Enum.KeyCode.J then
			emitAction("ToggleModes")
		elseif kc == Enum.KeyCode.Tab then
			emitAction("ToggleLeaderboard")
		elseif kc == Enum.KeyCode.H then
			emitAction("ToggleHelp")
		end
	end)
end

function InputController.Sample(): InputState
	local lp = Players.LocalPlayer
	if lp and lp:GetAttribute("BenchActive") == true then
		local bSteer = tonumber(lp:GetAttribute("BenchSteer")) or 0
		local bThrottle = tonumber(lp:GetAttribute("BenchThrottle")) or 0
		local bTuck = lp:GetAttribute("BenchTuck") == true
		local bJump = lp:GetAttribute("BenchJump") == true
		local bGrab = lp:GetAttribute("BenchGrab")
		local grabStr = if type(bGrab) == "string" and bGrab ~= "" then bGrab else nil
		local jPressed = bJump and not prevJumpHeld
		local jReleased = (not bJump) and prevJumpHeld
		prevJumpHeld = bJump
		return {
			Steer = math.clamp(bSteer, -1, 1),
			Throttle = math.clamp(bThrottle, -1, 1),
			Tuck = bTuck,
			JumpHeld = bJump,
			JumpJustPressed = jPressed,
			JumpJustReleased = jReleased,
			ActiveGrabKey = grabStr,
			SwitchPressed = false,
		}
	end

	local steer = virtual.Steer
	local throttle = virtual.Throttle

	if UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Left) then
		steer -= 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right) then
		steer += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.W) or UserInputService:IsKeyDown(Enum.KeyCode.Up) then
		throttle += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) or UserInputService:IsKeyDown(Enum.KeyCode.Down) then
		throttle -= 1
	end

	-- Gamepad thumbstick
	local gp = UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1)
	local gpJump = false
	local gpTuck = false
	local gpGrab: string? = nil

	for _, obj in ipairs(gp) do
		if obj.KeyCode == Enum.KeyCode.Thumbstick1 then
			if math.abs(obj.Position.X) > 0.16 then
				steer += obj.Position.X
			end
			if math.abs(obj.Position.Y) > 0.16 then
				throttle += obj.Position.Y
			end
		elseif obj.KeyCode == Enum.KeyCode.ButtonA then
			gpJump = obj.UserInputState == Enum.UserInputState.Begin or obj.UserInputState == Enum.UserInputState.Change
		elseif obj.KeyCode == Enum.KeyCode.ButtonL2 then
			gpTuck = obj.Position.Z > 0.35
		elseif obj.KeyCode == Enum.KeyCode.ButtonX and obj.UserInputState == Enum.UserInputState.Begin then
			gpGrab = "Q"
		elseif obj.KeyCode == Enum.KeyCode.ButtonY and obj.UserInputState == Enum.UserInputState.Begin then
			gpGrab = "E"
		elseif obj.KeyCode == Enum.KeyCode.ButtonB and obj.UserInputState == Enum.UserInputState.Begin then
			gpGrab = "F"
		end
	end

	local tuck = virtual.Tuck
		or UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
		or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
		or gpTuck

	local jumpHeld = virtual.JumpHeld
		or UserInputService:IsKeyDown(Enum.KeyCode.Space)
		or gpJump

	local justPressed = jumpHeld and not prevJumpHeld
	local justReleased = (not jumpHeld) and prevJumpHeld
	prevJumpHeld = jumpHeld

	local grabKey = virtual.GrabKey or gpGrab
	if not grabKey then
		if UserInputService:IsKeyDown(Enum.KeyCode.Q) then
			grabKey = "Q"
		elseif UserInputService:IsKeyDown(Enum.KeyCode.E) then
			grabKey = "E"
		elseif UserInputService:IsKeyDown(Enum.KeyCode.F) then
			grabKey = "F"
		elseif UserInputService:IsKeyDown(Enum.KeyCode.Z) then
			grabKey = "Z"
		elseif UserInputService:IsKeyDown(Enum.KeyCode.X) then
			grabKey = "X"
		elseif UserInputService:IsKeyDown(Enum.KeyCode.One) then
			grabKey = "One"
		elseif UserInputService:IsKeyDown(Enum.KeyCode.Two) then
			grabKey = "Two"
		end
	end

	return {
		Steer = math.clamp(steer, -1, 1),
		Throttle = math.clamp(throttle, -1, 1),
		Tuck = tuck,
		JumpHeld = jumpHeld,
		JumpJustPressed = justPressed,
		JumpJustReleased = justReleased,
		ActiveGrabKey = grabKey,
		SwitchPressed = false,
	}
end

return InputController
