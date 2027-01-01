-- A20+ fixed courses. Separate CRS paths keep legacy records separate.
local basicCache = {}
local busy = false

function CourseFourLevelsTarget(course)
    if not course then return false end
    local path = tostring(course:GetCourseDir()):gsub("\\", "/")
    -- Both virtual roots identify course sources; keep the actual path unchanged
    -- for loading, caching, and score records below.
    path = path:gsub("^/?AdditionalCourses/", "Courses/")
    local group = path:match("^/?Courses/([^/]+)/")
    local version = group and (DDRGroupParts(group) or tonumber(group:match("^(%d+)%s*%-")))
    return version ~= nil and version >= 17 and path:match("%-4LEVEL%.crs$") ~= nil
end

function CourseFourLevelsBasic(course)
    if busy or not CourseFourLevelsTarget(course) then return nil end
    local style = GAMESTATE:GetCurrentStyle()
    local players = GAMESTATE:GetHumanPlayers()
    if not style or #players == 0 then return nil end
    local st = style:GetStepsType()
    local path = course:GetCourseDir()
    local key = tostring(path) .. ":" .. tostring(st)
    if basicCache[key] then return basicCache[key] end
    -- A missing song/chart can leave an imported course without any playable
    -- trail for this style. Never issue a selection command for such a course.
    if course.IsPlayableIn and not course:IsPlayableIn(st) then return nil end
    busy = true
    local oldCourse = GAMESTATE:GetCurrentCourse()
    local oldRaw = {}
    for _, pn in ipairs(players) do
        local tr = GAMESTATE:GetCurrentTrail(pn)
        oldRaw[pn] = tr and tostring(tr:GetDifficulty()) or false
    end
    local result
    local ok, err = pcall(function()
        -- Populate native keys before retaining any pointers. Adding Beginner in
        -- 0.5 can relocate every Trail belonging to this Course, including DP/SP.
        course:GetAllTrails()
        course:GetAllTrails()
        -- Only this Course can relocate. Keep other courses' caches intact.
        for saved in pairs(basicCache) do
            if saved:sub(1,#tostring(path)+1)==tostring(path)..":" then basicCache[saved]=nil end
        end
        GAMESTATE:SetCurrentCourse(course)
        GAMESTATE:ApplyGameCommand("trail,beginner", players[1])
        local tr = GAMESTATE:GetCurrentTrail(players[1])
        if not tr or tr:GetStepsType() ~= st or tr:GetDifficulty() ~= "Difficulty_Beginner" then
            error("BASIC Trail not generated")
        end
        result = tr
    end)
    -- Restore from raw difficulty names, never from pre-generation pointers.
    local restoreOK, restoreErr = pcall(function()
        GAMESTATE:SetCurrentCourse(oldCourse) -- also restore nil when expanding from a folder
        for _, pn in ipairs(players) do
            if oldCourse and oldRaw[pn] then
                local name = oldRaw[pn]:gsub("^Difficulty_", ""):lower()
                GAMESTATE:ApplyGameCommand("trail," .. name, pn)
            else
                GAMESTATE:SetCurrentTrail(pn, nil)
            end
        end
    end)
    busy = false
    if not ok or not restoreOK then
        Trace("[CourseFourLevels] prepare failed " .. key .. " " .. tostring(err or restoreErr))
        return nil
    end
    basicCache[key] = result
    return result
end
