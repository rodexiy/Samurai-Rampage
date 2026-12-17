local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local BowConfig = require(ReplicatedStorage.Shared.BowConfig)
local RangedWeaponConfig = require(ReplicatedStorage.Shared.RangedWeaponConfig)
local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)
local BowSoundController = Knit.CreateController({ Name = "BowSoundController" })

local SoundEffectController
local HapticsController
local ChargingTemplate: Sound
local EquipTemplate: Sound
local ShootFolder: Folder
local ImpactSounds: { [string]: Folder | Sound } = {}
local ChargingSounds: { [Model]: Sound } = {}

function BowSoundController:StopCharging(Character: Model)
	local Sound = ChargingSounds[Character]
	ChargingSounds[Character] = nil
	if Sound then
		Sound:Stop()
		Sound:Destroy()
	end
	if Character == Players.LocalPlayer.Character then
		HapticsController:Stop("BowCharge")
	end
end

local function UpdateCharging(Character: Model)
	BowSoundController:StopCharging(Character)
	if not Character.Parent or not Character:GetAttribute("BowDrawing") or not Character:GetAttribute("BowEquipped")
		or RangedWeaponConfig.GetForCharacter(Character).IsFirearm or not LayerUtil.CanLocalPlayerSee(Character) then
		return
	end

	local Started = Character:GetAttribute("BowDrawStarted")
	local Remaining = BowConfig.FullChargeTime - (if typeof(Started) == "number" then workspace:GetServerTimeNow() - Started else 0)
	local Root = Character.PrimaryPart
	if Remaining <= 0 or not Root then
		return
	end

	local Sound = SoundEffectController:PlaySoundEffect(ChargingTemplate, true, Root)
	if not Sound then
		return
	end
	ChargingSounds[Character] = Sound
	HapticsController:PlayForCharacter(Character, "BowCharge", { Duration = Remaining })
	task.delay(Remaining, function()
		if ChargingSounds[Character] == Sound then
			BowSoundController:StopCharging(Character)
			HapticsController:PlayForCharacter(Character, "BowCharged")
		end
	end)
end

local function BindCharacter(Character: Model)
	Character:GetAttributeChangedSignal("BowDrawing"):Connect(function()
		UpdateCharging(Character)
	end)
	Character:GetAttributeChangedSignal("BowEquipped"):Connect(function()
		if Character:GetAttribute("BowEquipped") and not RangedWeaponConfig.GetForCharacter(Character).IsFirearm then
			local Root = Character.PrimaryPart
			if Root and LayerUtil.CanLocalPlayerSee(Character) then
				SoundEffectController:PlaySoundEffect(EquipTemplate, true, Root)
			end
		else
			BowSoundController:StopCharging(Character)
		end
	end)
	Character.Destroying:Once(function()
		BowSoundController:StopCharging(Character)
	end)
	UpdateCharging(Character)
end

local function PlayAtPosition(Source: Folder | Sound, Position: Vector3)
	local Emitter = Instance.new("Attachment")
	Emitter.Name = "BowAudioEmitter"
	Emitter.Parent = workspace.Terrain
	Emitter.WorldPosition = Position
	Debris:AddItem(Emitter, 15)

	local Sound = if Source:IsA("Sound") then SoundEffectController:PlaySoundEffect(Source, true, Emitter)
		else SoundEffectController:PlayRandomFromFolder(Source, true, Emitter)
	if Sound then
		Sound.Ended:Once(function()
			Emitter:Destroy()
		end)
	else
		Emitter:Destroy()
	end
end

function BowSoundController.KnitStart()
	SoundEffectController = Knit.GetController("SoundEffectController")
	HapticsController = Knit.GetController("HapticsController")
	local Package = SoundService:WaitForChild("SoundServicePackage")
	local Combat = Package:WaitForChild("Combat")
	local Sounds = Combat:WaitForChild("Bow")
	ChargingTemplate = Sounds:WaitForChild("Bow Charging") :: Sound
	EquipTemplate = Sounds:WaitForChild("Bow Equip") :: Sound
	ShootFolder = Sounds:WaitForChild("Bow Shoot") :: Folder
	local Materials = Sounds:WaitForChild("Bow Impacts")
	ImpactSounds = {
		Player = Sounds:WaitForChild("Bow Hit") :: Folder,
		Metal = Materials:WaitForChild("Metal") :: Sound,
		Wood = Materials:WaitForChild("Wood") :: Sound,
		Default = Materials:WaitForChild("Default") :: Sound,
	}

	local function BindPlayer(Player: Player)
		Player.CharacterAdded:Connect(BindCharacter)
		Player.CharacterRemoving:Connect(function(Character: Model)
			BowSoundController:StopCharging(Character)
		end)
		if Player.Character then
			BindCharacter(Player.Character)
		end
	end
	Players.PlayerAdded:Connect(BindPlayer)
	for _, Player in Players:GetPlayers() do
		BindPlayer(Player)
	end

	Knit.GetService("BowService").Projectile:Connect(function(Action: string, _Id: number, ...: any)
		if Action == "Launch" then
			local Shooter, Origin, _Velocity, _Acceleration, _ServerTime, ItemName = ...
			if not RangedWeaponConfig.Get(ItemName).IsFirearm then
				PlayAtPosition(ShootFolder, Origin)
				if Shooter == Players.LocalPlayer then
					HapticsController:Play("ArrowRelease")
				end
			end
		elseif Action == "Hit" then
			local Position, _Velocity, HitPart, ImpactType = ...
			local Kind = ImpactType or BowConfig.GetImpactSoundType(HitPart)
			PlayAtPosition(ImpactSounds[Kind] or ImpactSounds.Default, Position)
		end
	end)
end

return BowSoundController
