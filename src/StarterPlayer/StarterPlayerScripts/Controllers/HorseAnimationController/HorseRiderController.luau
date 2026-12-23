local Players = game:GetService("Players")

local HorseRiderStateController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseRiderStateController)

local HorseRiderController = {}

export type State = {
	Joint: Weld?,
	Rest: CFrame?,
	IsPassenger: boolean?,
	Mounting: boolean?,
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
	State.Mounting = false
end

function HorseRiderController.Update(State: State, Model: Model, SaddleMotion: CFrame)
	local Root = Model.PrimaryPart
	local Joint = Root and Root:FindFirstChild(if State.IsPassenger then "PassengerWeld" else "RiderWeld")
	local Occupant = Model:GetAttribute(if State.IsPassenger then "PassengerUserId" else "RiderUserId")
	local RiderRoot = if Joint and Joint:IsA("Weld") then Joint.Part1 else nil
	if typeof(Occupant) ~= "number" or not Root or not Joint or not Joint:IsA("Weld")
		or Joint.Part0 ~= Root or not RiderRoot or not RiderRoot:IsDescendantOf(workspace)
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
		local Seat = SaddleMotion * State.Rest
		State.Mounting = false
		local Character = RiderRoot.Parent
		local Clip = Character and HorseRiderStateController.GetMountAnimation(Character:GetAttribute("HorseMountSide"))
		if Clip and Character then
			local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
			local Animator = Humanoid and Humanoid:FindFirstChildWhichIsA("Animator")
			local Offset = Animator and HorseRiderStateController.GetMountOffset(Animator, Clip)
			if Offset then
				State.Mounting = true
				Seat *= CFrame.new(Offset)
			end
		end
		Joint.C0 = Seat
	end
end

return HorseRiderController
