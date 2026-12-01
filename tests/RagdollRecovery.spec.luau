return function(Source: string, RigSource: string, Config: any): string
	local Checks = 0
	local function Check(Condition: boolean, Message: string)
		assert(Condition, Message)
		Checks += 1
	end

	local Connection: any
	local Callback: ((number) -> ())?
	local Jobs = {}
	local Created = {}
	local Rig: any
	local Now = 0
	local World = {}
	local Signal = {}
	function Signal:Connect(Handler: (number) -> ()): any
		Check(Connection == nil or not Connection.Connected, "Recovery uses only one simulation connection")
		Connection = { Connected = true }
		function Connection.Disconnect(Current: any)
			Current.Connected = false
		end
		Callback = Handler
		return Connection
	end
	local function Step(DeltaTime: number)
		if Connection and Connection.Connected and Callback then
			Callback(DeltaTime)
		end
	end
	local Frame = {}
	Frame.__index = Frame
	local function NewFrame(Position: vector): any
		return setmetatable({ Position = Position, LookVector = vector.create(0, 0, -1) }, Frame)
	end
	function Frame.__mul(First: any, Second: any): any
		return NewFrame(First.Position + Second.Position)
	end
	function Frame:ToObjectSpace(Target: any): any
		return NewFrame(Target.Position - self.Position)
	end

	local function Character(Standing: boolean?): any
		local Subject = {
			InWorld = true,
			Attributes = { Ragdoll = not Standing },
			Humanoid = {
				Health = 100, ChangeState = function() end, SetStateEnabled = function() end,
				RequiresNeck = true, BreakJointsOnDeath = true,
			},
			PrimaryPart = {
				CFrame = NewFrame(vector.create(0, 0, 0)),
				CanCollide = true,
				AssemblyLinearVelocity = { Magnitude = 0 },
				AssemblyAngularVelocity = { Magnitude = 0 },
			},
		}
		local CarryChanged: (() -> ())?
		local Torso = Subject.PrimaryPart
		Subject.Torso = Torso
		Subject.Destroying = { Once = function(): any
			return { Disconnect = function() end }
		end }
		Torso.Parent = Subject
		Subject.Humanoid.Parent = Subject
		function Subject.Humanoid:FindFirstChildWhichIsA(_Class: string): nil
			return nil
		end
		local RightLeg = { Parent = Subject, Size = vector.create(1, 2, 1), CFrame = NewFrame(vector.create(1, -2, 1)) }
		local LeftLeg = { Parent = Subject, Size = RightLeg.Size, CFrame = NewFrame(vector.create(-1, -2, -1)) }
		local function Motor(Name: string, Limb: any, Enabled: boolean): any
			return {
				Name = Name, Parent = Torso, Part0 = Torso, Part1 = Limb, Enabled = Enabled, Transform = "animated",
				GetAttribute = function(): nil return nil end,
				IsDescendantOf = function(_Motor: any, Model: any): boolean return Model == Subject end,
			}
		end
		Subject.Motors = { Motor("Right Hip", RightLeg, true), Motor("RootJoint", Torso, false), Motor("Left Hip", LeftLeg, true) }
		Subject.Parts = { Subject.PrimaryPart }
		function Subject.PrimaryPart:CanSetNetworkOwnership(): boolean
			return true
		end
		function Subject.PrimaryPart:SetNetworkOwner(Owner: any)
			self.OwnershipChanges = (self.OwnershipChanges or 0) + 1
			self.Owner = Owner
			self.Automatic = false
		end
		function Subject.PrimaryPart:GetNetworkOwner(): any
			return self.Owner
		end
		function Subject.PrimaryPart:GetNetworkOwnershipAuto(): boolean
			return self.Automatic == true
		end
		function Torso:ApplyImpulse(Impulse: vector)
			self.Impulse = Impulse
		end
		function Torso:IsA(Class: string): boolean
			return Class == "BasePart"
		end
		function Subject:SetAttribute(Name: string, Value: any)
			self.Attributes[Name] = Value
			if Name == "Carried" and CarryChanged then
				CarryChanged()
			end
		end
		function Subject:GetAttributeChangedSignal(_Name: string): any
			return {
				Connect = function(_Signal: any, Handler: () -> ()): any
					CarryChanged = Handler
					return { Disconnect = function()
						CarryChanged = nil
					end }
				end,
			}
		end
		function Subject:FindFirstChild(Name: string): any
			return self[Name]
		end
		function Subject:IsA(Class: string): boolean
			return Class == "Model"
		end
		function Subject:IsDescendantOf(Ancestor: any): boolean
			return self.InWorld and Ancestor == World
		end
		function Subject:GetAttribute(Name: string): any
			return self.Attributes[Name]
		end
		function Subject:FindFirstChildWhichIsA(Class: string): any
			return if Class == "Humanoid" then self.Humanoid else nil
		end
		function Subject:QueryDescendants(Selector: string): { any }
			if Selector == "BasePart" then
				return self.Parts
			elseif Selector == "Motor6D" then
				return self.Motors
			end
			return {}
		end
		if not Standing then
			Rig.Enable(Subject, Subject.Humanoid, Subject.PrimaryPart)
		end
		return Subject
	end
	local function Remote(): any
		local Event = { Calls = {} }
		function Event:Fire(...: any)
			table.insert(self.Calls, { ... })
			if self.Callback then
				self.Callback(...)
			end
		end
		function Event:Connect(Handler: (...any) -> ())
			self.Callback = Handler
		end
		return Event
	end
	local Knit = { CreateSignal = Remote, CreateService = function(Definition: any): any
		return Definition
	end, GetService = function(Name: string): any
		assert(Name == "WaterService", "Ragdoll recovery uses the water service")
		return { IsFloating = function(_Self: any, Subject: any): boolean
			return Subject:GetAttribute("Floating") == true
		end }
	end }
	local Storage = { Packages = { Knit = Knit }, Shared = { RagdollConfig = Config } }
	local ServerModules = { RagdollRig = "Rig" }
	local Groups = { Entity = {}, Default = {} }
	local Environment = setmetatable({
		workspace = World,
		CFrame = { identity = "identity", new = function(X: number, Y: number, Z: number): any
			return NewFrame(vector.create(X, Y, Z))
		end },
		Instance = { new = function(Class: string): any
			local Object = { ClassName = Class, Attributes = {} }
			function Object:SetAttribute(Name: string, Value: any)
				self.Attributes[Name] = Value
			end
			function Object:Destroy()
				self.Parent = nil
				self.Destroyed = true
			end
			table.insert(Created, Object)
			return Object
		end },
		Enum = { HumanoidStateType = { GettingUp = "GettingUp", Physics = "Physics", Swimming = "Swimming" } },
		os = { clock = function(): number
			return Now
		end },
		typeof = function(Value: any): string
			return if type(Value) == "table" and Value.IsA then "Instance" else type(Value)
		end,
		Vector3 = { zero = { Magnitude = 0 }, new = function(X: number, _Y: number, Z: number): any
			return { Magnitude = math.sqrt(X * X + Z * Z) }
		end },
		game = { GetService = function(_Self: any, Name: string): any
			if Name == "ReplicatedStorage" then
				return Storage
			elseif Name == "Players" then
				return { GetPlayerFromCharacter = function(_Players: any, Subject: any): any
					return Subject.Player
				end }
			elseif Name == "ServerStorage" then
				return { Services = { Services = ServerModules } }
			elseif Name == "PhysicsService" then
				return {
					IsCollisionGroupRegistered = function(_Physics: any, Group: string): boolean return Groups[Group] ~= nil end,
					RegisterCollisionGroup = function(_Physics: any, Group: string) Groups[Group] = {} end,
					CollisionGroupSetCollidable = function(_Physics: any, A: string, B: string, Enabled: boolean)
						Groups[A][B] = Enabled
					end,
				}
			end
			return { PostSimulation = Signal, PreSimulation = { Once = function() end } }
		end },
		require = function(Value: any): any
			return if Value == "Rig" then Rig else Value
		end,
		task = {
			delay = function(Duration: number, Handler: () -> ()): any
				local Job = { Duration = Duration, Handler = Handler, Cancelled = false }
				table.insert(Jobs, Job)
				return Job
			end,
			cancel = function(Job: any)
				Job.Cancelled = true
			end,
		},
	}, { __index = getfenv() })
	local LoadRig = assert(loadstring(RigSource))
	setfenv(LoadRig, Environment)
	Rig = LoadRig()
	local Load = assert(loadstring(Source))
	setfenv(Load, Environment)
	local Service = Load()
	Service.KnitInit()
	Service.KnitStart()
	local Subject = Character(true)
	Service:Ragdoll(Subject, 0, nil, 1)
	local RightHip, LeftHip = Created[3], Created[8]
	local Collider = Created[4]
	Check(RightHip.Attachment0.CFrame.Position.x == 0.5 and LeftHip.Attachment0.CFrame.Position.x == -0.5,
		"Each leg attaches to its own side of the torso without crossed constraints")
	for _, Hip in { RightHip, LeftHip } do
		local First = Hip.Attachment0.Parent.CFrame * Hip.Attachment0.CFrame
		local Second = Hip.Attachment1.Parent.CFrame * Hip.Attachment1.CFrame
		Check(First.Position == Second.Position, "Each ragdoll joint starts aligned to the limb's current pose")
	end
	Check(RightHip.MaxFrictionTorque == Config.JointFrictionTorque and LeftHip.MaxFrictionTorque == Config.JointFrictionTorque,
		"Ragdoll joints receive friction to settle their movement")
	Check(Collider.CanCollide and Collider.Massless and Collider.Transparency == 1
		and Groups[Collider.CollisionGroup].Entity == false and Groups[Collider.CollisionGroup].Default == nil,
		"The imported colliders can hit the floor and ignore character bodies")
	Check(not Subject.Humanoid.RequiresNeck and not Subject.Humanoid.BreakJointsOnDeath and not Subject.PrimaryPart.CanCollide,
		"Building the rig protects the neck and disables root collision")
	Subject:SetAttribute("Carried", true)
	Check(not Collider.CanCollide, "The colliders are disabled while being carried")
	Subject:SetAttribute("Carried", false)
	Check(Collider.CanCollide, "The colliders resume working when dropped")
	Check(Jobs[1].Duration == 1 and Connection == nil, "Timed ragdoll preserves its minimum duration")
	Jobs[1].Handler()
	Subject.PrimaryPart.AssemblyLinearVelocity = { Magnitude = Config.RecoveryMaxSpeed + 1 }
	Step(1)
	Check(Subject:GetAttribute("Ragdoll"), "A moving or falling body stays ragdolled after the timer")
	Subject.PrimaryPart.AssemblyLinearVelocity = { Magnitude = 0 }
	Subject.PrimaryPart.AssemblyAngularVelocity = { Magnitude = Config.RecoveryMaxAngularSpeed + 1 }
	Step(1)
	Check(Subject:GetAttribute("Ragdoll"), "A spinning body cannot recover even when translation is slow")
	Subject.PrimaryPart.AssemblyAngularVelocity = { Magnitude = 0 }
	Step(Config.RecoveryStableTime / 2)
	Check(Subject:GetAttribute("Ragdoll"), "A brief pause does not trigger recovery")
	Subject.PrimaryPart.AssemblyLinearVelocity = { Magnitude = Config.RecoveryMaxSpeed + 1 }
	Step(0.1)
	Subject.PrimaryPart.AssemblyLinearVelocity = { Magnitude = Config.RecoveryMaxSpeed }
	Step(Config.RecoveryStableTime / 2)
	Check(Subject:GetAttribute("Ragdoll"), "New movement resets the stability interval")
	Service:Unragdoll(Subject)
	Step(Config.RecoveryStableTime / 2)
	Step(0)
	Check(not Subject:GetAttribute("Ragdoll"), "Repeated requests preserve progress and slow bodies recover")
	Check(RightHip.Destroyed and LeftHip.Destroyed and Collider.Destroyed and Subject.Motors[1].Transform == "identity",
		"Recovery removes the imported constraints and colliders")
	Check(Subject.Humanoid.RequiresNeck and Subject.Humanoid.BreakJointsOnDeath and Subject.PrimaryPart.CanCollide
		and not Subject.Motors[2].Enabled, "Recovery restores prior flags and leaves unrelated motors untouched")
	Check(not Connection.Connected, "Monitoring stops after the last recovery")

	Subject = Character()
	Subject:SetAttribute("Floating", true)
	Service:Unragdoll(Subject)
	Subject.PrimaryPart.AssemblyLinearVelocity = { X = Config.RecoveryMaxSpeed + 1, Y = 8, Z = 0 }
	Step(1)
	Check(Subject:GetAttribute("Ragdoll"), "Horizontal motion still delays recovery while floating")
	Subject.PrimaryPart.AssemblyLinearVelocity = { X = 0, Y = 8, Z = 0 }
	Step(Config.RecoveryStableTime)
	Step(0)
	Check(not Subject:GetAttribute("Ragdoll"), "Vertical wave motion allows recovery near the water surface")

	Subject = Character()
	Service:Ragdoll(Subject, nil, nil, 1)
	local OldJob = Jobs[#Jobs]
	Service:Ragdoll(Subject)
	Check(OldJob.Cancelled, "A new ragdoll cancels a stale recovery timer")
	Service:Unragdoll(Subject)
	Step(Config.RecoveryStableTime / 2)
	Service:Ragdoll(Subject)
	Step(1)
	Check(Subject:GetAttribute("Ragdoll") and not Connection.Connected, "A new knockdown cancels pending recovery")
	Service:Unragdoll(Subject)
	Step(Config.RecoveryStableTime)
	Step(0)
	Check(not Subject:GetAttribute("Ragdoll"), "Manual recovery uses the same motion check")

	for _, Attribute in { "Downed", "Carried", "Died" } do
		Subject = Character()
		Service:Unragdoll(Subject)
		Subject.Attributes[Attribute] = true
		Step(1)
		Check(Subject:GetAttribute("Ragdoll") and not Connection.Connected, Attribute .. " cancels pending recovery")
	end
	for _, Case in { "Removed", "DeadHumanoid", "MissingRoot", "AlreadyRecovered" } do
		Subject = Character()
		Service:Unragdoll(Subject)
		if Case == "Removed" then
			Subject.InWorld = false
		elseif Case == "DeadHumanoid" then
			Subject.Humanoid.Health = 0
		elseif Case == "MissingRoot" then
			Subject.PrimaryPart = nil
		else
			Subject.Attributes.Ragdoll = false
		end
		Step(1)
		Check(not Connection.Connected, Case .. " removes its pending simulation work")
	end

	local Slow, Fast = Character(), Character()
	Fast.PrimaryPart.AssemblyLinearVelocity = { Magnitude = Config.RecoveryMaxSpeed + 1 }
	Service:Unragdoll(Slow)
	Service:Unragdoll(Fast)
	Step(Config.RecoveryStableTime)
	Step(0)
	Check(not Slow:GetAttribute("Ragdoll") and Fast:GetAttribute("Ragdoll") and Connection.Connected,
		"Multiple characters recover independently on one connection")
	Fast.PrimaryPart.AssemblyLinearVelocity = { Magnitude = 0 }
	Step(Config.RecoveryStableTime)
	Step(0)
	Check(not Fast:GetAttribute("Ragdoll") and not Connection.Connected, "The final character stops monitoring")

	Subject = Character()
	local Owner = { Character = Subject }
	Subject.Player = Owner
	Service:Unragdoll(Subject)
	Step(Config.RecoveryStableTime)
	local Id = Subject:GetAttribute("RagdollRecoveryId")
	Check(Subject:GetAttribute("Ragdoll") and Subject.Motors[1].Enabled and Subject.PrimaryPart.Owner == nil,
		"Rebuilt player rigs remain server-owned through the initial physics step")
	Service.Client.RecoveryReady:Fire(Owner, Subject, Id)
	Check(Subject.PrimaryPart.Owner == nil, "Acknowledgements before preparation are rejected")
	Service.Client.PrepareRecovery:Connect(function(Recipient: any, Prepared: any, _Id: number)
		Check(Prepared.PrimaryPart.Owner == Recipient and Prepared:GetAttribute("Ragdoll"),
			"Ownership transfers before preparation while the character is still held in Physics")
	end)
	Step(0)
	local Packet = Service.Client.PrepareRecovery.Calls[#Service.Client.PrepareRecovery.Calls]
	Check(Packet[1] == Owner and Packet[2] == Subject and Packet[3] == Id and Packet[4] == nil,
		"The owner receives preparation after a full simulation step without a stale pose to apply")
	Service.Client.RecoveryReady:Fire({ Character = Subject }, Subject, Id)
	Service.Client.RecoveryReady:Fire(Owner, Subject, Id + 1)
	Check(Subject:GetAttribute("Ragdoll") and Subject.PrimaryPart.Owner == Owner,
		"Forged and stale confirmations cannot release recovery")
	local RecoveryVelocity = { Magnitude = 2 }
	local RecoveryAngularVelocity = { Magnitude = 1 }
	local OwnershipChanges = Subject.PrimaryPart.OwnershipChanges
	local RecoveryFrame = NewFrame(vector.create(0, 3, 1))
	Subject.PrimaryPart.CFrame = RecoveryFrame
	Subject.PrimaryPart.AssemblyLinearVelocity = RecoveryVelocity
	Subject.PrimaryPart.AssemblyAngularVelocity = RecoveryAngularVelocity
	Service.Client.RecoveryReady:Fire(Owner, Subject, Id)
	Check(Subject.PrimaryPart.Owner == Owner and not Subject:GetAttribute("Ragdoll")
		and Subject:GetAttribute("RagdollRecoveryId") == nil and not Connection.Connected,
		"A valid confirmation releases getting up after ownership transferred")
	Check(Subject.PrimaryPart.OwnershipChanges == OwnershipChanges, "Confirmation does not change the network owner again")
	Check(Subject.PrimaryPart.CFrame == RecoveryFrame
		and Subject.PrimaryPart.AssemblyLinearVelocity == RecoveryVelocity
		and Subject.PrimaryPart.AssemblyAngularVelocity == RecoveryAngularVelocity,
		"Ownership transfer preserves movement during a delayed confirmation")

	Service:Ragdoll(Subject, 0)
	Service:Unragdoll(Subject)
	Step(Config.RecoveryStableTime)
	Step(0)
	Id = Subject:GetAttribute("RagdollRecoveryId")
	Service:Ragdoll(Subject, 0, nil, 1)
	Service.Client.RecoveryReady:Fire(Owner, Subject, Id)
	Check(Subject:GetAttribute("Ragdoll") and Subject.PrimaryPart.Owner == Owner
		and Subject.PrimaryPart.OwnershipChanges == OwnershipChanges,
		"A new combat knockdown invalidates the pending recovery without changing the simulator")
	Service:Unragdoll(Subject)
	Step(Config.RecoveryStableTime)
	Step(0)
	Now += Config.RecoverySyncTimeout
	Step(0)
	Check(not Subject:GetAttribute("Ragdoll") and Subject.PrimaryPart.Owner == Owner,
		"An unresponsive client cannot leave recovery permanently stuck")
	Service:Ragdoll(Subject, 0)
	Service:Unragdoll(Subject)
	Step(Config.RecoveryStableTime)
	Step(0)
	Id = Subject:GetAttribute("RagdollRecoveryId")
	Subject.PrimaryPart:SetNetworkOwner(nil)
	Service.Client.RecoveryReady:Fire(Owner, Subject, Id)
	Check(Subject:GetAttribute("Ragdoll"), "A confirmation cannot unlock a character whose ownership was reclaimed")
	Now += Config.RecoverySyncTimeout
	Step(0)
	Check(not Subject:GetAttribute("Ragdoll") and Subject.PrimaryPart.Owner == Owner,
		"The timeout restores reclaimed ownership before unlocking movement")
	Service:Ragdoll(Subject, 0, nil, 1)
	local PreviousRecovery = Jobs[#Jobs]
	Service:Unragdoll(Subject)
	Step(Config.RecoveryStableTime)
	Step(0)
	Id = Subject:GetAttribute("RagdollRecoveryId")
	Service:Ragdoll(Subject, 0, nil, 1)
	Service.Client.RecoveryReady:Fire(Owner, Subject, Id)
	Check(Subject:GetAttribute("Ragdoll") and Subject:GetAttribute("RagdollRecoveryId") == nil
		and Subject.PrimaryPart.Owner == Owner and not Subject.Motors[1].Enabled,
		"An incoming fling rebuilds the ragdoll and keeps player ownership during recovery")
	Check(PreviousRecovery.Cancelled and Jobs[#Jobs] ~= PreviousRecovery and Jobs[#Jobs].Duration == 1,
		"A new impact starts its own full recovery delay")

	Subject = Character(true)
	Owner = { Character = Subject }
	Subject.Player = Owner
	Subject.PrimaryPart.Owner = Owner
	Subject.PrimaryPart.Automatic = true
	Service:Ragdoll(Subject)
	local Push = Service.Client.ApplyRagdollImpulse.Calls[1]
	Check(Push[1] == Owner and Push[2] == Subject and Push[3] == Subject:GetAttribute("RagdollImpulseId")
		and Push[4].z == Config.FallImpulse and not Subject.PrimaryPart.Impulse,
		"The normal fall sends the imported backward impulse to the player owning the rig")
	Check(not Subject.PrimaryPart.Automatic and Subject.PrimaryPart.Owner == Owner,
		"Automatic ownership is pinned to the current player for the fall")
	Service:Unragdoll(Subject)
	Step(Config.RecoveryStableTime)
	Step(0)
	Id = Subject:GetAttribute("RagdollRecoveryId")
	Service.Client.RecoveryReady:Fire(Owner, Subject, Id)
	Check(Subject.PrimaryPart.Owner == Owner and Subject.PrimaryPart.OwnershipChanges == 1 and not Subject:GetAttribute("Ragdoll"),
		"A regular player ragdoll keeps the same simulator through recovery")

	Service:Ragdoll(Subject, 0, nil, 1)
	local UpwardImpulse = vector.create(0, 500, 0)
	Service:ApplyRagdollImpulse(Subject, UpwardImpulse)
	Push = Service.Client.ApplyRagdollImpulse.Calls[2]
	Check(Subject.PrimaryPart.Owner == Owner and Push[1] == Owner and Push[4] == UpwardImpulse
		and not Subject.PrimaryPart.Impulse, "An attack's explicit impulse is sent to the same player simulator")
	Service:Ragdoll(Subject, 0, nil, 1)
	Check(Subject:GetAttribute("RagdollImpulseId") == nil and Subject.PrimaryPart.OwnershipChanges == 1,
		"A subsequent sustained knockback cancels any pending impulse without taking ownership")

	Subject = Character(true)
	Service:Ragdoll(Subject)
	Check(Subject.PrimaryPart.Impulse.z == Config.FallImpulse and #Service.Client.ApplyRagdollImpulse.Calls == 2,
		"The server applies the imported impulse for an NPC")
	Service:Unragdoll(Subject)
	Step(Config.RecoveryStableTime)
	Subject.PrimaryPart = nil
	Step(0)
	Check(Subject:GetAttribute("RagdollRecoveryId") == nil and not Connection.Connected,
		"A rig that loses its root during recovery clears the handoff and stops monitoring")

	return string.format("Ragdoll recovery: %d checks passed", Checks)
end
