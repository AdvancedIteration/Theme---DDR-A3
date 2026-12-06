-- Approved display-title rules. Applied only to the Theme's standalone movie.
-- Native widescreen wins over historical rules after a video replacement.
local titleRules = {
    ["ACROSS WORLD"] = "fit_width",
    ["Cheerleader"] = "fit_height_black",
    ["Dance Dance Revolution"] = "fit_width",
    ["Gamelan de Couple"] = "fit_width",
    ["Illegal Function Call"] = "fit_height_black",
    ["JOKER"] = "fit_width",
    ["KI・SE・KI (DDR edit)"] = "fit_height_blur",
    ["LA BAMBA"] = "fit_height_black",
    ["Starry HEAVEN"] = "fit_width",
    ["The Island Song"] = "fit_width",
    ["Twin Bee -Generation X-"] = "fit_height_black",
    ["VEGA"] = "fit_height_black",
    ["You're Not Here"] = "fit_height_black",
    ["Your Rain(RAGE MIX)"] = "fit_height_black",
    ["bag"] = "fit_width",
    ["女々しくて"] = "fit_height_black",
    ["腐れ外道とチョコレゐト"] = "fit_height_black",
}

function SongBackgroundVideoLayout(song, width, height, videoStage)
    if not song or videoStage or not width or not height or width<=0 or height<=0 then return nil end
    -- Existing declarations and stage movies retain their own display path.
    local changes=SongSimfileChanges(song)
    if not changes then return nil end
    for _,list in ipairs({changes.bg or {},changes.fg or {}}) do
        for _,entry in ipairs(list) do
            local file=entry.file or ""
            if file~="" and file:lower()~="-nosongbg-" then return nil end
        end
    end
    if width/height >= 16/9-.05 then return "native_wide" end
    return titleRules[song:GetDisplayFullTitle()]
end
