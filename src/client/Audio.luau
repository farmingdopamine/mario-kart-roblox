-- Local race audio. Sound asset ids can be supplied through Config.Audio:
-- { MusicId = "rbxassetid://...", Cues = { Start = "rbxassetid://..." } }
-- Music stays optional so a project can provide its own licensed soundtrack.
local SoundService = game:GetService("SoundService")

local Audio = {}
Audio.__index = Audio

local FALLBACK_CUE_ID = "rbxasset://sounds/electronicpingshort.wav"

local CUE_SETTINGS = {
	Start = { volume = 0.65, speed = 1.0 },
	Countdown = { volume = 0.55, speed = 1.25 },
	Drift = { volume = 0.28, speed = 0.8 },
	Boost = { volume = 0.55, speed = 1.5 },
	Item = { volume = 0.5, speed = 1.1 },
	Lap = { volume = 0.65, speed = 1.35 },
	Finish = { volume = 0.8, speed = 0.7 },
	Pause = { volume = 0.35, speed = 0.9 },
}

local function soundId(value: any): string?
	if type(value) == "number" and value > 0 then
		return "rbxassetid://" .. tostring(math.floor(value))
	end
	if type(value) == "string" and value ~= "" then
		return value
	end
	return nil
end

local function makeSound(parent: Instance, name: string, id: string, volume: number, looped: boolean): Sound
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = id
	sound.Volume = volume
	sound.Looped = looped
	sound.Parent = parent
	return sound
end

function Audio.new(config: any?): any
	config = if type(config) == "table" then config else {}
	local self = setmetatable({
		config = config,
		cues = {},
		connections = {},
		destroyed = false,
		lastDriftCue = 0,
	}, Audio)

	local musicId = soundId(config.MusicId or config.Music)
	if musicId then
		local music = makeSound(SoundService, "RaceMusic", musicId, tonumber(config.MusicVolume) or 0.32, true)
		music.PlaybackSpeed = tonumber(config.MusicSpeed) or 1
		self.music = music
		music:Play()
	end

	return self
end

function Audio:PlayCue(name: string, options: any?)
	if self.destroyed then
		return
	end
	local key = string.lower(name)
	local settings = CUE_SETTINGS[name]
		or CUE_SETTINGS[string.upper(string.sub(name, 1, 1)) .. string.sub(name, 2)]
		or {}
	local configured = self.config.Cues
	local configuredId = if type(configured) == "table" then soundId(configured[name] or configured[key]) else nil
	local id = configuredId or FALLBACK_CUE_ID
	local opts = if type(options) == "table" then options else {}
	local now = os.clock()
	if name == "Drift" and now - self.lastDriftCue < 0.2 then
		return
	end
	if name == "Drift" then
		self.lastDriftCue = now
	end

	local sound =
		makeSound(SoundService, "RaceCue_" .. name, id, tonumber(opts.Volume) or settings.volume or 0.45, false)
	sound.PlaybackSpeed = tonumber(opts.PlaybackSpeed) or settings.speed or 1
	table.insert(self.cues, sound)
	local endedConnection
	endedConnection = sound.Ended:Connect(function()
		if endedConnection then
			endedConnection:Disconnect()
		end
		for index, connection in ipairs(self.connections) do
			if connection == endedConnection then
				table.remove(self.connections, index)
				break
			end
		end
		for index, cue in ipairs(self.cues) do
			if cue == sound then
				table.remove(self.cues, index)
				break
			end
		end
		sound:Destroy()
	end)
	table.insert(self.connections, endedConnection)
	sound:Play()
end

-- Named helpers keep race code readable and ensure repeated drift ticks do not
-- create a dense stream of overlapping effects.
function Audio:PlayStart()
	self:PlayCue("Start")
end
function Audio:PlayCountdown()
	self:PlayCue("Countdown")
end
function Audio:PlayBoost()
	self:PlayCue("Boost")
end
function Audio:PlayItem()
	self:PlayCue("Item")
end
function Audio:PlayLap()
	self:PlayCue("Lap")
end
function Audio:PlayFinish()
	self:PlayCue("Finish")
end
function Audio:PlayPause()
	self:PlayCue("Pause")
end
function Audio:PlayDrift()
	self:PlayCue("Drift")
end

function Audio:SetMusicEnabled(enabled: boolean)
	if not self.music or self.destroyed then
		return
	end
	if enabled then
		if not self.music.IsPlaying then
			self.music:Play()
		end
	else
		self.music:Pause()
	end
end

function Audio:SetMusicVolume(volume: number)
	if self.music then
		self.music.Volume = math.clamp(volume, 0, 1)
	end
end

function Audio:Destroy()
	if self.destroyed then
		return
	end
	self.destroyed = true
	for _, connection in ipairs(self.connections) do
		connection:Disconnect()
	end
	table.clear(self.connections)
	for _, cue in ipairs(self.cues) do
		cue:Stop()
		cue:Destroy()
	end
	table.clear(self.cues)
	if self.music then
		self.music:Stop()
		self.music:Destroy()
		self.music = nil
	end
end

return Audio
