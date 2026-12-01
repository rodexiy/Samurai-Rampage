local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HorseMovementEffectsController = {}

-- The source effects were positioned on a horse facing +X in Studio.
local AUTHORED_HEADING = CFrame.lookAlong(Vector3.zero, Vector3.xAxis)
local SPEED_SADDLE_OFFSET = Vector3.new(0.09, 0.33, -0.61)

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
	Emitters: { ParticleEmitter | Beam | Trail },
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

function HorseMovementEffectsController.CreateSpeed(Parent: BasePart, Scale: number): Speed?
	local Template = GetTemplate("Speed")
	if not Template or not Template:IsA("Model") then
		return nil
	end

	local Model = Template:Clone()
	local Rotation = AUTHORED_HEADING:ToObjectSpace(Model:GetPivot().Rotation)
	local Emitters: { ParticleEmitter | Beam | Trail } = {}
	for _, Object in Model:QueryDescendants("BasePart, WeldConstraint, ParticleEmitter, Beam, Trail") do
		if Object:IsA("BasePart") then
			PreparePart(Object)
		elseif Object:IsA("WeldConstraint") then
			Object:Destroy()
		elseif Object:IsA("ParticleEmitter") or Object:IsA("Beam") or Object:IsA("Trail") then
			if Object.Enabled then
				table.insert(Emitters, Object)
			end
			Object.Enabled = false
		end
	end

	Model:ScaleTo(Model:GetScale() * Scale)
	Model:PivotTo(Parent.CFrame)
	Model.Parent = Parent
	return {
		Model = Model, Offset = CFrame.new(SPEED_SADDLE_OFFSET * Scale) * Rotation,
		Emitters = Emitters, Enabled = false,
	}
end

function HorseMovementEffectsController.SetSpeedEnabled(Speed: Speed, Enabled: boolean)
	if Speed.Enabled == Enabled then
		return
	end

	Speed.Enabled = Enabled
	for _, Emitter in Speed.Emitters do
		Emitter.Enabled = Enabled
	end
end

function HorseMovementEffectsController.UpdateSpeed(Speed: Speed, Frame: CFrame, Enabled: boolean)
	if Enabled then
		Speed.Model:PivotTo(Frame * Speed.Offset)
	end
	HorseMovementEffectsController.SetSpeedEnabled(Speed, Enabled)
end

return HorseMovementEffectsController
