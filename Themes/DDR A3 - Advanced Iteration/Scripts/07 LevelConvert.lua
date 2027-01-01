-- レベル変換(旧 10 段階 -> 20 段階)。現行対象は LevelConvertGroups の保存設定／初期値。
-- 以下は旧判定の互換用履歴(2026-10-04)。通常はグループ判定を最優先する。
--   ① BEGINNER が無く BASIC〜EXPERT とダブルがある
--   ② ① の条件 + 6 パネル(dance-solo)がある(ダブルが無くても)
--   ③ MAX〜SuperNOVA2 のグループ(06〜10)で、現行の曲一覧(LEVEL_CONVERT_MASTER)に無く、最高レベルが 10 以下
--   LEVEL_CONVERT_FORCE で曲ごとに上書き(true = 変換する / false = しない)
-- 曲一覧は Scripts/07 LevelConvertMaster.lua(SKILL ATTACK の連携とは独立。日本以外でも使う)

LEVEL_CONVERT_ENABLE = true
local FINAL_LEVEL_THRESHOLD = 0.54
LEVEL_CONVERT_TRACE  = false      -- ログイン時に全曲を判定して件数と一覧をログに出す(1 起動 1 回)
LEVEL_CONVERT_OLD_GROUPS = { min = 6, max = 10 }
LEVEL_CONVERT_OLD_MAX_METER = 10
-- キー = "グループ/曲フォルダ"(小文字)
LEVEL_CONVERT_FORCE = {
}
-- ④ グループ名にこの文字列を含む曲集は全部変換する(旧 10 段階の曲集。11 以上は「10 超え」の意味)。
-- 照合は大小文字・空白・記号を無視する(「foon mix 2」「FOONMIX PLUS」も foonmix に当たる)
LEVEL_CONVERT_GROUP_WORDS = { "foonmix", "popcandy", "d3mix" }

local function Key(s)
	s = string.lower(s or "")
	return (s:gsub("[^a-z0-9\128-\255]", ""))
end

local function Tail(song)
	local dir = song:GetSongDir() or ""
	local g, f = dir:match("([^/]+)/([^/]+)/?$")
	if not g then return "" end
	return string.lower(g .. "/" .. f)
end

function LevelConvertMasterEntry(song)
	if type(LEVEL_CONVERT_MASTER) ~= "table" or not song then return nil end
	local cands = {}
	local ok, v
	for _, f in ipairs({ "GetMainTitle", "GetTranslitMainTitle", "GetDisplayMainTitle" }) do
		ok, v = pcall(function() return song[f](song) end)
		if ok and type(v) == "string" then
			cands[#cands + 1] = v
			local ok2, sub = pcall(function() return song:GetSubTitle() end)
			if ok2 and type(sub) == "string" and sub ~= "" then
				cands[#cands + 1] = v .. sub
			end
		end
	end
	for _, c in ipairs(cands) do
		local e = LEVEL_CONVERT_MASTER[Key(c)]
		if e then return e end
	end
	return nil
end

local CACHE = {}
local MODERN_CACHE = {}
local PROTECT_DIAG = {}
function LevelConvertClearJudgeCache()
	CACHE = {}
	MODERN_CACHE = {}
	PROTECT_DIAG = {}
end

local function ModernSongKey(song)
	if type(song.GetSongDir) == "function" then
		local dir = song:GetSongDir()
		if type(dir) == "string" and dir ~= "" then return dir:gsub("\\", "/"):gsub("^/", ""):lower() end
	end
	return song -- test/compatibility objects without an engine directory
end
-- History protects the SONG, not a proven local-file scale. Ignore manual force
-- here so the draft editor can inspect/restore the underlying automatic policy.
function LevelConvertProtectionReason(song)
	if not song then return nil end
	local songKey = ModernSongKey(song)
	if MODERN_CACHE[songKey] ~= nil then return MODERN_CACHE[songKey] or nil end
	local group = song:GetGroupName()
	local official = type(LevelConvertGroups) == "table" and type(LevelConvertGroups.IsDDR) == "function"
		and LevelConvertGroups.IsDDR(group) or false
	if not official and type(LevelConvertGroups) ~= "table" then
		local key = Key(group)
		official = key:find("ddr", 1, true) or key:find("dancedancerevolution", 1, true) or key:find("dancingstage", 1, true)
	end
	local reason, location
	if official then
		if type(LevelConvertHistoryMatch) == "function" then
			local history = LevelConvertHistoryMatch(song)
			if history then
				if history.kind == "location-test" then location = history else reason = "history" end
			end
		elseif LevelConvertMasterEntry(song) then reason = "history" end
		if not reason then
			for _, candidate in ipairs(song:GetAllSteps() or {}) do
				local auto = type(candidate.IsAutogen) == "function" and candidate:IsAutogen()
				if not auto and candidate:GetDifficulty() ~= "Difficulty_Edit" and candidate:GetMeter() >= 11 then reason = "meter" break end
			end
		end
		if not reason and location and type(LevelConvertLocationMatches) == "function"
			and LevelConvertLocationMatches(song, location) then reason = "location" end
	end
	MODERN_CACHE[songKey] = reason or false
	local title = song:GetMainTitle()
	if (title == "switch" or title == "♥LOVE²シュガ→♥" or title == "BAILA! BAILA!") and not PROTECT_DIAG[songKey] then
		PROTECT_DIAG[songKey] = true
		local artistOK, artist = pcall(function() return song:GetDisplayArtist() end)
		Trace("[LevelConvertProtect] title=" .. title .. " reason=" .. tostring(reason)
			.. " artist=" .. tostring(artistOK and artist or "unavailable"))
	end
	return reason
end
function LevelConvertAlreadyModern(song, step)
	if not song or not step then return false end
	if type(step.IsAutogen) == "function" and step:IsAutogen() then return false end
	if type(LevelConvertGroups) == "table" and type(LevelConvertGroups.IsForced) == "function"
		and LevelConvertGroups.IsForced(song) then return false end
	return LevelConvertProtectionReason(song) ~= nil
end

-- 戻り値: 変換するか(bool), 理由(文字列)
function LevelConvertJudge(song)
	if not song then return false, "曲なし" end
	if type(LevelConvertGroups) == "table" and type(LevelConvertGroups.IsTarget) == "function" then
		local target, why
		if type(LevelConvertGroups.IsSongTarget) == "function" then target, why = LevelConvertGroups.IsSongTarget(song)
		else target, why = LevelConvertGroups.IsTarget(song:GetGroupName()) end
		if not target then return false, why end
		if type(LevelConvertGroups.IsForced) == "function" and LevelConvertGroups.IsForced(song) then return true, "song-forced" end
		-- Do not read chart structure for general packs; their explicit choice remains authoritative.
		local official = type(LevelConvertGroups.IsDDR) == "function" and LevelConvertGroups.IsDDR(song:GetGroupName())
			or type(LevelConvertGroups.IsDDR) ~= "function" and LevelConvertGroups.Classify(song:GetGroupName()) ~= "other"
		if not official then return true, why end
		for _, step in ipairs(song:GetAllSteps() or {}) do
			local autogen = type(step.IsAutogen) == "function" and step:IsAutogen()
			if step:GetDifficulty() ~= "Difficulty_Edit" and not autogen and not LevelConvertAlreadyModern(song, step) then return true, why end
		end
		return false, "official-modern"
	end
	local tail = Tail(song)
	if CACHE[tail] then return CACHE[tail][1], CACHE[tail][2] end
	local res, why = false, "対象外"
	local f = LEVEL_CONVERT_FORCE[tail]
	if f ~= nil then
		res, why = f, "手動"
	else
		local single, hasDouble, hasSolo, maxMeter = {}, false, false, 0
		for _, st in ipairs(song:GetAllSteps() or {}) do
			local t = st:GetStepsType()
			local m = st:GetMeter() or 0
			if t == "StepsType_Dance_Single" then
				single[st:GetDifficulty()] = true
			elseif t == "StepsType_Dance_Double" then
				hasDouble = true
			elseif t == "StepsType_Dance_Solo" then
				hasSolo = true
			end
			if st:GetDifficulty() ~= "Difficulty_Edit" and m > maxMeter then maxMeter = m end
		end
		local noBeg = not single["Difficulty_Beginner"] and single["Difficulty_Easy"]
			and single["Difficulty_Medium"] and single["Difficulty_Hard"]
		local gkey = Key(song:GetGroupName())
		local gword = nil
		for _, w in ipairs(LEVEL_CONVERT_GROUP_WORDS) do
			if gkey:find(Key(w), 1, true) then gword = w break end
		end
		local gnum = tonumber((song:GetGroupName() or ""):match("^(%d+)"))
		if gword then
			res, why = true, "④"
		elseif noBeg and hasSolo then
			res, why = true, "②"
		elseif noBeg and hasDouble then
			res, why = true, "①"
		elseif gnum and gnum >= LEVEL_CONVERT_OLD_GROUPS.min and gnum <= LEVEL_CONVERT_OLD_GROUPS.max
			and maxMeter <= LEVEL_CONVERT_OLD_MAX_METER and not LevelConvertMasterEntry(song) then
			res, why = true, "③"
		end
	end
	CACHE[tail] = { res, why }
	return res, why
end

local scanned = false
function LevelConvertScanTrace()
	if scanned or not LEVEL_CONVERT_TRACE then return end
	scanned = true
	local ok, err = pcall(function()
		local n, modern, cnt, list = 0, 0, { ["①"] = 0, ["②"] = 0, ["③"] = 0, ["④"] = 0, ["手動"] = 0 }, {}
		for _, song in ipairs(SONGMAN:GetAllSongs()) do
			n = n + 1
			local r, why = LevelConvertJudge(song)
			if why == "official-modern" then modern = modern + 1 end
			if r then
				cnt[why] = (cnt[why] or 0) + 1
				list[#list + 1] = why .. " " .. Tail(song)
			end
		end
		Trace(string.format("[LevelConvert] 全 %d 曲 / 対象 %d / group-saved %d group-default %d / 旧判定① %d ② %d ③ %d ④ %d 手動 %d", n, #list,
			cnt["group-saved"] or 0, cnt["group-default"] or 0, cnt["①"], cnt["②"], cnt["③"], cnt["④"], cnt["手動"]))
		Trace(string.format("[LevelConvert] DDR曲を自動保護: %d 曲(収録履歴または実譜面11以上。旧版は曲別の強制指定が必要)", modern))
		for _, l in ipairs(list) do Trace("[LevelConvert] " .. l) end
	end)
	if not ok then Trace("[LevelConvert] 走査の例外: " .. tostring(err)) end
end

-- ======== 段階 2: 換算と ON / OFF ========
-- SYSTEM SETTING は OFF / 設定。内部pref "OptionRowLevelConvert" は従来どおり Off / On。
-- 換算は WAIEI2 Scripts/90 cnvMeterType.lua の GetConvertDifficulty_DDRX をそのまま移した(20 段階)。
local DDR2X = { 1, 3.8, 5.5, 6.0, 7.0, 8.2, 9.5, 11.4, 13, 15.0, 16.2, 17.8 }
local TAPSP2X = {
	 0.5,0.75, 1.0, 1.2, 1.4, 1.6, 1.8, 2.0, 2.2, 2.4,
	 2.6, 2.8, 3.0, 3.3, 3.6, 4.0, 4.3, 4.6, 5.0, 5.2,
	 5.5, 5.7, 6.0, 6.2, 6.5, 6.7, 7.0, 7.2, 7.4, 7.6,
	 7.8, 8.0, 8.3, 8.6, 9.0, 9.2, 9.4, 9.6, 9.8,10.0,
	10.2,10.5,10.7,11.0,11.3,11.6,12.0,12.0,12.2,12.4,
	12.6,12.8,13.0,13.0,13.3,13.5,13.7,14.0,14.1,14.2,
	14.3,14.4,14.5,14.6,14.7,14.8,14.9,15.0,15.2,15.4,
	15.6,15.8,16.0,16.2,16.4,16.6,16.8,16.9,17.0,17.1,
	17.2,17.3,17.4,17.5,17.6,17.7,17.8,17.9,18.0,18.1,
	18.2,18.2,18.2,18.2,18.2,18.2,18.5,18.7,19.0,19.5
}
local function rnd(x) return math.floor(x + 0.5) end
function LevelConvertRoundLevel(value)
	local base = math.floor(value)
	if value >= base + FINAL_LEVEL_THRESHOLD then base = base + 1 end
	return math.max(1, math.min(20, base))
end

local enabledCache, enabledAt = nil, -10
function LevelConvertEnabled()
	if not LEVEL_CONVERT_ENABLE then return false end
	local now = GetTimeSinceStart and GetTimeSinceStart() or 0
	if enabledCache == nil or now - enabledAt > 1 then
		local v = ReadPrefFromFile("OptionRowLevelConvert") and GetUserPref("OptionRowLevelConvert") or "Off"
		enabledCache = (v == "On")
		enabledAt = now
	end
	return enabledCache
end
function LevelConvertPrefChanged()
	enabledCache = nil
	if type(LevelConvertClearMeterCache) == "function" then LevelConvertClearMeterCache() end
end

function LevelConvertCalc(song, step)
	local meter = step:GetMeter()
	local pn = GAMESTATE:GetMasterPlayerNumber() or PLAYER_1
	local rv = step:GetRadarValues(pn)
	local function R(c) return rv:GetValue("RadarCategory_" .. c) or 0 end
	local songlen = math.max(song:GetLastSecond(), 90)
	local baselen = 110
	local bpms = step:GetTimingData():GetActualBPM()
	local tap, jump = R("TapsAndHolds"), R("Jumps")
	local str = (tap + jump / 2) / math.min(songlen * 1.05, 110)
	local tp = str * 1.1 * baselen
	tp = jump + tp
	tp = math.max(tp - 400, 0) * 0.05 + tp
	tp = math.max(tp - 500, 0) * 0.25 + tp
	tp = math.max(tp - 666, 0) * 0.75 + tp
	tp = R("Mines") / 8 + tp
	tp = R("Holds") / 8 + tp
	tp = R("Rolls") + tp
	tp = R("Lifts") / 8 + tp
	tp = R("Chaos") * 10 + tp
	tp = math.max(130 - bpms[1], 0) + tp
	tp = math.max(math.min(bpms[2], 400) - 160, 0) / 3 + tp
	tp = rnd(tp * 6 / songlen + str / 2)
	local m = math.max(math.min(rnd(meter + str / 7 * 2), #DDR2X), 1)
	m = DDR2X[m]
	tp = math.min(math.max(tp + 1, 1), #TAPSP2X)
	tp = TAPSP2X[tp]
	-- Keep intermediate WAIEI calculations unchanged; apply .54 only to the output.
	if tp - m > 2 then return LevelConvertRoundLevel(tp) end
	return LevelConvertRoundLevel((m + tp) / 2)
end

local MCACHE = setmetatable({}, { __mode = "k" })
function LevelConvertClearMeterCache() MCACHE = setmetatable({}, { __mode = "k" }) end
-- 表示用のレベル。song を省略すると現在の曲。変換しないときは元のレベル。
function LevelConvertMeter(steps, song)
	if not steps then return 0 end
	local raw = steps:GetMeter()
	if not LevelConvertEnabled() then return raw end
	if MCACHE[steps] then return MCACHE[steps] end
	song = song or GAMESTATE:GetCurrentSong()
	local v = raw
	local ok, err = pcall(function()
		if song and not LevelConvertAlreadyModern(song, steps) and LevelConvertJudge(song) then v = LevelConvertCalc(song, steps) end
	end)
	if not ok then Trace("[LevelConvert] 換算の例外: " .. tostring(err)) v = raw end
	MCACHE[steps] = v
	return v
end
