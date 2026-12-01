local HorseRiderController = {}

export type State = {
	Joint: Weld?,
	Rest: CFrame?,
	IsPassenger: boolean?,
}

function HorseRiderController.Create(IsPassenger: boolean?): State
	return { IsPassenger = IsPassenger }
end

function HorseRiderController.Reset(State: State)
	if State.Joint and State.Joint.Parent and State.Rest then
		State.Joint.C0 = State.Rest
	end
	State.Joint = nil
	State.Rest = nil
end

function HorseRiderController.Update(State: State, Model: Model, SaddleMotion: CFrame)
	local Root = Model.PrimaryPart
	local Joint = Root and Root:FindFirstChild(if State.IsPassenger then "PassengerWeld" else "RiderWeld")
	local Occupant = Model:GetAttribute(if State.IsPassenger then "PassengerUserId" else "RiderUserId")
	if typeof(Occupant) ~= "number" or not Root or not Joint or not Joint:IsA("Weld")
		or Joint.Part0 ~= Root or not Joint.Part1 or not Joint.Part1:IsDescendantOf(workspace)
	then
		HorseRiderController.Reset(State)
		return
	end

	if State.Joint ~= Joint then
		HorseRiderController.Reset(State)
		State.Joint = Joint
		State.Rest = Joint.C0
	end
	if State.Rest then
		-- Follow the animated saddle, including the spine's flexion and the body motion.
		Joint.C0 = SaddleMotion * State.Rest
	end
end

return HorseRiderController
