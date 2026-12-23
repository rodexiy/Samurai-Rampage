local SoundService = game:GetService("SoundService")
local Sounds = SoundService.SoundServicePackage.Misc.Footsteps

local FootstepConfig = {
	AudibleDistance = 60,
	RollOffMinDistance = 5,
	VoicesPerLayer = 2,
	PreloadedVoicesPerSound = 2,
	MaximumVoicesPerSound = 8,
	MinimumStepInterval = 0.045,
	MinimumSpeed = 0.5,
	MinimumTrackWeight = 0.1,
	ProbeHeight = 0.35,
	ProbeDepth = 0.75,
	FootprintLifetime = 5,
	MaximumFootprints = 64,
	Volume = 0.6,
	GrassVolume = 0.42,
	ArmorVolume = 0.55,
	MinimumPitch = 0.95,
	MaximumPitch = 1.05,
	Marker = "Step",
	AnimationNames = { walk = true, run = true, running = true },
	BlockedAttributes = {
		"Mounted", "InHorse", "Died", "Downed", "Ragdoll", "Rolling", "RollClientDebounce", "Meditating",
	},
	FootprintMaterials = {
		[Enum.Material.Sand] = true,
		[Enum.Material.Snow] = true,
		[Enum.Material.Mud] = true,
	},
}

local FootstepLibrary = {
	[Enum.Material.Fabric] = {
		Sounds.Fabric.Fabric01.SoundId,
		Sounds.Fabric.Fabric02.SoundId,
		Sounds.Fabric.Fabric03.SoundId,
		Sounds.Fabric.Fabric04.SoundId,
	},

	[Enum.Material.Concrete] = {
		Sounds.Concrete.Concrete01.SoundId,
		Sounds.Concrete.Concrete02.SoundId,
		Sounds.Concrete.Concrete03.SoundId,
		Sounds.Concrete.Concrete04.SoundId,
	},

	[Enum.Material.Ground] = {
		Sounds.Ground.Ground01.SoundId,
		Sounds.Ground.Ground02.SoundId,
		Sounds.Ground.Ground03.SoundId,
		Sounds.Ground.Ground04.SoundId,
	},

	[Enum.Material.Glass] = {
		Sounds.Glass.Glass01.SoundId,
		Sounds.Glass.Glass02.SoundId,
		Sounds.Glass.Glass03.SoundId,
		Sounds.Glass.Glass04.SoundId,
	},

	[Enum.Material.Grass] = {
		Sounds.Grass.Grass01.SoundId,
		Sounds.Grass.Grass02.SoundId,
		Sounds.Grass.Grass03.SoundId,
		Sounds.Grass.Grass04.SoundId,
	},

	[Enum.Material.Metal] = {
		Sounds.Metal.Metal01.SoundId,
		Sounds.Metal.Metal02.SoundId,
		Sounds.Metal.Metal03.SoundId,
		Sounds.Metal.Metal04.SoundId,
	},

	[Enum.Material.Sand] = {
		Sounds.Sand.Sand01.SoundId,
		Sounds.Sand.Sand02.SoundId,
		Sounds.Sand.Sand03.SoundId,
	},

	[Enum.Material.Snow] = {
		Sounds.Snow.Snow01.SoundId,
		Sounds.Snow.Snow02.SoundId,
		Sounds.Snow.Snow03.SoundId,
	},

	[Enum.Material.CeramicTiles] = {
		Sounds.CeramicTiles.CeramicTiles01.SoundId,
		Sounds.CeramicTiles.CeramicTiles02.SoundId,
		Sounds.CeramicTiles.CeramicTiles03.SoundId,
		Sounds.CeramicTiles.CeramicTiles04.SoundId,
	},

	[Enum.Material.Wood] = {
		Sounds.Wood.Wood01.SoundId,
		Sounds.Wood.Wood02.SoundId,
		Sounds.Wood.Wood03.SoundId,
		Sounds.Wood.Wood04.SoundId,
	},

	[Enum.Material.Foil] = {
		Sounds.Foil.Foil01.SoundId,
		Sounds.Foil.Foil02.SoundId,
		Sounds.Foil.Foil03.SoundId,
	},

	MetalArmor = {
		Sounds.MetalArmor.MetalArmor01.SoundId,
		Sounds.MetalArmor.MetalArmor02.SoundId,
		Sounds.MetalArmor.MetalArmor03.SoundId,
		Sounds.MetalArmor.MetalArmor04.SoundId,
		Sounds.MetalArmor.MetalArmor05.SoundId,
	},
}

FootstepLibrary[Enum.Material.LeafyGrass] = FootstepLibrary[Enum.Material.Grass]
FootstepLibrary[Enum.Material.WoodPlanks] = FootstepLibrary[Enum.Material.Wood]
FootstepLibrary[Enum.Material.Slate] = FootstepLibrary[Enum.Material.Concrete]
FootstepLibrary[Enum.Material.Cobblestone] = FootstepLibrary[Enum.Material.Concrete]
FootstepLibrary[Enum.Material.Rock] = FootstepLibrary[Enum.Material.Concrete]
FootstepLibrary[Enum.Material.Asphalt] = FootstepLibrary[Enum.Material.Concrete]
FootstepLibrary[Enum.Material.Basalt] = FootstepLibrary[Enum.Material.Concrete]
FootstepLibrary[Enum.Material.Brick] = FootstepLibrary[Enum.Material.Concrete]
FootstepLibrary[Enum.Material.Cardboard] = FootstepLibrary[Enum.Material.Fabric]
FootstepLibrary[Enum.Material.ClayRoofTiles] = FootstepLibrary[Enum.Material.CeramicTiles]
FootstepLibrary[Enum.Material.CorrodedMetal] = FootstepLibrary[Enum.Material.Metal]
FootstepLibrary[Enum.Material.SmoothPlastic] = FootstepLibrary[Enum.Material.Concrete]
FootstepLibrary[Enum.Material.Plastic] = FootstepLibrary[Enum.Material.Concrete]
FootstepLibrary[Enum.Material.Sandstone] = FootstepLibrary[Enum.Material.Sand]
FootstepLibrary[Enum.Material.Salt] = FootstepLibrary[Enum.Material.Concrete]
FootstepLibrary[Enum.Material.Rubber] = FootstepLibrary[Enum.Material.Fabric]
FootstepLibrary[Enum.Material.Pebble] = FootstepLibrary[Enum.Material.Concrete]
FootstepLibrary[Enum.Material.Mud] = FootstepLibrary[Enum.Material.Ground]
FootstepLibrary[Enum.Material.Granite] = FootstepLibrary[Enum.Material.Concrete]
FootstepLibrary[Enum.Material.DiamondPlate] = FootstepLibrary[Enum.Material.Metal]
FootstepLibrary[Enum.Material.Marble] = FootstepLibrary[Enum.Material.Concrete]
FootstepLibrary[Enum.Material.CrackedLava] = FootstepLibrary[Enum.Material.Concrete]
FootstepLibrary[Enum.Material.Ice] = FootstepLibrary[Enum.Material.Glass]
FootstepLibrary[Enum.Material.Glacier] = FootstepLibrary[Enum.Material.Glass]
FootstepLibrary[Enum.Material.Leather] = FootstepLibrary[Enum.Material.Fabric]
FootstepLibrary[Enum.Material.Limestone] = FootstepLibrary[Enum.Material.Concrete]

FootstepConfig.Sounds = FootstepLibrary

function FootstepConfig.GetSounds(Material: Enum.Material): { string }?
	if Material == Enum.Material.Air or Material == Enum.Material.Water then
		return nil
	end

	return FootstepLibrary[Material] or FootstepLibrary[Enum.Material.Concrete]
end

function FootstepConfig.GetVolume(Material: Enum.Material): number
	return if Material == Enum.Material.Grass or Material == Enum.Material.LeafyGrass
		then FootstepConfig.GrassVolume else FootstepConfig.Volume
end

return FootstepConfig
