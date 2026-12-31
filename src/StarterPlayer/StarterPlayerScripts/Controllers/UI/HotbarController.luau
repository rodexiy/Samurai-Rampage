local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Knit = require(ReplicatedStorage.Packages.Knit)
local InventoryHotbarSlots = require(ReplicatedStorage.Shared.Utils.InventoryHotbarSlots)
local Water = require(ReplicatedStorage.Shared.Utils.Water)
local Items = require(ReplicatedStorage.Shared.Index.Items)
local InputMode = require(ReplicatedStorage.Shared.InputMode)
local ControlBindings = require(ReplicatedStorage.Shared.ControlBindings)
local LayerQuery = require(ReplicatedStorage.Shared.Utils.LayerQuery)

type HotbarSlot = {
	Button: ImageButton,
	ItemName: TextLabel,
	Index: TextLabel,
	Amount: TextLabel,
	Cooldown: Frame,
	Trim: ImageLabel?,
	Stroke: UIStroke?,
	TextColor: Color3,
	IndexColor: Color3,
	TrimColor: Color3?,
	StrokeColor: Color3?,
	Tool: Tool?,
	Character: Model?,
	Connections: { RBXScriptConnection },
}

local HotbarController = Knit.CreateController({
	Name = "HotbarController",
})
local Updated = Instance.new("BindableEvent")
HotbarController.Updated = Updated.Event

local InventoryService
local SkillService
local AnimationController
local InventoryController
local MenuController
local InventoryDragController
local KeybindController
local ControlHintsController

local Player = Players.LocalPlayer
local PlayerGui: PlayerGui
local Hud: ScreenGui
local Hotbar: ScreenGui
local Background: Frame
local InventoryGui: ScreenGui?
local Slots: { [number]: HotbarSlot } = {}
local MenusHidingHotbar: { [ScreenGui]: boolean } = {}

local SkillTreeController

local EquipDebounce = false
local SelectedSlot: number?
local Ghosts = false
local DialogHidden = false
local InventoryModalHidden = false
local TutorialHidden = false
local SelectionHighlight = false
local RefreshQueued = false
local PendingHotbarItem: string? = nil
local AssigningSlots: { [number]: boolean } = {}

type QuickCharge = {
	Id: number, Slot: number, Tool: Tool, Character: Model, Input: InputObject?,
	Aim: RBXScriptConnection?, Timer: thread?, Look: AlignOrientation?, Lock: AlignPosition?,
}
local Charge: QuickCharge?
local ArmedSlot: number?
local ArmedGamepad: Enum.UserInputType?
local ArmedTool: Tool?
local NextChargeId = 0

local Character = Player.Character
local KeysDisplay = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.Seven] = 7,
	[Enum.KeyCode.Eight] = 8,
	[Enum.KeyCode.Nine] = 9,
	[Enum.KeyCode.Zero] = 0,
}

local EquippedColor = Color3.fromRGB(242, 196, 119)

local function IsQuickSkill(Tool: Tool): boolean
	return Tool:GetAttribute("Class") == "Skill" and Tool:GetAttribute("EquipBeforeUse") ~= true
end

function HotbarController:HotbarEnabledBooleans(): (boolean, boolean)
	local Menu = PlayerGui and PlayerGui:FindFirstChild("Menu")
	local SkillTree = Menu and Menu:FindFirstChild("SkillTree") :: ScreenGui?

	return InventoryController:IsOpen() or self:IsSelectingSlot() or (SkillTree ~= nil and SkillTree.Enabled),
		self:IsSelectingSlot()
end

function HotbarController:IsSelectingSlot(): boolean
	return PendingHotbarItem ~= nil
end

function HotbarController:UpdateVisibility()
	local InventoryOpen = InventoryController:IsOpen()
	local StatsOpen = InventoryOpen and InventoryController:GetCurrentTab() == "Stats"
	local ConsoleHidden = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
		and not InventoryOpen and not self:IsSelectingSlot()
	local MenuHidden = false
	for Menu in MenusHidingHotbar do
		if Menu.Enabled then
			MenuHidden = true
			break
		end
	end
	local GameplayHidden = TutorialHidden or DialogHidden or ConsoleHidden or MenuHidden
	if TutorialHidden or DialogHidden or MenuHidden or InventoryOpen or InventoryModalHidden then
		self:CancelQuickSkill()
	end

	if Background and Hotbar then
		local Parent = if InventoryOpen and InventoryGui then InventoryGui else Hotbar
		if Background.Parent ~= Parent then
			Background.Parent = Parent
		end
		Background.Visible = not GameplayHidden and not InventoryModalHidden and not StatsOpen
	end

	if Hotbar then
		Hotbar.Enabled = not GameplayHidden and not InventoryOpen
	end
end

function HotbarController:SetTutorialHidden(Hidden: boolean)
	if TutorialHidden ~= Hidden then
		TutorialHidden = Hidden
		self:UpdateVisibility()
	end
end

function HotbarController:HideWhileMenuOpen(Menu: ScreenGui)
	if MenusHidingHotbar[Menu] then
		return
	end

	MenusHidingHotbar[Menu] = true
	Menu:GetPropertyChangedSignal("Enabled"):Connect(function()
		self:UpdateVisibility()
	end)
	Menu.Destroying:Connect(function()
		MenusHidingHotbar[Menu] = nil
		self:UpdateVisibility()
	end)
	self:UpdateVisibility()
end

function HotbarController:SetInventoryModalHidden(Hidden: boolean)
	InventoryModalHidden = Hidden
	self:UpdateVisibility()
end

function HotbarController:ConfigureInventory(Gui: ScreenGui)
	InventoryGui = Gui
	self:UpdateVisibility()
end

function HotbarController:GetSlotAtPoint(Point: Vector2): (number?, ImageButton?)
	if not InventoryController:IsOpen() or DialogHidden or not Background or not Background.Visible then
		return nil, nil
	end

	for Index, Slot in Slots do
		local Button = Slot.Button
		local Position, Size = Button.AbsolutePosition, Button.AbsoluteSize
		if
			Button.Visible
			and Point.X >= Position.X
			and Point.Y >= Position.Y
			and Point.X < Position.X + Size.X
			and Point.Y < Position.Y + Size.Y
		then
			return Index, Button
		end
	end

	return nil, nil
end

function HotbarController:GetSlotButtons(): { [number]: ImageButton }
	local Buttons: { [number]: ImageButton } = {}
	if InventoryController:IsOpen() and not DialogHidden and Background and Background.Visible then
		for Index, Slot in Slots do
			if Slot.Button.Visible then
				Buttons[Index] = Slot.Button
			end
		end
	end

	return Buttons
end

function HotbarController:CanAssignItem(Item: { [string]: any }, Index: number): boolean
	local Tool = self:GetToolInHotbarIndex(Index)
	return InventoryHotbarSlots.IsValidIndex(Index)
		and InventoryHotbarSlots.Accepts(Item)
		and (not Tool or Tool:GetAttribute("Class") ~= "Artifact")
		and InventoryController:CanAssignKata(Item, Index)
end

function HotbarController:CanMoveSlot(SourceIndex: number, Index: number, ItemName: string): boolean
	if not InventoryHotbarSlots.IsValidIndex(SourceIndex) or not InventoryHotbarSlots.IsValidIndex(Index) then
		return false
	end

	local Tool = self:GetToolInHotbarIndex(SourceIndex)
	return Tool ~= nil and (Tool:GetAttribute("Id") or Tool.Name) == ItemName
end

function HotbarController:CancelSlotSelection()
	if not PendingHotbarItem then
		return
	end

	PendingHotbarItem = nil
	MenuController:SetHudFocus(false)
	self:LoadHotbar(self:HotbarEnabledBooleans())
	self:UpdateVisibility()
end

function HotbarController:BeginSlotSelection(ItemName: string)
	if DialogHidden or not Hotbar then
		return
	end

	MenuController:CloseAllMenus()
	PendingHotbarItem = ItemName
	MenuController:SetHudFocus(true, Hotbar)
	self:LoadHotbar(true, true)
	self:UpdateVisibility()
end

function HotbarController:ConfirmSlotSelection(Index: number)
	local ItemName = PendingHotbarItem
	if not ItemName or Index < 0 or Index > 9 or Index % 1 ~= 0 then
		return
	end

	self:CancelSlotSelection()
	InventoryService:EquipToHotbar(ItemName, Index)
end

function HotbarController:SetDialogHidden(Hidden: boolean)
	DialogHidden = Hidden

	if Hidden then
		self:CancelSlotSelection()
	end

	self:UpdateVisibility()
end

function HotbarController:GetToolInHotbarIndex(Index: number?): Tool?
	if Index == nil then
		return nil
	end

	for _, Tool: Tool in Player.Backpack:GetChildren() do
		if Tool:IsA("Tool") and Tool:GetAttribute("HotbarIndex") == Index then
			return Tool
		end
	end
	if not Character then
		return nil
	end

	local Tool = Character:FindFirstChildWhichIsA("Tool")
	if Tool and Tool:GetAttribute("HotbarIndex") == Index then
		return Tool
	end

	return nil
end

local CooldownTweens: { [Frame]: Tween } = {}

function HotbarController:CreateSlots()
	local Template = Background:WaitForChild("HotbarTemplate") :: ImageButton
	Template.Visible = false

	for Order = 1, 10 do
		local Index = Order % 10
		local Button = Template:Clone()
		Button.Name = tostring(Index)
		Button.LayoutOrder = Order
		Button.Size = UDim2.fromScale(1, 1)
		Button:SetAttribute("EquipmentSlot", nil)
		Button:SetAttribute("HotbarIndex", Index)
		Button.Visible = false

		local NameLabel = Button:WaitForChild("ItemName") :: TextLabel
		local IndexLabel = Button:WaitForChild("HotbarIndex") :: TextLabel
		local AmountLabel = Button:WaitForChild("ItemAmount") :: TextLabel
		local Cooldown = Button:WaitForChild("Cooldown") :: Frame
		local Trim = Button:FindFirstChild("Trim") :: ImageLabel?
		local Stroke = Button:FindFirstChildWhichIsA("UIStroke")
		Cooldown.Visible = false
		Cooldown.Size = UDim2.fromScale(1, 0)
		IndexLabel.Text = tostring(Index)
		NameLabel.Text = ""
		AmountLabel.Text = ""

		Slots[Index] = {
			Button = Button,
			ItemName = NameLabel,
			Index = IndexLabel,
			Amount = AmountLabel,
			Cooldown = Cooldown,
			Trim = Trim,
			Stroke = Stroke,
			TextColor = NameLabel.TextColor3,
			IndexColor = IndexLabel.TextColor3,
			TrimColor = if Trim then Trim.ImageColor3 else nil,
			StrokeColor = if Stroke then Stroke.Color else nil,
			Connections = {},
		}
		Button.Parent = Background
	end
end

local function ClearCooldown(Slot: HotbarSlot)
	local Cooldown = Slot.Cooldown
	local Tween = CooldownTweens[Cooldown]
	if Tween then
		CooldownTweens[Cooldown] = nil
		Tween:Cancel()
	end

	Cooldown:SetAttribute("TweeningEndTickOf", nil)
	Cooldown:SetAttribute("EndTick", nil)
	Cooldown.Visible = false
	Cooldown.Size = UDim2.fromScale(1, 0)
end

function HotbarController:ClearHotbar()
	for _, Slot in Slots do
		for _, Connection in Slot.Connections do
			Connection:Disconnect()
		end
		table.clear(Slot.Connections)
		Slot.Tool = nil
		Slot.Character = nil
		ClearCooldown(Slot)

		Slot.Button:SetAttribute("ItemName", nil)
		Slot.Button.Visible = false
		Slot.ItemName.Text = ""
		Slot.Amount.Text = ""
		Slot.Amount.Visible = false
		Slot.Index.TextColor3 = Slot.IndexColor
		Slot.ItemName.TextColor3 = Slot.TextColor
		if Slot.Trim and Slot.TrimColor then
			Slot.Trim.ImageColor3 = Slot.TrimColor
		end
		if Slot.Stroke and Slot.StrokeColor then
			Slot.Stroke.Color = Slot.StrokeColor
		end
	end
end

function HotbarController:QueueRefresh()
	if RefreshQueued then
		return
	end

	RefreshQueued = true
	task.defer(function()
		RefreshQueued = false
		self:LoadHotbar(self:HotbarEnabledBooleans())
	end)
end

function HotbarController:UpdateCooldown(Slot: HotbarSlot, Tool: Tool)
	local EndTick = if Character then Character:GetAttribute(Tool.Name .. "DebounceEndTick") else nil
	local Duration = if typeof(EndTick) == "number" then EndTick - workspace:GetServerTimeNow() else 0
	if Duration <= 0 then
		ClearCooldown(Slot)
		return
	end

	local Cooldown = Slot.Cooldown
	if
		CooldownTweens[Cooldown]
		and Cooldown:GetAttribute("EndTick") == EndTick
		and Cooldown:GetAttribute("TweeningEndTickOf") == Tool.Name
	then
		return
	end

	ClearCooldown(Slot)
	Cooldown.Visible = true
	Cooldown.Size = UDim2.fromScale(1, 1)
	Cooldown:SetAttribute("TweeningEndTickOf", Tool.Name)
	Cooldown:SetAttribute("EndTick", EndTick)

	local Tween = TweenService:Create(Cooldown, TweenInfo.new(Duration, Enum.EasingStyle.Linear), {
		Size = UDim2.fromScale(1, 0),
	})
	CooldownTweens[Cooldown] = Tween
	Tween.Completed:Once(function(State: Enum.PlaybackState)
		if State == Enum.PlaybackState.Completed and CooldownTweens[Cooldown] == Tween then
			CooldownTweens[Cooldown] = nil
			Cooldown.Visible = false
			Cooldown:SetAttribute("TweeningEndTickOf", nil)
			Cooldown:SetAttribute("EndTick", nil)
		end
	end)
	Tween:Play()
end

function HotbarController:UpdateSlot(Index: number, Tool: Tool?)
	local Slot = Slots[Index]
	if Slot.Tool ~= Tool or Slot.Character ~= Character then
		for _, Connection in Slot.Connections do
			Connection:Disconnect()
		end
		table.clear(Slot.Connections)
		ClearCooldown(Slot)
		Slot.Tool = Tool
		Slot.Character = Character

		if Tool then
			for _, Attribute in { "Stack", "DisplayName" } do
				table.insert(
					Slot.Connections,
					Tool:GetAttributeChangedSignal(Attribute):Connect(function()
						self:UpdateSlot(Index, Tool)
					end)
				)
			end
			table.insert(
				Slot.Connections,
				Tool:GetAttributeChangedSignal("HotbarIndex"):Connect(function()
					self:QueueRefresh()
				end)
			)
			if Character then
				table.insert(
					Slot.Connections,
					Character:GetAttributeChangedSignal(Tool.Name .. "DebounceEndTick"):Connect(function()
						self:UpdateCooldown(Slot, Tool)
					end)
				)
			end
			self:UpdateCooldown(Slot, Tool)
		end
	end

	local Visible = Tool ~= nil or Ghosts
	local Name = if Tool then Tool:GetAttribute("DisplayName") or Tool.Name else ""
	local Amount = if Tool then Tool:GetAttribute("Stack") else nil
	local AmountVisible = typeof(Amount) == "number" and Amount > 1
	local AmountText = if AmountVisible then "x" .. tostring(Amount) else ""
	local Equipped = Tool ~= nil and Tool.Parent == Character
	local TextColor = if Equipped then EquippedColor else Slot.TextColor
	local IndexColor = if Equipped or SelectionHighlight then EquippedColor else Slot.IndexColor
	local TrimColor = if Equipped then EquippedColor else Slot.TrimColor
	if Slot.Button.Visible ~= Visible then
		Slot.Button.Visible = Visible
	end
	if Slot.Button:GetAttribute("ItemName") ~= (Tool and Tool.Name) then
		Slot.Button:SetAttribute("ItemName", Tool and Tool.Name)
	end
	if Slot.ItemName.Text ~= Name then
		Slot.ItemName.Text = Name
	end
	if Slot.Amount.Visible ~= AmountVisible then
		Slot.Amount.Visible = AmountVisible
	end
	if Slot.Amount.Text ~= AmountText then
		Slot.Amount.Text = AmountText
	end
	if Slot.ItemName.TextColor3 ~= TextColor then
		Slot.ItemName.TextColor3 = TextColor
	end
	if Slot.Index.TextColor3 ~= IndexColor then
		Slot.Index.TextColor3 = IndexColor
	end
	if Slot.Trim and TrimColor and Slot.Trim.ImageColor3 ~= TrimColor then
		Slot.Trim.ImageColor3 = TrimColor
	end
	if Slot.Stroke and Slot.StrokeColor then
		local Color = if Equipped then EquippedColor else Slot.StrokeColor
		if Slot.Stroke.Color ~= Color then
			InventoryDragController:SetSlotStrokeColor(Slot.Button, Color)
		end
	end
	Updated:Fire(Index)
end

function HotbarController:LoadHotbar(ShowEmpty: boolean, Selected: boolean?)
	if not Background then
		return
	end

	Ghosts = ShowEmpty or InventoryController:IsOpen()
	SelectionHighlight = Selected == true
	local ByIndex: { [number]: Tool } = {}
	for _, Tool in Player.Backpack:GetChildren() do
		local Index = Tool:GetAttribute("HotbarIndex")
		if Tool:IsA("Tool") and InventoryHotbarSlots.IsValidIndex(Index) then
			ByIndex[Index] = Tool
		end
	end

	local EquippedTool = if Character then Character:FindFirstChildWhichIsA("Tool") else nil
	SelectedSlot = if EquippedTool then EquippedTool:GetAttribute("HotbarIndex") else nil
	if EquippedTool and InventoryHotbarSlots.IsValidIndex(SelectedSlot) then
		ByIndex[SelectedSlot] = EquippedTool
	end
	for Index in Slots do
		self:UpdateSlot(Index, ByIndex[Index])
	end

	self:UpdateVisibility()
	if InventoryDragController:IsDragging() then
		InventoryDragController:RefreshDropHighlights()
	end
end

function HotbarController:HandleEquip()
	if not Character or Character:GetAttribute("Downed") or Character:GetAttribute("RealmEditing")
		or Water.BlocksActions(Character) or Player:GetAttribute("InIntroCutscene") then
		return
	end

	local Tool = HotbarController:GetToolInHotbarIndex(SelectedSlot)
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	if not Humanoid then
		return
	end

	if Tool then
		if Tool.Parent ~= Player.Character then
			Humanoid:EquipTool(Tool)
			Tool.Parent = Player.Character
		else
			Humanoid:UnequipTools()
			if Tool.Parent ~= nil then
				Tool.Parent = Player.Backpack
			end
		end
	else
		Humanoid:UnequipTools()
		if Tool and Tool.Parent ~= nil then
			Tool.Parent = Player.Backpack
		end
	end

	HotbarController:LoadHotbar(HotbarController:HotbarEnabledBooleans())
end

function HotbarController:SelectConsoleSlot(Index: number?, Gamepad: Enum.UserInputType?)
	if not Character or Character:GetAttribute("Downed") or Character:GetAttribute("RealmEditing")
		or Water.BlocksActions(Character) or Player:GetAttribute("InIntroCutscene")
		or DialogHidden or Player:GetAttribute("InDialog") or InventoryController:IsOpen() then
		return
	end

	self:CancelQuickSkill()
	local Tool = self:GetToolInHotbarIndex(Index)
	if Tool and IsQuickSkill(Tool) then
		local Data = Items[Tool.Name]
		if Data and Data.FireOnRelease and Gamepad then
			ArmedSlot, ArmedGamepad, ArmedTool = Index, Gamepad, Tool
			self:RefreshQuickSkillHint()
			ContextActionService:BindActionAtPriority("CancelChargedSkill", function(_, State: Enum.UserInputState, Input: InputObject)
				if State == Enum.UserInputState.Begin and Input.UserInputType == ArmedGamepad then
					self:CancelQuickSkill()
					return Enum.ContextActionResult.Sink
				end
				return Enum.ContextActionResult.Pass
			end, false, Enum.ContextActionPriority.High.Value + 11, Enum.KeyCode.ButtonB)
		else
			self.OnKeyPress(Index, Enum.UserInputState.Begin)
		end
		return
	end

	if Tool and Tool.Parent == Character then
		return
	end

	SelectedSlot = if Tool then Index else nil
	self:HandleEquip()
end

function HotbarController:GetToolByNameFromPlayer(ToolName: string): Tool?
	for _, Tool: Tool in Player.Backpack:GetChildren() do
		if Tool:IsA("Tool") and Tool.Name == ToolName then
			return Tool
		end
	end

	local Tool = if Character then Character:FindFirstChildWhichIsA("Tool") else nil
	if Tool and Tool.Name == ToolName then
		return Tool
	end

	return nil
end

local CameraMouse = Player:GetMouse()
local Validate = require(ReplicatedStorage.Shared.Validate)

local function UseQuickSkill(Tool: Tool, Caster: Model, State: Enum.UserInputState, Input: InputObject?, Id: number?)
	if State == Enum.UserInputState.Cancel then
		SkillService:UseSkill(Tool.Name, { InputState = State, ChargeId = Id, Character = Caster })
		return
	end

	local Camera = workspace.CurrentCamera
	if not Camera then
		return
	end
	local Gamepad = Input ~= nil and InputMode.IsGamepad(Input.UserInputType)
	local Ray = if Gamepad then Camera:ViewportPointToRay(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2) else CameraMouse.UnitRay
	local Params = RaycastParams.new()
	Params.FilterDescendantsInstances = LayerQuery.AppendHidden({ Caster, workspace.FaceHeadFolder })
	Params.FilterType = Enum.RaycastFilterType.Exclude
	local Cast = workspace:Spherecast(Ray.Origin, 5, Ray.Direction * 1000, Params)
	local Hit = if Gamepad then CFrame.new(if Cast then Cast.Position else Ray.Origin + Ray.Direction * 1000) else CameraMouse.Hit

	SkillService:UseSkill(Tool.Name, {
		RootCFrame = Caster:GetPivot(),
		CameraCFrame = Camera.CFrame,
		MouseHit = Hit,
		MouseCast = Cast,
		InputState = State,
		Character = Caster,
		ChargeId = Id,
	})
end

local function ClearArmedSkill()
	if ArmedSlot ~= nil then
		ArmedSlot, ArmedGamepad, ArmedTool = nil, nil, nil
		ControlHintsController:Clear("ChargedSkill")
		ContextActionService:UnbindAction("CancelChargedSkill")
	end
end

function HotbarController:CancelQuickSkill()
	if Charge then
		self:FinishQuickSkill(Enum.UserInputState.Cancel)
	else
		ClearArmedSkill()
	end
end

function HotbarController:FinishQuickSkill(State: Enum.UserInputState)
	local Current = Charge
	if not Current then
		return
	end
	Charge = nil
	local Timer = Current.Timer
	if Timer and Timer ~= coroutine.running() then
		task.cancel(Timer)
	end
	if Current.Aim then
		Current.Aim:Disconnect()
	end
	if Current.Look then
		Current.Look.Enabled = false
	end
	if Current.Lock then
		Current.Lock.Enabled = false
	end
	if Current.Aim then
		AnimationController:StopAnimationFind(Current.Character, "ThunderWrathStart")
	end
	ClearArmedSkill()
	UseQuickSkill(Current.Tool, Current.Character, State, Current.Input, Current.Id)
end

local function BeginQuickSkill(Index: number, Tool: Tool, Caster: Model, Input: InputObject?)
	local Data = Items[Tool.Name]
	if not Data.FireOnRelease then
		UseQuickSkill(Tool, Caster, Enum.UserInputState.Begin, Input)
		return
	end
	if Charge or not Validate:CanUseSkill(Caster, Data.StaminaCost or 0) then
		return
	end

	NextChargeId += 1
	local Current: QuickCharge = { Id = NextChargeId, Slot = Index, Tool = Tool, Character = Caster, Input = Input }
	Charge = Current
	local Root = Caster.PrimaryPart
	if Data.FollowMouse and Root then
		local Look = Root:FindFirstChild("LookAtMouse") :: AlignOrientation?
		local Lock = Root:FindFirstChild("LockCharacterMouse") :: AlignPosition?
		if Look and Lock and not Look.Enabled and not Lock.Enabled then
			Current.Look, Current.Lock = Look, Lock
			Lock.Position = Root.Position
			Lock.Enabled = true
			Look.Enabled = true
			Current.Aim = RunService.RenderStepped:Connect(function()
				local Camera = workspace.CurrentCamera
				if Camera then
					local Aim = if Input and InputMode.IsGamepad(Input.UserInputType)
						then Camera.CFrame.Position + Camera.CFrame.LookVector * 1000 else CameraMouse.Hit.Position
					Look.LookAtPosition = Aim
				end
			end)
			AnimationController:PlayAnimation(Caster, ReplicatedStorage.Assets.Animations.Skills.Artifacts.ThunderHeart.ThunderWrathStart)
		end
	end

	if ArmedSlot ~= nil then
		HotbarController:RefreshQuickSkillHint()
	end
	Current.Timer = task.delay(Data.MaxHoldDuration or 5, function()
		if Charge == Current then
			HotbarController:FinishQuickSkill(Enum.UserInputState.End)
		end
	end)
	UseQuickSkill(Tool, Caster, Enum.UserInputState.Begin, Input, Current.Id)
end

function HotbarController:RefreshQuickSkillHint()
	if ArmedSlot == nil then
		return
	end
	local Attack = KeybindController:Get("Attack", "Gamepad")
	ControlHintsController:Set("ChargedSkill", {
		{ Label = if Charge then "Release to cast" else "Charge skill", Hold = not Charge, Gamepad = { Attack } },
		ControlBindings.Menus.Cancel,
	}, { Priority = 9 })
end

function HotbarController:HandleConsoleSkillInput(State: Enum.UserInputState, Input: InputObject): boolean
	if State == Enum.UserInputState.Begin then
		if ArmedSlot == nil or ArmedGamepad ~= Input.UserInputType then
			return false
		end
		if self:GetToolInHotbarIndex(ArmedSlot) ~= ArmedTool then
			self:CancelQuickSkill()
			return true
		end
		self.OnKeyPress(ArmedSlot, State, Input)
		return true
	end
	if Charge and Charge.Input == Input then
		self:FinishQuickSkill(State)
	end
	return false
end

function HotbarController.OnKeyPress(value: number?, state: Enum.UserInputState, Input: InputObject?)
	if Charge and Charge.Slot == value and Charge.Input == Input and state ~= Enum.UserInputState.Begin then
		HotbarController:FinishQuickSkill(state)
		return
	end
	if not value or not Character or Character:GetAttribute("RealmEditing") or Water.BlocksActions(Character)
		or (state == Enum.UserInputState.Begin
			and (Player:GetAttribute("InIntroCutscene") or Character:GetAttribute("CounterLocked")
				or Character:GetAttribute("Downed"))) then
		return
	end

	if DialogHidden or Player:GetAttribute("InDialog") then
		return
	end

	if state == Enum.UserInputState.End and AssigningSlots[value] then
		AssigningSlots[value] = nil
		return
	end

	if HotbarController:IsSelectingSlot() then
		if state == Enum.UserInputState.Begin then
			AssigningSlots[value] = true
			HotbarController:ConfirmSlotSelection(value)
		end

		return
	end

	if InventoryController:IsOpen() then
		return
	end

	local _Tool = HotbarController:GetToolInHotbarIndex(value)
	if not _Tool then
		return
	end

	if Character.Humanoid.Health <= 0 then
		return
	end

	if state == Enum.UserInputState.Begin and EquipDebounce then
		return
	end

	EquipDebounce = true
	task.delay(0.1, function()
		EquipDebounce = false
	end)

	local SkillData = Items[_Tool.Name]
	if IsQuickSkill(_Tool) and SkillData then
		if state == Enum.UserInputState.Begin then
			Character.Humanoid:UnequipTools()
			BeginQuickSkill(value, _Tool, Character, Input)
		end
		return
	end

	if state ~= Enum.UserInputState.Begin then
		return
	end

	if value == SelectedSlot then
		SelectedSlot = nil
	else
		SelectedSlot = value
	end

	if value and UserInputService:GetFocusedTextBox() == nil then
		HotbarController:HandleEquip()
	end
end

function HotbarController:BindCharacter()
	Character = Player.Character
	if not Character then
		return
	end

	SelectedSlot = nil
	local BoundCharacter = Character
	for _, Attribute in { "Died", "Downed", "Ragdoll", "RealmEditing", "UnlockMouse", "RealmTeleporting" } do
		BoundCharacter:GetAttributeChangedSignal(Attribute):Connect(function()
			if Character == BoundCharacter and BoundCharacter:GetAttribute(Attribute) then
				self:CancelQuickSkill()
			end
		end)
	end
	local function RefreshTools(Child: Instance)
		if Child:IsA("Tool") then
			self:QueueRefresh()
		end
	end

	Character.ChildAdded:Connect(RefreshTools)
	Character.ChildRemoved:Connect(RefreshTools)

	Character:GetAttributeChangedSignal("Loaded"):Connect(function()
		if Character:GetAttribute("Loaded") then
			self:QueueRefresh()
		end
	end)

	local function ClearMouseLock()
		local Root = BoundCharacter.PrimaryPart
		local LookAtMouse = if Root then Root:FindFirstChild("LookAtMouse") :: AlignOrientation? else nil
		local LockCharacterMouse = if Root then Root:FindFirstChild("LockCharacterMouse") :: AlignPosition? else nil
		if LookAtMouse then
			LookAtMouse.Enabled = false
		end
		if LockCharacterMouse then
			LockCharacterMouse.Enabled = false
		end
	end

	Character:GetAttributeChangedSignal("RealmEditing"):Connect(function()
		if BoundCharacter:GetAttribute("RealmEditing") then
			ClearMouseLock()
		end
	end)

	Character:GetAttributeChangedSignal("UnlockMouse"):Connect(function()
		if not Character:GetAttribute("UnlockMouse") then
			return
		end
		ClearMouseLock()
	end)

	Character:GetAttributeChangedSignal("SkillState"):Connect(function()
		if not Character:GetAttribute("SkillState") then
			ClearMouseLock()
		end
	end)

	for _, Attribute in { "Ragdoll", "Downed" } do
		BoundCharacter:GetAttributeChangedSignal(Attribute):Connect(function()
			if Character == BoundCharacter and BoundCharacter:GetAttribute(Attribute) then
				ClearMouseLock()
			end
		end)
	end
end

function HotbarController.KnitInit()
	InventoryService = Knit.GetService("InventoryService")
	InventoryController = Knit.GetController("InventoryController")
	MenuController = Knit.GetController("MenuController")
	SkillService = Knit.GetService("SkillService")
	SkillTreeController = Knit.GetController("SkillTreeController")
	AnimationController = Knit.GetController("AnimationController")
	InventoryDragController = Knit.GetController("InventoryDragController")
	KeybindController = Knit.GetController("KeybindController")
	ControlHintsController = Knit.GetController("ControlHintsController")
end

function HotbarController:BindButtons()
	for Index, Slot in Slots do
		Slot.Button.InputBegan:Connect(function(Input: InputObject)
			if
				Input.UserInputType ~= Enum.UserInputType.MouseButton1
				and Input.UserInputType ~= Enum.UserInputType.Touch
			then
				return
			end

			local Tool = self:GetToolInHotbarIndex(Index)
			if InventoryController:IsOpen() then
				if Tool then
					InventoryDragController:BeginHotbarDrag(Slot.Button, Index, Tool, Input)
				end
				return
			end

			if
				not InventoryController:IsOpen()
				and not Ghosts
				and not self:IsSelectingSlot()
				and Tool
				and IsQuickSkill(Tool)
			then
				self.OnKeyPress(Index, Enum.UserInputState.Begin, Input)
			end
		end)

		Slot.Button.Activated:Connect(function()
			if InventoryDragController:IsDragging() or InventoryDragController:ConsumesClick(Slot.Button) then
				return
			end

			if InventoryController:IsOpen() then
				if self:GetToolInHotbarIndex(Index) then
					InventoryService:RemoveItemFromHotbar(Index)
				end
				return
			end

			if self:IsSelectingSlot() then
				self:ConfirmSlotSelection(Index)
				return
			end

			local SelectedNode = SkillTreeController:GetSelected()
			local SkillTree = MenuController:GetMenu("SkillTree")

			if SelectedNode and SkillTree and SkillTree.Enabled then
				SelectedNode = SelectedNode:gsub(" ", "")
				InventoryService:EquipToHotbar(SelectedNode, Index)
				HotbarController:LoadHotbar(false, false)
			elseif not Ghosts then
				local Tool = self:GetToolInHotbarIndex(Index)
				if Tool and not IsQuickSkill(Tool) then
					self.OnKeyPress(Index, Enum.UserInputState.Begin)
				end
			elseif Slot.Button:GetAttribute("ItemName") then
				InventoryService:RemoveItemFromHotbar(Index)
			end
		end)
	end

end

function HotbarController.KnitStart()
	PlayerGui = Player:WaitForChild("PlayerGui") :: PlayerGui
	Hud = PlayerGui:WaitForChild("Hud") :: ScreenGui
	Hotbar = Hud:WaitForChild("NewHotbar") :: ScreenGui
	Background = Hotbar:WaitForChild("Background") :: Frame
	Hotbar:GetPropertyChangedSignal("Enabled"):Connect(function()
		if not Hotbar.Enabled and Charge and ArmedGamepad == nil then
			HotbarController:CancelQuickSkill()
		end
	end)
	HotbarController:CreateSlots()
	HotbarController:UpdateVisibility()
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		HotbarController:CancelQuickSkill()
		HotbarController:UpdateVisibility()
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		HotbarController:CancelQuickSkill()
	end)
	UserInputService.TextBoxFocused:Connect(function()
		HotbarController:CancelQuickSkill()
	end)
	UserInputService.GamepadDisconnected:Connect(function(Gamepad: Enum.UserInputType)
		if ArmedGamepad == Gamepad then
			HotbarController:CancelQuickSkill()
		end
	end)
	GuiService:GetPropertyChangedSignal("MenuIsOpen"):Connect(function()
		if GuiService.MenuIsOpen then
			HotbarController:CancelQuickSkill()
		end
	end)
	for _, Attribute in { "ActionWheelOpen", "ConsoleHotbarOpen", "InDialog", "EditingMobileControls" } do
		Player:GetAttributeChangedSignal(Attribute):Connect(function()
			if Player:GetAttribute(Attribute) then
				HotbarController:CancelQuickSkill()
			end
		end)
	end
	Player.CharacterRemoving:Connect(function()
		HotbarController:CancelQuickSkill()
	end)
	KeybindController.Changed:Connect(function()
		HotbarController:CancelQuickSkill()
	end)

	Player.Backpack.ChildAdded:Connect(function(Child: Instance)
		if Child:IsA("Tool") then
			HotbarController:QueueRefresh()
		end
	end)
	Player.Backpack.ChildRemoved:Connect(function(Child: Instance)
		if Child:IsA("Tool") then
			HotbarController:QueueRefresh()
		end
	end)

	Player.CharacterAdded:Connect(function(character: Model)
		HotbarController:CancelSlotSelection()
		HotbarController:ClearHotbar()
		Character = character

		HotbarController:BindCharacter()
		HotbarController:LoadHotbar(HotbarController:HotbarEnabledBooleans())
	end)

	Character = Player.Character

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessedEvent: boolean)
		if input.KeyCode == Enum.KeyCode.Escape and HotbarController:IsSelectingSlot() then
			HotbarController:CancelSlotSelection()
			return
		end

		if gameProcessedEvent then
			return
		end

		local value = KeysDisplay[input.KeyCode]
		if not value then
			return
		end

		HotbarController.OnKeyPress(value, Enum.UserInputState.Begin, input)
	end)

	UserInputService.InputEnded:Connect(function(Input: InputObject)
		if Charge and Charge.Input == Input and not InputMode.IsGamepad(Input.UserInputType) then
			local State = if Input.UserInputState == Enum.UserInputState.End
				then Enum.UserInputState.End else Enum.UserInputState.Cancel
			HotbarController.OnKeyPress(Charge.Slot, State, Input)
			return
		end
		local Index = KeysDisplay[Input.KeyCode]
		if Index then
			AssigningSlots[Index] = nil
		end
	end)


	if Character then
		HotbarController:LoadHotbar(HotbarController:HotbarEnabledBooleans())
	end

	InventoryService.HotbarUpdated:Connect(function()
		HotbarController:QueueRefresh()
	end)

	HotbarController:BindCharacter()
	HotbarController:BindButtons()
end

return HotbarController
