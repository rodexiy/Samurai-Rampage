-- These tests use Roblox vector and Instance types with simulated input events.
return function(Sources: { [string]: string }): string
	local function Signal()
		local Callbacks = {}
		local Event = {}
		function Event:Connect(Callback)
			table.insert(Callbacks, Callback)
		end
		function Event:Fire(...)
			for _, Callback in Callbacks do
				Callback(...)
			end
		end
		return Event
	end

	local Preferred = Signal()
	local Input = {
		InputBegan = Signal(), InputChanged = Signal(), InputEnded = Signal(), GamepadDisconnected = Signal(),
		WindowFocusReleased = Signal(), TextBoxFocused = Signal(),
	}
	function Input:GetPropertyChangedSignal(Name)
		assert(Name == "PreferredInput", "The input fixture only exposes PreferredInput changes")
		return Preferred
	end
	function Input:GetFocusedTextBox()
		return nil
	end
	local Gui = { MenuOpened = Signal(), MenuIsOpen = false }
	function Gui:GetPropertyChangedSignal()
		return Signal()
	end
	local Pointer = { Navigating = false }
	function Pointer:IsNavigatingUi(): boolean
		return self.Navigating
	end
	function Pointer:IsGamepad(): boolean
		return true
	end

	local Controllers = { RealmPointerController = Pointer }
	local Knit = {
		CreateController = function(Controller) return Controller end,
		GetController = function(Name) return Controllers[Name] end,
	}
	local Replicated = { Packages = { Knit = Knit }, Shared = {} }
	local RealGame = game
	local function Load(Name: string, Source: string)
		local Chunk = assert(loadstring(Source, Name))
		setfenv(Chunk, setmetatable({
			game = { GetService = function(_, Service)
				if Service == "Players" then
					return { LocalPlayer = { GetMouse = function()
						return {}
					end } }
				elseif Service == "UserInputService" then
					return Input
				elseif Service == "GuiService" then
					return Gui
				elseif Service == "ReplicatedStorage" then
					return Replicated
				end
				return RealGame:GetService(Service)
			end },
			require = function(Module) return Module end,
		}, { __index = getfenv() }))
		return Chunk()
	end
	Replicated.Shared.InputMode = Load("InputMode", Sources.Mode)

	local Checks = 0
	local function Check(Value: boolean, Message: string)
		assert(Value, Message)
		Checks += 1
	end

	local GizmoSource = Sources.Gizmo:gsub("return RealmGizmoController%s*$", [[
		return {
			Controller = RealmGizmoController,
			Track = function(Input)
				Container = Instance.new("Folder")
				Drag = { Input = Input, Handle = { Pieces = {} } }
			end,
			MoveCount = function(Observe)
				UpdateDrag = Observe
			end,
		}
	]])
	local GizmoTest = Load("Gizmo", GizmoSource)
	local Gizmo = GizmoTest.Controller
	Controllers.RealmGizmoController = Gizmo
	Gizmo.KnitStart()
	local First = { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(10, 10, 0) }
	local Second = { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(100, 100, 0) }
	local Moves = 0
	GizmoTest.MoveCount(function()
		Moves += 1
	end)
	GizmoTest.Track(First)
	Input.InputChanged:Fire(Second)
	Input.InputEnded:Fire(Second)
	Check(Gizmo:IsDragging() and Moves == 0, "Moving or releasing a second finger does not affect the gizmo")
	Input.InputChanged:Fire(First)
	Check(Moves == 1, "The original finger still moves the gizmo")
	Input.InputEnded:Fire(First)
	Check(not Gizmo:IsDragging(), "Only the original finger ends the drag")
	GizmoTest.Track(First)
	Preferred:Fire()
	Check(not Gizmo:IsDragging(), "A mode change ends only the drag gesture")
	Gizmo:Hide()

	local FreecamSource = Sources.Freecam:gsub("return RealmFreecamController%s*$", [[
		return {
			Controller = RealmFreecamController,
			EnableInput = function()
				State = {}
			end,
			Axes = function()
				return MoveStick, LookStick, TriggerUp, TriggerDown
			end,
		}
	]])
	local Freecam = Load("Freecam", FreecamSource)
	Freecam.Controller.KnitInit()
	Freecam.Controller.KnitStart()
	Freecam.EnableInput()
	local Pad1, Pad2 = Enum.UserInputType.Gamepad1, Enum.UserInputType.Gamepad2
	local R2 = { UserInputType = Pad1, KeyCode = Enum.KeyCode.ButtonR2, Position = Vector3.new(0, 0, 0.8) }
	local L2 = { UserInputType = Pad2, KeyCode = Enum.KeyCode.ButtonL2, Position = Vector3.new(0, 0, 0.7) }
	local Move = { UserInputType = Pad1, KeyCode = Enum.KeyCode.Thumbstick1, Position = Vector3.new(1, 0, 0) }
	local Look = { UserInputType = Pad2, KeyCode = Enum.KeyCode.Thumbstick2, Position = Vector3.new(1, 0, 0) }
	for _, Change in { R2, L2, Move, Look } do
		Input.InputChanged:Fire(Change)
	end
	Input.GamepadDisconnected:Fire(Pad1)
	local Movement, Aim, Up, Down = Freecam.Axes()
	Check(Movement == Vector2.zero and Aim.X == 1 and Up == 0 and Down > 0,
		"Disconnecting one gamepad clears only the stick and trigger it owns")
	Input.InputEnded:Fire(L2)
	Movement, Aim, Up, Down = Freecam.Axes()
	Check(Down == 0 and Aim.X == 1, "Releasing a trigger zeros only that axis")
	Input.TextBoxFocused:Fire()
	Pointer.Navigating = true
	Input.InputChanged:Fire(R2)
	Input.InputChanged:Fire(Move)
	Pointer.Navigating = false
	Movement, Aim, Up, Down = Freecam.Axes()
	Check(Movement == Vector2.zero and Aim == Vector2.zero and Up == 0 and Down == 0,
		"UI navigation cannot leave values that resume camera motion afterwards")

	return tostring(Checks) .. " realm input gesture checks passed"
end
