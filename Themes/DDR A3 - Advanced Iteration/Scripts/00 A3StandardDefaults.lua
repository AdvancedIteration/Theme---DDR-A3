-- Initial defaults from Step Environment Manager/theme.json, a3-standard.
-- Existing Theme configurations retain their current settings.
local themeDefaults = {
    ["BoomSync"] = "BPM Sync",
    ["CardLoginDefaultSide"] = "P1",
    ["CharacterSync"] = "BPM Sync",
    ["DiscoStars"] = "Normal",
    ["ExtraStageType"] = "NORMAL",
    ["HoldWindowOn"] = "Off",
    ["HoldWindowSec"] = "0.45",
    ["LeagueAuto"] = "On",
    ["LeaguePeriod"] = "60S",
    ["LevelConvertGroups"] = "LCG3\nG\t3031202d2064647220317374\t1\nG\t3032202d2064647220326e646d6978\t1\nG\t3033202d20646472203372646d6978\t1\nG\t3034202d20646472203474686d6978\t1\nG\t3035202d20646472203574686d6978\t1\nG\t3036202d20646472206d6178\t1\nG\t3037202d20646472206d617832\t1\nG\t3038202d206464722065787472656d65\t1\nG\t3039202d206464722073757065726e6f7661\t1\nG\t3130202d206464722073757065726e6f766132\t1\nG\t3131202d206464722078\t0\nG\t3132202d20646472207832\t0\nG\t3133202d2064647220783320767320326e646d6978\t0\nG\t3134202d206464722032303133\t0\nG\t3135202d206464722032303134\t0\nG\t3136202d206464722061\t0\nG\t3137202d2064647220613230\t0\nG\t3138202d206464722061323020706c7573\t0\nG\t3230202d20646472206133\t0\nG\t3231202d2064647220776f726c64\t0\nG\t666f6f6e6d6978\t1\nG\t666f6f6e6d69782032\t1\nG\t666f6f6e6d697820706c7573\t1\nG\t6f7574666f78\t0\nG\t706f7063616e6479\t1\nG\t706f7063616e647932\t1\nG\t706f7063616e647932202d7477696e6b6c652d\t1\nG\t737472216b65\t1\n",
    ["Mate1"] = "None",
    ["Mate2"] = "None",
    ["Mate3"] = "None",
    ["NTOption"] = "On",
    ["OptionRowBPM"] = "Name",
    ["OptionRowComboUnderField"] = "true",
    ["OptionRowCutIns"] = "Off",
    ["OptionRowEXScore"] = "Off",
    ["OptionRowGameplayBackground"] = "DanceStages",
    ["OptionRowGoldenLeague"] = "Off",
    ["OptionRowGrooveRadar"] = "Wiki",
    ["OptionRowJudgementAnimation"] = "Normal",
    ["OptionRowLevelConvert"] = "Off",
    ["OptionRowModel"] = "Gold",
    ["OptionRowSkillAttack"] = "Off",
    ["OptionRowSpeedDisplay"] = "Off",
    ["OptionRowStreamMode"] = "Off",
    ["OptionSet"] = "GRANDPRIX",
    ["RMStage"] = "Random Movies",
    ["SkillAttackArea"] = "JP-40",
    ["TimingMode"] = "DDR",
    ["DDRSeriesOnly"] = "Off",
}
local nativeDefaults = {
    ["Announcer"] = "DDR A",
    ["CoinMode"] = "Home",
    ["SongsPerPlay"] = "3",
    ["AutoPlay"] = "Human",
    ["GimmickMode"] = "1",
    ["EventMode"] = "0",
    ["MenuTimer"] = "0",
    ["OnlyDedicatedMenuButtons"] = "1",
    ["TimingWindowScale"] = "0.840000",
    ["TimingWindowAdd"] = "0.000000",
    ["AllowExtraStage"] = "0",
    ["VideoRenderers"] = "opengl",
    ["Vsync"] = "1",
    ["FastLoad"] = "1",
    ["FastLoadAdditionalSongs"] = "1",
}

local folder = "Save/UserPrefs/" .. THEME:GetThemeDisplayName() .. "/"
local marker = folder .. "A3StandardInitialized.cfg"
local function read(path)
    if not FILEMAN:DoesFileExist(path) then return nil end
    local file = RageFileUtil.CreateRageFile()
    local result = nil
    if file:Open(path, 1) then result = file:Read() end
    file:destroy()
    return result
end
local function write(path, value)
    local file = RageFileUtil.CreateRageFile()
    local ok = file:Open(path, 2)
    if ok then file:Write(value) end
    file:destroy()
    return ok and read(path) == value
end
local function initialize()
    local state = read(marker)
    if state == "done" then return end
    if state ~= "pending" then
        for _, name in ipairs(FILEMAN:GetDirListing(folder, false, false) or {}) do
            if name:lower():match("%.cfg$") and name~="VsyncInitialized.cfg" then return end
        end
        if not write(marker, "pending") then
            Trace("[A3StandardDefaults] Cannot create initialization marker")
            return
        end
    end
    for key, value in pairs(themeDefaults) do
        if not write(folder .. key .. ".cfg", value) then
            Trace("[A3StandardDefaults] Initialization pending: " .. key)
            return
        end
    end
    for key, value in pairs(nativeDefaults) do
        if key~="Vsync" or read(folder.."VsyncInitialized.cfg")~="done" then
        local ok, current = pcall(function() return PREFSMAN:GetPreference(key) end)
        if ok and current ~= nil then
            local target = value
            if type(current) == "boolean" then target = value == "1" or value == "true"
            elseif type(current) == "number" then
                if key == "AutoPlay" then target = ({Human=0,Autoplay=1,CPU=2})[value]
                elseif key == "CoinMode" then target = ({Home=0,Pay=1,Free=2})[value]
                else target = tonumber(value) end
            elseif type(current) == "string" then
                local prefix = (key == "CoinMode" or key == "AutoPlay") and current:match("^(.-_)[^_]+$")
                if prefix then target = prefix .. value end
            end
            local applied = pcall(function() PREFSMAN:SetPreference(key, target) end)
            if not applied then Trace("[A3StandardDefaults] Unsupported value: " .. key) end
        else Trace("[A3StandardDefaults] Unsupported preference: " .. key) end
        end
    end
    local saved = pcall(function() PREFSMAN:SavePreferences() end)
    if not saved then
        Trace("[A3StandardDefaults] Native preferences not saved; initialization remains pending")
        return
    end
    if write(marker, "done") then Trace("[A3StandardDefaults] Standard defaults initialized") end
end
initialize()

-- Adopt the recommendation once, including existing installations. The marker
-- also records explicit Manager choices, so an intentional OFF stays OFF.
local vsyncMarker=folder.."VsyncInitialized.cfg"
if read(vsyncMarker)~="done" then
    local ok,current=pcall(function()return PREFSMAN:GetPreference("Vsync")end)
    if ok and current~=nil then
        local target=type(current)=="boolean" and true or (type(current)=="number" and 1 or "1")
        local applied=pcall(function()
            PREFSMAN:SetPreference("Vsync",target)
            PREFSMAN:SavePreferences()
        end)
        if applied and write(vsyncMarker,"done") then Trace("[A3StandardDefaults] VSync default initialized") end
    end
end
