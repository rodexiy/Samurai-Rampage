-- Exercise the production touch binding and Katana action with simulated input signals.
return function(Sources: { [string]: string }): string
	local Checks = 0
	local function Check(Value: boolean, Message: string)
		assert(Value, Message)
		Checks += 1
	end

	local function Signal()
		local Handlers = {}
		local Event = {}
		function Event:Connect(Callback)
			table.insert(Handlers, Callback)
			return { Disconnect = function()
				table.remove(Handlers, table.find(Handlers, Callback))
			end }
		end
		function Event:Fire(...)
			for _, Handler in table.clone(Handlers) do
				Handler(...)
			end
		end
		return Event
	end

	local function Object(Name, Class)
		local Attributes, Properties, Children = {}, {}, {}
		local Node = { Name = Name, ClassName = Class, Visible = true, Enabled = true,
			Destroying = Signal(), InputBegan = Signal(), DescendantAdded = Signal(), AttributeChanged = Signal() }
		function Node:GetAttribute(Key)
			return Attributes[Key]
		end
		function Node:SetAttribute(Key, Value)
			Attributes[Key] = Value
			self:GetPropertyChangedSignal(Key):Fire()
			self.AttributeChanged:Fire(Key)
		end
		function Node:GetAttributeChangedSignal(Key)
			return self:GetPropertyChangedSignal(Key)
		end
		function Node:GetPropertyChangedSignal(Key)
			Properties[Key] = Properties[Key] or Signal()
			return Properties[Key]
		end
		function Node:FindFirstChild(Key)
			return self[Key]
		end
		function Node:WaitForChild(Key)
			return assert(self[Key], Key)
		end
		function Node:GetChildren()
			return table.clone(Children)
		end
		function Node:QueryDescendants()
			return {}
		end
		function Node:IsA(Type)
			return Class == Type
		end
		function Node:FindFirstChildWhichIsA()
			return nil
		end
		function Node:Add(Child)
			self[Child.Name] = Child
			table.insert(Children, Child)
		end
		function Node:Destroy()
			self.Destroying:Fire()
			self.Parent[self.Name] = nil
			table.remove(self.Parent._Children, table.find(self.Parent._Children, self))
		end
		Node._Children = Children
		return Node
	end

	local function MakeEnum(Names)
		local Items = {}
		for Name in Names:gmatch("%w+") do
			Items[Name] = { Name = Name }
		end
		return Items
	end
	local Enums = {
		EasingStyle = MakeEnum("Sine"), EasingDirection = MakeEnum("Out"),
		UserInputState = MakeEnum("Begin End Cancel"),
		GuiState = MakeEnum("Press Idle"),
		UserInputType = MakeEnum("Touch Gamepad1 MouseButton1"),
		PreferredInput = MakeEnum("Touch Gamepad KeyboardAndMouse"),
		KeyCode = MakeEnum("E"),
	}
	local Input = Object("Input", "UserInputService")
	Input.PreferredInput = Enums.PreferredInput.Touch
	Input.TouchEnabled = true
	Input.InputEnded, Input.WindowFocusReleased, Input.TextBoxFocused, Input.InputBegan = Signal(), Signal(), Signal(), Signal()
	function Input:GetFocusedTextBox()
		return nil
	end
	local Gui = Object("Gui", "GuiService")
	Gui.MenuIsOpen = false
	local Player = Object("User", "Player")
	Player.Character = Object("Character", "Model")
	Player.Character.ChildAdded = Signal()
	Player.CharacterAdded, Player.CharacterRemoving = Signal(), Signal()
	Player.PlayerGui = Object("PlayerGui", "PlayerGui")
	local Actions = Object("Actions", "ScreenGui")
	local Content = Object("content", "Frame")
	local Template = Object("Template", "ImageButton")
	Player.PlayerGui:Add(Actions)
	Actions:Add(Content)
	Actions:Add(Template)
	function Template:Clone()
		local Button = Object("Button", "ImageButton")
		Button:Add(Object("ActionName", "TextLabel"))
		return setmetatable(Button, { __newindex = function(Self, Key, Value)
			rawset(Self, Key, Value)
			if Key == "Parent" then
				Value:Add(Self)
			end
		end })
	end
	local Controller, EquipRequests = nil, {}
	local BlockRequests = {}
	local Posture = { BlockResult = Signal(), BlockRequest = { Fire = function(_, _, Held)
		table.insert(BlockRequests, Held)
	end } }
	local Animation = {}
	function Animation:GetCombatAnimationFolder()
		return { EquipHold = "EquipHold", EquipDraw = "EquipDraw", Block = "Block" }
	end
	function Animation:PlayAnimation(_, Key)
		self[Key] = true
	end
	function Animation:StopAnimationFind(_, Key)
		self[Key] = nil
	end
	function Animation:GetAnimationFind(_, Key)
		return self[Key]
	end

	local Shared = { Utils = {}, MobileControlLayout = {}, Validate = {}, InputMode = {}, CharacterShared = {}, HorseConfig = {} }
	Shared.Utils.Water, Shared.Utils.ShapeshiftAppearance = {}, {}
	local KnitReference = {}
	local Replicated = { Shared = Shared, Packages = { Knit = KnitReference } }
	local Knit = {
		CreateController = function(Value) return Value end,
		GetController = function(Name)
			return ({ DeviceController = Controller, AnimationController = Animation,
				SoundEffectController = { PlaySoundEffect = function() end }, BowController = {},
				KeybindController = { Matches = function()
					return false
				end }, CameraController = {} })[Name]
		end,
		GetService = function(Name)
			if Name == "PostureService" then
				return Posture
			end
			return { Equip = function(_, Value)
				table.insert(EquipRequests, Value)
			end }
		end,
	}
	local function Load(Name, Modules)
		local Chunk = assert(loadstring(Sources[Name], Name))
		local Environment = getfenv(Chunk)
		setfenv(Chunk, setmetatable({
			Enum = Enums,
			game = { GetService = function(_, Service)
				return ({ Players = { LocalPlayer = Player }, ReplicatedStorage = Replicated,
					UserInputService = Input, GuiService = Gui, StarterGui = {} })[Service]
			end },
			Instance = { new = function() return { Event = Signal(), Fire = function() end } end },
			TweenInfo = { new = function() return {} end },
			UDim2 = { fromScale = function() return {} end },
			workspace = Object("Workspace", "Workspace"),
			task = { delay = function() end },
			require = function(Reference)
				return assert(Modules[Reference], "Missing fixture module for " .. Name)
			end,
		}, { __index = Environment }))
		return Chunk()
	end
	local Mode = Load("Mode", {})
	Controller = Load("Device", {
		[KnitReference] = Knit, [Shared.InputMode] = Mode,
		[Shared.MobileControlLayout] = { GetSafeArea = function() end, GetDefaultPosition = function() end },
		[Shared.Validate] = { CanPerformIntroAction = function() return true end },
	})
	Controller.KnitStart()
	local Equip = Load("Equip", {
		[KnitReference] = Knit, [Shared.Validate] = { CanEquipWeapon = function() return true end },
		[Shared.CharacterShared] = { UpdateBoth = function() end }, [Shared.HorseConfig] = { IsMounted = function() return false end },
		[Shared.Utils.Water] = { BlocksActions = function() return false end },
		[Shared.Utils.ShapeshiftAppearance] = { Name = "Disguise", SetAnimationPreset = function() end },
	})
	Player.Character:SetAttribute("Weapon", "Katana")
	Equip.Start()
	local State = Enums.UserInputState
	local function Switch(Preference)
		Input.PreferredInput = Preference
		Input:GetPropertyChangedSignal("PreferredInput"):Fire()
	end
	local function Press(Button)
		local Touch = { UserInputType = Enums.UserInputType.Touch, UserInputState = State.Begin }
		Button.InputBegan:Fire(Touch)
		Button.GuiState = Enums.GuiState.Press
		Button:GetPropertyChangedSignal("GuiState"):Fire()
		return Touch
	end
	local function Release(Touch)
		Touch.UserInputState = State.End
		Input.InputEnded:Fire(Touch)
	end

	local First = Press(Content.EquipWeapon)
	Check(Player.Character:GetAttribute("Equipping") and Animation.EquipHold, "Touch starts the ready pose")
	Switch(Enums.PreferredInput.Gamepad)
	Release(First)
	Check(#EquipRequests == 0 and not Player.Character:GetAttribute("Equipping") and not Animation.EquipHold,
		"Switching mode cancels the hold without drawing")
	Switch(Enums.PreferredInput.Touch)
	local Second = Press(Content.EquipWeapon)
	Release(First)
	Check(Animation.EquipHold and #EquipRequests == 0, "A late release cannot commit the next hold")
	Release(Second)
	Release(Second)
	Check(#EquipRequests == 1 and EquipRequests[1] == true, "An intentional release draws exactly once")

	Player.Character:SetAttribute("WeaponEquipped", true)
	local Third = Press(Content.EquipWeapon)
	Switch(Enums.PreferredInput.Gamepad)
	Release(Third)
	Check(#EquipRequests == 1, "An interrupted press cannot sheathe an equipped katana")
	Switch(Enums.PreferredInput.Touch)
	Release(Press(Content.EquipWeapon))
	Check(#EquipRequests == 2 and EquipRequests[2] == false, "An intentional release sheathes exactly once")

	local Calls = {}
	Controller:BindAction("Attack", function()
		table.insert(Calls, "old")
	end, "Attack", {})
	Controller:BindAction("Attack", function(Next)
		table.insert(Calls, Next)
	end, "Attack", {})
	local Fourth = Press(Content.Attack)
	Player:SetAttribute("InDialog", true)
	Release(Fourth)
	Release(Press(Content.Attack))
	Check(#Calls == 2 and Calls[1] == State.Begin and Calls[2] == State.Cancel,
		"The latest binding runs and opening a dialog cancels it and blocks new gameplay presses")

	Player:SetAttribute("InDialog", false)
	Player.Character:SetAttribute("WeaponEquipped", true)
	local Block = Load("Block", {
		[KnitReference] = Knit,
		[Shared.CharacterShared] = { UpdateBoth = function() end },
		[Shared.Validate] = { CanBlock = function() return true end },
	})
	Block.KnitStart()
	local Defense = Press(Content.Block)
	local Gamepad = { UserInputType = Enums.UserInputType.Gamepad1 }
	Block:HandleInput(State.Begin, Gamepad)
	Switch(Enums.PreferredInput.Gamepad)
	Release(Defense)
	Check(#BlockRequests == 2 and BlockRequests[2] == true and Player.Character:GetAttribute("ClientBlocking"),
		"Canceling touch defense does not release defense already taken over by a gamepad")
	Block:HandleInput(State.End, Gamepad)
	Check(#BlockRequests == 3 and BlockRequests[3] == false and not Player.Character:GetAttribute("ClientBlocking"),
		"Only the gamepad release ends its own defense")
	Block:HandleInput(State.End, Gamepad)
	Check(#BlockRequests == 3, "A duplicate release does not send another request")

	return tostring(Checks) .. " mobile input checks passed"
end
