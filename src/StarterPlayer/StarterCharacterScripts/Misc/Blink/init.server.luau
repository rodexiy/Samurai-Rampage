local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Appearance = require(ReplicatedStorage.Shared.Utils.ShapeshiftAppearance)
local RaceTattoos = require(ReplicatedStorage.Shared.Utils.RaceTattoos)
local RaceTraits = require(ReplicatedStorage.Shared.Utils.RaceTraits)

local Character = script:FindFirstAncestorOfClass("Model")
if not Character then
	return
end

local Head = Character:FindFirstChild("Head")
if not Head or not Head:IsA("BasePart") then
	return
end

local Faces = ReplicatedStorage.Assets:FindFirstChild("Faces")
local MaleFaces = Faces and Faces:FindFirstChild("Male")
local Template = MaleFaces and MaleFaces:FindFirstChild("1")
if not Template then
	warn("[Blink] Missing player face template Assets.Faces.Male.1")
	return
end

local FaceHeadFolder = workspace:WaitForChild("FaceHeadFolder")
local FaceHead = Head:Clone() :: BasePart
for _, Child in FaceHead:GetChildren() do
	if Child:IsA("Decal") then
		Child:Destroy()
	end
end
for _, Layer in Template:GetChildren() do
	if Layer:IsA("Decal") then
		Layer:Clone().Parent = FaceHead
	end
end

local function BindEyeColor(Name: string, Attribute: string)
	local Eye = FaceHead:FindFirstChild(Name)
	if not Eye or not Eye:IsA("Decal") then
		return
	end

	local TemplateColor = Eye.Color3

	local function UpdateColor()
		local Color = Appearance.GetAttribute(Character, Attribute) or Appearance.GetAttribute(Character, "EyesColor")
		Eye.Color3 = if typeof(Color) == "Color3" then Color else TemplateColor
	end

	local function UpdateDisguise(Child: Instance)
		if Child.Name == Appearance.Name then
			UpdateColor()
		end
	end

	UpdateColor()
	Character:GetAttributeChangedSignal(Attribute):Connect(UpdateColor)
	Character:GetAttributeChangedSignal("EyesColor"):Connect(UpdateColor)
	Character.ChildAdded:Connect(UpdateDisguise)
	Character.ChildRemoved:Connect(UpdateDisguise)
end

BindEyeColor("EyeR", "RightEyeColor")
BindEyeColor("EyeL", "LeftEyeColor")

local BackEyes = FaceHead:FindFirstChild("BackEyes") :: Decal?
local BackEyesColor = if BackEyes then BackEyes.Color3 else Color3.new(1, 1, 1)
local FaceTattoos: { Decal } = {}

-- Black eyes and face tattoos of the race others see.
local function UpdateRaceFace()
	if BackEyes then
		BackEyes.Color3 = if RaceTraits.GetApparent(Character).BlackEyes then Color3.new() else BackEyesColor
	end

	for _, Tattoo in FaceTattoos do
		Tattoo:Destroy()
	end
	table.clear(FaceTattoos)
	for _, Decal in RaceTattoos.GetDecals(Character, "Head") do
		local Tattoo = Decal:Clone()
		table.insert(FaceTattoos, Tattoo)
		Tattoo.Parent = FaceHead
	end
end

local function UpdateDisguisedFace(Child: Instance)
	if Child.Name == Appearance.Name then
		UpdateRaceFace()
	end
end

UpdateRaceFace()
Character:GetAttributeChangedSignal("Race"):Connect(UpdateRaceFace)
Character:GetAttributeChangedSignal(RaceTattoos.Attribute):Connect(UpdateRaceFace)
Character.ChildAdded:Connect(UpdateDisguisedFace)
Character.ChildRemoved:Connect(UpdateDisguisedFace)

local Weld = Instance.new("WeldConstraint")
Weld.Part0 = Head
Weld.Part1 = FaceHead
Weld.Name = "FaceHeadWeld"
Weld.Parent = FaceHead

Weld:GetPropertyChangedSignal("Enabled"):Connect(function()
	if not Weld.Enabled then
		Weld.Enabled = true
	end
end)

FaceHead.Name = Character.Name .. "FaceHead"
FaceHead:PivotTo(Head:GetPivot())
FaceHead.Anchored = false
FaceHead.Transparency = 1
FaceHead.CanCollide = false
FaceHead.CanQuery = false
FaceHead.CanTouch = false
FaceHead.Massless = true
FaceHead.Size = Head.Size * 1.001

local function RemoveDefaultFace(Child: Instance)
	if Child:IsA("Decal") and Child.Name == "face" then
		Child:Destroy()
	end
end

local DefaultFace = Head:FindFirstChild("face")
if DefaultFace then
	RemoveDefaultFace(DefaultFace)
end
Head.ChildAdded:Connect(RemoveDefaultFace)

Head.Destroying:Once(function()
	FaceHead:Destroy()
end)

-- The humanoid model's renderer ignores the eye decals' UV transforms.
FaceHead:AddTag("PlayerFaceHead")
FaceHead.Parent = FaceHeadFolder
