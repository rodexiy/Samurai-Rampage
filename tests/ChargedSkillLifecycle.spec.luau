return function(Source: string): string
	local Checks = 0
	local function Check(Value: boolean, Message: string)
		assert(Value, Message)
		Checks += 1
	end

	local Time = 0
	local Events = {}
	local Tasks = {}
	function Tasks.delay(Seconds, Callback)
		table.insert(Events, { At = Time + Seconds, Run = Callback })
	end
	function Tasks.spawn(Callback, ...)
		Callback(...)
	end
	function Tasks.wait() end
	local function Advance(Seconds)
		local Deadline = Time + Seconds
		while #Events > 0 do
			table.sort(Events, function(A, B)
				return A.At < B.At
			end)
			if Events[1].At > Deadline then
				break
			end
			local Event = table.remove(Events, 1)
			Time = Event.At
			Event.Run()
		end
		Time = Deadline
	end

	local Character = { Attributes = {} }
	function Character:GetAttribute(Name)
		return self.Attributes[Name]
	end

	local States, Strikes = {}, {}
	local Skill = {}
	function Skill:GetSkillState(_, Name)
		return States[Name]
	end
	function Skill:SetSkillData(_, Name, Value)
		States[Name] = Value
	end
	function Skill:ClearChargeState(_, Name)
		States[Name] = nil
	end
	function Skill:GetPositionInRange(_, Position)
		return Position
	end
	function Skill:GetGroundInMousePosition()
		return nil
	end

	local Services = {
		SkillService = Skill,
		RenderService = { RenderNearby = function(_, _, _, Data)
			table.insert(Strikes, Data.End)
		end },
		DebounceService = { HaveDebounce = function() return false end, AddDebounce = function() end },
		AnimationService = { StopAnimationFind = function() end, PlayAnimation = function() end },
		HitboxService = { CreatePartHitbox = function() end },
	}
	local Modules = {
		Knit = { GetService = function(Name) return Services[Name] end },
		Validate = {
			CanUseSkill = function(_, Caster) return States.ThunderWrath == nil and not Caster:GetAttribute("Died") end,
			IsInDialog = function(_, Caster) return Caster:GetAttribute("InDialog") end,
		},
	}
	local DataModel = { ReplicatedStorage = {
		Packages = { Knit = "Knit" }, Shared = { Validate = "Validate" },
		Assets = { Animations = { Skills = { Artifacts = { ThunderHeart = { ThunderWrathRelease = {} } } } } },
	} }
	function DataModel:GetService(Name)
		return self[Name]
	end
	local FakeVector = {}
	local function Vector(X, Y, Z)
		return setmetatable({ X = X, Y = Y, Z = Z }, FakeVector)
	end
	local FakeCFrame = {}
	FakeCFrame.__index = FakeCFrame
	function FakeCFrame:ToOrientation()
		return 0, 0, 0
	end
	function FakeCFrame.__mul(A)
		return A
	end
	local function Frame()
		return setmetatable({ Position = Vector(0, 0, 0) }, FakeCFrame)
	end
	local Chunk = assert(loadstring(Source, "ThunderWrath"))
	setfenv(Chunk, setmetatable({
		game = DataModel, task = Tasks,
		require = function(Module)
			return assert(Modules[Module], "Missing fixture module " .. tostring(Module))
		end,
		Enum = { UserInputState = { Begin = "Begin", End = "End", Cancel = "Cancel" } },
		Vector3 = { new = Vector }, CFrame = { new = Frame, Angles = Frame },
		typeof = function(Value)
			local Meta = getmetatable(Value)
			return if Meta == FakeVector then "Vector3" elseif Meta == FakeCFrame then "CFrame" else typeof(Value)
		end,
	}, { __index = getfenv() }))
	local Thunder = Chunk()
	Thunder.Start()
	local function Send(State, Id, X)
		return Thunder.Caller(Character, {
			ChargeId = Id, InputState = State, RootCFrame = Frame(),
			MousePosition = Vector(X or 0, 0, 0),
		})
	end

	Check(Send("Begin", 1), "Start a short charge")
	Check(Send("End", 1, 52) and not Send("End", 1, 99), "Only the first short release queues a strike")
	Advance(0.49)
	Check(#Strikes == 0, "The server still enforces the minimum charge")
	Advance(0.02)
	Check(#Strikes == 1 and Strikes[1].X == 52, "The strike uses the confirmation aim after the minimum")

	Send("Begin", 2)
	Advance(0.6)
	Check(Thunder.CancelCharge(Character, 2), "Cancel a fully charged skill before confirming")
	Check(not Thunder.CancelCharge(Character, 2) and not Send("End", 2, 100), "Cancel and stale release are idempotent")
	Advance(1)
	Check(#Strikes == 1, "Cancelling a charged action produces zero strikes")

	Send("Begin", 3)
	Check(not Thunder.CancelCharge(Character, 2), "A stale cancel cannot clear a newer charge")
	Advance(5)
	Check(Send("End", 3, 98) and not Send("End", 3, 99), "A timeout confirmation and physical release can produce only one strike")
	Check(#Strikes == 2 and Strikes[2].X == 98, "A long charge strikes at its final aim")

	Send("Begin", 4)
	Thunder.CancelCharge(Character, 4)
	Send("Begin", 5)
	Advance(0.6)
	Check(Send("End", 5, 85) and #Strikes == 3, "A canceled timer cannot complete the following charge")
	Send("Begin", 6)
	Send("End", 6, 50)
	Character.Attributes.Died = true
	Advance(0.6)
	Check(#Strikes == 3 and States.ThunderWrath == nil, "Death before the minimum prevents the queued strike")
	Character.Attributes.Died = false
	Send("Begin", 7)
	Advance(10)
	Check(States.ThunderWrath == nil and not Send("End", 7, 50), "An abandoned charge expires without striking")
	return tostring(Checks) .. " charged skill checks passed"
end
