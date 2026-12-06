-- Manager writes only the reviewed mapping. Missing mappings use the original names.
local mapping = {}
local path = THEME:GetCurrentThemeDirectory() .. "Manager/announcer-map.lua"
if not FILEMAN:DoesFileExist(path) then
    path = THEME:GetCurrentThemeDirectory() .. "Step Environment Manager/announcer-map.lua"
end
if FILEMAN:DoesFileExist(path) then
    local ok, result = pcall(function() return loadfile(path)() end)
    if ok and type(result) == "table" then mapping = result end
end
function A3AnnouncerName(name)
    local selected = mapping[name]
    if type(selected) == "string" and not selected:find("[/\\]") then
        local ok, exists = pcall(function() return ANNOUNCER:DoesAnnouncerExist(selected) end)
        if ok and exists then return selected end
    end
    return name
end

-- Apply the saved mapping to the normal announcer as well as DDR SELECTION.
pcall(function()
    local current = ANNOUNCER:GetCurrentAnnouncer()
    if type(current) == "string" then
        if current == "" then
            local ok, configured = pcall(function() return PREFSMAN:GetPreference("Announcer") end)
            if ok and type(configured) == "string" and mapping[configured] then
                local selected = A3AnnouncerName(configured)
                if selected ~= configured then ANNOUNCER:SetCurrentAnnouncer(selected) end
            end
            return
        end
        local selected = A3AnnouncerName(current)
        if selected ~= current then ANNOUNCER:SetCurrentAnnouncer(selected) end
    end
end)
