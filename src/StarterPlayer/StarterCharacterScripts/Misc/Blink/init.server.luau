local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Appearance = require(ReplicatedStorage.Shared.Utils.ShapeshiftAppearance)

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

local FaceHeadFolder = workspace:FindFirstChild("FaceHeadFolder")
if not FaceHeadFolder then
	FaceHeadFolder = Instance.new("Model")
	FaceHeadFolder.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	FaceHeadFolder.Name = "FaceHeadFolder"
	FaceHeadFolder.Parent = workspace
end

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
FaceHead.Transparency = 1
FaceHead.CanCollide = false
FaceHead.CanQuery = false
FaceHead.CanTouch = false
FaceHead.Size = Head.Size * 1.001

local Mask = FaceHead:FindFirstChild("Mask")
if Mask and Mask:IsA("Decal") then
	Mask.Color3 = Head.Color
	Head:GetPropertyChangedSignal("Color"):Connect(function()
		Mask.Color3 = Head.Color
	end)
end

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

FaceHead:AddTag("PlayerFaceHead")
FaceHead.Parent = FaceHeadFolder
Character.Destroying:Connect(function()
	FaceHead:Destroy()
end)
