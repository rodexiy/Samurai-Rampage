local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- Keeps track of which guard holds which post. A guard asks for the post that has been empty the
-- longest, so the post guards keep checking on the posts nobody is watching.
local GuardPostService = Knit.CreateService({
	Name = "GuardPostService",
	Client = {},
})

type Post = {
	Part: BasePart,
	Holder: Model?,
	FreeSince: number,
}

local PostsByFolder: { [Folder]: { Post } } = {}
local HeldPosts: { [Model]: Post } = {}
local TrackedGuards: { [Model]: boolean } = {}

local function GetPosts(Folder: Folder): { Post }
	local Posts = PostsByFolder[Folder]
	if Posts then
		return Posts
	end

	Posts = {}
	for _, Part in Folder:QueryDescendants("BasePart") do
		table.insert(Posts, { Part = Part :: BasePart, Holder = nil, FreeSince = 0 })
	end
	PostsByFolder[Folder] = Posts

	return Posts
end

local function IsBetterPost(Candidate: Post, Best: Post?, Origin: Vector3?): boolean
	if not Best then
		return true
	end
	if Candidate.FreeSince ~= Best.FreeSince then
		return Candidate.FreeSince < Best.FreeSince
	end
	if not Origin then
		return false
	end

	return (Candidate.Part.Position - Origin).Magnitude < (Best.Part.Position - Origin).Magnitude
end

-- A guard that dies or is removed gives its post back without waiting for its runner.
local function TrackGuard(Guard: Model)
	if TrackedGuards[Guard] then
		return
	end
	TrackedGuards[Guard] = true

	Guard:GetAttributeChangedSignal("Died"):Connect(function()
		if Guard:GetAttribute("Died") then
			GuardPostService:Release(Guard)
		end
	end)
	Guard.Destroying:Connect(function()
		GuardPostService:Release(Guard)
		TrackedGuards[Guard] = nil
	end)
end

function GuardPostService:CountPosts(Folder: Folder): number
	return #GetPosts(Folder)
end

function GuardPostService:GetPost(Guard: Model): BasePart?
	local Post = HeldPosts[Guard]
	return if Post then Post.Part else nil
end

-- Gives the guard the free post that has been empty the longest, the nearest one on a tie. The post
-- the guard is leaving is only picked again when no other post is free.
function GuardPostService:Claim(Guard: Model, Folder: Folder, Origin: Vector3?): BasePart?
	local Leaving = HeldPosts[Guard]
	self:Release(Guard)

	local Best: Post? = nil
	for _, Post in GetPosts(Folder) do
		if not Post.Holder and Post ~= Leaving and IsBetterPost(Post, Best, Origin) then
			Best = Post
		end
	end

	Best = Best or (if Leaving and not Leaving.Holder then Leaving else nil)
	if not Best then
		return nil
	end

	Best.Holder = Guard
	HeldPosts[Guard] = Best
	TrackGuard(Guard)

	return Best.Part
end

function GuardPostService:Release(Guard: Model)
	local Post = HeldPosts[Guard]
	if not Post then
		return
	end

	HeldPosts[Guard] = nil
	Post.Holder = nil
	Post.FreeSince = os.clock()
end

return GuardPostService
