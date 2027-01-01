-- 0.5 stores Course::CacheData inline in a vector. GetAllTrails creates
-- missing keys while collecting Trail pointers, so a later insertion can move
-- earlier Trails. Finish that population pass without dereferencing its result,
-- then enumerate again after the cache has stopped growing.
local trailWarmup = false
if type(ProductVersion) == "function" then
    local ok, version = pcall(ProductVersion)
    trailWarmup = ok and tostring(version):match("^0%.5") ~= nil
end
-- コースごとに 1 回だけ数える印。Course の Lua オブジェクトは呼ぶたび別物なので、コースのパスを鍵にする(2026-10-30)
-- ログは 1 コースずつ出さず(初回は全コースで約 620 行になっていた)、新しく数えたコースが途切れて
-- TRAIL_COMPAT_FLUSH_SEC 秒たった後の次の呼び出しで、件数を 1 行にまとめて出す
local TRAIL_COMPAT_FLUSH_SEC = 1
local trailCompatLogged = {}
local trailCompatPending = { count = 0, trails = 0, last = 0, first = nil }

-- Only the engine owns the warmed data. Never keep Course/Trail userdata
-- between screens. The path set just prevents repeat work on later credits.
local warmed = {}
function ResetCourseWarmup()
    warmed = {}
end

function NewCautionCourseWarmup()
    local courses, index, seriesOnly = nil, 0, nil
    return function()
        if not courses then
            seriesOnly = ReadPrefFromFile("DDRSeriesOnly") == "On"
            courses = SONGMAN:GetAllCourses(false) or {}
            return #courses == 0
        end
        local start = GetTimeSinceStart()
        for i = 1, 8 do
            index = index + 1
            local course = courses[index]
            if not course then return true end
            local path = course:GetCourseDir()
            if path and path ~= "" and not warmed[path]
                and course.AllSongsAreFixed and course:AllSongsAreFixed()
                and DDRIsCourseAvailable(course, seriesOnly) then
                -- Populate native keys only. CourseFourLevelsBasic changes
                -- GAMESTATE and must remain on the actual course screen.
                course:GetAllTrails()
                warmed[path] = true
            end
            if GetTimeSinceStart() - start >= 0.0015 then break end
        end
        return index >= #courses
    end
end
function CourseAllTrails(course)
    if not course then return {} end
    local basic = type(CourseFourLevelsBasic) == "function" and CourseFourLevelsBasic(course) or nil
    if trailWarmup then course:GetAllTrails() end -- discard every pointer from the population pass
    local trails = course:GetAllTrails() or {}
    if basic then
        local found = false
        for _, tr in ipairs(trails) do
            if tr:GetStepsType() == basic:GetStepsType() and tr:GetDifficulty() == "Difficulty_Beginner" then found = true break end
        end
        if not found then trails[#trails + 1] = basic end
    end
    local logKey = nil
    if trailWarmup then
        local okK, dir = pcall(function() return course:GetCourseDir() end)
        logKey = (okK and dir) or tostring(course:GetDisplayFullTitle())
    end
    local P = trailCompatPending
    if logKey and not trailCompatLogged[logKey] then
        trailCompatLogged[logKey] = true
        P.count = P.count + 1
        P.trails = P.trails + #trails
        P.last = GetTimeSinceStart()
        P.first = P.first or tostring(course:GetDisplayFullTitle())
    elseif P.count > 0 and GetTimeSinceStart() - P.last >= TRAIL_COMPAT_FLUSH_SEC then
        P.count, P.trails, P.first = 0, 0, nil
    end
    return trails
end

-- コースフォルダと表示難易度。CourseWheel・パネル・バッヂが同じ規則を使う。
COURSE_GROUP_LAST = nil
COURSE_DIFF_ORDER = { "Difficulty_Beginner", "Difficulty_Easy", "Difficulty_Medium", "Difficulty_Hard", "Difficulty_Challenge" }
local order = {}
for i, d in ipairs(COURSE_DIFF_ORDER) do order[d] = i end

function CourseGroupLess(a, b)
	local da, db = IsDanGroup(a), IsDanGroup(b)
	if da ~= db then return da end
	local plainA, plainB = a:lower() == "dan", b:lower() == "dan"
	if plainA ~= plainB then return plainA end
	if da then
		return VersionSortLess(a:sub(7), b:sub(7))
	end
	if a == "" or b == "" then return b == "" and a ~= "" end
	return VersionSortLess(a, b)
end

function CourseGroupDisplayName(group)
	local lang = type(ThemeLangIni) == "function" and ThemeLangIni() or "ja"
	if group == "" then return ThemeLStr("CourseSelection", "OtherGroup") end
	if IsDanGroup(group) then
		local label = lang == "ja" and "段位認定" or (lang == "ko" and "단위인정" or "Dan(Class)")
		if group:lower() == "dan" then return label end
		group = group:sub(7)
		if VersionSortNumber(group) then group = DDRGroupLabel(group) end
		return label .. " - " .. group
	end
	if VersionSortNumber(group) then return DDRGroupLabel(group) end
	return group
end

-- TrailのEasy/Medium/Hardではなく、収録譜面の最高難易度を表示する。
function CourseTrailDisplayDifficulty(trail)
	if not trail then return nil end
	local best = 0
	pcall(function()
		-- 秘密コースの譜面難易度は開示せず、従来のTrail難易度を使う。
		if trail.IsSecret and trail:IsSecret() then return end
		for i = 0, #(trail:GetTrailEntries() or {}) - 1 do
			local entry = trail:GetTrailEntry(i)
			local steps = entry:GetSteps()
			if steps then best = math.max(best, order[tostring(steps:GetDifficulty())] or 0) end
		end
	end)
	return COURSE_DIFF_ORDER[best] or tostring(trail:GetDifficulty())
end

function CourseDisplayTrails(course, st)
	local result = {}
	if not course then return result end
	local dan = IsDanCourseObject(course)
	for _, trail in ipairs(CourseAllTrails(course)) do
		if trail:GetStepsType() == st then
			if dan then
				if trail:GetDifficulty() == "Difficulty_Medium" then
					return { Difficulty_Challenge = trail }
				end
				result.Difficulty_Challenge = result.Difficulty_Challenge or trail
			else
				local diff = CourseTrailDisplayDifficulty(trail)
				local previous = result[diff]
				-- 同じ表示難易度へ重複する場合は記載どおりのMedium Trailを優先。
				if not previous or trail:GetDifficulty() == "Difficulty_Medium" then result[diff] = trail end
			end
		end
	end
	return result
end

function CourseCardTrail(course, pn)
	if not course then return nil end
	local style = GAMESTATE:GetCurrentStyle()
	if not style then return nil end
	local trails = CourseDisplayTrails(course, style:GetStepsType())
	if IsDanCourseObject(course) then return trails.Difficulty_Challenge, "Difficulty_Challenge" end
	local want = COURSE_PREF_DIFF and COURSE_PREF_DIFF[pn]
	local current = GAMESTATE:GetCurrentTrail(pn)
	if not want and current then want = CourseTrailDisplayDifficulty(current) end
	if not want then want = GAMESTATE:GetPreferredDifficulty(pn) end
	if trails[want] then return trails[want], want end
	local pos = order[want] or 3
	for i = pos - 1, 1, -1 do local d = COURSE_DIFF_ORDER[i]; if trails[d] then return trails[d], d end end
	for i = pos + 1, #COURSE_DIFF_ORDER do local d = COURSE_DIFF_ORDER[i]; if trails[d] then return trails[d], d end end
	return nil
end
