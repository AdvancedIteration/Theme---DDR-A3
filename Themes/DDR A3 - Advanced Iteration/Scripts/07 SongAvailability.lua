local disabled, lastSetting = {}, nil

local function songPath(path)
    return tostring(path or ""):gsub("\\", "/"):gsub("^/+", ""):gsub("/+$", ""):lower()
end

local function savedDisabledSongs()
    local file = RageFileUtil:CreateRageFile()
    local opened = file:Open("Save/Preferences.ini", 1)
    local data = opened and file:Read() or ""
    file:destroy()
    return ("\n" .. (data or "")):match("\n%s*DisabledSongs%s*=%s*([^\r\n]*)") or ""
end

function DDRRefreshSongAvailability()
    local ok, setting = pcall(function() return PREFSMAN:GetPreference("DisabledSongs") end)
    if not ok or type(setting) ~= "string" then setting = savedDisabledSongs() end
    if setting ~= lastSetting then
        disabled = {}
        local count = 0
        for entry in setting:gmatch("[^;]+") do
            local path = songPath(entry:match("^%s*(.-)%s*$"))
            if path ~= "" and not disabled[path] then
                disabled[path] = true
                count = count + 1
            end
        end
        lastSetting = setting
    end
    return lastSetting .. "|DDRSeriesOnly=" .. tostring(ReadPrefFromFile("DDRSeriesOnly"))
end

function DDRIsSongAvailable(song, seriesOnly)
    if not song then return false end
    if seriesOnly == nil then seriesOnly = ReadPrefFromFile("DDRSeriesOnly")=="On" end
    if seriesOnly and not DDRGroupParts(song:GetGroupName()) then return false end
    if lastSetting == nil then DDRRefreshSongAvailability() end
    return not disabled[songPath(song:GetSongDir())]
end

function DDRSelectableSongs()
    DDRRefreshSongAvailability()
    local seriesOnly = ReadPrefFromFile("DDRSeriesOnly")=="On"
    local result = {}
    for _, song in ipairs(SONGMAN:GetAllSongs() or {}) do
        if DDRIsSongAvailable(song, seriesOnly) then result[#result+1] = song end
    end
    return result
end

-- Course filtering is by owning group only; never inspect or exclude its songs.
function DDRIsCourseAvailable(course, seriesOnly)
    if not course then return false end
    if seriesOnly == nil then seriesOnly = ReadPrefFromFile("DDRSeriesOnly")=="On" end
    if not seriesOnly then return true end
    local ok,group=pcall(function() return course:GetGroupName() end)
    if not ok or type(group)~="string" or group=="" then
        local got,path=pcall(function() return course:GetCourseDir() end)
        path=got and tostring(path):gsub("\\","/") or ""
        group=path:match("[Cc]ourses/([^/]+)/") or ""
    end
    if DDRGroupParts(group) then return true end
    local lower=group:match("^%s*(.-)%s*$"):lower()
    if lower=="dan" then return true end
    local version=lower:match("^dan%s*%-%s*(.+)$")
    return version~=nil and (version:match("^ddr[%s%w]")~=nil or DDRGroupParts(version:upper())~=nil)
end
