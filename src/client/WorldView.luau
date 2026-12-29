-- Client-side track, lighting, camera, and ambient presentation.
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local WorldView = {}
WorldView.__index = WorldView

local function point(value: any): Vector3
	return Vector3.new(tonumber(value.X or value.x) or 0, 0, tonumber(value.Z or value.z) or 0)
end

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	tint: Color3,
	material: Enum.Material,
	collidable: boolean?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cf
	part.Color = tint
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanCollide = collidable == true
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = true
	part.Parent = parent
	return part
end

local function segmentFrame(a: Vector3, b: Vector3, y: number): (CFrame, number, Vector3)
	local delta = b - a
	local length = delta.Magnitude
	local midpoint = (a + b) * 0.5
	return CFrame.lookAt(Vector3.new(midpoint.X, y, midpoint.Z), Vector3.new(b.X, y, b.Z)), length, delta.Unit
end

local function addTree(parent: Instance, at: Vector3, scale: number, leaves: Color3)
	makePart(
		parent,
		"TreeTrunk",
		Vector3.new(1.1, 3.4, 1.1) * scale,
		CFrame.new(at.X, 1.7 * scale, at.Z),
		Color3.fromRGB(126, 77, 45),
		Enum.Material.Wood
	)
	local crown = makePart(
		parent,
		"TreeCanopy",
		Vector3.new(4.8, 5.5, 4.8) * scale,
		CFrame.new(at.X, 5.3 * scale, at.Z),
		leaves,
		Enum.Material.SmoothPlastic
	)
	crown.Shape = Enum.PartType.Ball
end

local function addMushroom(parent: Instance, at: Vector3, tint: Color3, scale: number)
	local stem = makePart(
		parent,
		"MushroomStem",
		Vector3.new(1.5, 2.1, 1.5) * scale,
		CFrame.new(at.X, 1.05 * scale, at.Z),
		Color3.fromRGB(250, 239, 208),
		Enum.Material.SmoothPlastic
	)
	stem.Shape = Enum.PartType.Cylinder
	local cap = makePart(
		parent,
		"MushroomCap",
		Vector3.new(3.7, 1.7, 3.7) * scale,
		CFrame.new(at.X, 2.4 * scale, at.Z),
		tint,
		Enum.Material.SmoothPlastic
	)
	cap.Shape = Enum.PartType.Ball
end

local function trackFor(levelData: any, state: any): any
	local tracks = levelData.Tracks or {}
	local requested = type(state) == "table" and (state.trackId or state.TrackId or state.trackName or state.TrackName)
	for _, track in ipairs(tracks) do
		if requested and (track.Id == requested or track.Name == requested) then
			return track
		end
	end
	return tracks[1]
end

function WorldView.new(config: any, levelData: any): any
	local old = Workspace:FindFirstChild("RaceWorld")
	if old then
		old:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "RaceWorld"
	root.Parent = Workspace
	local self =
		setmetatable({ config = config, levelData = levelData, root = root, trackId = nil, elapsed = 0 }, WorldView)
	self:_applyLighting("castle_gardens")
	self:_buildTrack(trackFor(levelData, nil))
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = (config.Camera and config.Camera.FieldOfView) or 60
	end
	return self
end

function WorldView:_applyLighting(theme: string)
	local backgrounds = {
		castle_gardens = Color3.fromRGB(139, 205, 255),
		sunny_farm = Color3.fromRGB(164, 220, 255),
		coastal_harbor = Color3.fromRGB(110, 196, 240),
		starry_space = Color3.fromRGB(21, 27, 70),
	}
	Lighting.ClockTime = if theme == "starry_space" then 0 else 14
	Lighting.Brightness = if theme == "starry_space" then 2 else 2.4
	Lighting.Ambient = if theme == "starry_space" then Color3.fromRGB(77, 82, 145) else Color3.fromRGB(135, 143, 163)
	Lighting.OutdoorAmbient = Color3.fromRGB(160, 170, 185)
	Lighting.GlobalShadows = true
	Lighting.FogColor = backgrounds[theme]
	Lighting.FogStart = 260
	Lighting.FogEnd = 700
	local atmosphere = Lighting:FindFirstChild("RaceAtmosphere") :: Atmosphere?
	if not atmosphere then
		atmosphere = Instance.new("Atmosphere")
		atmosphere.Name = "RaceAtmosphere"
		atmosphere.Parent = Lighting
	end
	atmosphere.Color = backgrounds[theme]
	atmosphere.Decay = Color3.fromRGB(205, 218, 245)
	atmosphere.Density = 0.18
	atmosphere.Glare = 0.14
	atmosphere.Haze = 1.1
	local correction = Lighting:FindFirstChild("RaceColorCorrection") :: ColorCorrectionEffect?
	if not correction then
		correction = Instance.new("ColorCorrectionEffect")
		correction.Name = "RaceColorCorrection"
		correction.Parent = Lighting
	end
	correction.Saturation = 0.12
	correction.Contrast = 0.04
end

function WorldView:_buildTrack(track: any)
	if not track or self.trackId == track.Id then
		return
	end
	self.root:ClearAllChildren()
	self.trackId = track.Id
	local theme = track.Theme or "castle_gardens"
	self.theme = theme
	local trackColors = {
		castle_gardens = {
			grass = Color3.fromRGB(72, 172, 100),
			road = Color3.fromRGB(73, 78, 94),
			curb = Color3.fromRGB(255, 83, 95),
			accent = Color3.fromRGB(255, 219, 93),
		},
		sunny_farm = {
			grass = Color3.fromRGB(148, 205, 104),
			road = Color3.fromRGB(93, 91, 81),
			curb = Color3.fromRGB(250, 235, 203),
			accent = Color3.fromRGB(255, 209, 72),
		},
		coastal_harbor = {
			grass = Color3.fromRGB(72, 178, 175),
			road = Color3.fromRGB(80, 91, 106),
			curb = Color3.fromRGB(255, 244, 225),
			accent = Color3.fromRGB(255, 119, 95),
		},
		starry_space = {
			grass = Color3.fromRGB(24, 28, 68),
			road = Color3.fromRGB(39, 45, 89),
			curb = Color3.fromRGB(255, 255, 255),
			accent = Color3.fromRGB(255, 81, 191),
		},
	}
	local palette = trackColors[theme] or trackColors.castle_gardens
	local scenery = Instance.new("Folder")
	scenery.Name = "Scenery"
	scenery.Parent = self.root
	local road = Instance.new("Folder")
	road.Name = "Track"
	road.Parent = self.root
	local waypoints = track.Waypoints or {}
	if #waypoints < 2 then
		return
	end
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, raw in ipairs(waypoints) do
		local p = point(raw)
		minX, maxX = math.min(minX, p.X), math.max(maxX, p.X)
		minZ, maxZ = math.min(minZ, p.Z), math.max(maxZ, p.Z)
	end
	local center = Vector3.new((minX + maxX) / 2, -1.4, (minZ + maxZ) / 2)
	makePart(
		scenery,
		"Infield",
		Vector3.new(maxX - minX + 100, 1, maxZ - minZ + 100),
		CFrame.new(center),
		palette.grass,
		Enum.Material.Grass
	)
	for index = 1, #waypoints - 1 do
		local a, b = point(waypoints[index]), point(waypoints[index + 1])
		local frame, length, direction = segmentFrame(a, b, 0)
		local width = track.Width or 18
		makePart(
			road,
			"RoadSegment",
			Vector3.new(width, 0.65, length + 2),
			frame,
			palette.road,
			Enum.Material.Asphalt,
			true
		)
		local side = Vector3.new(-direction.Z, 0, direction.X)
		for _, sign in ipairs({ -1, 1 }) do
			local edge = (a + b) * 0.5 + side * (sign * (width / 2 + 0.35))
			makePart(
				road,
				"ColorCurb",
				Vector3.new(1.1, 0.82, length + 1),
				CFrame.lookAt(
					Vector3.new(edge.X, 0.02, edge.Z),
					Vector3.new(edge.X + direction.X, 0.02, edge.Z + direction.Z)
				),
				palette.curb,
				Enum.Material.SmoothPlastic,
				true
			)
		end
		-- Short bright lane dashes make the racing line readable at a glance.
		local dashCount = math.max(1, math.floor(length / 13))
		for dash = 1, dashCount do
			local t = dash / (dashCount + 1)
			local p = a:Lerp(b, t)
			makePart(
				road,
				"LaneDash",
				Vector3.new(0.25, 0.03, 3.2),
				CFrame.lookAt(Vector3.new(p.X, 0.35, p.Z), Vector3.new(p.X + direction.X, 0.35, p.Z + direction.Z)),
				Color3.fromRGB(238, 238, 232),
				Enum.Material.SmoothPlastic
			)
		end
	end
	-- Finish stripe crosses the road at the first waypoint.
	local startPoint = point(waypoints[1])
	local nextPoint = point(waypoints[2])
	local startDirection = (nextPoint - startPoint).Unit
	local startSide = Vector3.new(-startDirection.Z, 0, startDirection.X)
	for stripe = -4, 3 do
		local p = startPoint + startSide * (stripe * (track.Width or 18) / 8)
		makePart(
			road,
			"FinishStripe",
			Vector3.new((track.Width or 18) / 8, 0.04, 1.8),
			CFrame.new(p.X, 0.36, p.Z) * CFrame.Angles(0, math.atan2(startDirection.X, startDirection.Z), 0),
			if stripe % 2 == 0 then Color3.new(1, 1, 1) else Color3.fromRGB(30, 30, 34),
			Enum.Material.SmoothPlastic
		)
	end
	-- Theme scenery stays outside the road edges.
	local foliage = if theme == "sunny_farm"
		then Color3.fromRGB(83, 166, 78)
		elseif theme == "coastal_harbor" then Color3.fromRGB(49, 155, 132)
		else Color3.fromRGB(68, 177, 101)
	for index = 1, #waypoints - 1 do
		local a, b = point(waypoints[index]), point(waypoints[index + 1])
		local _, length, direction = segmentFrame(a, b, 0)
		local side = Vector3.new(-direction.Z, 0, direction.X)
		local count = math.max(1, math.floor(length / 24))
		for item = 1, count do
			local t = item / (count + 1)
			local base = a:Lerp(b, t)
			for _, sign in ipairs({ -1, 1 }) do
				local at = base + side * (sign * ((track.Width or 18) / 2 + 9 + (item % 2) * 3))
				if theme == "starry_space" then
					local star = makePart(
						scenery,
						"TracksideStar",
						Vector3.new(1.5, 1.5, 1.5),
						CFrame.new(at.X, 5 + (item % 3), at.Z),
						palette.accent,
						Enum.Material.Neon
					)
					star.Shape = Enum.PartType.Ball
				elseif theme == "sunny_farm" and item % 3 == 0 then
					addMushroom(
						scenery,
						at,
						if item % 2 == 0 then Color3.fromRGB(240, 78, 76) else Color3.fromRGB(255, 206, 65),
						0.72
					)
				else
					addTree(scenery, at, 0.78 + (item % 3) * 0.09, foliage)
				end
			end
		end
	end
	self:_applyLighting(theme)
	local sky = Lighting:FindFirstChild("RaceAtmosphere")
	if sky and sky:IsA("Atmosphere") then
		sky.Color = if theme == "starry_space"
			then Color3.fromRGB(110, 119, 216)
			elseif theme == "coastal_harbor" then Color3.fromRGB(123, 205, 247)
			elseif theme == "sunny_farm" then Color3.fromRGB(164, 220, 255)
			else Color3.fromRGB(139, 205, 255)
	end
end

function WorldView:update(state: any, deltaTime: number?)
	if type(state) ~= "table" then
		return
	end
	local track = trackFor(self.levelData, state)
	if track then
		self:_buildTrack(track)
	end
	self.elapsed += deltaTime or 0
	local player = state.player or state.localPlayer or state.kart
	local camera = Workspace.CurrentCamera
	if not player or not camera then
		return
	end
	local x = tonumber(player.x or player.X) or 0
	local z = tonumber(player.z or player.Z) or 0
	local y = tonumber(player.height or player.altitude or player.y) or 0
	local heading = tonumber(player.heading or player.rotation or player.yaw) or 0
	local forward = Vector3.new(-math.sin(heading), 0, -math.cos(heading))
	local height = (self.config.Camera and self.config.Camera.Height) or 32
	local behind = (self.config.Camera and self.config.Camera.OffsetZ) or 24
	local target = Vector3.new(x, y + 0.8, z)
	local cameraPosition = target - forward * behind + Vector3.new(0, height, 0)
	camera.CameraType = Enum.CameraType.Scriptable
	local baseFieldOfView = (self.config.Camera and self.config.Camera.FieldOfView) or 60
	local speed = math.abs(tonumber(player.speed or player.velocity) or 0)
	camera.FieldOfView = math.clamp(baseFieldOfView + math.min(speed, 34) * 0.16, baseFieldOfView, baseFieldOfView + 6)
	camera.CFrame = CFrame.lookAt(cameraPosition, target + forward * 7)
end

function WorldView:render(state: any, deltaTime: number?)
	self:update(state, deltaTime)
end

return WorldView
