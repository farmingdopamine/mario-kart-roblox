--!strict
-- Client-side presentation for karts, rivals, dropped items, and transient effects.
-- The renderer reads simulation snapshots only; it never changes race state.

local EntityView = {}
EntityView.__index = EntityView

type EntityRecord = {
	model: Model,
	parts: { [string]: BasePart },
	lastSeen: number,
	kind: string?,
}

type EffectRecord = {
	part: Part,
	untilTime: number,
	duration: number,
}

local KART_COLORS = {
	Color3.fromRGB(255, 92, 122),
	Color3.fromRGB(83, 192, 255),
	Color3.fromRGB(255, 206, 73),
	Color3.fromRGB(112, 224, 143),
	Color3.fromRGB(184, 132, 255),
	Color3.fromRGB(255, 145, 72),
}
local ITEM_COLORS = {
	banana = Color3.fromRGB(255, 224, 74),
	coin = Color3.fromRGB(255, 202, 55),
	shell = Color3.fromRGB(74, 205, 112),
	green_shell = Color3.fromRGB(74, 205, 112),
	red_shell = Color3.fromRGB(235, 72, 84),
	blue_shell = Color3.fromRGB(84, 139, 255),
	mushroom = Color3.fromRGB(235, 72, 84),
	star = Color3.fromRGB(255, 240, 118),
	itembox = Color3.fromRGB(83, 192, 255),
}

local function firstValue(source: any, ...: string): any
	if type(source) ~= "table" then
		return nil
	end
	for index = 1, select("#", ...) do
		local key = select(index, ...)
		local value = source[key]
		if value ~= nil then
			return value
		end
	end
	return nil
end

local function asArray(value: any): { any }
	if type(value) ~= "table" then
		return {}
	end
	local result = {}
	for _, item in pairs(value) do
		table.insert(result, item)
	end
	return result
end

local function positionOf(entity: any): Vector3
	local position = firstValue(entity, "position", "Position", "pos", "location")
	if typeof(position) == "Vector3" then
		return position
	elseif typeof(position) == "Vector2" then
		return Vector3.new(position.X, 0, position.Y)
	elseif type(position) == "table" then
		local x = tonumber(firstValue(position, "x", "X", "[1]")) or tonumber(position[1]) or 0
		local y = tonumber(firstValue(position, "y", "Y")) or 0
		local z = tonumber(firstValue(position, "z", "Z")) or tonumber(position[3]) or tonumber(position[2]) or 0
		return Vector3.new(x, y, z)
	end
	local x = tonumber(firstValue(entity, "x", "X")) or 0
	local y = tonumber(firstValue(entity, "y", "Y")) or 0
	local z = tonumber(firstValue(entity, "z", "Z")) or 0
	return Vector3.new(x, y, z)
end

local function yawOf(entity: any): number
	local rotation = firstValue(entity, "rotation", "heading", "yaw", "angle")
	if typeof(rotation) == "Vector3" then
		return rotation.Y
	elseif type(rotation) == "table" then
		return tonumber(firstValue(rotation, "y", "Y")) or 0
	elseif type(rotation) == "number" then
		return rotation
	end
	return 0
end

local function colorOf(entity: any, fallback: Color3): Color3
	local color = firstValue(entity, "color", "Color")
	if typeof(color) == "Color3" then
		return color
	elseif type(color) == "table" then
		local r = tonumber(color[1]) or tonumber(color.r) or 255
		local g = tonumber(color[2]) or tonumber(color.g) or 255
		local b = tonumber(color[3]) or tonumber(color.b) or 255
		return Color3.fromRGB(r, g, b)
	end
	return fallback
end

local function makePart(parent: Instance, name: string, size: Vector3, color: Color3, shape: Enum.PartType?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Shape = shape or Enum.PartType.Block
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = true
	part.Parent = parent
	return part
end

local function makeKart(parent: Instance, name: string, color: Color3): EntityRecord
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	local parts: { [string]: BasePart } = {}
	parts.chassis = makePart(model, "Chassis", Vector3.new(3.2, 0.7, 4.2), color)
	parts.nose = makePart(model, "Nose", Vector3.new(2.25, 0.42, 1.05), color:Lerp(Color3.new(1, 1, 1), 0.18))
	parts.driver = makePart(model, "Driver", Vector3.new(1.15, 1.25, 1.1), Color3.fromRGB(242, 190, 151))
	parts.helmet =
		makePart(model, "Helmet", Vector3.new(1.25, 0.65, 1.25), Color3.fromRGB(248, 248, 248), Enum.PartType.Ball)
	parts.wheelFL = makePart(
		model,
		"WheelFrontLeft",
		Vector3.new(0.7, 0.7, 0.55),
		Color3.fromRGB(35, 36, 43),
		Enum.PartType.Cylinder
	)
	parts.wheelFR = makePart(
		model,
		"WheelFrontRight",
		Vector3.new(0.7, 0.7, 0.55),
		Color3.fromRGB(35, 36, 43),
		Enum.PartType.Cylinder
	)
	parts.wheelRL = makePart(
		model,
		"WheelRearLeft",
		Vector3.new(0.8, 0.8, 0.65),
		Color3.fromRGB(35, 36, 43),
		Enum.PartType.Cylinder
	)
	parts.wheelRR = makePart(
		model,
		"WheelRearRight",
		Vector3.new(0.8, 0.8, 0.65),
		Color3.fromRGB(35, 36, 43),
		Enum.PartType.Cylinder
	)
	return { model = model, parts = parts, lastSeen = 0, kind = nil }
end

local function makeItem(parent: Instance, name: string, kind: string): EntityRecord
	local normalizedKind = string.lower(kind)
	local color = ITEM_COLORS[normalizedKind] or Color3.fromRGB(255, 209, 92)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	local shape = if normalizedKind == "itembox" then Enum.PartType.Block else Enum.PartType.Ball
	local size = if normalizedKind == "itembox" then Vector3.new(1.8, 1.8, 1.8) else Vector3.new(1.2, 1.2, 1.2)
	local item = makePart(model, "Item", size, color, shape)
	item.Material = Enum.Material.Neon
	return { model = model, parts = { item = item }, lastSeen = 0, kind = string.lower(kind) }
end

local function setPartCFrame(part: BasePart?, base: CFrame, offset: Vector3, rotation: CFrame?)
	if part then
		part.CFrame = base * CFrame.new(offset) * (rotation or CFrame.identity)
	end
end

local function itemKind(entity: any): string
	local kind = firstValue(entity, "kind", "type", "itemType", "name")
	return if type(kind) == "string" then kind else "item"
end

function EntityView.new(configOrParent: any?, _levelData: any?): any
	local root = Instance.new("Folder")
	root.Name = "RaceEntities"
	local parent = if typeof(configOrParent) == "Instance" then configOrParent else workspace
	root.Parent = parent
	local config = if type(configOrParent) == "table" then configOrParent else {}
	local self = setmetatable({
		root = root,
		config = config,
		kartsFolder = Instance.new("Folder"),
		itemsFolder = Instance.new("Folder"),
		effectsFolder = Instance.new("Folder"),
		karts = {} :: { [string]: EntityRecord },
		items = {} :: { [string]: EntityRecord },
		effects = {} :: { EffectRecord },
		effectPool = {} :: { EffectRecord },
		frame = 0,
	}, EntityView)
	self.kartsFolder.Name = "Karts"
	self.kartsFolder.Parent = root
	self.itemsFolder.Name = "Items"
	self.itemsFolder.Parent = root
	self.effectsFolder.Name = "Effects"
	self.effectsFolder.Parent = root
	local configuredKartColor = config.Colors and config.Colors.Kart
	if type(configuredKartColor) == "table" then
		KART_COLORS[1] = Color3.fromRGB(
			tonumber(configuredKartColor[1]) or 255,
			tonumber(configuredKartColor[2]) or 92,
			tonumber(configuredKartColor[3]) or 122
		)
	end
	return self
end

function EntityView:_upsertKart(id: string, entity: any, isPlayer: boolean)
	local record = self.karts[id]
	local color =
		colorOf(entity, if isPlayer then KART_COLORS[1] else KART_COLORS[(tonumber(id) or 1) % #KART_COLORS + 1])
	if not record then
		record = makeKart(self.kartsFolder, (if isPlayer then "Player_" else "Rival_") .. id, color)
		self.karts[id] = record
	end
	record.lastSeen = self.frame
	local position = positionOf(entity)
	local y = tonumber(firstValue(entity, "height", "altitude")) or position.Y
	-- Simulation heading is measured from +X toward +Z; Roblox models face -Z.
	local base = CFrame.new(position.X, y + 0.9, position.Z) * CFrame.Angles(0, yawOf(entity) - math.pi / 2, 0)
	local p = record.parts
	setPartCFrame(p.chassis, base, Vector3.new(0, 0.05, 0))
	setPartCFrame(p.nose, base, Vector3.new(0, 0.22, -1.28))
	setPartCFrame(p.driver, base, Vector3.new(0, 0.93, 0.15))
	setPartCFrame(p.helmet, base, Vector3.new(0, 1.72, 0.1))
	setPartCFrame(p.wheelFL, base, Vector3.new(-1.35, -0.32, -1.15), CFrame.Angles(0, 0, math.pi / 2))
	setPartCFrame(p.wheelFR, base, Vector3.new(1.35, -0.32, -1.15), CFrame.Angles(0, 0, math.pi / 2))
	setPartCFrame(p.wheelRL, base, Vector3.new(-1.35, -0.32, 1.2), CFrame.Angles(0, 0, math.pi / 2))
	setPartCFrame(p.wheelRR, base, Vector3.new(1.35, -0.32, 1.2), CFrame.Angles(0, 0, math.pi / 2))
	local boost = firstValue(entity, "boostRemaining", "boosting", "boost")
	if (type(boost) == "number" and boost > 0) or boost == true or firstValue(entity, "drifting") == true then
		self:_emit(base:PointToWorldSpace(Vector3.new(0, 0.45, 2.15)), color, 0.18)
	end

	local heldItem = firstValue(entity, "item", "heldItem")
	local heldId = "held_" .. id
	if heldItem ~= nil and heldItem ~= false then
		self:_upsertItem(heldId, { kind = heldItem, position = position + Vector3.new(0, 2.75, 0) })
	else
		self:_removeItem(heldId)
	end
end

function EntityView:_upsertItem(id: string, entity: any)
	local kind = itemKind(entity)
	local record = self.items[id]
	if record and record.kind ~= string.lower(kind) then
		record.model:Destroy()
		record = nil
		self.items[id] = nil
	end
	if not record then
		record = makeItem(self.itemsFolder, "Item_" .. id .. "_" .. kind, kind)
		self.items[id] = record
	end
	record.lastSeen = self.frame
	local position = positionOf(entity)
	local part = record.parts.item
	if part then
		part.CFrame =
			CFrame.new(position + Vector3.new(0, 1.1 + math.sin(os.clock() * 3 + (tonumber(id) or 0)) * 0.12, 0))
	end
end

function EntityView:_removeItem(id: string)
	local record = self.items[id]
	if record then
		record.model:Destroy()
		self.items[id] = nil
	end
end

function EntityView:_emit(position: Vector3, color: Color3, lifetime: number)
	local now = os.clock()
	local effect = table.remove(self.effectPool)
	if not effect then
		local part =
			makePart(self.effectsFolder, "BoostSpark", Vector3.new(0.45, 0.45, 0.45), color, Enum.PartType.Ball)
		part.Material = Enum.Material.Neon
		effect = { part = part, untilTime = 0, duration = lifetime }
	end
	effect.part.Color = color
	effect.part.CFrame = CFrame.new(position)
	effect.part.Transparency = 0.05
	effect.part.Size = Vector3.new(0.45, 0.45, 0.45)
	effect.untilTime = now + lifetime
	effect.duration = lifetime
	table.insert(self.effects, effect)
end

function EntityView:_updateEffects()
	local now = os.clock()
	for index = #self.effects, 1, -1 do
		local effect = self.effects[index]
		local remaining = effect.untilTime - now
		if remaining <= 0 then
			effect.part.Transparency = 1
			table.remove(self.effects, index)
			table.insert(self.effectPool, effect)
		else
			effect.part.Transparency = 1 - math.clamp(remaining / effect.duration, 0, 1)
			effect.part.Size = Vector3.one * (0.2 + remaining * 1.4)
		end
	end
end

-- Accepts a simulation snapshot with player/kart/racer and item arrays or maps.
-- Stable ids preserve instances across frames, which keeps the scene allocation light.
function EntityView:render(state: any)
	if type(state) ~= "table" then
		return
	end
	self.frame += 1
	local player = firstValue(state, "player", "localPlayer", "kart")
	if player then
		self:_upsertKart("player", player, true)
	end

	local racers = asArray(firstValue(state, "racers", "karts", "rivals", "opponents"))
	for index, racer in ipairs(racers) do
		local isPlayer = racer == player or firstValue(racer, "isPlayer", "local") == true
		local id = tostring(firstValue(racer, "id", "userId", "name") or index)
		if isPlayer then
			self:_upsertKart("player", racer, true)
		else
			self:_upsertKart(id, racer, false)
		end
	end

	for id, record in pairs(self.karts) do
		if record.lastSeen ~= self.frame then
			record.model:Destroy()
			self.karts[id] = nil
		end
	end

	for index, item in ipairs(asArray(firstValue(state, "items", "pickups", "projectiles", "hazards"))) do
		local id = tostring(firstValue(item, "id", "guid") or index)
		self:_upsertItem(id, item)
	end
	local itemBoxes = firstValue(state, "itemBoxes")
	local collected = firstValue(state, "itemBoxesCollected") or {}
	local elapsed = tonumber(firstValue(state, "elapsed", "time")) or 0
	for index, itemBox in ipairs(asArray(itemBoxes)) do
		local availableAt = tonumber(collected[index]) or 0
		local id = "box_" .. tostring(index)
		if availableAt <= elapsed then
			self:_upsertItem(id, { kind = "itembox", position = itemBox })
		else
			self:_removeItem(id)
		end
	end
	for id, record in pairs(self.items) do
		if record.lastSeen ~= self.frame then
			record.model:Destroy()
			self.items[id] = nil
		end
	end

	for _, effect in ipairs(asArray(firstValue(state, "effects", "visualEffects"))) do
		local effectColor = colorOf(effect, Color3.fromRGB(255, 209, 92))
		local lifetime = math.clamp(tonumber(firstValue(effect, "lifetime", "duration")) or 0.18, 0.05, 2)
		self:_emit(positionOf(effect), effectColor, lifetime)
	end
	self:_updateEffects()
end

function EntityView:destroy()
	if self.root then
		self.root:Destroy()
	end
	table.clear(self.karts)
	table.clear(self.items)
	table.clear(self.effects)
	table.clear(self.effectPool)
end

return EntityView
