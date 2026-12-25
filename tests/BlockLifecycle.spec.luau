-- Runs production server/client modules with queued networking and separate replicas.
return function(Sources: { [string]: string }): string
	local Checks = 0
	local function Check(Condition: boolean, Message: string)
		assert(Condition, Message)
		Checks += 1
	end

	local function Signal(): any
		local Listeners = {}
		local Event = {}
		function Event:Connect(Callback: (...any) -> ()): any
			local Connection = { Connected = true, Callback = Callback }
			function Connection.Disconnect(Current: any)
				Current.Connected = false
			end

			table.insert(Listeners, Connection)
			return Connection
		end

		function Event:Fire(...: any)
			for _, Connection in table.clone(Listeners) do
				if Connection.Connected then
					Connection.Callback(...)
				end
			end
		end

		return Event
	end

	local function Object(ClassName: string): any
		local Attributes = {}
		local Signals = {}
		local Result = {
			ClassName = ClassName,
			Humanoid = { Health = 100, WalkSpeed = 12, JumpPower = 30 },
			PrimaryPart = {},
			Destroying = Signal(),
			AttributeChanged = Signal(),
			CharacterAdded = Signal(),
			CharacterRemoving = Signal(),
			InWorkspace = true,
		}
		function Result:IsA(Name: string): boolean
			return self.ClassName == Name
		end

		function Result:FindFirstChildWhichIsA(Name: string): any
			return if Name == "Humanoid" then self.Humanoid else nil
		end

		function Result:FindFirstChild(_Name: string): any
			return nil
		end

		function Result:IsDescendantOf(_Ancestor: any): boolean
			return self.InWorkspace
		end

		function Result:GetAttribute(Name: string): any
			return Attributes[Name]
		end

		function Result:SetAttribute(Name: string, Value: any)
			if Attributes[Name] == Value then
				return
			end

			Attributes[Name] = Value
			if Signals[Name] then
				Signals[Name]:Fire()
			end
			self.AttributeChanged:Fire(Name)
		end

		function Result:GetAttributeChangedSignal(Name: string): any
			Signals[Name] = Signals[Name] or Signal()
			return Signals[Name]
		end

		return Result
	end

	local function Fixture(MovementBindings: boolean?): any
		local F = { Requests = {}, Results = {}, Jobs = {}, Playing = false, Starts = 0, KickRequests = 0 }
		local Now = 100
		local Frame = setmetatable({
			Position = {},
			LookVector = {},
			ToOrientation = function() return 0, 0, 0 end,
		}, {
			__mul = function(First: any): any
				return First
			end,
		})
		local ClientPlayer = Object("Player")
		local ServerPlayer = Object("Player")
		local ClientCharacter = Object("Model")
		local ServerCharacter = Object("Model")
		ClientPlayer.Character = ClientCharacter
		ServerPlayer.Character = ServerCharacter
		ClientPlayer:SetAttribute("FovEffects", true)
		ClientCharacter:SetAttribute("WeaponEquipped", true)
		ServerCharacter:SetAttribute("WeaponEquipped", true)
		ServerCharacter:SetAttribute("Posture", 0)
		ServerCharacter:SetAttribute("MaxPosture", 100)
		function ServerCharacter:GetPivot(): any
			return Frame
		end
		for _, Character in { ClientCharacter, ServerCharacter } do
			Character:SetAttribute("Weapon", "Katana")
			Character:SetAttribute("DefaultWalkSpeed", 12)
			Character:SetAttribute("DefaultJumpPower", 30)
			Character:SetAttribute("Blocking", false)
			Character:SetAttribute("Stamina", 100)
		end
		local CharacterMap = { [ClientCharacter] = ServerCharacter }
		local Input = {
			InputBegan = Signal(), InputEnded = Signal(), WindowFocusReleased = Signal(), TextBoxFocused = Signal(),
			IsKeyDown = function() return F.KeyDown == true end,
			GetConnectedGamepads = function() return { "Gamepad1" } end,
			IsGamepadButtonDown = function() return F.ButtonDown == true end,
		}
		local EnumMock = {
			UserInputState = { Begin = "Begin", End = "End", Cancel = "Cancel" },
			KeyCode = { F = "F", ButtonL2 = "ButtonL2" }, EasingStyle = { Sine = "Sine" }, EasingDirection = { Out = "Out" },
			AnimationPriority = { Action3 = "Action3" },
		}
		local Noop = setmetatable({}, { __index = function(): any
			return function() end
		end })
		local Debounce
		local KnitServer = {
			CreateService = function(Service: any): any
				return Service
			end,
			CreateSignal = Signal,
			GetService = function(Name: string): any
				if Name == "DebounceService" then
					return Debounce
				end
				if Name == "AnimationService" then
					return {
						StopAttackAnimations = function() F.Starts += 1 end,
						StopAnimationFind = function() end,
						PlayAnimation = function() return {} end,
					}
				end
				if Name == "WeaponService" then
					return {
						GetCombatAnimationFolder = function()
							return {
								Deflected = {
									GetChildren = function()
										return { {} }
									end,
								},
							}
						end,
					}
				end
				if Name == "QuestService" then
					return { CallQuestFunction = function()
						F.ParryAtQuestCallback = ServerCharacter:GetAttribute("DeflectTime") == true
							and ServerCharacter:GetAttribute("Blocking") == true
					end }
				end

				return Noop
			end,
		}
		local function Load(Source: string, Knit: any, Players: any): any
			local ReplicatedStorage = { Packages = { Knit = Knit },
				Assets = { Animations = { Combat = { Kick = { GetChildren = function() return {} end } } } }, Shared = {
				Validate = F.Validate, CharacterShared = F.Movement or Noop, Constants = { DEFAULT_FIELD_OF_VIEW = 70 },
				BowConfig = { DrawWalkSpeed = 6 },
				KickConfig = { StaminaCost = 10 },
				SkillTreeConfig = { Effects = { GuardWalkSpeed = 10, BlockRecovery = 0.4, ParryRecovery = 0.15 } },
				Utils = { GetModelMass = Noop, TeleportCharacter = Noop,
					Water = { BlocksActions = function() return false end } },
			} }
			local Camera = { FieldOfView = 70 }
			local Services = { Players = Players, ReplicatedStorage = ReplicatedStorage, UserInputService = Input,
				SoundService = { SoundServicePackage = { Combat = { Kick = {} } } },
				ContentProvider = { PreloadAsync = function() end },
				TweenService = { Create = function(_Self: any, _Camera: any, _Info: any, Target: any): any
					return { Cancel = function() end, Destroy = function() end, Play = function()
						Camera.FieldOfView = Target.FieldOfView
					end }
				end },
			}
			local Environment = setmetatable({
				game = { ReplicatedStorage = ReplicatedStorage, GetService = function(_Self: any, Name: string): any
					return Services[Name] or Noop
				end },
				require = function(Module: any): any
					return Module
				end,
				workspace = { CurrentCamera = Camera }, Enum = EnumMock,
				TweenInfo = { new = function(): any return {} end },
				UDim2 = { fromScale = function(): any return {} end },
				Vector3 = { new = function(): any return {} end },
				CFrame = {
					new = function() return Frame end,
					Angles = function() return Frame end,
				},
				task = {
					spawn = function(Callback: () -> ()) Callback() end,
					delay = function(Duration: number, Callback: () -> ())
						table.insert(F.Jobs, { At = Now + Duration, Run = Callback })
					end,
				},
				tick = function(): number return Now end,
				typeof = function(Value: any): string
					return if type(Value) == "table" and Value.ClassName then "Instance" else typeof(Value)
				end,
			}, { __index = getfenv() })
			local Chunk = assert(loadstring(Source))
			setfenv(Chunk, Environment)
			return Chunk()
		end

		F.Validate = Load(Sources.Validate, KnitServer, {
			LocalPlayer = ClientPlayer,
			GetPlayerFromCharacter = function(_Self: any, Character: any)
				return if Character == ClientPlayer.Character then ClientPlayer
					elseif Character == ServerPlayer.Character then ServerPlayer else nil
			end,
		})
		local ServerPlayers = { GetPlayerFromCharacter = function(): any
			return ServerPlayer
		end }
		Debounce = Load(Sources.Debounce, KnitServer, ServerPlayers)
		F.Movement = Load(Sources.Movement, KnitServer, ServerPlayers)
		if MovementBindings then
			local CharacterService = Load(Sources.Character, KnitServer, ServerPlayers)
			CharacterService:BindEvents(ServerCharacter, ServerPlayer)
		end
		F.Server = Load(Sources.Server, KnitServer, ServerPlayers)
		F.Server.Client.BlockResult.Fire = function(_Self: any, _Player: any, Character: any, Sequence: number, Blocking: boolean)
			table.insert(F.Results, { Character = Character, Sequence = Sequence, Blocking = Blocking })
		end
		F.Server.KnitInit()
		F.Server.KnitStart()
		local ResultEvent = Signal()
		local ClientPosture = { BlockResult = ResultEvent, BlockRequest = {
			Fire = function(_Self: any, Character: any, Held: boolean, Sequence: number)
				table.insert(F.Requests, { Character = Character, Held = Held, Sequence = Sequence })
			end,
		} }
		local ClientKick = { Started = Signal(), Stopped = Signal(), Impact = Signal(), Request = {
			Fire = function(_Self: any, Character: any)
				assert(Character == ClientPlayer.Character, "Kick must request the local character")
				F.KickRequests += 1
			end,
		} }
		local Device = {
			RegisterAction = function() end,
			IsDown = function() return F.TouchDown == true end,
			BindAction = function(_Self: any, Name: string, Callback: any)
				if Name == "Block" then
					F.MobileInput = Callback
				end
			end,
			UnbindAction = function()
				F.MobileInput = nil
			end,
		}
		local Animation = {
			GetCombatAnimationFolder = function(): any return { Block = {} } end,
			GetAnimationFind = function(): any return F.Playing end,
			PlayAnimation = function()
				F.RequestsAtAnimationStart = #F.Requests
				F.Playing = true
			end,
			StopAnimationFind = function() F.Playing = false end,
		}
		local Keybinds = {
			Matches = function(_Self: any, Event: any): boolean return Event.KeyCode == "F" end,
			IsKeyboardDown = function(): boolean return F.KeyDown == true end,
			IsGamepadDown = function(): boolean return F.ButtonDown == true end,
		}
		local Camera = {
			GetDefaultFieldOfView = function(): number
				return 70
			end,
		}
		local KnitClient = {
			CreateController = function(Controller: any): any return Controller end,
			GetService = function(Name: string): any return if Name == "KickService" then ClientKick else ClientPosture end,
			GetController = function(Name: string): any
				return if Name == "AnimationController" then Animation elseif Name == "DeviceController" then Device
					elseif Name == "KeybindController" then Keybinds elseif Name == "CameraController" then Camera
					elseif Name == "BlockController" then F.Client else Noop
			end,
		}
		F.Client = Load(Sources.Client, KnitClient, { LocalPlayer = ClientPlayer })
		F.Client.KnitStart()
		F.Kick = Load(Sources.Kick, KnitClient, { LocalPlayer = ClientPlayer })
		F.Kick.KnitStart()
		F.ClientCharacter = ClientCharacter
		F.ServerCharacter = ServerCharacter
		F.Player = ClientPlayer
		F.Input = Input

		function F:Press(Processed: boolean?)
			self.KeyDown = true
			self.KeyboardInput = { KeyCode = "F" }
			Input.InputBegan:Fire(self.KeyboardInput, Processed == true)
		end

		function F:Release()
			self.KeyDown = false
			Input.InputEnded:Fire(self.KeyboardInput, true)
		end

		function F:Request(Index: number?)
			local Request = assert(table.remove(self.Requests, Index or 1))
			self.Server.Client.BlockRequest:Fire(ServerPlayer, CharacterMap[Request.Character], Request.Held, Request.Sequence)
		end

		function F:ResultsToClient()
			while #self.Results > 0 do
				local Result = table.remove(self.Results, 1)
				local Replica = if Result.Character == ServerCharacter then ClientCharacter else nil
				ResultEvent:Fire(Replica, Result.Sequence, Result.Blocking)
			end
		end

		function F:Replicate(Attribute: string)
			ClientCharacter:SetAttribute(Attribute, ServerCharacter:GetAttribute(Attribute))
		end

		function F:SetBoth(Attribute: string, Value: any)
			ServerCharacter:SetAttribute(Attribute, Value)
			ClientCharacter:SetAttribute(Attribute, Value)
		end

		function F:Advance(Seconds: number)
			Now += Seconds
			for _, Job in self.Jobs do
				if not Job.Done and Job.At <= Now then
					Job.Done = true
					Job.Run()
				end
			end
		end

		function F:Respawn()
			ClientPlayer.CharacterRemoving:Fire(ClientCharacter)
			ClientPlayer.Character = Object("Model")
			ClientPlayer.Character:SetAttribute("WeaponEquipped", true)
			ServerPlayer.Character = Object("Model")
			ServerPlayer.Character:SetAttribute("WeaponEquipped", true)
			CharacterMap[ClientPlayer.Character] = ServerPlayer.Character
			ClientPlayer.CharacterAdded:Fire(ClientPlayer.Character)
		end

		return F
	end

	local function CheckReleased(F: any)
		Check(not F.Playing, "Released block animation must stop")
		Check(F.ClientCharacter:GetAttribute("ClientBlocking") == false, "ClientBlocking must clear immediately")
	end

	local F = Fixture()
	F:Press()
	Check(F.Playing, "Prediction must show block without waiting for the network")
	Check(#F.Requests == 1, "Press must send one request")
	Check(F.RequestsAtAnimationStart == 1, "Send guard input before loading the animation")
	F:Request()
	F:ResultsToClient()
	Check(F.ServerCharacter:GetAttribute("Blocking") == true, "Server must enable valid block")
	Check(F.ParryAtQuestCallback, "A fresh block must be able to parry before quest callbacks run")
	F:Release()
	CheckReleased(F)
	F:Request()
	Check(F.ServerCharacter:GetAttribute("Blocking") == false, "Processed release must reach the server")
	F:ResultsToClient()
	CheckReleased(F)

	F = Fixture()
	F:Press()
	F:Release()
	F:Request(2)
	F:Request()
	Check(F.ServerCharacter:GetAttribute("Blocking") ~= true, "Late Begin must not override a newer release")
	Check(F.Starts == 0, "Stale requests must not open a parry window")

	F = Fixture()
	F:Press()
	F:Request()
	F:Release()
	F:ResultsToClient()
	F:Replicate("Blocking")
	CheckReleased(F)
	F:Request()
	F:Replicate("Blocking")
	F:ResultsToClient()
	CheckReleased(F)

	F = Fixture()
	F:Press()
	F:Release()
	F:Press()
	F:Request(3)
	F:Request()
	F:Request()
	F:ResultsToClient()
	Check(F.ServerCharacter:GetAttribute("Blocking") == true, "Newest rapid press must survive old release")
	Check(F.Playing, "Old replies must not stop the newest press")
	F:Release()
	F:Request()
	Check(F.ServerCharacter:GetAttribute("Blocking") == false, "Newest release must stop rapid presses")

	F = Fixture()
	F:Press()
	F:Request()
	F:Release()
	F:Request()
	F:Press()
	F:ResultsToClient()
	Check(F.Playing, "Replies from an older press and release must not override new prediction")
	F:Request()
	F:ResultsToClient()
	Check(F.Playing, "Latest reply must confirm the current press")

	F = Fixture()
	F:Press()
	F.KeyDown = false -- The input ended without a release callback.
	F:Press()
	Check(#F.Requests == 2 and F.Requests[2].Held, "A new press must replace a stale hold")

	for _, InputHeld in { "KeyDown", "ButtonDown", "TouchDown" } do
		F = Fixture()
		F[InputHeld] = true
		F.Client:HandleInput("Begin")
		Check(not F.Validate:CanKick(F.ClientCharacter), "Predicted guard inhibits kick")
		F.Kick:HandleInput("Begin")
		Check(#F.Requests == 1 and F.Playing and F.KickRequests == 0, "A physically held guard must stay active")
		F[InputHeld] = false
		F.Kick:HandleInput("Begin")
		Check(#F.Requests == 2 and not F.Requests[2].Held, "A missed release must still notify the server")
		CheckReleased(F)
		Check(F.KickRequests == 1, "A stale predicted guard must no longer inhibit kick")
	end

	for _, Attribute in { "BeenDeflected", "HeavyDeflect", "Attack", "BlockDebounce" } do
		F = Fixture()
		F:SetBoth(Attribute, true)
		F:Press()
		F:Request()
		F:ResultsToClient()
		Check(F.Starts == 0 and not F.Playing, "Blocked input must wait without opening block")
		Check(#F.Requests == 0, "Waiting for stun must not spam requests")
		F:SetBoth(Attribute, false)
		F:ResultsToClient()
		Check(F.ServerCharacter:GetAttribute("Blocking") == true and F.Playing, "Held block must start after recovery")
		Check(F.Starts == 1, "Recovery must start block only once")
		F:Advance(0.175)
		Check(F.ServerCharacter:GetAttribute("DeflectTime") == false, "Original parry duration must expire")
	end

	F = Fixture()
	F:Press()
	F:Request()
	F:Advance(0.10)
	local ParryResult = F.Server:Deflected(F.ServerCharacter, Object("Model"), 10, { Ranged = true, DontApplyForce = true })
	Check(ParryResult == "Deflect", "A confirmed parry should grant one refresh")
	F.Server:Block(F.ServerCharacter, true)
	F:Release()
	F:Request()
	F:Press()
	F:Request()
	F:Advance(0.10)
	Check(F.ServerCharacter:GetAttribute("DeflectTime") == true, "Repress after a parry must survive the old window's expiry")
	F:Release()
	F:Request()
	F:Press()
	F:Request()
	F:Advance(0.074)
	Check(F.ServerCharacter:GetAttribute("DeflectTime") == true, "The refreshed window must last the full 175 ms")
	F:Advance(0.002)
	Check(F.ServerCharacter:GetAttribute("DeflectTime") == false, "Repress without another parry must not extend the refreshed window")

	F = Fixture()
	F:Press()
	F:Request()
	F:Advance(0.18)
	F:Release()
	F:Request()
	F:Press()
	F:Request()
	Check(F.ServerCharacter:GetAttribute("DeflectTime") == false, "A missed parry still requires 70 ms after release")
	F:Release()
	F:Request()
	F:Advance(0.071)
	F:Press()
	F:Request()
	Check(F.ServerCharacter:GetAttribute("DeflectTime") == true, "A fresh press after the release delay must open a new window")

	F = Fixture()
	F:SetBoth("BeenDeflected", true)
	F:Press()
	F:Request()
	F:Release()
	F:Request()
	F:SetBoth("BeenDeflected", false)
	F:ResultsToClient()
	Check(F.Starts == 0, "Release during parry stun must cancel the pending attempt")
	CheckReleased(F)

	F = Fixture()
	F:Press()
	F:Request()
	F.ServerCharacter:SetAttribute("Blocking", false)
	F:ResultsToClient()
	CheckReleased(F)
	Check(F.ServerCharacter:GetAttribute("Blocking") == false, "Server cancellation must stop visual block even without attribute replication")

	for _, Attribute in { "PostureBreak", "Ragdoll", "Died", "Rolling", "RealmEditing" } do
		F = Fixture()
		F:Press()
		F:Request()
		F:ResultsToClient()
		F.ClientCharacter:SetAttribute(Attribute, true)
		CheckReleased(F)
		F:Request()
		Check(F.ServerCharacter:GetAttribute("Blocking") == false, "Interruptions must send a release")
	end

	for _, Event in { "WindowFocusReleased", "TextBoxFocused" } do
		F = Fixture()
		F:Press()
		F.Input[Event]:Fire()
		CheckReleased(F)
		Check(#F.Requests == 2, "Focus loss must send exactly one release")
	end

	F = Fixture()
	F:Press(true)
	Check(#F.Requests == 0 and not F.Playing, "UI-consumed Begin must not start block")
	F.MobileInput("Begin")
	Check(F.Playing, "Touch input must predict block")
	F.MobileInput("Cancel")
	CheckReleased(F)

	F = Fixture()
	F:SetBoth("RealmEditing", true)
	F:Press()
	F.MobileInput("Begin")
	Check(#F.Requests == 0 and not F.Playing, "Realm editor must reject keyboard and touch block")
	F:SetBoth("RealmEditing", false)
	Check(#F.Requests == 0 and not F.Playing, "Leaving the editor must not replay blocked input")
	F:Press()
	F:Request()
	Check(F.ServerCharacter:GetAttribute("Blocking") == true, "Fresh input must work after leaving the editor")

	F = Fixture()
	F:Press()
	F.ServerCharacter:SetAttribute("RealmEditing", true)
	F:Request()
	Check(F.Starts == 0, "Server must reject combat requests arriving after editor activation")
	F.ServerCharacter:SetAttribute("RealmEditing", false)
	Check(F.Starts == 0, "Server must discard editor inputs instead of queuing them until exit")

	F = Fixture()
	F:Press()
	F:Request()
	F:Respawn()
	F:ResultsToClient()
	Check(not F.Playing, "Old character replies must not animate the new character")
	F:Press()
	F:Request()
	F:Request()
	Check(F.Starts == 2, "Old character release must not prevent new character block")

	F = Fixture()
	F:Press()
	F:Request()
	F:ResultsToClient()
	F.ClientCharacter:SetAttribute("WeaponEquipped", false)
	CheckReleased(F)
	Check(F.MobileInput == nil, "Unequipping must remove the touch action")
	F:Request()
	Check(F.ServerCharacter:GetAttribute("Blocking") == false, "Unequipping must release server block")

	-- Release before the Blocking=false replica arrives must still restore movement later.
	F = Fixture()
	F:Press()
	F:Request()
	F:ResultsToClient()
	F:Replicate("Blocking")
	F.Movement:UpdateBoth(F.ClientCharacter)
	Check(F.ClientCharacter:GetAttribute("TargetWalkSpeed") == 8, "Fixture must enter block movement")
	Check(F.ClientCharacter.Humanoid.JumpPower == 0, "Fixture must disable jumping during block")
	F:Release()
	F:Request()
	F:ResultsToClient()
	F:Replicate("Blocking")
	Check(F.ClientCharacter:GetAttribute("TargetWalkSpeed") == 12, "Delayed block release must restore walking speed")
	Check(F.ClientCharacter.Humanoid.JumpPower == 30, "Delayed block release must restore jumping")

	F = Fixture(true)
	F:Press()
	F:Request()
	Check(F.ServerCharacter:GetAttribute("TargetWalkSpeed") == 8, "Server block must update movement")
	F:Release()
	F:Request()
	Check(F.ServerCharacter:GetAttribute("TargetWalkSpeed") == 12, "Server release must restore its movement target")

	for _, Attribute in { "BeenDeflected", "HeavyDeflect" } do
		F = Fixture(true)
		F:SetBoth(Attribute, true)
		F:Press()
		F:Request()
		F:Release()
		F:Request()
		local StunSpeed = if Attribute == "HeavyDeflect" then 0 else 8
		Check(F.ClientCharacter:GetAttribute("TargetWalkSpeed") == StunSpeed, "Release must respect an active parry stun")
		Check(F.ServerCharacter:GetAttribute("TargetWalkSpeed") == StunSpeed, "Server must keep active stun movement")
		F:SetBoth(Attribute, false)
		F:ResultsToClient()
		F:Replicate("Blocking")
		Check(F.ServerCharacter:GetAttribute("TargetWalkSpeed") == 12, "Parry recovery must restore server movement")
		Check(F.ClientCharacter:GetAttribute("TargetWalkSpeed") == 12, "Parry recovery must restore client movement")
	end

	return `BlockLifecycle: {Checks} checks passed`
end
