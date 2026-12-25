local DEBUG_MODE = false

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Player = Players.LocalPlayer
local ZoneLibrary = require(ReplicatedStorage.Assets.Libraries.Zone)
local SettingsConfig = require(ReplicatedStorage.Shared.SettingsConfig)

local SoundRegions = ReplicatedStorage:FindFirstChild("SoundRegions")
if SoundRegions then
	SoundRegions.Parent = workspace
end

local LightingRegions = ReplicatedStorage:FindFirstChild("LightingRegions")
local NamedRegions = ReplicatedStorage:FindFirstChild("NamedRegions")
local OSTRegions = ReplicatedStorage:FindFirstChild("OSTRegions")

local SoundPackage = SoundService:WaitForChild("SoundServicePackage")
local Ambiences = SoundPackage:WaitForChild("Ambience")
local OSTFolder = SoundPackage:WaitForChild("OST")
local MusicGroup = SoundService:WaitForChild("Music") :: SoundGroup

local Tweens = {}
local OSTTweens = {}
local AmbienceTweens = {}
local InNamedRegions = {}

local FadeTime = 10
local OSTWaitTime = { 20, 45 }
local CombatCrossfade = 1
local DefaultOSTRegion = "Forest"

local CurrentRegion: string?
local CurrentOST: Sound?
local CurrentCombatOST: Sound?
local NextOST: thread?
local CombatActive = Player:GetAttribute("InCombat") == true

local function DebugPrint(...)
	if DEBUG_MODE then
		print(...)
	end
end

local function IsOSTEnabled(): boolean
	local Character = Player.Character
	return Player:GetAttribute("OST") ~= false and (Player:GetAttribute("Fear") or 0) <= 25
		and (not Character or Character:GetAttribute("EgoActive") ~= true)
end

local function FadeSound(sound: Sound?, targetVolume: number, duration: number, tweenTable: { [Sound]: Tween }): Tween?
	if not sound then
		return
	end
	if tweenTable[sound] then
		tweenTable[sound]:Cancel()
	end
	local tween = TweenService:Create(sound, TweenInfo.new(duration), { Volume = targetVolume })
	tweenTable[sound] = tween
	tween:Play()
	return tween
end

local function StopSound(sound: Sound?, fade: number?)
	if not sound then
		return
	end
	local duration = fade or FadeTime
	local tween = FadeSound(sound, 0, duration, OSTTweens)
	DebugPrint("[SOUND] Stopping:", sound.Name)
	task.delay(duration, function()
		if OSTTweens[sound] == tween then
			OSTTweens[sound] = nil
			sound:Destroy()
		end
	end)
end

local function PauseSound(sound: Sound?, fade: number?)
	if not sound then
		return
	end
	local duration = fade or FadeTime
	DebugPrint("[SOUND] Pausing:", sound.Name)
	local tween = FadeSound(sound, 0, duration, OSTTweens)
	task.delay(duration, function()
		if OSTTweens[sound] == tween and sound.IsPlaying then
			sound:Pause()
		end
	end)
end

local function ResumeSound(sound: Sound?, fade: number?)
	if not sound or not IsOSTEnabled() then
		return
	end
	DebugPrint("[SOUND] Resuming:", sound.Name)
	if not sound.IsPlaying then
		sound:Resume()
	end
	FadeSound(sound, sound:GetAttribute("DefaultVolume") or 0.8, fade or FadeTime, OSTTweens)
end

local function PlaySound(sound: Sound?)
	if not sound or not IsOSTEnabled() then
		return
	end
	DebugPrint("[SOUND] Playing:", sound.Name)
	sound.TimePosition = 0
	sound.Looped = false
	sound.Volume = 0
	sound:Play()
	FadeSound(sound, sound:GetAttribute("DefaultVolume") or 0.8, FadeTime, OSTTweens)
end

--// Stops all ambiences when OST/Combat starts
local function FadeAmbienceOut()
	DebugPrint("[AMBIENCE] Fading out ALL ambiences")

	for _, amb in ipairs(Ambiences:GetChildren()) do
		if amb:IsA("Sound") and amb.IsPlaying then
			FadeSound(amb, 0, 1, AmbienceTweens)
			task.delay(1, function()
				if amb and amb.IsPlaying then
					DebugPrint("[AMBIENCE] Stopped ambience:", amb.Name)
					amb:Stop()
				end
			end)
		end
	end
end

local function FadeAmbienceIn(regionName: string?)
	if CombatActive or CurrentOST then
		return
	end
	if not regionName or CurrentRegion ~= regionName then
		return
	end
	local amb = Ambiences:FindFirstChild(regionName)
	if not amb or not amb:IsA("Sound") then
		return
	end
	if not amb.IsPlaying then
		DebugPrint("[AMBIENCE] Starting ambience:", regionName)
		amb.Looped = true
		amb:Play()
	end
	FadeSound(amb, amb:GetAttribute("DefaultVolume") or 0.5, FadeTime, AmbienceTweens)
end

local function FindPlaylist(name: string?): Instance?
	local folder = name and OSTFolder:FindFirstChild(name)
	return if folder and folder:FindFirstChildWhichIsA("Sound") then folder else nil
end

local function RegionPlaylist(): Instance?
	return FindPlaylist(CurrentRegion) or FindPlaylist(DefaultOSTRegion)
end

local function CombatPlaylist(): Instance?
	return FindPlaylist(CurrentRegion and CurrentRegion .. "_Combat") or FindPlaylist("DefaultCombat")
end

local function CloneTrack(playlist: Instance?): Sound?
	if not playlist then
		return nil
	end

	local tracks: { Sound } = {}
	for _, child in playlist:GetChildren() do
		if child:IsA("Sound") then
			table.insert(tracks, child)
		end
	end
	if #tracks == 0 then
		return nil
	end

	local track = tracks[math.random(1, #tracks)]:Clone()
	track.SoundGroup = track.SoundGroup or MusicGroup
	return track
end

local function CancelNextOST()
	if NextOST then
		task.cancel(NextOST)
		NextOST = nil
	end
end

local function StopRegionMusic()
	CancelNextOST()
	local track = CurrentOST
	CurrentOST = nil
	StopSound(track, CombatCrossfade)
end

local function PlayRegionMusic()
	if CurrentOST or NextOST or CombatActive or not IsOSTEnabled() then
		return
	end

	local track = CloneTrack(RegionPlaylist())
	if not track then
		FadeAmbienceIn(CurrentRegion)
		return
	end

	CurrentOST = track
	track.Parent = SoundService
	track.Ended:Once(function()
		if CurrentOST ~= track then
			return
		end

		CurrentOST = nil
		OSTTweens[track] = nil
		track:Destroy()
		FadeAmbienceIn(CurrentRegion)

		if not CombatActive and IsOSTEnabled() then
			NextOST = task.delay(math.random(OSTWaitTime[1], OSTWaitTime[2]), function()
				NextOST = nil
				PlayRegionMusic()
			end)
		end
	end)

	FadeAmbienceOut()
	PlaySound(track)
end

local function PlayCombatMusic()
	if CurrentCombatOST then
		return
	end

	local track = CloneTrack(CombatPlaylist())
	if not track then
		return
	end

	FadeAmbienceOut()
	PauseSound(CurrentOST, CombatCrossfade)
	CurrentCombatOST = track
	track:SetAttribute("CombatMusic", true)
	track.Volume = 0
	track.Parent = SoundService
	track:Play()
	FadeSound(track, track:GetAttribute("DefaultVolume") or 0.8, CombatCrossfade, OSTTweens)
end

local function StopCombatMusic()
	local track = CurrentCombatOST
	CurrentCombatOST = nil
	StopSound(track, CombatCrossfade)
end

local function UpdateOST()
	if not IsOSTEnabled() then
		StopRegionMusic()
		StopCombatMusic()
		FadeAmbienceIn(CurrentRegion)
	elseif CombatActive then
		CancelNextOST()
		PlayCombatMusic()
	else
		PlayRegionMusic()
	end
end

local function SetOSTRegion(name: string?)
	if CurrentRegion == name then
		return
	end

	local previousPlaylist = RegionPlaylist()
	local previousCombatPlaylist = CombatPlaylist()
	CurrentRegion = name

	if previousPlaylist ~= RegionPlaylist() then
		StopRegionMusic()
	end
	if previousCombatPlaylist ~= CombatPlaylist() then
		StopCombatMusic()
	end

	FadeAmbienceOut()
	UpdateOST()
end

Player:GetAttributeChangedSignal("InCombat"):Connect(function()
	local inCombat = Player:GetAttribute("InCombat") == true
	if CombatActive == inCombat then
		return
	end

	CombatActive = inCombat
	if not inCombat then
		StopCombatMusic()
		ResumeSound(CurrentOST, CombatCrossfade)
	end

	UpdateOST()
end)

for _, Ambience in Ambiences:GetChildren() do
	Ambience.Looped = true
	Ambience:Play()
	Ambience.TimePosition = math.random(0, Ambience.TimeLength / 2)
	if not Ambience:GetAttribute("DefaultVolume") then
		Ambience:SetAttribute("DefaultVolume", Ambience.Volume)
	end
	Ambience.Volume = 0
end

if SoundRegions then
	for _, Container in SoundRegions:GetChildren() do
		local Zone = ZoneLibrary.new(Container)
		Zone:relocate()
		local SoundLastExit = {}

		Zone.localPlayerEntered:Connect(function()
			DebugPrint("[ZONE] Entered sound region:", Container.Name)
			local Sound = Ambiences:FindFirstChild(Container.Name, true)
			if not Sound then
				return
			end
			if Tweens[Sound] then
				Tweens[Sound]:Cancel()
				Tweens[Sound] = nil
			end
			local Tween = TweenService:Create(Sound, TweenInfo.new(1), { Volume = Sound:GetAttribute("DefaultVolume") })
			Tweens[Sound] = Tween
			Tween:Play()
		end)

		Zone.localPlayerExited:Connect(function()
			DebugPrint("[ZONE] Exited sound region:", Container.Name)
			local Sound = Ambiences:FindFirstChild(Container.Name, true)
			if not Sound then
				return
			end
			local now = os.clock()
			SoundLastExit[Sound] = now
			task.wait(1)
			if SoundLastExit[Sound] ~= now then
				return
			end
			local Tween = TweenService:Create(Sound, TweenInfo.new(1), { Volume = 0 })
			Tweens[Sound] = Tween
			Tween:Play()
		end)
	end
end

if LightingRegions then
	LightingRegions.Parent = workspace
	for _, Container in LightingRegions:GetChildren() do
		local Zone = ZoneLibrary.new(Container)
		Zone:relocate()
		Zone.localPlayerEntered:Connect(function()
			DebugPrint("[LIGHT] Entered lighting region:", Container.Name)
			Player:SetAttribute("LightingRegion", Container.Name)
		end)
		Zone.localPlayerExited:Connect(function()
			DebugPrint("[LIGHT] Exited lighting region:", Container.Name)
			Player:SetAttribute("LightingRegion", false)
		end)
	end
end

local function UpdateNamedRegions(name, left)
	if left then
		DebugPrint("[NAMED] Left region:", name)
		Player:SetAttribute("NamedRegion", false)
	else
		DebugPrint("[NAMED] Entered region:", name)
		Player:SetAttribute("NamedRegion", name)
	end
end

if NamedRegions then
	NamedRegions.Parent = workspace
	for _, Container in NamedRegions:GetChildren() do
		local Zone = ZoneLibrary.new(Container)
		Zone:relocate()
		Zone.localPlayerEntered:Connect(function()
			UpdateNamedRegions(Container.Name)
			table.insert(InNamedRegions, Container.Name)
		end)
		Zone.localPlayerExited:Connect(function()
			table.remove(InNamedRegions, table.find(InNamedRegions, Container.Name))
			UpdateNamedRegions(Container.Name, true)
		end)
	end
end

if OSTRegions then
	OSTRegions.Parent = workspace
	local InOSTRegions: { Instance } = {}
	local function UpdateOSTRegion()
		local region = InOSTRegions[#InOSTRegions]
		SetOSTRegion(region and region.Name)
	end

	for _, Container in OSTRegions:GetChildren() do
		local Zone = ZoneLibrary.new(Container)
		Zone:relocate()

		Zone.localPlayerEntered:Connect(function()
			if not table.find(InOSTRegions, Container) then
				table.insert(InOSTRegions, Container)
			end
			task.defer(UpdateOSTRegion)
		end)

		Zone.localPlayerExited:Connect(function()
			local index = table.find(InOSTRegions, Container)
			if index then
				table.remove(InOSTRegions, index)
				task.defer(UpdateOSTRegion)
			end
		end)
	end
end

local function UpdateAmbienceGroup()
	DebugPrint("[AMBIENCE] Group volume update:", Player:GetAttribute("Ambience"))
	local Volume = (SettingsConfig.Read(Player, "AmbienceVolume") :: number) / 100
	Ambiences.Volume = if Player:GetAttribute("Ambience") then Volume else 0
end

Player:GetAttributeChangedSignal("Ambience"):Connect(UpdateAmbienceGroup)
Player:GetAttributeChangedSignal("AmbienceVolume"):Connect(UpdateAmbienceGroup)

Player:GetAttributeChangedSignal("OST"):Connect(UpdateOST)

local FearBlocksOST = (Player:GetAttribute("Fear") or 0) > 25
Player:GetAttributeChangedSignal("Fear"):Connect(function()
	local Blocked = (Player:GetAttribute("Fear") or 0) > 25
	if Blocked == FearBlocksOST then
		return
	end

	FearBlocksOST = Blocked
	UpdateOST()
end)

local EgoConnection: RBXScriptConnection?
local function TrackEgo(Character: Model)
	if EgoConnection then
		EgoConnection:Disconnect()
	end

	EgoConnection = Character:GetAttributeChangedSignal("EgoActive"):Connect(UpdateOST)
	UpdateOST()
end

Player.CharacterAdded:Connect(TrackEgo)
if Player.Character then
	TrackEgo(Player.Character)
else
	UpdateOST()
end
