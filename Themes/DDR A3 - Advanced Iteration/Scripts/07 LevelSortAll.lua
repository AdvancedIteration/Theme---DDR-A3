-- 全難易度のレベルソート(新ソート)のデータ層。→ docs/level-sort-all.md
-- 段階 1: 一覧を組み立ててログに出すだけ(画面にはまだ何も出さない)。
-- 1 枚のカード = 1 譜面。フォルダ = レベル(LEVEL CONVERT が On なら換算値)。
-- 並び: 曲名順 → 同じ曲は難易度順。EDIT は並べない。DOUBLE は BEGINNER が無いので自然に出ない。

LEVEL_SORT_ALL_ENABLE = true   -- false で新ソートを丸ごと止める(SYSTEM SETTING に関係なく従来のレベルソート)
LEVEL_SORT_ALL_TRACE  = false
SELECTION_COURSE_ENABLE = true -- falseでコース／段位のみ従来の独立画面へ戻す
SELECTION_STYLE_ENABLE = true -- falseでSINGLE⇔DOUBLEのみ従来の画面再生成へ戻す
-- 共通選択画面の左右パネル。少し重なる時間差で入れ替え、全体は0.36秒以内。
SELECTION_LAYOUT = {
	RadarFade = 0.14, PanelDelay = 0.07, PanelSlide = 0.22,
	ScoreOut = 0.14, ScoreGap = 0.04, ScoreIn = 0.16,
	Duration = 0.36, SideShift = 350,
}
SELECTION_LAYOUT_BUSY = false

function CourseOrSharedScreen(name)
	if COURSE_GROUP_ENABLE and name == "Dan" then name = "Course" end
	if SELECTION_COURSE_ENABLE then
		CUSTOM_SONG_CATEGORY = name
		return "ScreenSelectLevel"
	end
	return name == "Dan" and "ScreenSelectDan" or "ScreenSelectCourse"
end

-- 「レベルから選ぶ」は常に新ソートの画面(ScreenSelectLevel。自前ホイール)へ行く。
-- 2026-10-08 ユーザー判断で SYSTEM SETTING の LEVEL SORT(Classic / New)は廃止し、新ソートに統一した。
-- 旧ソート(エンジンのレベルソート)に戻すのは切り分け用の LEVEL_SORT_ALL_ENABLE = false だけ。
function LevelSortAllUse()
	return LEVEL_SORT_ALL_ENABLE == true
end

-- いま新ソートの画面から遊んでいるか(ScreenSelectLevel に入ると true、選曲 / コース / 段位の画面に入ると false)。
-- IMPORTANT: GAMESTATE のソートは前の画面のまま残る(DDR SELECTION = Preferred のこともある)ので、
--   DDR SELECTION の判定は自前CatSelectionだけ許可し、他ソートでは古いPreferredを無視する。
LEVEL_SORT_ACTIVE = false

-- 新ソートの画面で最後に見ていた譜面({ song, diff, lv })。スタイル切り替え / プレイ後に戻るときの起点
LEVEL_SORT_LAST = nil

-- ログインをまたぐ選曲位置はマシン共通の LastCategory ではなく各プロファイルに持つ。
PROFILE_SELECT_RESTORE = nil
PROFILE_SELECT_RESTORE_APPLIED = false
function ProfileSelectRead()
	local pn = GAMESTATE:GetMasterPlayerNumber()
	if not pn or (type(IsGuestPlayer) == "function" and IsGuestPlayer(pn)) then return nil end
	local data = LoadDDRProfileData(pn)
	local saved = data and data.LastSelect
	if type(saved) ~= "table" or type(saved.category) ~= "string" or type(saved.songDir) ~= "string" then return nil end
	-- 日付と残ステージは選曲入場時に再評価。開催終了なら画面側で復帰先を選ぶ。
	if saved.category == "CatEvent" then
		if EVENT_SORT_ENABLE then return saved end
		return {category="CatVersion", songDir=saved.songDir, diff=saved.diff}
	end
	-- 保存した項目だけを調べ、入場前の全曲走査を避ける。
	for _, name in ipairs(MODEMENU_ORDER) do
		if name == saved.category and CanSelectCategory(name) then return saved end
	end
	return nil
end
function ProfileSelectWrite(category, entry)
	if not entry or not entry.song or type(entry.song.GetSongDir) ~= "function" then return end
	for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
		if not (type(IsGuestPlayer) == "function" and IsGuestPlayer(pn)) then
			local data = LoadDDRProfileData(pn)
			data.LastSelect = { category = category, songDir = entry.song:GetSongDir(),
				diff = tostring(entry.diff), lv = entry.meter }
			if category == "CatEvent" then
				local steps = GAMESTATE:GetCurrentSong() == entry.song and GAMESTATE:GetCurrentSteps(pn)
				data.LastSelect.eventId = entry.eventId
				data.LastSelect.lv = nil
				if steps then data.LastSelect.diff = tostring(steps:GetDifficulty()) end
			end
			if not SaveDDRProfileData(pn, data) then Trace("[LevelSortAll] 選曲位置を保存できません " .. tostring(pn)) end
		end
	end
end

-- 「並び替えとしての画面の切り替え」(選曲 ⇔ 新ソート)の合図。
-- 新ソートはソートの 1 つなので、切り替えのときはカード / ワイドバー以外(情報欄・難易度・レーダー・
-- ターゲットスコア・フッター・タイマー・下地)の入退場アニメーションを出さない(2026-10-07 ユーザー指定)。
--   QUICK_EXIT  … 出ていく画面が見る(退場を出さない)
--   QUICK_ENTRY … 入ってくる画面が見る(入場を出さない)。入った画面が OnCommand の少し後に消す
SELECT_QUICK_EXIT  = false
SELECT_QUICK_ENTRY = false
-- 並び替えとしての切り替えでは、行き先の画面のアナウンサー(エンジンが鳴らす "<画面> intro")を鳴らさない。
-- 切り替えの間だけアナウンサーを空にし、入った画面が SelectQuickDone を呼んだら戻す(2026-10-07)
SELECT_QUICK_MUTE = true
SELECT_QUICK_SAVED_ANNOUNCER = nil
function SelectQuickMark(why)
	SELECT_QUICK_EXIT, SELECT_QUICK_ENTRY = true, true
	if SELECT_QUICK_MUTE and SELECT_QUICK_SAVED_ANNOUNCER == nil then
		pcall(function()
			local cur = ANNOUNCER:GetCurrentAnnouncer()
			if type(cur) ~= "string" or cur == "" then cur = "DDR A" end
			SELECT_QUICK_SAVED_ANNOUNCER = cur
			ANNOUNCER:SetCurrentAnnouncer("")
		end)
	end
	if LEVEL_SORT_ALL_TRACE then Trace("[LevelSortAll] 並び替えとして切り替え " .. tostring(why)) end
end
function SelectQuickExit() return SELECT_QUICK_EXIT == true end
function SelectQuickEntry() return SELECT_QUICK_ENTRY == true end
function SelectQuickDone()
	SELECT_QUICK_EXIT, SELECT_QUICK_ENTRY = false, false
	if SELECT_QUICK_SAVED_ANNOUNCER ~= nil then
		local a = SELECT_QUICK_SAVED_ANNOUNCER
		SELECT_QUICK_SAVED_ANNOUNCER = nil
		pcall(function() ANNOUNCER:SetCurrentAnnouncer(a) end)
	end
end

-- 曲を選ぶ画面の行き先(Branches の SelectMusicOrCourse / AfterCaution / HowToPlay)。
-- 新ソートが有効で、前回のソートが「レベルから選ぶ」(または GALAXY の Encore)なら新ソートの画面へ。
-- ゲスト初回はジャンル／ENCOREはレベルへ直接入り、初期化時に対象カードを選ぶ。
function MusicOrLevelScreen()
	local ok, r = pcall(function()
		local guestSession = type(AllGuestPlayers) == "function" and AllGuestPlayers()
		local sessionCategory = CUSTOM_SONG_CATEGORY
		CUSTOM_SONG_CATEGORY = "CatLevel"
		local encore = type(GalaxyEncorePickWanted) == "function" and GalaxyEncorePickWanted()
		local guest = guestSession and not GUEST_SORT_APPLIED
		if not encore and type(PickupApplyInitial)=="function" and PickupApplyInitial() then return "ScreenSelectLevel" end
		if encore and LevelSortAllUse() then
			-- 前回ボタン／ModeMenu／コースの保留値よりENCORE初期カードを優先。
			-- ネイティブホイールの再ソート・settle待ちを挟まない。
			PENDING_CATEGORY, MODEMENU_PENDING, CATEGORY_COLUMN_PHASE = nil, nil, nil
			return "ScreenSelectLevel"
		end
		if guestSession and GENRE_SORT_ENABLE and not encore then
			-- ゲストはマシン共通のLastCategoryを使わず、このセッションで実際に開いたソートへ戻る。
			-- 初回・コース直後はジャンルへ。曲の復元は画面側のChooseStartに任せる。
			local name = guest and "CatGenre" or sessionCategory
			if name == nil or name == "Course" or name == "Dan" then name = "CatGenre" end
			if name == "CatEvent" and not EVENT_SORT_ENABLE then name = "CatVersion" end
			CUSTOM_SONG_CATEGORY = name
			return "ScreenSelectLevel"
		end
		if not PROFILE_SELECT_RESTORE_APPLIED and not encore and type(ProfileSelectRead) == "function" then
			local saved = ProfileSelectRead()
			if saved then
				PROFILE_SELECT_RESTORE = saved
				CUSTOM_SONG_CATEGORY = saved.category
				return "ScreenSelectLevel"
			end
		end
		if GENRE_SORT_ENABLE and not encore and (guest or (type(LoadLastCategory) == "function" and LoadLastCategory() == "CatGenre")) then
			CUSTOM_SONG_CATEGORY = "CatGenre"
			return "ScreenSelectLevel"
		end
		if BPM_SORT_ENABLE and not encore and not guest and type(LoadLastCategory) == "function" and LoadLastCategory() == "CatBpm" then
			CUSTOM_SONG_CATEGORY = "CatBpm"
			return "ScreenSelectLevel"
		end
		if VERSION_SORT_ENABLE and not encore and not guest and type(LoadLastCategory) == "function" and LoadLastCategory() == "CatVersion" then
			CUSTOM_SONG_CATEGORY = "CatVersion"
			return "ScreenSelectLevel"
		end
		if TITLE_SORT_ENABLE and not encore and not guest and type(LoadLastCategory) == "function" and LoadLastCategory() == "CatTitle" then
			CUSTOM_SONG_CATEGORY = "CatTitle"
			return "ScreenSelectLevel"
		end
		if not encore and not guest and type(LoadLastCategory) == "function" and LoadLastCategory() == "CatEvent" then
			CUSTOM_SONG_CATEGORY = EVENT_SORT_ENABLE and "CatEvent" or "CatVersion"
			return "ScreenSelectLevel"
		end
		if PICKUP_SORT_ENABLE and not encore and not guest and LoadLastCategory()=="CatPickup" and CanSelectCategory("CatPickup") then CUSTOM_SONG_CATEGORY="CatPickup";return "ScreenSelectLevel" end
		if SELECTION_SORT_ENABLE and not encore and not guest and type(LoadLastCategory) == "function" and LoadLastCategory() == "CatSelection" then
			CUSTOM_SONG_CATEGORY = "CatSelection"
			return "ScreenSelectLevel"
		end
		if RANK_SORT_ENABLE and not encore and not guest and type(LoadLastCategory) == "function" then
			local rank=RankSortResolveCategory(LoadLastCategory())
			if rank then CUSTOM_SONG_CATEGORY=rank; return "ScreenSelectLevel" end
		end
		if not LevelSortAllUse() then return "ScreenSelectMusic" end
		if type(AllGuestPlayers) == "function" and AllGuestPlayers() and not GUEST_SORT_APPLIED then
			return "ScreenSelectMusic"
		end
		if type(GalaxyEncorePickWanted) == "function" and GalaxyEncorePickWanted() == true then
			return "ScreenSelectLevel"
		end
		if type(LoadLastCategory) == "function" and LoadLastCategory() == "CatLevel" then
			return "ScreenSelectLevel"
		end
		-- 指定ソートの新実装を切り分けで無効化している場合は従来経路を残す。
		local previous = type(LoadLastCategory) == "function" and LoadLastCategory() or nil
		if previous and previous ~= "Course" and previous ~= "Dan" then return "ScreenSelectMusic" end
		-- 保存値が無い／Course・Danなど無効な場合も旧MusicWheelへ戻さない。
		-- 従来の初期ソート(DefaultSort=Group)は自前バージョンへ読み替える。
		local entry = type(EntryCategoryName) == "function" and EntryCategoryName() or "CatVersion"
		if entry == "CatVersion" and VERSION_SORT_ENABLE then
			CUSTOM_SONG_CATEGORY = "CatVersion"
		else CUSTOM_SONG_CATEGORY = "CatLevel" end
		return "ScreenSelectLevel"
	end)
	if ok and type(r) == "string" then return r end
	Trace("[LevelSortAll] 入口の復元失敗: " .. tostring(r))
	return "ScreenSelectMusic"
end

-- 新ソートのカテゴリは ModeMenu と同じ固定順。開いているカテゴリも移動しない。
function LevelSortCategoryNames()
	if type(ModeMenuNames) == "function" then return ModeMenuNames() end
	local names = {}
	for _, name in ipairs(MODEMENU_ORDER or CATEGORY_ITEMS or {}) do
		if type(CanSelectCategory) ~= "function" or CanSelectCategory(name) then names[#names + 1] = name end
	end
	return names
end

local DIFF_ORDER = {
	Difficulty_Beginner = 1, Difficulty_Easy = 2, Difficulty_Medium = 3,
	Difficulty_Hard = 4, Difficulty_Challenge = 5,
}

-- キャッシュ: [StepsType] = { folders = { [lv] = { entry... } }, levels = { lv... }, count = n }
LEVEL_SORT_ALL_CACHE = {}

function LevelSortAllReset() LEVEL_SORT_ALL_CACHE = {} end

local function TitleKey(song)
	local t = song:GetTranslitFullTitle() or song:GetDisplayFullTitle() or ""
	return string.lower(t)
end

-- st = "StepsType_Dance_Single" 等。省略時は現在のスタイル。
function LevelSortAllBuild(st)
	if not LEVEL_SORT_ALL_ENABLE then return nil end
	if not st then
		local style = GAMESTATE:GetCurrentStyle()
		if not style then return nil end
		st = style:GetStepsType()
	end
	local availability = DDRRefreshSongAvailability()
	local cached = LEVEL_SORT_ALL_CACHE[st]
	if cached and cached.availability == availability then return cached end
	local folders, count = {}, 0
	for _, song in ipairs(DDRSelectableSongs()) do
		local key = TitleKey(song)
		for _, steps in ipairs(song:GetStepsByStepsType(st) or {}) do
			local d = steps:GetDifficulty()
			local ord = DIFF_ORDER[d]
			if ord then
				local lv = steps:GetMeter()
				if type(LevelConvertMeter) == "function" then
					local ok, v = pcall(LevelConvertMeter, steps, song)
					if ok and type(v) == "number" then lv = v end
				end
				folders[lv] = folders[lv] or {}
				table.insert(folders[lv], { song = song, steps = steps, diff = d, meter = lv, key = key, ord = ord })
				count = count + 1
			end
		end
	end
	local levels = {}
	for lv, list in pairs(folders) do
		table.sort(list, function(a, b)
			if a.key ~= b.key then return a.key < b.key end
			return a.ord < b.ord
		end)
		levels[#levels + 1] = lv
	end
	table.sort(levels)
	local r = { folders = folders, levels = levels, count = count, st = st, availability = availability }
	LEVEL_SORT_ALL_CACHE[st] = r
	return r
end

function LevelSortAllTrace()
	if not LEVEL_SORT_ALL_TRACE then return end
	LevelSortAllReset()
	for _, st in ipairs({ "StepsType_Dance_Single", "StepsType_Dance_Double" }) do
		local ok, r = pcall(LevelSortAllBuild, st)
		if not ok then
			Trace("[LevelSortAll] 例外 " .. st .. ": " .. tostring(r))
		elseif r then
			local parts = {}
			for _, lv in ipairs(r.levels) do parts[#parts + 1] = lv .. ":" .. #r.folders[lv] end
			local first = r.levels[1] and r.folders[r.levels[1]][1]
			if first then
			end
		end
	end
	LevelSortAllReset() -- 実際の画面ではスタイル確定後に作り直す(換算はマスタープレイヤーの値を使うため)
end
