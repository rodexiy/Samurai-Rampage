local function SafeUnit(v3)
	if v3.Magnitude == 0 then
		return Vector3.zero
	end

	return v3.Unit
end

return function(self, Position, BoneTree)
	local ParentIndex = self.ParentIndex
	local ParentBone = BoneTree.Bones[ParentIndex]

	if not ParentBone then
		return Position
	end

	local GrandParentBone = BoneTree.Bones[ParentBone.ParentIndex]

	if not GrandParentBone then
		return Position
	end

	local ParentBoneLimit = ParentBone.RotationLimit

	-- Checked before any vector math: 180 is the default and means no limit
	if ParentBoneLimit >= 180 then
		return Position
	end

	local ParentBonePosition = ParentBone.Position
	local DefaultDirection = SafeUnit(ParentBone.Position - GrandParentBone.Position)
	local DistanceToParent = (Position - ParentBonePosition).Magnitude

	if ParentBoneLimit <= 0 then
		return ParentBonePosition + DefaultDirection * DistanceToParent
	end

	local DirectionToSelf = SafeUnit(Position - ParentBonePosition)

	local RotationLimit = math.rad(self.RotationLimit)
	local VectorAngle = math.acos(math.clamp(DefaultDirection:Dot(DirectionToSelf), -1, 1))
	local LimitedVector

	if VectorAngle >= RotationLimit then
		local Cross = SafeUnit(DefaultDirection:Cross(DirectionToSelf))
		LimitedVector = CFrame.fromAxisAngle(Cross, RotationLimit) * DefaultDirection
	else
		LimitedVector = DirectionToSelf
	end

	Position = ParentBonePosition + LimitedVector * DistanceToParent

	return Position
end
