local Config = {
	Physics = {
		Gravity = 32,
		JumpVelocity = 14,
		MoveSpeed = 14,
		DriftSpeed = 18,
		KartRadius = 0.9,
		MaxDelta = 0.05,
	},
	Camera = { Height = 32, OffsetZ = 24, FieldOfView = 60 },
	Colors = {
		Background = { 24, 28, 48 },
		Track = { 70, 78, 102 },
		Kart = { 255, 92, 122 },
		Item = { 255, 209, 92 },
	},
}

return Config
