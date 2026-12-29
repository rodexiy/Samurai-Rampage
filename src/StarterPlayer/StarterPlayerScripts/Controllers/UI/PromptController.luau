local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Collector = require(ReplicatedStorage.Shared.Collector)
local Knit = require(ReplicatedStorage.Packages.Knit)
local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)
local RaceTraits = require(ReplicatedStorage.Shared.Utils.RaceTraits)

local PromptController = Knit.CreateController({ Name = "PromptController" })

local Player = Players.LocalPlayer
local RARITY_COLORS = {
	Common = { Primary = Color3.fromRGB(238, 242, 247), Secondary = Color3.fromRGB(142, 154, 170) },
	Uncommon = { Primary = Color3.fromRGB(105, 255, 137), Secondary = Color3.fromRGB(23, 179, 93) },
	Rare = { Primary = Color3.fromRGB(86, 226, 255), Secondary = Color3.fromRGB(31, 111, 255) },
	Epic = { Primary = Color3.fromRGB(218, 147, 255), Secondary = Color3.fromRGB(128, 46, 255) },
	Legendary = { Primary = Color3.fromRGB(255, 224, 102), Secondary = Color3.fromRGB(255, 92, 46) },
}

-- Where the action goes when there is no object name under it.
local CENTERED_ACTION = UDim2.fromScale(0.35, 0.5)

type PromptColors = { Primary: Color3, Secondary: Color3 }
-- Something without a ProximityPrompt that touch players can tap, since they have no key for it.
type TapPrompt = { Target: BasePart, Action: string, Activated: () -> () }

local function GetTarget(Prompt: ProximityPrompt): (BasePart | Attachment)?
	local Parent = Prompt.Parent
	if not Parent then
		return nil
	end

	if Parent:IsA("BasePart") or Parent:IsA("Attachment") then
		return Parent
	end

	if Parent:IsA("Model") then
		return Parent.PrimaryPart or Parent:FindFirstChildWhichIsA("BasePart", true)
	end

	return Parent:FindFirstAncestorWhichIsA("BasePart")
end

local Glyphs
local VisiblePrompt: ProximityPrompt?
local VisibleBillboard: BillboardGui?
local OfferedTap: TapPrompt?
local RefreshPrompt: ((Fade: boolean?) -> ())?

function PromptController:CapturesGamepadKey(Key: Enum.KeyCode): boolean
	local Prompt = VisiblePrompt
	return Prompt ~= nil and VisibleBillboard ~= nil and VisibleBillboard.Enabled
		and ProximityPromptService.Enabled and not Player:GetAttribute("InDialog")
		and Prompt.Enabled and Prompt.GamepadKeyCode == Key and Prompt:IsDescendantOf(workspace)
		and LayerUtil.CanLocalPlayerSee(Prompt)
end

-- Shows a button over Target that calls Activated when tapped, on touch only. Any proximity prompt in
-- reach is shown instead of it. Without a Target, the button goes away.
function PromptController:SetTapPrompt(Target: BasePart?, Action: string?, Activated: (() -> ())?)
	OfferedTap = if Target and Action and Activated
		then { Target = Target, Action = Action, Activated = Activated }
		else nil
	if RefreshPrompt then
		RefreshPrompt(true)
	end
end

-- Draws what to press: the same key icons as the control hints, the key's name when it has no icon, or a
-- hand on touch.
local function DrawInput(Badge: Frame, Prompt: ProximityPrompt?)
	local Icon = Badge:FindFirstChild("Icon") :: ImageLabel
	local KeyLabel = Badge:FindFirstChild("Key") :: TextLabel
	local Tap = Badge:FindFirstChild("Tap") :: ImageLabel
	local Device = Glyphs:GetDevice()
	local Touch = Device == "Touch" or not Prompt
	Tap.Visible = Touch
	if Touch or not Prompt then
		Icon.Visible = false
		KeyLabel.Visible = false
		return
	end

	local Key = if Device == "Gamepad" then Prompt.GamepadKeyCode else Prompt.KeyboardKeyCode
	Icon.Visible = Glyphs:Apply(Icon, Key, "Outline")
	KeyLabel.Visible = not Icon.Visible
	KeyLabel.Text = Glyphs:GetKeyText(Key)
end

local function UseCustomStyle(InstanceToCheck: Instance)
	if InstanceToCheck:IsA("ProximityPrompt") and InstanceToCheck.Style ~= Enum.ProximityPromptStyle.Custom then
		InstanceToCheck.Style = Enum.ProximityPromptStyle.Custom
	end
end

local function CreateHighlight(Adornee: Instance, Colors: PromptColors): Highlight
	local Effect = Instance.new("Highlight")
	Effect.Name = "PromptHighlight"
	Effect.Adornee = Adornee
	Effect.DepthMode = Enum.HighlightDepthMode.Occluded
	Effect.FillTransparency = 0.96
	Effect.OutlineColor = Colors.Primary
	Effect.FillColor = Colors.Secondary
	Effect.OutlineTransparency = 0.65
	Effect.Parent = Adornee
	return Effect
end

local function FadeHighlight(Effect: Highlight)
	local Tween = TweenService:Create(Effect, TweenInfo.new(0.25), { FillTransparency = 1, OutlineTransparency = 1 })
	Tween.Completed:Once(function()
		Effect:Destroy()
	end)
	Tween:Play()
end

function PromptController.KnitStart()
	Glyphs = Knit.GetController("InputGlyphController")
	local PlayerGui = Player:WaitForChild("PlayerGui")
	local Template = ReplicatedStorage.Assets.Billboards:WaitForChild("InteractionPrompt") :: BillboardGui
	local Billboard = Template:Clone()
	local Button = Billboard.Button :: ImageButton
	local Badge = Button.Badge :: Frame
	local ActionLabel = Button.Interaction :: TextLabel
	local ObjectLabel = Button.Object :: TextLabel
	local DefaultObjectColor = ObjectLabel.TextColor3
	local DefaultActionPosition = ActionLabel.Position
	Billboard.Enabled = false
	Billboard.ResetOnSpawn = false
	Billboard.Parent = PlayerGui
	VisibleBillboard = Billboard

	local ShownPrompts: { ProximityPrompt } = {}
	local CurrentPrompt: ProximityPrompt? = nil
	local CurrentTap: TapPrompt? = nil
	local HeldInput: InputObject? = nil
	local PromptHighlight: Highlight? = nil
	local ActiveConnections = Collector.new()

	local function StopHold()
		local Prompt = CurrentPrompt
		if HeldInput and Prompt and Prompt.Parent then
			Prompt:InputHoldEnd()
		end
		HeldInput = nil
	end

	local function HidePrompt(Fade: boolean?)
		ActiveConnections:DisconnectAll()
		StopHold()
		CurrentPrompt = nil
		CurrentTap = nil
		VisiblePrompt = nil
		Billboard.Enabled = false
		Billboard.Adornee = nil

		local Highlight = PromptHighlight
		PromptHighlight = nil
		if Highlight then
			if Fade and Highlight.Parent then
				FadeHighlight(Highlight)
			else
				Highlight:Destroy()
			end
		end
	end

	local function SetText(Action: string, Object: string)
		ActionLabel.Text = string.upper(Action)
		ActionLabel.Position = if Object ~= "" then DefaultActionPosition else CENTERED_ACTION
		ObjectLabel.Text = Object
		ObjectLabel.Visible = Object ~= ""
	end

	local function ShowTap(Tap: TapPrompt)
		CurrentTap = Tap
		SetText(Tap.Action, "")
		DrawInput(Badge)
		Billboard.Adornee = Tap.Target
		Billboard.Enabled = true
	end

	-- The action, with the price the player's race pays when it names one.
	local function GetActionText(Prompt: ProximityPrompt): string
		local Action = if Prompt.ActionText ~= "" then Prompt.ActionText else "Interact"
		local Price = tonumber(Prompt:GetAttribute("Price"))
		if not Price then
			return Action
		end

		local Charged = tostring(RaceTraits.GetPrice(Player.Character, Price))
		return (Action:gsub(`%f[%d]{Price}%f[%D]`, Charged))
	end

	local function ShowPrompt(Prompt: ProximityPrompt, Target: BasePart | Attachment)
		local function UpdateText()
			local DisplayName = Prompt:GetAttribute("DisplayName") or Prompt.ObjectText
			local FallbackName = Prompt.Parent and Prompt.Parent.Name or ""
			local ObjectName = if typeof(DisplayName) == "string" and DisplayName ~= "" then DisplayName else FallbackName
			SetText(
				GetActionText(Prompt),
				if Prompt:GetAttribute("HideObjectName") == true then "" else ObjectName
			)
			DrawInput(Badge, Prompt)
		end

		CurrentPrompt = Prompt
		VisiblePrompt = Prompt
		UpdateText()
		for _, Property in { "ActionText", "ObjectText", "KeyboardKeyCode", "GamepadKeyCode" } do
			ActiveConnections:Add(Prompt:GetPropertyChangedSignal(Property):Connect(UpdateText))
		end
		ActiveConnections:Add(Prompt:GetAttributeChangedSignal("DisplayName"):Connect(UpdateText))
		ActiveConnections:Add(Glyphs.Changed:Connect(UpdateText))

		local Rarity = Prompt:GetAttribute("Rarity")
		local RarityColor = RARITY_COLORS[Rarity]
		local Colors = RarityColor or RARITY_COLORS.Common
		ObjectLabel.TextColor3 = if RarityColor then RarityColor.Primary else DefaultObjectColor
		Billboard.Adornee = Target
		Billboard.Enabled = true

		local Adornee = if Target:IsA("Attachment") then Target:FindFirstAncestorWhichIsA("BasePart") else Prompt.Parent
		if Adornee then
			PromptHighlight = CreateHighlight(Adornee, Colors)
		end
	end

	local function Refresh(Fade: boolean?)
		if ProximityPromptService.Enabled and not Player:GetAttribute("InDialog") then
			for Index = #ShownPrompts, 1, -1 do
				local Prompt = ShownPrompts[Index]
				local Target = GetTarget(Prompt)
				if Target and Prompt.Enabled and Prompt:IsDescendantOf(workspace) and LayerUtil.CanLocalPlayerSee(Prompt) then
					if Prompt ~= CurrentPrompt or Target ~= Billboard.Adornee then
						HidePrompt()
						ShowPrompt(Prompt, Target)
					end
					return
				end
			end

			local Tap = OfferedTap
			if Tap and Glyphs:GetDevice() == "Touch" and Tap.Target:IsDescendantOf(workspace) then
				if Tap ~= CurrentTap then
					HidePrompt(Fade)
					ShowTap(Tap)
				end
				return
			end
		end

		HidePrompt(Fade)
	end
	RefreshPrompt = Refresh

	local function RemoveShownPrompt(Prompt: ProximityPrompt)
		local Index = table.find(ShownPrompts, Prompt)
		if Index then
			table.remove(ShownPrompts, Index)
		end
	end

	Button.InputBegan:Connect(function(Input: InputObject)
		local Prompt = CurrentPrompt
		if not Prompt or HeldInput or not Billboard.Enabled or not Prompt.Enabled or not LayerUtil.CanLocalPlayerSee(Prompt) then
			return
		end

		if Input.UserInputType == Enum.UserInputType.MouseButton1 or Input.UserInputType == Enum.UserInputType.Touch then
			HeldInput = Input
			Prompt:InputHoldBegin()
		end
	end)
	Button.Activated:Connect(function()
		if CurrentTap and Billboard.Enabled then
			CurrentTap.Activated()
		end
	end)
	UserInputService.InputEnded:Connect(function(Input: InputObject)
		if Input == HeldInput then
			StopHold()
		end
	end)

	ProximityPromptService.PromptShown:Connect(function(Prompt: ProximityPrompt)
		RemoveShownPrompt(Prompt)
		table.insert(ShownPrompts, Prompt)
		Refresh()
	end)
	ProximityPromptService.PromptHidden:Connect(function(Prompt: ProximityPrompt)
		RemoveShownPrompt(Prompt)
		Refresh(true)
	end)
	ProximityPromptService:GetPropertyChangedSignal("Enabled"):Connect(function()
		if not ProximityPromptService.Enabled then
			table.clear(ShownPrompts)
		end
		Refresh()
	end)
	Player:GetAttributeChangedSignal("InDialog"):Connect(function()
		Refresh()
	end)
	Glyphs.Changed:Connect(function()
		Refresh()
	end)
	Player.CharacterRemoving:Connect(function()
		table.clear(ShownPrompts)
		HidePrompt()
	end)

	workspace.DescendantAdded:Connect(UseCustomStyle)
	for _, Prompt in workspace:QueryDescendants("ProximityPrompt") do
		UseCustomStyle(Prompt)
	end
end

return PromptController
