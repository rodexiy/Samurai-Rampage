export type ActivityTransition = {
	AfterSeconds: number,
	Activity: string,
}

export type Patrol = {
	StaySeconds: number,
	RetrySeconds: number,
}

export type Sitting = {
	Start: Animation,
	Loop: Animation,
	Duration: number,
}

export type Work = {
	Character: Model,
	Paths: Folder,
	Stop: CFrame,
	IsCurrent: () -> boolean,
	Visit: (CFrame, string, boolean) -> boolean,
	Animate: (string, string?, boolean?) -> (),
}

export type Stage = {
	Minute: number,
	Activity: string,
	Marker: string,
	MarkerAliases: { string }?,
	LocalOffset: CFrame?,
	FaceMarker: boolean?,
	Patrol: Patrol?,
	SleepOffset: Vector3?,
	AfterArrival: { ActivityTransition }?,
	Sitting: Sitting?,
	Work: ((Work) -> ())?,
}

export type Definition = {
	ModelNames: { string },
	MarkerFolder: string,
	WalkSpeed: number?,
	CanRun: boolean?,
	RunSpeed: number?,
	Animations: { [string]: string }?,
	Stages: { Stage },
	PrepareRig: ((Model) -> ())?,
}

return {}
