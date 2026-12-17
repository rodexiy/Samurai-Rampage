-- Configuration

return {
	VERSION = "0.3.1",
	-- Controls if when an object is out of activation distance / fov if its bones should be sent back to their rest location.
	RESET_TRANSFORM_ON_SKIP = true,
	-- Wouldn't recommend enabling, controls if we should wait after each collider setup.
	YIELD_ON_COLLIDER_GATHER = false,
	-- Allows for debug tools out of studio
	ALLOW_LIVE_GAME_DEBUG = false,
	-- Actors that run the simulation. Objects are spread over them by bone count.
	ACTOR_POOL_SIZE = 16,
	-- Objects loaded per frame when SmartBone starts.
	SETUP_BATCH_SIZE = 8,
	-- Quality levels of the SmartBone setting. RateScale multiplies every update rate tier, DistanceScale the
	-- ActivationDistance. A worker that has spent BudgetMs in a frame leaves its other objects for the next frame.
	QUALITY_LEVELS = {
		High = { RateScale = 1, DistanceScale = 1, BudgetMs = 2 },
		Low = { RateScale = 0.5, DistanceScale = 0.5, BudgetMs = 1 },
	},
	DEFAULT_QUALITY = "High",
	-- Most physics steps a bone tree takes in one frame. After a hitch the rest of the backlog is dropped.
	MAX_SUBSTEPS = 8,
	-- Forces, damping, wind and elasticity are tuned per step at this rate. Trees stepping at other rates are scaled to move the same per second.
	REFERENCE_RATE = 60,
	-- Fixed update rates by camera distance. MaxDistance goes from 0 at ThrottleDistance to 1 at ActivationDistance,
	-- and the first tier that fits runs at UpdateRate * RateScale. Past ActivationDistance the tree is not simulated.
	UPDATE_RATE_TIERS = {
		{ MaxDistance = 0.25, RateScale = 1 },
		{ MaxDistance = 0.5, RateScale = 0.5 },
		{ MaxDistance = 1, RateScale = 0.25 },
	},
	-- Maximum distance for field of view checks, if an object is out of this distance its skipped regardless of activation distance.
	FAR_PLANE = 500,
	-- Debug info in output, can lag the game.
	LOG_VERBOSE = false,
	-- Controls if we should reset bone positions when .Stop() is called
	RESET_BONE_ON_DESTROY = true,
	-- Enable or disable the startup print
	STARTUP_PRINT_ENABLED = false,
	-- Overlay config, not meant for end users
	DEBUG_OVERLAY_ENABLED = false, -- enable or disable when debug is enabled
	DEBUG_OVERLAY_TREE = true, -- enable tree debug
	DEBUG_OVERLAY_TREE_INFO = false,
	DEBUG_OVERLAY_TREE_OBJECTS = false,
	DEBUG_OVERLAY_TREE_NUMERICS = false,
	DEBUG_OVERLAY_TREE_OFFSET = 0, -- how offset into the roots we should be
	DEBUG_OVERLAY_MAX_TREES = 5, -- -1 for no max
	DEBUG_OVERLAY_BONE = true, -- enable bone debug info
	DEBUG_OVERLAY_BONE_OFFSET = 0, -- how offset into the bone tree we should be
	DEBUG_OVERLAY_MAX_BONES = -1, -- -1 for no max
	DEBUG_OVERLAY_BONE_INFO = false,
	DEBUG_OVERLAY_BONE_NUMERICS = false,
	DEBUG_OVERLAY_BONE_CONSTRAIN = false,
	DEBUG_OVERLAY_BONE_WELD = true,
	DEBUG_OVERLAY_BONE_FORCES = true,
}
