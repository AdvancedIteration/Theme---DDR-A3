-- Both songs use the same captions. WORLD must wait for OnCommand
-- because its overlay can be prepared during the stage information screen.
local variant = ...
local world = variant == "World"
local lang = Language()
local prefix = (lang == "jp_" or lang == "kor_") and lang or ""
local delay = (world or GetUserPref("OptionRowSongTiming") == "DDR") and 0 or 2
local cues = world and {{3,2.7}, {6,3.7}, {10,4.3}}
                   or {{4.3,4.7}, {9,4.3}, {13.3,4.3}}

local t = Def.ActorFrame{
    InitCommand=function(s)
        s:x(_screen.cx):y(SCREEN_BOTTOM - (world and 100 or 120)):zoom(world and 0.55 or 0.667)
    end,
}
for i, cue in ipairs(cues) do
    local function show(s)
        s:diffusealpha(0):sleep(delay + cue[1]):diffusealpha(1):sleep(cue[2]):diffusealpha(0)
    end
    t[#t+1] = LoadActor(prefix..i..".png")..{
        InitCommand=function(s)
            if prefix ~= "" then s:y(14) end
            if world then s:diffusealpha(0) else show(s) end
        end,
        OnCommand=world and function(s) s:stoptweening() show(s) end or nil,
    }
end
return t
