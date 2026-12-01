local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local WetController = Knit.CreateController({ Name = "WetController" })

local WET_FACE_TEXTURE = "rbxassetid://106705902823057"
local REFRESH_INTERVAL = 0.25

type Visuals = { Effects: { [Model]: Model }, Face: Decal? }

local Templates: { Model } = {}
local Active: { [Model]: Visuals } = {}
local CharacterConnections: { [Model]: RBXScriptConnection } = {}

local function attachEffect(Template: Model, Target: BasePart): Model?
	local Effect = Template:Clone()
	local Root = Effect.PrimaryPart
	if not Root then
		Effect:Destroy()
		return nil
	end

	Effect.Name = "WetEffect"
	Effect:PivotTo(Target.CFrame * Root.CFrame:ToObjectSpace(Effect:GetPivot()))
	for _, Part in Effect:QueryDescendants("BasePart") :: { BasePart } do
		Part.Anchored = false
		Part.Massless = true
		Part.CanCollide = false
		Part.CanTouch = false
		Part.CanQuery = false
	end

	local Weld = Instance.new("WeldConstraint")
	Weld.Part0 = Target
	Weld.Part1 = Root
	Weld.Parent = Root
	Effect.Parent = Target
	return Effect
end

local function getFacePart(Character: Model): BasePart?
	local Head = Character:FindFirstChild("Head")
	if not Head or not Head:IsA("BasePart") then
		return nil
	end

	local Folder = workspace:FindFirstChild("FaceHeadFolder")
	local FaceHead = Folder and Folder:FindFirstChild(Character.Name .. "FaceHead")
	if FaceHead and FaceHead:IsA("BasePart") then
		local Weld = FaceHead:FindFirstChild("FaceHeadWeld")
		if Weld and Weld:IsA("WeldConstraint") and (Weld.Part0 == Head or Weld.Part1 == Head) then
			return FaceHead
		end
	end

	return Head
end

local function clearVisuals(State: Visuals)
	for _, Effect in State.Effects do
		Effect:Destroy()
	end
	table.clear(State.Effects)

	if State.Face then
		State.Face:Destroy()
		State.Face = nil
	end
end

local function refreshVisuals(Character: Model, State: Visuals)
	if not Character:IsDescendantOf(workspace) then
		clearVisuals(State)
		return
	end

	for _, Template in Templates do
		local Target = Character:FindFirstChild(Template.Name)
		local Effect = State.Effects[Template]
		if Effect and (not Target or Effect.Parent ~= Target) then
			Effect:Destroy()
			State.Effects[Template] = nil
		end

		if not State.Effects[Template] and Target and Target:IsA("BasePart") then
			State.Effects[Template] = attachEffect(Template, Target)
		end
	end

	local FacePart = getFacePart(Character)
	if State.Face and (not FacePart or State.Face.Parent ~= FacePart) then
		State.Face:Destroy()
		State.Face = nil
	end
	if FacePart and not State.Face then
		local Decal = Instance.new("Decal")
		Decal.Name = "Wet"
		Decal.Face = Enum.NormalId.Front
		Decal.Texture = WET_FACE_TEXTURE
		Decal.ZIndex = 3
		Decal.Parent = FacePart
		State.Face = Decal
	end
end

local function removeWet(Character: Model)
	local State = Active[Character]
	if State then
		Active[Character] = nil
		clearVisuals(State)
	end
end

local function unbindCharacter(Character: Model)
	local Connection = CharacterConnections[Character]
	if Connection then
		Connection:Disconnect()
		CharacterConnections[Character] = nil
	end

	removeWet(Character)
end

local function bindCharacter(Character: Model)
	if CharacterConnections[Character] then
		return
	end

	local function Update()
		if not Character:GetAttribute("Wet") then
			removeWet(Character)
			return
		end

		local State = Active[Character] or { Effects = {} }
		Active[Character] = State
		refreshVisuals(Character, State)
	end

	CharacterConnections[Character] = Character:GetAttributeChangedSignal("Wet"):Connect(Update)
	Update()
end

local function bindPlayer(Player: Player)
	Player.CharacterAdded:Connect(bindCharacter)
	Player.CharacterRemoving:Connect(unbindCharacter)
	if Player.Character then
		bindCharacter(Player.Character)
	end
end

function WetController.KnitStart()
	local Folder = ReplicatedStorage.Assets.VFX.Weather:FindFirstChild("WetEffect")
	if Folder then
		for _, Template in Folder:GetChildren() do
			if Template:IsA("Model") then
				table.insert(Templates, Template)
			end
		end
	end

	Players.PlayerAdded:Connect(bindPlayer)
	Players.PlayerRemoving:Connect(function(Player: Player)
		if Player.Character then
			unbindCharacter(Player.Character)
		end
	end)
	for _, Player in Players:GetPlayers() do
		bindPlayer(Player)
	end

	local Elapsed = 0
	RunService.Heartbeat:Connect(function(DeltaTime: number)
		if next(Active) == nil then
			return
		end
		Elapsed += DeltaTime
		if Elapsed < REFRESH_INTERVAL then
			return
		end
		Elapsed %= REFRESH_INTERVAL

		-- The face proxy and body parts can finish replicating after the wet state arrives.
		for Character, State in Active do
			refreshVisuals(Character, State)
		end
	end)
end

return WetController
