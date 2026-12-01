local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ClothCutConfig = require(ReplicatedStorage.Shared.ClothCutConfig)
if not ClothCutConfig.Enabled then
	return {}
end

local Knit = require(ReplicatedStorage.Packages.Knit)
local SwordClothController = Knit.CreateController({ Name = "SwordClothController" })

local Player = Players.LocalPlayer
local ClothController

local MAX_START_DISPLACEMENT = 8

type BladeSource = { Base: Attachment, Tip: Attachment, StartBase: Vector3?, StartTip: Vector3? }
type Blade = { Base: Attachment, Tip: Attachment, PreviousBase: Vector3, PreviousTip: Vector3 }
type Swing = { Id: number, Character: Model, EndsAt: number, SampledAt: number, Blades: { Blade }, Cuts: any }
local CurrentSwing: Swing?
local RenderConnection: RBXScriptConnection?

local function StopSwing(Apply: boolean?)
	local Swing = CurrentSwing
	CurrentSwing = nil
	if RenderConnection then
		RenderConnection:Disconnect()
		RenderConnection = nil
	end
	if Swing and Apply ~= false then
		ClothController:CommitBladeCuts(Swing.Cuts, true)
	end
end

local function StepSwing()
	local Swing = CurrentSwing
	if not Swing then
		return
	end
	if Swing.Character ~= Player.Character or not Swing.Character.Parent then
		StopSwing(false)
		return
	end
	local Now = workspace:GetServerTimeNow()
	local Finished = Now >= Swing.EndsAt
	local Alpha = if Now > Swing.EndsAt then math.clamp((Swing.EndsAt - Swing.SampledAt) / (Now - Swing.SampledAt), 0, 1) else 1

	for _, Blade in Swing.Blades do
		if Alpha <= 0 or not Blade.Base:IsDescendantOf(Swing.Character) or not Blade.Tip:IsDescendantOf(Swing.Character) then
			continue
		end

		local Base = Blade.PreviousBase:Lerp(Blade.Base.WorldPosition, Alpha)
		local Tip = Blade.PreviousTip:Lerp(Blade.Tip.WorldPosition, Alpha)
		if not Finished or Base ~= Blade.PreviousBase or Tip ~= Blade.PreviousTip then
			ClothController:CollectBladeCuts(Swing.Cuts, Blade.PreviousBase, Blade.PreviousTip, Base, Tip)
		end
		Blade.PreviousBase, Blade.PreviousTip = Base, Tip
	end

	Swing.SampledAt = math.min(Now, Swing.EndsAt)
	if Finished then
		StopSwing()
	end
end

function SwordClothController:StartSwing(Id: number, Character: Model, EndsAt: number, Blades: { BladeSource }, StartedAt: number?)
	local Now = workspace:GetServerTimeNow()
	if Player:GetAttribute("ClothCut") == false or Character ~= Player.Character or EndsAt <= Now then
		return
	end

	StopSwing()
	local Active: { Blade } = {}
	for _, Blade in Blades do
		if Blade.Base and Blade.Tip and Blade.Base:IsDescendantOf(Character) and Blade.Tip:IsDescendantOf(Character) then
			local Base, Tip = Blade.Base.WorldPosition, Blade.Tip.WorldPosition
			if Blade.StartBase and Blade.StartTip and (Blade.StartBase - Base).Magnitude <= MAX_START_DISPLACEMENT
				and (Blade.StartTip - Tip).Magnitude <= MAX_START_DISPLACEMENT then
				Base, Tip = Blade.StartBase, Blade.StartTip
			end
			table.insert(Active, {
				Base = Blade.Base, Tip = Blade.Tip,
				PreviousBase = Base, PreviousTip = Tip,
			})
		end
	end
	if #Active == 0 then
		return
	end

	CurrentSwing = { Id = Id, Character = Character, EndsAt = EndsAt, SampledAt = math.min(StartedAt or Now, Now), Blades = Active, Cuts = {} }
	RenderConnection = RunService.PreRender:Connect(StepSwing)
end

function SwordClothController.KnitInit()
	ClothController = Knit.GetController("ClothController")
end

function SwordClothController.KnitStart()
	Knit.GetService("ClothService").Swing:Connect(function(Action: string, Id: number, Character: Model,
		At: number?, Blades: { BladeSource }?, StartedAt: number?)
		if Action == "Start" and At and Blades then
			SwordClothController:StartSwing(Id, Character, At, Blades, StartedAt)
		elseif Action == "Stop" and CurrentSwing and CurrentSwing.Id == Id then
			CurrentSwing.EndsAt = math.min(CurrentSwing.EndsAt, At or workspace:GetServerTimeNow())
			StepSwing()
		end
	end)
	Player.CharacterRemoving:Connect(function()
		StopSwing(false)
	end)
	Player:GetAttributeChangedSignal("ClothCut"):Connect(function()
		if Player:GetAttribute("ClothCut") == false then
			StopSwing(false)
		end
	end)
end

return SwordClothController
