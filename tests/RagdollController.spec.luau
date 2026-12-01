return function(Source: string, AutoRotateSource: string): string
	local Checks = 0
	local function Check(Condition: boolean, Message: string)
		assert(Condition, Message)
		Checks += 1
	end
	local function Signal(): any
		local Listeners = {}
		local Event = { Calls = {} }
		function Event:Connect(Callback: (...any) -> ()): any
			local Connection = { Connected = true }
			function Connection.Disconnect(Current: any)
				Current.Connected = false
			end
			table.insert(Listeners, { Callback = Callback, Connection = Connection })
			return Connection
		end
		function Event:Fire(...: any)
			table.insert(self.Calls, { ... })
			for _, Listener in table.clone(Listeners) do
				if Listener.Connection.Connected then
					Listener.Callback(...)
				end
			end
		end
		return Event
	end
	local function Track(): any
		return { Stop = function(Current: any, Fade: number)
			Current.Stopped = Fade == 0
		end }
	end
	local Zero = {}
	local function Character(AnimateEnabled: boolean): any
		local RagdollChanged, RecoveryChanged, RotateChanged = Signal(), Signal(), Signal()
		local Subject = { Attributes = {}, PrimaryPart = { CFrame = "replicated-frame" } }
		local Root = Subject.PrimaryPart
		Root.AssemblyRootPart, Root.Parent = Root, Subject
		Root.Impulses = {}
		function Root:ApplyImpulse(Impulse: any)
			table.insert(self.Impulses, Impulse)
		end
		local Torso = { Parent = Subject, AssemblyRootPart = Root }
		local LeftArm = { Parent = Subject, IsA = function(_Self: any, Class: string): boolean
			return Class == "BasePart"
		end }
		LeftArm.AssemblyRootPart = LeftArm
		local LeftHand = { Parent = Subject, AssemblyRootPart = LeftArm }
		Subject.BodyMotor = { Part0 = Root, Part1 = Torso, Enabled = true }
		Subject.LeftShoulder = { Name = "Left Shoulder", Part0 = Torso, Part1 = LeftArm, Enabled = false }
		Subject.LeftHand = { Name = "LeftHand", Part0 = LeftArm, Part1 = LeftHand, Enabled = true }
		Subject["Left Arm"] = LeftArm
		Subject.RagdollJoints = {}
		local Animate = { Enabled = AnimateEnabled, Parent = Subject, IsA = function(_Self: any, Class: string): boolean
			return Class == "LocalScript"
		end }
		local Animator = { AnimationPlayed = Signal(), Tracks = { Track(), Track() } }
		function Animator:GetPlayingAnimationTracks(): { any }
			return self.Tracks
		end
		local AutoRotate = true
		local Humanoid = setmetatable({ EnabledStates = { GettingUp = true }, Jump = true }, {
			__index = function(_Self: any, Key: string): any
				return if Key == "AutoRotate" then AutoRotate else nil
			end,
			__newindex = function(Self: any, Key: string, Value: any)
				if Key == "AutoRotate" then
					AutoRotate = Value
					RotateChanged:Fire()
				else
					rawset(Self, Key, Value)
				end
			end,
		})
		function Humanoid:GetStateEnabled(Name: string): boolean
			return self.EnabledStates[Name]
		end
		function Humanoid:SetStateEnabled(Name: string, Enabled: boolean)
			self.EnabledStates[Name] = Enabled
		end
		function Humanoid:FindFirstChildWhichIsA(Class: string): any
			return if Class == "Animator" then Animator else nil
		end
		function Humanoid:GetPropertyChangedSignal(_Name: string): any
			return RotateChanged
		end
		function Humanoid:Move(Direction: any)
			self.MoveDirection = Direction
		end
		function Humanoid:ChangeState(State: string)
			self.State = State
		end
		function Humanoid:GetState(): string?
			return self.State
		end
		function Humanoid:GetAttribute(_Name: string): any
			return nil
		end
		Subject.Humanoid, Subject.Animate, Subject.Animator = Humanoid, Animate, Animator
		function Subject:GetAttribute(Name: string): any
			return self.Attributes[Name]
		end
		function Subject:FindFirstChild(Name: string): any
			return self[Name]
		end
		function Subject:FindFirstChildWhichIsA(Class: string): any
			return if Class == "Humanoid" then self.Humanoid else nil
		end
		function Subject:QueryDescendants(Selector: string): { any }
			if Selector == "Motor6D" then
				return { self.BodyMotor, self.LeftShoulder, self.LeftHand }
			end
			return self.RagdollJoints
		end
		Subject.WaitForChild = Subject.FindFirstChild
		function Subject:GetAttributeChangedSignal(Name: string): any
			return if Name == "Ragdoll" then RagdollChanged else RecoveryChanged
		end
		function Subject:SetRagdoll(Value: boolean)
			self.Attributes.Ragdoll = Value
			RagdollChanged:Fire()
		end
		function Subject:SetRecoveryId(Id: number?)
			self.Attributes.RagdollRecoveryId = Id
			RecoveryChanged:Fire()
		end
		return Subject
	end
	local Player = { CharacterAdded = Signal(), CharacterRemoving = Signal(), Character = Character(true) }
	local Service = { ApplyRagdollImpulse = Signal(), PrepareRecovery = Signal(), RecoveryReady = Signal() }
	local PostSimulation = Signal()
	local Modules = { Knit = { CreateController = function(Definition: any): any
		return Definition
	end, GetService = function(_Name: string): any
		return Service
	end }, SetAutoRotate = assert(loadstring(AutoRotateSource))(),
		RagdollConfig = { RecoverySyncTimeout = 1 }, Stances = { OneArm = { LeftArmRagdoll = true } } }
	local Storage = {
		Packages = { Knit = "Knit" },
		Shared = { RagdollConfig = "RagdollConfig", Index = { Stances = "Stances" }, Utils = { SetAutoRotate = "SetAutoRotate" } },
	}
	local Load = assert(loadstring(Source))
	setfenv(Load, setmetatable({
		game = { GetService = function(_Self: any, Name: string): any
			if Name == "Players" then
				return { LocalPlayer = Player }
			elseif Name == "RunService" then
				return { PostSimulation = PostSimulation }
			end
			return Storage
		end },
		require = function(Name: string): any
			return Modules[Name]
		end,
		Vector3 = { zero = Zero },
		Enum = { HumanoidStateType = { Physics = "Physics", GettingUp = "GettingUp", Swimming = "Swimming" } },
	}, { __index = getfenv() }))
	Load().KnitStart()
	local Subject = Player.Character
	Check(Subject.Animate.Enabled and Subject.Humanoid.State == nil, "A standing character keeps its animation script and state")
	Subject:SetRagdoll(true)
	Check(not Subject.Animate.Enabled and Subject.Animator.Tracks[1].Stopped and Subject.Animator.Tracks[2].Stopped,
		"Entering ragdoll disables locomotion and immediately stops existing animations")
	Check(not Subject.Humanoid.AutoRotate and not Subject.Humanoid.Jump and Subject.Humanoid.MoveDirection == Zero
		and Subject.Humanoid.State == "Physics" and not Subject.Humanoid.EnabledStates.GettingUp,
		"Ragdoll suppresses movement, jumping, rotation and automatic recovery")
	local Late = Track()
	Subject.Animator.AnimationPlayed:Fire(Late)
	Check(Late.Stopped, "Late combat animations cannot restart during ragdoll")
	Subject.Humanoid.AutoRotate = true
	Check(not Subject.Humanoid.AutoRotate, "Camera rotation restoration cannot fight the ragdoll")
	local Push = {}
	Service.ApplyRagdollImpulse:Fire(Subject, 1, Push)
	PostSimulation:Fire()
	Check(#Subject.PrimaryPart.Impulses == 0, "An impulse waits for its replicated id")
	Subject.Attributes.RagdollImpulseId = 1
	PostSimulation:Fire()
	Check(#Subject.PrimaryPart.Impulses == 0, "An impulse waits for the physical joints")
	Subject.RagdollJoints = { { Attachment0 = {}, Attachment1 = {}, GetAttribute = function(): boolean
		return true
	end } }
	PostSimulation:Fire()
	PostSimulation:Fire()
	Check(#Subject.PrimaryPart.Impulses == 1 and Subject.PrimaryPart.Impulses[1] == Push,
		"The local physics owner applies the server-selected impulse once")
	Subject.Attributes.RagdollImpulseId = nil
	Subject.RagdollJoints = {}
	Subject.Attributes.Stance = "OneArm"
	Service.PrepareRecovery:Fire(Subject, 2)
	PostSimulation:Fire()
	Check(#Service.RecoveryReady.Calls == 0,
		"Preparation arriving before its replicated recovery id waits for the correct session")
	local LinearVelocity, AngularVelocity = {}, {}
	Subject.PrimaryPart.CFrame = "updated-frame"
	Subject.PrimaryPart.AssemblyLinearVelocity = LinearVelocity
	Subject.PrimaryPart.AssemblyAngularVelocity = AngularVelocity
	Subject.BodyMotor.Enabled = false
	Subject:SetRecoveryId(2)
	PostSimulation:Fire()
	Check(#Service.RecoveryReady.Calls == 0, "A replicated id does not confirm while a body motor is disabled")
	Subject.BodyMotor.Enabled = true
	Subject.BodyMotor.Part1.AssemblyRootPart = Subject.BodyMotor.Part1
	PostSimulation:Fire()
	Check(#Service.RecoveryReady.Calls == 0, "Enabled motors must reconnect the body to the root assembly")
	Subject.BodyMotor.Part1.AssemblyRootPart = Subject.PrimaryPart
	Subject.RagdollJoints = { { GetAttribute = function(_Self: any, Name: string): boolean
		return Name == "__Ragdoll"
	end } }
	PostSimulation:Fire()
	Check(#Service.RecoveryReady.Calls == 0, "Confirmation waits for the server ragdoll constraints to disappear")
	Subject.RagdollJoints = {}
	Check(#Service.RecoveryReady.Calls == 0, "Confirmation waits for a simulation step after the rig is restored")
	Subject.LeftHand.Part1.AssemblyRootPart = Subject.LeftHand.Part1
	PostSimulation:Fire()
	Check(#Service.RecoveryReady.Calls == 0, "The one-arm hand must still reconnect to its arm")
	Subject.LeftHand.Part1.AssemblyRootPart = Subject.LeftShoulder.Part1
	Subject.Humanoid:ChangeState("Running")
	PostSimulation:Fire()
	Check(#Service.RecoveryReady.Calls == 0 and Subject.Humanoid.State == "Physics",
		"Recovery restores Physics before confirming a rig that became active during the transfer")
	PostSimulation:Fire()
	Check(#Service.RecoveryReady.Calls == 1 and Service.RecoveryReady.Calls[1][1] == Subject,
		"The owner confirms the restored rig with the hand still attached to the separate one-arm assembly")
	PostSimulation:Fire()
	Check(#Service.RecoveryReady.Calls == 1, "Each preparation is confirmed only once")
	Check(Subject.PrimaryPart.CFrame == "updated-frame"
		and Subject.PrimaryPart.AssemblyLinearVelocity == LinearVelocity
		and Subject.PrimaryPart.AssemblyAngularVelocity == AngularVelocity,
		"Confirming recovery preserves the latest replicated pose and velocity")
	Subject:SetRagdoll(false)
	Check(not Subject.Animate.Enabled and Subject.Humanoid.State == "Physics", "Getting up waits for the ownership handoff to finish")
	Subject:SetRecoveryId(nil)
	Check(Subject.Animate.Enabled and Subject.Humanoid.AutoRotate and Subject.Humanoid.EnabledStates.GettingUp
		and Subject.Humanoid.State == "GettingUp", "Recovery restores the animation script, rotation and get-up state")
	local Resumed = Track()
	Subject.Animator.AnimationPlayed:Fire(Resumed)
	Check(not Resumed.Stopped, "Animations can play again after recovery")
	Subject:SetRagdoll(true)
	Service.PrepareRecovery:Fire(Subject, 2)
	Player.CharacterRemoving:Fire(Subject)
	local Replacement = Character(false)
	Replacement.Attributes.Ragdoll = true
	Replacement.Humanoid.EnabledStates.GettingUp = false
	Player.Character = Replacement
	Player.CharacterAdded:Fire(Replacement)
	Check(Replacement.Humanoid.State == "Physics", "An already ragdolled replacement character initializes correctly")
	Replacement:SetRagdoll(false)
	Check(not Replacement.Animate.Enabled and not Replacement.Humanoid.EnabledStates.GettingUp,
		"Recovery preserves scripts and humanoid states that were already disabled")
	local OldTrack = Track()
	Subject.Animator.AnimationPlayed:Fire(OldTrack)
	Check(not OldTrack.Stopped, "Character removal disconnects the old animation blocker")
	Subject:SetRecoveryId(2)
	PostSimulation:Fire()
	Check(#Service.RecoveryReady.Calls == 1, "Character removal cancels a pending confirmation")
	Service.PrepareRecovery:Fire(Subject, 2)
	Check(#Service.RecoveryReady.Calls == 1, "The client ignores delayed preparation for a previous character")

	return string.format("Ragdoll controller: %d checks passed", Checks)
end
