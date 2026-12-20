-- Select R6 models in ServerStorage.ServerAssets.Mobs.CustomSkins and paste into the Studio Command Bar.
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local RunService = game:GetService("RunService")
local Selection = game:GetService("Selection")
local ServerStorage = game:GetService("ServerStorage")

assert(RunService:IsEdit(), "Execute em modo de edicao.")

local Mobs = ServerStorage.ServerAssets.Mobs
local Template = Mobs.Bandit
local Mounts = { Template["Right Arm"].RightHand, Template.Torso.SheathPart }
local Selected = Selection:Get()

local function EnsureMount(Skin: Model, Source: Motor6D)
	local Limb = Skin[Source.Part0.Name]
	local Part = Skin:FindFirstChild(Source.Part1.Name) :: BasePart?
	local Motor = Limb:FindFirstChild(Source.Name) :: Motor6D?
	if Part or Motor then
		assert(Part and Motor and Motor.Part0 == Limb and Motor.Part1 == Part,
			Skin.Name .. " tem um encaixe incompleto em " .. Source.Name)
		return
	end

	local Mount = Source:Clone()
	local AttachmentPart = Source.Part1:Clone()
	AttachmentPart.CFrame = Limb.CFrame * Mount.C0 * Mount.C1:Inverse()
	AttachmentPart.Parent = Skin
	Mount.Part0 = Limb
	Mount.Part1 = AttachmentPart
	Mount.Parent = Limb
end

local function PrepareSkin(Skin: Model)
	local Humanoid = Skin:FindFirstChildWhichIsA("Humanoid")
	assert(Humanoid and Humanoid.RigType == Enum.HumanoidRigType.R6, Skin.Name .. " precisa ser R6.")
	assert(Skin:GetScale() == Template:GetScale(), Skin.Name .. " precisa da mesma escala do Bandit.")
	Skin.PrimaryPart = Skin[Template.PrimaryPart.Name]

	for _, Source in Mounts do
		EnsureMount(Skin, Source)
	end

	for _, Attribute in { "HitboxType", "HideName", "Loaded" } do
		Skin:SetAttribute(Attribute, Template:GetAttribute(Attribute))
	end
end

assert(#Selected > 0, "Selecione as skins em Mobs.CustomSkins.")
local Recording = assert(ChangeHistoryService:TryBeginRecording("PrepareMobSkins"), "Nao foi possivel iniciar a edicao.")
local Success, Message = pcall(function()
	for _, Skin in Selected do
		assert(Skin:IsA("Model") and Skin.Parent == Mobs.CustomSkins, "Selecione apenas modelos em Mobs.CustomSkins.")
		PrepareSkin(Skin)
	end
end)

ChangeHistoryService:FinishRecording(Recording, if Success then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel)
assert(Success, Message)
print("Skins preparadas:", #Selected)
