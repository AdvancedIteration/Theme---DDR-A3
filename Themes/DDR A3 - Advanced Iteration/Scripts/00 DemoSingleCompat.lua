-- Demo chart compatibility: native chart filter in 0.5; pre-song style pin in 0.4.19.
-- The old native Init reads AllowStyleTypes, chooses a style, broadcasts
-- PlayModeChanged, then ScreenJukebox::SetSong chooses charts for that style.
local pending = false
local ready = false
local function Version()
    if type(ProductVersion) ~= "function" then return "unknown" end
    local ok, value = pcall(ProductVersion)
    return ok and tostring(value) or "unknown"
end
-- LTS Windows builds also advertise 0.4-git-<hash> as ProductVersion.
local function Legacy(version)
    return version:match("^0%.4%.19") or version:match("^0%.4%-git%-")
end
function DemoSingleAllowedStyleTypes()
    pending = false
    local version = Version()
    if Legacy(version) then
        if ready then
            pending = true
        else
            Trace("[DemoSingleCompat] ERROR: legacy guard not ready")
        end
    end
    return "TwoPlayersTwoSides"
end
function DemoSingleGuardActor()
    return Def.Actor{
        InitCommand=function() ready = true end,
        PlayModeChangedMessageCommand=function()
            if not pending then return end
            pending = false -- consume once; SetCurrentStyle may broadcast other messages.
            if not Legacy(Version()) then return end
            local style = GAMESTATE:GetCurrentStyle()
            if not style then
                Trace("[DemoSingleCompat] ERROR: no style at legacy pre-song event")
                return
            end
            local before = style:GetName()
            GAMESTATE:SetCurrentStyle("versus")
            local selected = GAMESTATE:GetCurrentStyle()
        end,
        ScreenChangedMessageCommand=function() pending = false end,
        OffCommand=function() pending = false; ready = false end,
    }
end
