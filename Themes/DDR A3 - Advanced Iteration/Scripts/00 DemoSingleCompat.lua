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
function DemoSingleAllowedStyleTypes()
    pending = false
    local version = Version()
    if version:match("^0%.4%.19") then
        if ready then
            pending = true
            Trace("[DemoSingleCompat] armed legacy pre-song style pin version=" .. version)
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
            if not Version():match("^0%.4%.19") then return end
            local style = GAMESTATE:GetCurrentStyle()
            if not style then
                Trace("[DemoSingleCompat] ERROR: no style at legacy pre-song event")
                return
            end
            local before = style:GetName()
            GAMESTATE:SetCurrentStyle("versus")
            local selected = GAMESTATE:GetCurrentStyle()
            Trace("[DemoSingleCompat] legacy pre-song style=" .. tostring(before)
                .. " -> " .. tostring(selected and selected:GetName())
                .. " steps=" .. tostring(selected and selected:GetStepsType()))
        end,
        ScreenChangedMessageCommand=function() pending = false end,
        OffCommand=function() pending = false; ready = false end,
    }
end
