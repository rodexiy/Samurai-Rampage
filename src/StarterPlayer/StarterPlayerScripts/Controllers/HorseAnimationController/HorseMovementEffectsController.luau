local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local HorseMovementEffectsController = {}

-- The source effects were positioned on a horse facing +X in Studio.
local AUTHORED_HEADING = CFrame.lookAlong(Vector3.zero, Vector3.xAxis)
local SPEED_SADDLE_OFFSET = Vector3.new(0.09, 0.33, -0.61)
local BEAM_FADE_IN = TweenInfo.new(0.18, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
local BEAM_FADE_OUT = TweenInfo.new(0.25, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
local HIDDEN_BEAM = NumberSequence.new(1)

local ShoeNames: { [string]: string } = {
	SK_L_F_leg_ = "FrontLeft",
	SK_R_F_leg_ = "FrontRight",
	SK_L_B_leg_ = "BackLeft",
	SK_R_B_leg_ = "BackRight",
}

export type Shoe = { Part: BasePart, Rotation: CFrame, Emitters: { ParticleEmitter } }
export type Speed = {
	Model: Model,
	Offset: CFrame,
	Emitters: { ParticleEmitter | Trail },
	BeamOpacity: NumberValue?,
	BeamTween: Tween?,
	Enabled: boolean,
}

local function GetTemplate(Name: string): Instance?
	local Horse = ReplicatedStorage.Assets.VFX:FindFirstChild("Horse")
	local Movement = Horse and Horse:FindFirstChild("HorseMove")
	return if Movement then Movement:FindFirstChild(Name) else nil
end

local function PreparePart(Part: BasePart)
	Part.Anchored = true
	Part.CanCollide = false
	Part.CanTouch = false
	Part.CanQuery = false
	Part.CastShadow = false
end

function HorseMovementEffectsController.CreateShoe(Parent: BasePart, LegPrefix: string): Shoe?
	local Folder = GetTemplate("Shoes")
	local Name = ShoeNames[LegPrefix]
	local Template = if Folder and Name then Folder:FindFirstChild(Name) else nil
	if not Template or not Template:IsA("BasePart") then
		return nil
	end

	local Part = Template:Clone()
	local Rotation = AUTHORED_HEADING:ToObjectSpace(Part.CFrame.Rotation)
	local Emitters: { ParticleEmitter } = {}
	for _, Emitter in Part:QueryDescendants("ParticleEmitter") :: { ParticleEmitter } do
		if Emitter.Enabled then
			table.insert(Emitters, Emitter)
		end
		Emitter.Enabled = false
		Emitter.LockedToPart = false
	end

	PreparePart(Part)
	Part.CFrame = Parent.CFrame
	Part.Parent = Parent
	return { Part = Part, Rotation = Rotation, Emitters = Emitters }
end

function HorseMovementEffectsController.EmitShoe(Shoe: Shoe, Position: Vector3, Normal: Vector3, Forward: Vector3)
	local GroundHeading = Forward - Normal * Forward:Dot(Normal)
	Shoe.Part.CFrame = CFrame.lookAlong(Position, GroundHeading, Normal) * Shoe.Rotation
	for _, Emitter in Shoe.Emitters do
		local Count = Emitter:GetAttribute("EmitCount")
		Emitter:Emit(if typeof(Count) == "number" then Count else 1)
	end
end

local function GetBeamTransparency(Authored: NumberSequence, Opacity: number): NumberSequence
	if Opacity <= 0 then
		return HIDDEN_BEAM
	elseif Opacity >= 1 then
		return Authored
	end

	local Keypoints = Authored.Keypoints
	local Blended = table.create(#Keypoints)
	for Index, Point in Keypoints do
		Blended[Index] = NumberSequenceKeypoint.new(Point.Time, 1 + (Point.Value - 1) * Opacity, Point.Envelope * Opacity)
	end

	return NumberSequence.new(Blended)
end

function HorseMovementEffectsController.CreateSpeed(Parent: BasePart, Scale: number): Speed?
	local Template = GetTemplate("Speed")
	if not Template or not Template:IsA("Model") then
		return nil
	end

	local Model = Template:Clone()
	local Rotation = AUTHORED_HEADING:ToObjectSpace(Model:GetPivot().Rotation)
	local Emitters: { ParticleEmitter | Trail } = {}
	local Beams: { { Beam: Beam, Transparency: NumberSequence } } = {}
	for _, Object in Model:QueryDescendants("BasePart, WeldConstraint, ParticleEmitter, Beam, Trail") do
		if Object:IsA("BasePart") then
			PreparePart(Object)
		elseif Object:IsA("WeldConstraint") then
			Object:Destroy()
		elseif Object:IsA("Beam") then
			if Object.Enabled then
				table.insert(Beams, { Beam = Object, Transparency = Object.Transparency })
				Object.Transparency = HIDDEN_BEAM
			end
			Object.Enabled = false
		elseif Object:IsA("ParticleEmitter") or Object:IsA("Trail") then
			if Object.Enabled then
				table.insert(Emitters, Object)
			end
			Object.Enabled = false
		end
	end

	local BeamOpacity: NumberValue? = nil
	if #Beams > 0 then
		-- Tween a shared opacity and keep each beam's authored transparency curve.
		local Opacity = Instance.new("NumberValue")
		Opacity.Name = "BeamOpacity"
		Opacity.Changed:Connect(function(Value: number)
			for _, Entry in Beams do
				Entry.Beam.Transparency = GetBeamTransparency(Entry.Transparency, Value)
				Entry.Beam.Enabled = Value > 0
			end
		end)
		Opacity.Parent = Model
		BeamOpacity = Opacity
	end

	Model:ScaleTo(Model:GetScale() * Scale)
	Model:PivotTo(Parent.CFrame)
	Model.Parent = Parent
	return {
		Model = Model, Offset = CFrame.new(SPEED_SADDLE_OFFSET * Scale) * Rotation,
		Emitters = Emitters, BeamOpacity = BeamOpacity, Enabled = false,
	}
end

local function TweenBeams(Speed: Speed, Enabled: boolean)
	local Opacity = Speed.BeamOpacity
	if not Opacity then
		return
	end
	if Speed.BeamTween then
		Speed.BeamTween:Cancel()
	end

	local Destination = if Enabled then 1 else 0
	if Opacity.Value == Destination then
		return
	end
	local Info = if Enabled then BEAM_FADE_IN else BEAM_FADE_OUT
	local Tween = TweenService:Create(Opacity, Info, { Value = Destination })
	Speed.BeamTween = Tween
	Tween.Completed:Once(function()
		if Speed.BeamTween == Tween then
			Speed.BeamTween = nil
		end
		Tween:Destroy()
	end)
	Tween:Play()
end

function HorseMovementEffectsController.SetSpeedEnabled(Speed: Speed, Enabled: boolean)
	if Speed.Enabled == Enabled then
		return
	end

	Speed.Enabled = Enabled
	for _, Emitter in Speed.Emitters do
		Emitter.Enabled = Enabled
	end
	TweenBeams(Speed, Enabled)
end

function HorseMovementEffectsController.UpdateSpeed(Speed: Speed, Frame: CFrame, Enabled: boolean)
	if Enabled or (Speed.BeamOpacity and Speed.BeamOpacity.Value > 0) then
		Speed.Model:PivotTo(Frame * Speed.Offset)
	end
	HorseMovementEffectsController.SetSpeedEnabled(Speed, Enabled)
end

function HorseMovementEffectsController.Destroy(Targets: BasePart, Speed: Speed?)
	if Speed then
		HorseMovementEffectsController.SetSpeedEnabled(Speed, false)
	end

	local Lifetime = 0
	for _, Effect in Targets:QueryDescendants("ParticleEmitter, Beam, Trail") do
		if Effect:IsA("ParticleEmitter") then
			Effect.Enabled = false
			if Effect.TimeScale == 0 then
				Effect.TimeScale = 1
			end
			Lifetime = math.max(Lifetime, Effect.Lifetime.Max / Effect.TimeScale)
		elseif Effect:IsA("Trail") then
			Effect.Enabled = false
			Lifetime = math.max(Lifetime, Effect.Lifetime)
		elseif Effect:IsA("Beam") and (not Speed or not Effect:IsDescendantOf(Speed.Model)) then
			Effect.Enabled = false
		end
	end

	if Lifetime > 0 or (Speed and Speed.BeamTween) then
		task.delay(Lifetime, function()
			local Tween = Speed and Speed.BeamTween
			if Tween and Tween.PlaybackState == Enum.PlaybackState.Playing then
				Tween.Completed:Wait()
			end
			Targets:Destroy()
		end)
	else
		Targets:Destroy()
	end
end

return HorseMovementEffectsController
