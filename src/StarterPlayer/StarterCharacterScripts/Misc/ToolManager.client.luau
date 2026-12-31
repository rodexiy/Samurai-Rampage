local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
Knit.OnStart():await()

local Player = Players.LocalPlayer
local Character = Player.Character or Player.CharacterAdded:Wait()
local Humanoid = Character:WaitForChild("Humanoid") :: Humanoid
Humanoid:WaitForChild("Animator")

local CurrentTool: Tool?
local IdleTrack: AnimationTrack?
local ActivatedConnection: RBXScriptConnection?

local ToolService = Knit.GetService("ToolService")
local AnimationController = Knit.GetController("AnimationController")
local ToolsClient = {}

local function CallToolClientFunction(tool: Tool, Function: string)
	if ToolsClient[tool.Name] and ToolsClient[tool.Name][Function] then
		task.spawn(ToolsClient[tool.Name][Function], Character, tool)
	end
end

local function toolEquipped(tool: Tool)
	local toolType = tool:GetAttribute("Class")
	if toolType == "Skill" and tool:GetAttribute("EquipBeforeUse") then
		CallToolClientFunction(tool, "Equipped")
		return
	end

	local ToolTypes = {
		Usable = function()
			ToolService:ToolInput("Equipped")
		end,

		Skill = function()
			task.defer(function()
				if tool.Parent == Character then
					Humanoid:UnequipTools()
				end
			end)
		end,
	}

	CallToolClientFunction(tool, "Equipped")

	if ToolTypes[toolType] then
		ToolTypes[toolType]()
	end

	if
		not tool:GetAttribute("CanBeEquippedWithWeapon")
		and Character:GetAttribute("WeaponEquipped")
		and toolType ~= "Skill"
	then
		Character:SetAttribute("CallUnequipWeaponClient", true)
		task.defer(function()
			Character:SetAttribute("CallUnequipWeaponClient", false)
		end)
	end

	local Animations = tool:FindFirstChild("Animations")
	local Idle = Animations and Animations:FindFirstChild("Idle")
	local Animation = if Idle and Idle:IsA("Animation") then Idle else ReplicatedStorage.Assets.Animations.Tools.DefaultIdle
	local Track = AnimationController:PlayAnimation(Character, Animation)
	if Track then
		Track.Looped = true
		Track.Name = "TOOL_IDLE"
		IdleTrack = Track
	end
end

local function ToolUnequipped(tool: Tool)
	local toolType = tool:GetAttribute("Class")
	local ToolTypes = {
		Usable = function()
			ToolService:ToolInput("Unequipped")
		end,

		Skill = function() end,

		Equipable = function() end,
	}

	CallToolClientFunction(tool, "Unequipped")

	if ToolTypes[toolType] then
		ToolTypes[toolType]()
	end

end

local function toolActivated(tool: Tool)
	local toolType = tool:GetAttribute("Class")

	local ToolTypes = {
		Usable = function()
			ToolService:ToolInput("Activated")
		end,

		Equipable = function()
			-- InventoryService:EquipItem()
		end,

		Artifact = function()
			ToolService:ToolInput("Activated")
		end,
	}

	CallToolClientFunction(tool, "Activated")

	if ToolTypes[toolType] then
		ToolTypes[toolType]()
	end
end

local function unbindTool(tool: Tool)
	if CurrentTool ~= tool then
		return
	end
	CurrentTool = nil
	if ActivatedConnection then
		ActivatedConnection:Disconnect()
		ActivatedConnection = nil
	end
	if IdleTrack then
		IdleTrack:Stop()
		IdleTrack:Destroy()
		IdleTrack = nil
	end
	ToolUnequipped(tool)
end

local function bindTool(tool: Tool)
	if CurrentTool == tool or tool.Parent ~= Character then
		return
	end
	if CurrentTool then
		unbindTool(CurrentTool)
	end

	CurrentTool = tool
	ActivatedConnection = tool.Activated:Connect(function()
		toolActivated(tool)
	end)
	toolEquipped(tool)
end

for _, ToolModule in ReplicatedStorage.Shared.ToolClient:GetChildren() do
	ToolsClient[ToolModule.Name] = require(ReplicatedStorage.Shared.ToolClient[ToolModule.Name])
end

Character.ChildAdded:Connect(function(child)
	if not child:IsA("Tool") then
		return
	end

	bindTool(child)
end)

Character.ChildRemoved:Connect(function(child)
	if not child:IsA("Tool") then
		return
	end
	unbindTool(child)
end)

local Equipped = Character:FindFirstChildWhichIsA("Tool")
if Equipped then
	bindTool(Equipped)
end
