local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

local Player = Players.LocalPlayer
local Character = Player.Character

local WeaponService
local Validate = require(ReplicatedStorage.Shared.Validate)
local CharacterShared = require(ReplicatedStorage.Shared.CharacterShared)
local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)
local Water = require(ReplicatedStorage.Shared.Utils.Water)
local Appearance = require(ReplicatedStorage.Shared.Utils.ShapeshiftAppearance)

local AnimationController
local SoundEffectController
local DeviceController
local BowController
local EquipInput: (InputObject | Enum.UserInputType)?
local EquipStarted = false

local function CancelDraw()
	AnimationController:StopAnimationFind(Character, "EquipHold")
	Character:SetAttribute("Equipping", false)
end

local EquipWeapon = {
	callback = function(inputState: Enum.UserInputState, Input: (InputObject | Enum.UserInputType)?, ForceUnequip: boolean?)
		if inputState == Enum.UserInputState.Cancel then
			if EquipStarted and EquipInput == Input then
				EquipStarted = false
				EquipInput = nil
				CancelDraw()
			end
			return
		end
		if inputState == Enum.UserInputState.End and not ForceUnequip then
			if not EquipStarted or EquipInput ~= Input then
				return
			end
			EquipStarted = false
			EquipInput = nil
		end

		if Player:GetAttribute("InIntroCutscene") or HorseConfig.IsMounted(Character) or Water.BlocksActions(Character)
			or Character:GetAttribute("Meditating") or Character:GetAttribute("RealmEditing") then
			if inputState == Enum.UserInputState.End then
				CancelDraw()
			end
			return
		end

		if ForceUnequip and not Character:GetAttribute("WeaponEquipped") then
			CancelDraw()
			return
		end

		if Character:FindFirstChild(Appearance.Name) then
			if inputState == Enum.UserInputState.Begin then
				CancelDraw()
				Knit.GetService("ShapeshiftService").BreakDisguise:Fire()
			end
			return
		end

		local CombatAnimations = AnimationController:GetCombatAnimationFolder(Character)
		if inputState == Enum.UserInputState.Begin then
			if EquipStarted or (not Character:GetAttribute("WeaponEquipped") and not Character:GetAttribute("BowEquipped")
				and not Validate:CanEquipWeapon(Character)) then
				return
			end
			EquipStarted = true
			EquipInput = Input
			if not Character:GetAttribute("WeaponEquipped") and not Character:GetAttribute("BowEquipped") then
				Character:SetAttribute("Equipping", true)
				AnimationController:PlayAnimation(Character, CombatAnimations.EquipHold)
				SoundEffectController:PlaySoundEffect("EquipHold", true, Character.PrimaryPart)
			end
			return
		end

		if inputState == Enum.UserInputState.End and not ForceUnequip and Character:GetAttribute("BowEquipped") then
			if BowController:EquipSword() then
				AnimationController:PlayAnimation(Character, CombatAnimations.EquipDraw)
			end
			return
		end

		if inputState == Enum.UserInputState.End then
			if not Character:GetAttribute("WeaponEquipped") then
				if
					not AnimationController:GetAnimationFind(Character, "EquipHold")
					or Character:GetAttribute("Unequipping")
				then
					Character:SetAttribute("Equipping", false)
					return
				end
				AnimationController:StopAnimationFind(Character, "EquipHold")
				AnimationController:PlayAnimation(Character, CombatAnimations.EquipDraw)

				WeaponService:Equip(true)
				Character:SetAttribute("Equipping", false)
			else
				if
					Character:GetAttribute("Unequipping")
					or Character:GetAttribute("Equipping")
					or Character:GetAttribute("ClientAttacking")
					or Character:GetAttribute("ClientStrongAttack")
					or Character:GetAttribute("EquipDebounce")
					or Character:GetAttribute("Attacking")
				then
					return
				end

				--Character:SetAttribute("Running", false)
				Character:SetAttribute("Unequipping", true)

				CharacterShared:UpdateBoth(Character)
				Appearance.SetAnimationPreset(Character, "Default")

				local DelayDuration = 1.4
				
				if Character:GetAttribute("InCombat") then
					DelayDuration = 1
				end
				task.delay(DelayDuration, function()
					CharacterShared:UpdateBoth(Character)
				end)

				task.delay(DelayDuration + 0.2, function()
					Character:SetAttribute("Unequipping", false)
				end)

				WeaponService:Equip(false)
			end
			return
		end
	end,

	keys = { Enum.KeyCode.E },
}

function EquipWeapon.Start()
	WeaponService = Knit.GetService("WeaponService")
	AnimationController = Knit.GetController("AnimationController")
	SoundEffectController = Knit.GetController("SoundEffectController")
	DeviceController = Knit.GetController("DeviceController")
	BowController = Knit.GetController("BowController")

	local Position = UDim2.fromScale(0.8, 0.2)
	DeviceController:RegisterAction("EquipWeapon", "Equip", Position)

	local function RefreshEquipButton()
		if Character:GetAttribute("Weapon") then
			DeviceController:BindAction("EquipWeapon", EquipWeapon.callback, "Equip", Position)
		else
			if Character:GetAttribute("Equipping") then
				CancelDraw()
			end
			DeviceController:UnbindAction("EquipWeapon")
		end
	end

	Character:GetAttributeChangedSignal("Weapon"):Connect(RefreshEquipButton)
	RefreshEquipButton()

	local function StopDraw()
		if Character:GetAttribute("InHorse") or Character:GetAttribute("InWater") then
			EquipStarted = false
			EquipInput = nil
			CancelDraw()
		end
	end
	Character:GetAttributeChangedSignal("InHorse"):Connect(StopDraw)
	Character:GetAttributeChangedSignal("InWater"):Connect(StopDraw)
	Character.ChildAdded:Connect(function(Child: Instance)
		if Child.Name == Appearance.Name then
			CancelDraw()
		end
	end)

	Character:GetAttributeChangedSignal("CallUnequipWeaponClient"):Connect(function()
		if
			(Character:GetAttribute("WeaponEquipped") or Character:GetAttribute("Equipping"))
			and Character:GetAttribute("CallUnequipWeaponClient")
		then
			Character:SetAttribute("Equipping", false)
			Character:SetAttribute("EquipDebounce", false)

			EquipStarted = false
			EquipInput = nil
			EquipWeapon.callback(Enum.UserInputState.End, nil, true)
		end
	end)
end

return EquipWeapon
