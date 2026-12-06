-- Cover the first draws of a result handoff while the movie starts rendering underneath.
local pick, holdSeconds, logScreen = ...
holdSeconds = holdSeconds or 0
local posters = {
    ["gold_background.avi"] = "gold",
    ["blue_background.avi"] = "blue",
    ["_galaxy background.mp4"] = "galaxy",
    ["_result background.mp4"] = "result",
}
local poster, loaded
local function Prepare()
    local movie = pick()
    local key = posters[movie:match("[^/]+$")]
    if not key then return false end
    if loaded ~= key then
        local path = THEME:GetPathG("", "ResultBackgroundHandoff/" .. key)
        poster:Load(path):FullScreen()
        loaded = key
    end
    return true
end

local function Start(self)
    local handoff = DDRResultBackgroundHandoff
    if not handoff then return end
    DDRResultBackgroundHandoff = nil
    if GetTimeSinceStart() - handoff > 15 or not Prepare() then return end
    if logScreen then Trace("[SelectHandoff] shown " .. logScreen .. " " .. loaded) end
    local frames, elapsed = 0, 0
    poster:stoptweening():diffusealpha(1)
    self:SetUpdateFunction(function(actor, dt)
        frames = frames + 1
        if frames > 1 then elapsed = elapsed + dt end
        if frames < 3 or elapsed < holdSeconds then return end
        actor:SetUpdateFunction(nil)
        poster:linear(0.045):diffusealpha(0)
        if logScreen then Trace("[SelectHandoff] fade " .. logScreen .. string.format(" after %.0fms (%d updates)", elapsed * 1000, frames)) end
    end)
end

return Def.ActorFrame {
    BeginCommand = Start,
    OnCommand = logScreen and Start or nil,
    OffCommand = function(self)
        self:SetUpdateFunction(nil)
        poster:stoptweening():diffusealpha(0)
    end,
    Def.Sprite {
        InitCommand = function(self) poster = self; self:diffusealpha(0) end,
    },
}
