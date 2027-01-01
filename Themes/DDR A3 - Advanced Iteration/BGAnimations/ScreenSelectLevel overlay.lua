-- 全難易度のレベルソート(新ソート)の画面。段階 4 = 選曲画面と同じ見た目と操作(→ docs/level-sort-all.md)。
--
-- エンジンの MusicWheel は 1 曲を複数のレベルのフォルダに並べられないので、ホイールは自前で描く
-- (コース / 段位の _CourseWheel.lua と同じ方式)。部品は選曲画面のものをそのまま使う:
--   曲カード     … Graphics/MusicWheelItem Song NormalPart(1 枚 = 1 譜面。params.Steps を渡す)
--   ワイドバー   … Graphics/MusicWheelItem SectionCollapsed / SectionExpanded NormalPart(Text = レベルの数字)
--   カテゴリ     … Graphics/MusicWheelItem Custom NormalPart(Label = 表示名)
--   情報欄など   … BGAnimations/ScreenSelectMusic overlay の各パネル(GAMESTATE の曲 / 譜面で動く)
--   難易度パネル … ScreenSelectMusic overlay/TwoPartDiff(StartSelectingSteps を送ると読み込まれる)
-- 部品の側には「自前ホイールが Set を流している間」だけ効く受け口がある(グローバル LEVEL_WHEEL_SETTING):
--   GridPad.Apply(位置を決めない)/ SectionName(LEVEL SORT n)/ CategoryStyle.IsOpenLabel(レベルが開いている)/
--   BannerDef(広告バナーとCatSelection専用の帯)/ WideLamp.LampFor(→ LevelSortFolderLamp)。
--
-- 並びの規則(選曲画面の MusicWheel + GridPad.lua と同じ値):
--   1 項目の縦送り 105 / 横 30(metrics [MusicWheel] ItemTransformFunction)、見出し → 1 行目 +20、最終行 → 次 +20 + 足りない列 x105、
--   カテゴリ群の前後 +45、曲カードは 3 列(列の横間隔 304、縦送りの打ち消し 105)、カテゴリは左右段違い(±235)。
--   ホイール全体は (SCREEN_CENTER_X, SCREEN_CENTER_Y+25) / zoom 0.4 / fov 60 / SetDrawByZPosition、項目の z = 1 - |offset|。
-- 描く枠は 20(NumWheelItems 18 + 2)。中央 = 10 番目。

local SCREEN_NAME = "ScreenSelectLevel"
local initialCourse = SELECTION_COURSE_ENABLE and
	((PENDING_CATEGORY == "Course" or PENDING_CATEGORY == "Dan") and PENDING_CATEGORY
	or ((CUSTOM_SONG_CATEGORY == "Course" or CUSTOM_SONG_CATEGORY == "Dan") and CUSTOM_SONG_CATEGORY)) or nil
local initialCourseButton = initialCourse and PENDING_CATEGORY == initialCourse
if PENDING_CATEGORY == "CatLevel" or PENDING_CATEGORY == "CatGenre" or PENDING_CATEGORY == "CatBpm" or PENDING_CATEGORY == "CatVersion" or PENDING_CATEGORY == "CatTitle" or (EVENT_SORT_ENABLE and PENDING_CATEGORY == "CatEvent") or (PICKUP_SORT_ENABLE and PENDING_CATEGORY == "CatPickup") or (SELECTION_SORT_ENABLE and PENDING_CATEGORY == "CatSelection") or (RANK_SORT_ENABLE and RankSortPlayer(PENDING_CATEGORY)) then CUSTOM_SONG_CATEGORY = PENDING_CATEGORY end
local GENRE = GENRE_SORT_ENABLE and CUSTOM_SONG_CATEGORY == "CatGenre"
local BPM = BPM_SORT_ENABLE and CUSTOM_SONG_CATEGORY == "CatBpm"
local VERSION = VERSION_SORT_ENABLE and CUSTOM_SONG_CATEGORY == "CatVersion"
local TITLE = TITLE_SORT_ENABLE and CUSTOM_SONG_CATEGORY == "CatTitle"
local EVENT = EVENT_SORT_ENABLE and CUSTOM_SONG_CATEGORY == "CatEvent"
local PICKUP = PICKUP_SORT_ENABLE and CUSTOM_SONG_CATEGORY == "CatPickup"
local SELECTION = SELECTION_SORT_ENABLE and CUSTOM_SONG_CATEGORY == "CatSelection"
local RANK_PN = RANK_SORT_ENABLE and RankSortPlayer(CUSTOM_SONG_CATEGORY)
local RANK = RANK_PN ~= nil and RANK_PN ~= false
local SONG_SORT = GENRE or BPM or VERSION or TITLE or SELECTION or PICKUP or EVENT
local LABEL_SORT = SONG_SORT or RANK
local CATEGORY = EVENT and "CatEvent" or PICKUP and "CatPickup" or SELECTION and "CatSelection" or (RANK and RankSortCategory(RANK_PN) or (GENRE and "CatGenre" or (BPM and "CatBpm" or (VERSION and "CatVersion" or (TITLE and "CatTitle" or "CatLevel")))))
-- 画面を読み直さずにソート種別を更新する。これらを読む描画・入力処理も同時に切り替わる。
local function ConfigureCategory(name)
	CUSTOM_SONG_CATEGORY, CATEGORY = name, name
	GENRE = GENRE_SORT_ENABLE and name == "CatGenre"
	BPM = BPM_SORT_ENABLE and name == "CatBpm"
	VERSION = VERSION_SORT_ENABLE and name == "CatVersion"
	TITLE = TITLE_SORT_ENABLE and name == "CatTitle"
	EVENT = EVENT_SORT_ENABLE and name == "CatEvent"
	PICKUP = PICKUP_SORT_ENABLE and name == "CatPickup"
	SELECTION = SELECTION_SORT_ENABLE and name == "CatSelection"
	RANK_PN = RANK_SORT_ENABLE and RankSortPlayer(name)
	RANK = RANK_PN ~= nil and RANK_PN ~= false
	SONG_SORT = GENRE or BPM or VERSION or TITLE or SELECTION or PICKUP or EVENT
	LABEL_SORT = SONG_SORT or RANK
end
local function Remember(entry)
	if EVENT then
		-- 同じ曲が複数のフォルダに入る。開催日や履歴で変わる連番は保存しない。
		local master = GAMESTATE:GetMasterPlayerNumber()
		local steps = master and GAMESTATE:GetCurrentSteps(master)
		EVENT_SORT_LAST = {eventId=entry.eventId, songDir=entry.song:GetSongDir(),
			diff=steps and steps:GetDifficulty() or entry.diff}
		return
	end
	if PICKUP then PICKUP_SORT_LAST = entry elseif SELECTION then SELECTION_SORT_LAST = entry elseif RANK then RANK_SORT_LAST[RANK_PN] = entry elseif GENRE then GENRE_SORT_LAST = entry elseif BPM then BPM_SORT_LAST = entry elseif VERSION then VERSION_SORT_LAST = entry elseif TITLE then TITLE_SORT_LAST = entry else LEVEL_SORT_LAST = entry end
end
local function T(s) if LEVEL_SORT_ALL_TRACE ~= false then Trace("[LevelSortAll] " .. tostring(s)) end end
local function StagePolicyReady()
    return type(DDRStageFilterCatalog)=="function" and type(DDRStageValidateSelection)=="function"
        and type(DDRStageHasCandidates)=="function"
end
local function FilterCatalog(source)
    if not StagePolicyReady() then return nil end
    return DDRStageFilterCatalog(source, CATEGORY)
end
local function QuickEntry() return type(SelectQuickEntry) == "function" and SelectQuickEntry() end

-- ---- 調整値 ------------------------------------------------------------------
local WHEEL_X, WHEEL_Y   = SCREEN_CENTER_X, SCREEN_CENTER_Y + 25
local WHEEL_ZOOM         = 0.4
local WHEEL_FOV          = 60
local NUM_SLOTS          = 20
local CENTER             = 10          -- 中央の枠(0 始まりの offset が 0 になる枠)
local STEP_X, STEP_Y     = 30, 105
local GAP_HEAD           = 20          -- 見出し → 曲ブロック
local GAP_TAIL           = 20          -- 曲ブロック → 次
local CAT_GAP_HEAD       = 45          -- カテゴリ群の前
local CAT_GAP_TAIL       = 45          -- カテゴリ群の後
local GRID_COL_X         = 304
local GRID_ROW_Y         = 105
-- 曲の行の間隔の倍率(2026-10-07 本家のスクリーンショットと比べて行間が約 1 割広かった: 本家 255px / こちら 280px)
local CARD_ROW_K         = 0.91
local SWITCH_SECONDS     = 0.15        -- 移動の滑り(metrics [MusicWheel] SwitchSeconds)
-- Idle main-thread prefetch: bounded work, same texture pool, no disk cache.
local JACKET_PREFETCH = {
    idle=SWITCH_SECONDS+1/60, relaxedIdle=0.40, spacing=1/60, slowSpacing=0.12,
    slowCost=1/60, frameStall=1/30, stableFrames=2, perSide=3, scan=9,
}

local MOVE_SKIP_TRIES    = 20          -- 左右で曲以外を飛ばす上限(選曲画面と同じ)
local ENTRY_HIDE_SORT    = 0.17        -- 並び替えとして入ったときに隠す時間(選曲画面の PendingCategory と同じ)
local FOLDER_REVEAL_LOAD_BUDGET = 1 / 120 -- Batch cheap card setup; yield after about 8ms.
local TIMER_EPS          = 0.15        -- 時間切れの直前に止めて処理する残り秒数(選曲画面 MENUTIMER_PICK_EPS と同じ)
local PREVIEW_FADE_OUT   = 1.5         -- 試聴区間の末尾のフェード。移動時の即時消音とは独立。
local FALLBACK_BGM       = "_systembgm2 (loop)"
local LIVE_SORT_SWITCH   = true        -- falseで従来の画面再入場へ戻す(切り分け用)

-- ---- 部品 --------------------------------------------------------------------
local CS = {}
do
	local chunk = loadfile(THEME:GetPathG("", "MusicWheelItem/CategoryStyle.lua"))
	local ok, m = pcall(function() return chunk and chunk() end)
	if ok and type(m) == "table" then CS = m end
end
local CAT_COLUMN_X = CS.COLUMN_X or 235
local FolderBanner = nil
do
	local chunk = loadfile(THEME:GetPathG("", "MusicWheelItem/BannerDef.lua"))
	local ok, m = pcall(function() return chunk and chunk() end)
	if ok and type(m) == "table" then FolderBanner = m end
end
local WideLamp = nil
do
	local chunk = loadfile(THEME:GetPathG("", "MusicWheelItem/WideLamp.lua"))
	local ok, m = pcall(function() return chunk and chunk() end)
	if ok and type(m) == "table" then WideLamp = m end
end

-- ---- スタイル切り替えの受け取り(選曲画面の overlay と同じ。画面を作り直した直後に当てる) ----
do
	local storedStyle = getenv("ForceStyle")
	if storedStyle then
		GAMESTATE:SetCurrentStyle(storedStyle)
		setenv("ForceStyle", nil)
	end
end

LEVEL_SORT_ACTIVE = true
-- 並び替えとして来たか(選曲 / コース / 段位のカテゴリ、↔ ポップアップ)。in.lua と同じ判定
local fromSort = (PENDING_CATEGORY ~= nil) or QuickEntry()

-- ---- 状態 --------------------------------------------------------------------
local data       = nil     -- LevelSortAllBuild() の結果
local catNames   = {}
local categoryPhase = 0    -- ソート切替時に押したボタンの左右を引き継ぐ
local items      = {}      -- { kind = "folder" | "card" | "cat", ... }
local absY       = {}      -- 1 周の中の縦位置
local lapLen     = 0       -- 1 周の長さ
local V          = 1       -- 仮想の現在位置(周をまたいで増減する整数)
local openLv     = nil
local gen        = 0       -- 一覧の作り直しの世代(枠の中身を描き直す判定)
local phase      = "list"  -- "list" | "diff" | "chosen"
local locked     = false
local optionsVisualReturned = false
local popupOpen  = false
local wheelFrame = nil
local slots      = {}      -- [1..NUM_SLOTS] = { frame, card, bar, barOpen, cat, v, gen, focus, kind }
local folderReveal = nil   -- 白い枠を描画 → 同期読み込み → 次の安定フレームで絵を表示
local jacketWarm = { activity=0, direction=1, plan=nil }

local pressed    = {}
local pendingLR  = nil
local LR_CHORD_GRACE = 0.05 -- 左右・上下共通の同時押し受付(秒)
local SHORTCUTS  = nil
local myScreen   = nil
local courseActive = false
local songViewActor, courseContainer, courseView = nil, nil, nil
local pendingSelection = nil
local pendingStyle = nil
local SwitchCourse, LeaveCourse
local lastSongViewCourse = nil -- 通常選曲中のエンジン参照と、コースへ戻る位置を分離する。
-- 自前の ModeMenu(ソートボタンだけを並べる状態。2026-10-08)。並びは Scripts/04 DanSelect.lua の ModeMenuNames()
local modeMenu   = false   -- いま ModeMenu か
local modeFrom   = nil     -- 入ってきたときのカテゴリ(カーソルの初期位置 / 色 / Back の戻り先)
local modeSaved  = nil     -- 入る前の一覧の状態 { openLv, it }(同じカテゴリを選んだ / Back で戻すため)
local modeOther  = false   -- 別の画面(選曲 = DDR SELECTION / コース / 段位)から ModeMenu として来たか

-- ---- 一覧 --------------------------------------------------------------------
local bannerFocusY = 0
local viewY = nil             -- 画面中央に来る位置(YOf の値)。nil = カーソルに合わせ直す
local function Wrap(v)
	local n = #items
	if n == 0 then return 1 end
	return ((v - 1) % n) + 1
end
local function Item(v) return items[Wrap(v)] end
local function IsCard(v) local it = Item(v) return it ~= nil and it.kind == "card" end

local function Step(a, b)
	local d = STEP_Y
	if a.kind == "card" and b.kind == "card" then d = STEP_Y * CARD_ROW_K end
	if a.kind == "folder" and b.kind == "card" then d = d + GAP_HEAD end
	if a.kind == "card" and b.kind ~= "card" then d = STEP_Y * CARD_ROW_K + GAP_TAIL + ((3 - a.n % 3) % 3) * STEP_Y * CARD_ROW_K end
	if a.kind ~= "cat" and b.kind == "cat" then d = d + CAT_GAP_HEAD end
	if a.kind == "cat" and b.kind ~= "cat" then d = d + CAT_GAP_TAIL end
	-- 広告バナー付きの閉じた見出しだけ高さを増やす。画像がない場合は余白も作らない。
	if (SELECTION or PICKUP or EVENT) and a.kind == "folder" and a.lv ~= openLv and FolderBanner and FolderBanner.ENABLE
		and data and FolderBanner.PathFor(data.labels[a.lv]) then
		d = d + (FolderBanner.BANNER_EXTRA or 0)
	end
	return d
end

local function ComputeLayout()
	absY = {}
	local y = 0
	for i = 1, #items do
		absY[i] = y
		local nxt = items[(i % #items) + 1]
		y = y + Step(items[i], nxt)
	end
	lapLen = y
end

local function BuildItems()
	-- Re-evaluate SP-only categories after an in-place style switch (including course/menu return).
	catNames = LevelSortCategoryNames()
	items = {}
	if modeMenu then
		local names = (type(ModeMenuNames) == "function") and ModeMenuNames() or catNames
		for k, name in ipairs(names) do items[#items + 1] = { kind = "cat", name = name, ck = k - 1 } end
		ComputeLayout()
		gen = gen + 1
		viewY = nil
		return
	end
	for k, name in ipairs(catNames) do
		items[#items + 1] = { kind = "cat", name = name, ck = k - 1 }
		-- ボタンの基本順は固定。そのボタンの直後にだけフォルダ・曲カードを挿入する。
		if name == CATEGORY and data then
			for _, lv in ipairs(data.levels) do
				local list = data.folders[lv]
				items[#items + 1] = { kind = "folder", lv = lv, n = #list }
				if lv == openLv then
					for j, e in ipairs(list) do
						items[#items + 1] = { kind = "card", e = e, lv = lv, col = (j - 1) % 3, k = j, n = #list }
					end
				end
			end
		end
	end
	ComputeLayout()
	gen = gen + 1
	viewY = nil
end

local function YOf(v)
	local n = #items
	local lap = math.floor((v - 1) / n)
	return lap * lapLen + (absY[Wrap(v)] or 0)
end

-- 本家どおりのスクロール(2026-10-07): 左右ではカーソルだけ動き、上下でカーソルが見える範囲
-- (中央から上下 SCROLL_MARGIN_Y)の外へ出るときだけ全体が動く。false で従来(カーソルが常に中央)
local SCROLL_KEEP     = true
-- 本家の動き(2026-10-07 確定): カーソルは常に中央の行。左右は行の中でカーソルだけ動き、
-- 行の端を越えたら隣の行へ移って 1 行ぶんスクロール。上下は必ず 1 行ぶんスクロール。フォルダ間も中央を保つ。
-- = 画面中央に来るのは「カーソルの行」(曲なら行の基準位置、曲以外はその項目)
local function ClampView()
	local fy = YOf(V)
	local it = Item(V)
	if SCROLL_KEEP and it and it.kind == "card" then fy = fy + (1 - it.col) * GRID_ROW_Y * CARD_ROW_K end
	bannerFocusY = 0
	-- Event folders focus the banner's upper-side arrows, not the header above it.
	-- Scrolling the viewport keeps adjacent items spaced correctly; the rail X stays unchanged below.
	if (SELECTION or PICKUP or EVENT) and it and it.kind == "folder" and it.lv ~= openLv
		and FolderBanner and FolderBanner.ENABLE and data and FolderBanner.PathFor(data.labels[it.lv]) then
		bannerFocusY = (FolderBanner.BANNER_CURSOR_Y or 0) * 2.2 * (FolderBanner.EVENT_SCALE or 1)
	end
	viewY = fy + bannerFocusY
end

local function CategoryRight(v)
	local it = Item(v)
	local ordinal = it.ck
	if modeMenu or not data or #data.levels == 0 then
		-- ボタンだけの周回は、奇数個でも仮想位置で段違いを続ける。
		ordinal = ordinal + math.floor((v - 1) / #items) * #catNames
	else
		-- 一覧で分断されるボタン列は、開いているボタンを基準に後ろ向きに数える。
		-- 末尾→先頭も連続した列として扱い、空白を追加しない。
		for k, name in ipairs(catNames) do
			if name == CATEGORY then
				if it.ck > k - 1 then ordinal = ordinal - #catNames end
				break
			end
		end
	end
	return (ordinal + categoryPhase) % 2 == 1
end

local function Pos(v)
	local it = Item(v)
	local dy = YOf(v) - (viewY or YOf(V))
	-- 選択中の拡大分だけ後続の見出しを押し下げ、次のイベント名が隠れるのを防ぐ。
	if EVENT and bannerFocusY > 0 and v > V then dy = dy + (FolderBanner.EVENT_FOCUS_EXTRA or 0) end
	local x, y = (dy + bannerFocusY) * STEP_X / STEP_Y, dy
	if it.kind == "card" then
		x = x + (it.col - 1) * GRID_COL_X
		y = y + (1 - it.col) * GRID_ROW_Y * CARD_ROW_K
	elseif it.kind == "cat" then
		local right = CategoryRight(v)
		x = x + (right and 1 or -1) * CAT_COLUMN_X
	end
	return x, y
end

local function IndexOf(pred)
	for i, it in ipairs(items) do if pred(it) then return i end end
	return nil
end

-- ---- フォルダのランプ(WideLamp.LampFor から呼ばれる。→ Graphics/MusicWheelItem/WideLamp.lua) ----
-- 戻り値: handled(この画面の判定か), lamp
local folderLampCache = {}
function LevelSortFolderLamp(section, pn)
	local top = SCREENMAN:GetTopScreen()
	if LEVEL_WHEEL_SETTING ~= true and (top == nil or top:GetName() ~= SCREEN_NAME) then return false end
	local lv = tonumber(section)
	local view = LEVEL_SORT_VIEW
	if LABEL_SORT and view then
		for i, label in ipairs(view.labels) do if label == section then lv = i break end end
	end
	if lv == nil or view == nil or view.folders[lv] == nil or WideLamp == nil then return true, nil end
	local key = tostring(view.st) .. "|" .. lv .. "|" .. tostring(pn) .. "|" .. tostring(GAMESTATE:GetPreferredDifficulty(pn))
	local hit = folderLampCache[key]
	if hit == nil then
		local charts = view.folders[lv]
		if SONG_SORT then
			charts = {}
			for _, e in ipairs(view.folders[lv]) do
				charts[#charts+1] = { song=e.song, steps=PICKUP and PickupChooseSteps(e.song,pn,view.st,e.pickup) or GenreSortSteps(e.song, pn, view.st) }
			end
		end
		hit = WideLamp.LampForCharts(charts, pn, RANK) or false
		folderLampCache[key] = hit
	end
	return true, (hit ~= false) and hit or nil
end

-- ---- GAMESTATE との同期 ------------------------------------------------------
local function Humans() return GAMESTATE:GetHumanPlayers() or {} end

-- 難易度の並びと音(③ 2026-10-07)
DIFF_SOUND_ON_MOVE = true   -- 曲の移動で難易度が変わったら難易度変更の音
local DIFF_LIST_LV = { "Difficulty_Beginner", "Difficulty_Easy", "Difficulty_Medium", "Difficulty_Hard", "Difficulty_Challenge" }
DIFF_ORD_LV = { Difficulty_Beginner = 1, Difficulty_Easy = 2, Difficulty_Medium = 3, Difficulty_Hard = 4, Difficulty_Challenge = 5 }
function PlayDiffSound(dir)
	if dir == 0 then return end
	pcall(function() SOUND:PlayOnce(THEME:GetPathS("ScreenSelectMusic", (dir > 0) and "difficulty harder" or "difficulty easier")) end)
end

ENTRY_INTRO_VOICE = true
-- アナウンサーを後から鳴らす(SOUND:PlayAnnouncer は後から呼ぶと鳴らないので自分で解決して PlayOnce。→ Announcer.lua)
function PlayIntroVoice(name)
	local ann = "DDR A"
	pcall(function()
		local cur = ANNOUNCER:GetCurrentAnnouncer()
		if type(cur) == "string" and cur ~= "" then ann = cur end
	end)
	local dir = "/Announcers/" .. ann .. "/" .. name .. "/"
	local listing = nil
	pcall(function() listing = FILEMAN:GetDirListing(dir, false, true) end)
	local pick = {}
	for _, f in pairs(listing or {}) do
		local file = tostring(f)
		local ext = string.lower(file:match("%.([^%./]+)$") or "")
		if ext == "mp3" or ext == "ogg" or ext == "wav" or ext == "oga" or ext == "opus" or ext == "flac" then
			if not file:find("/") then file = dir .. file end
			pick[#pick + 1] = file
		end
	end
	if #pick > 0 then SOUND:PlayOnce(pick[math.random(1, #pick)]) end
end

local function SyncFocus(silentDifficulty, preserveSteps)
    -- The target list needs the final song + steps, once within this call.
    -- Restore the marker even when an unrelated receiver raises an error.
    local previousBatch=DDR_SELECT_FOCUS_BATCH
    DDR_SELECT_FOCUS_BATCH=true
    local focusOK,focusError=pcall(function()
    local focusPlayers=Humans()
	-- Speed行はPlayModeに関係なくCurrentCourseがあるとCurrentTrailを必須参照する。
	-- コース退出後のスタイル変更でTrailだけ消えると、Options初期化でnative assert。
	-- 戻り先はThemeに控え、通常選曲ではCurrentCourseを必ず解除する。
	-- Trailは退場パネルの表示を維持するためここでは触らない。
	if not courseActive then
		local course = GAMESTATE:GetCurrentCourse()
		if course then
			lastSongViewCourse = course
			GAMESTATE:SetCurrentCourse(nil)
			T("通常選曲: コース参照を解除(戻り先は保持)")
		end
	end
	local it = Item(V)
	if it and it.kind == "card" then
		local e = it.e
		local sameSong = GAMESTATE:GetCurrentSong() == e.song
		if not sameSong then GAMESTATE:SetCurrentSong(e.song) end
		local sounded = false
		for _, pn in ipairs(focusPlayers) do
			local current = preserveSteps and sameSong and GAMESTATE:GetCurrentSteps(pn) or nil
			local selected = (PICKUP and PickupChooseSteps(e.song,pn,data.st,e.pickup)) or current or (SONG_SORT and GenreSortSteps(e.song, pn) or e.steps)
			pcall(function()
                if GAMESTATE:GetCurrentSteps(pn)~=selected then GAMESTATE:SetCurrentSteps(pn,selected) end
            end)
			local selectedDiff = selected and selected:GetDifficulty() or e.diff
			-- 曲に乗ったら選択中の難易度をカードの難易度へ(フォルダの上の難易度パネルのカーソルもこれ)。
			-- 難易度が変わったときだけ難易度変更の音を鳴らす(同じなら鳴らさない)
			local before = nil
			pcall(function() before = GAMESTATE:GetPreferredDifficulty(pn) end)
			if not SONG_SORT and before~=selectedDiff then pcall(function() GAMESTATE:SetPreferredDifficulty(pn, selectedDiff) end) end
			if not silentDifficulty and not SONG_SORT and DIFF_SOUND_ON_MOVE and not sounded and before ~= nil and before ~= selectedDiff then
				sounded = true
				PlayDiffSound((DIFF_ORD_LV[selectedDiff] or 0) - (DIFF_ORD_LV[before] or 0))
			end
		end
		local remembered = e
		if preserveSteps and not SONG_SORT then
			local chosen = GAMESTATE:GetCurrentSteps(GAMESTATE:GetMasterPlayerNumber())
			for _, lv in ipairs(data.levels) do
				for _, entry in ipairs(data.folders[lv]) do
					if entry.song == e.song and entry.steps == chosen then remembered = entry end
				end
			end
		end
		Remember(EVENT and e or { song = e.song, diff = remembered.diff, lv = remembered.meter })
	else
		if GAMESTATE:GetCurrentSong() ~= nil then GAMESTATE:SetCurrentSong(nil) end
		for _, pn in ipairs(focusPlayers) do
			pcall(function() if GAMESTATE:GetCurrentSteps(pn)~=nil then GAMESTATE:SetCurrentSteps(pn,nil) end end)
		end
	end
    local focusStyle=GAMESTATE:GetCurrentStyle()
    local snapshot={CardStepsType=focusStyle and focusStyle:GetStepsType(),CardDifficulty={}}
    for _,player in ipairs(focusPlayers) do
        local ok,diff=pcall(function()
            local selected=GAMESTATE:GetCurrentSteps(player)
            if selected then return selected:GetDifficulty() end
            return GAMESTATE:GetPreferredDifficulty(player)
        end)
        if ok then snapshot.CardDifficulty[player]={Difficulty=diff} end
    end
    MESSAGEMAN:Broadcast("LevelSortFocusChanged",snapshot)
    end)
    DDR_SELECT_FOCUS_BATCH=previousBatch
    if not focusOK then error(focusError,0) end
end

-- ---- 描画 --------------------------------------------------------------------
local function SlotIndexOf(v) return (v % NUM_SLOTS) + 1 end

local function PlayOn(actor, cname, p)
	if actor == nil then return end
	actor:playcommand(cname, p)
	actor:playcommand(cname .. "Message", p)
end

local function FillSlot(sl, it, v, focus)
	local p = { Index = v, HasFocus = focus, DrawIndex = sl.index - 1, Color = Color.White,
		CustomSongCategory = CATEGORY }
	local kind = it.kind
	local want = kind
	if kind == "folder" and it.lv == openLv then want = "barOpen" end
	if want ~= "card" then sl.card:playcommand("JacketRelease") end
	sl.card:visible(want == "card")
	sl.bar:visible(want == "folder")
	sl.barOpen:visible(want == "barOpen")
	sl.cat:visible(want == "cat")
	if kind == "card" then
		p.Type = "WheelItemDataType_Song"
		p.Song, p.Steps = it.e.song, it.e.steps
		if SONG_SORT then p.Steps = nil end
		p.Text = it.e.song:GetGroupName()
		p.Label = ""
		PlayOn(sl.card, "Set", p)
	elseif kind == "folder" then
		p.Type = "WheelItemDataType_Section"
		p.Text = LABEL_SORT and data.labels[it.lv] or tostring(it.lv)
		p.Label = ""
		PlayOn((want == "barOpen") and sl.barOpen or sl.bar, "Set", p)
	else
		local label = (type(CS.Label) == "function") and CS.Label(it.name) or it.name
		p.Type = "WheelItemDataType_Custom"
		p.Text, p.Label = label, label
		PlayOn(sl.cat, "Set", p)
	end
	sl.kind = want
end

-- tween = true: 同じ項目を持ち続ける枠は SWITCH_SECONDS で滑らせる
local function CancelFolderReveal()
	if not folderReveal then return end
	folderReveal = nil
	if wheelFrame then wheelFrame:SetUpdateFunction(nil) end
	for _, sl in ipairs(slots) do
		sl.barOpen:playcommand("EventFolderOpenCancel")
		sl.bar:playcommand("EventFolderCloseCancel")
		if sl.pendingReveal then
			sl.card:playcommand("WheelRevealCancel")
			sl.pendingReveal, sl.gen = nil, nil
		end
	end
end

local function PrepareRevealSlot(sl, it, v, focus)
	sl.bar:visible(false); sl.barOpen:visible(false); sl.cat:visible(false)
	sl.card:playcommand("JacketRelease")
	sl.card:visible(true):playcommand("WheelRevealPrepare", {
		Index = v, HasFocus = focus, DrawIndex = sl.index - 1, CustomSongCategory = CATEGORY,
	})
	sl.kind, sl.pendingReveal = "card", true
end

local function Refresh(tween, prepareLv, keepReveal)
    jacketWarm.activity=GetTimeSinceStart();jacketWarm.plan=nil
	if not keepReveal then CancelFolderReveal() end
	if wheelFrame == nil or #items == 0 then return end
	ClampView()
	if CUSTOM_SONG_CATEGORY ~= CATEGORY then
		T("描画ソート同期: " .. tostring(CUSTOM_SONG_CATEGORY) .. " -> " .. CATEGORY)
		CUSTOM_SONG_CATEGORY = CATEGORY
	end
	LEVEL_WHEEL_SETTING = true
	local ok, err = pcall(function()
		for o = -CENTER, NUM_SLOTS - 1 - CENTER do
			local v = V + o
			local sl = slots[SlotIndexOf(v)]
			if sl then
				local it = Item(v)
				local focus = (o == 0)
				local fresh = (sl.v ~= v) or (sl.gen ~= gen) or sl.pendingReveal
				if prepareLv ~= nil and it.kind == "card" and it.lv == prepareLv then
					PrepareRevealSlot(sl, it, v, focus)
				elseif fresh or (sl.focus ~= focus and it.kind ~= "card") then
					FillSlot(sl, it, v, focus)
				elseif sl.focus ~= focus then
					-- 曲／譜面／一覧世代は同じ。倍率・ハイライト・カーソルだけ。
					sl.card:playcommand("WheelFocus", { Index = v, HasFocus = focus,
						DrawIndex = sl.index - 1, CustomSongCategory = CATEGORY })
				end
				local x, y = Pos(v)
				sl.frame:stoptweening()
				if tween and not fresh then sl.frame:linear(SWITCH_SECONDS) end
				sl.frame:xy(x, y):z(1 - math.abs(o))
				sl.v, sl.gen, sl.focus = v, gen, focus
			end
		end
	end)
	LEVEL_WHEEL_SETTING = false
	if not ok then Trace("[LevelSortAll] Refresh で例外: " .. tostring(err)) end
end

-- Preparing one nearby image may still block one idle frame. Never run this
-- during movement, held input, reveal, menus, course mode, or a different screen.
local function JacketPrefetchTick(now)
    local gap=jacketWarm.tickAt and now-jacketWarm.tickAt or 0
    jacketWarm.tickAt=now
    if gap>JACKET_PREFETCH.frameStall then jacketWarm.stable=0
    else jacketWarm.stable=(jacketWarm.stable or 0)+1 end
    local top=SCREENMAN:GetTopScreen()
    local blocked = not LEVEL_SORT_LIVE or phase~="list" or locked or popupOpen or modeMenu
        or courseActive or folderReveal or pendingLR or SELECTION_LAYOUT_BUSY
        or not top or top~=myScreen or #items==0 or not openLv
    for _,held in pairs(pressed) do
        if held.MenuLeft or held.MenuRight or held.MenuUp or held.MenuDown or held.Start then blocked=true end
    end
    if blocked then jacketWarm.activity=now;jacketWarm.plan=nil;return end
    local idleNeeded=(jacketWarm.cost or 0)>JACKET_PREFETCH.slowCost
        and JACKET_PREFETCH.relaxedIdle or JACKET_PREFETCH.idle
    if type(DDRSelectJacketPrefetch)~="function" or type(GetJacketPath)~="function"
        or now-jacketWarm.activity<idleNeeded
        or (jacketWarm.stable or 0)<JACKET_PREFETCH.stableFrames then return end
    local plan=jacketWarm.plan
    if not plan then
        plan={paths={},protect={},index=1,nextAt=now,v=V,generation=gen}
        for side=1,2 do
            local direction=side==1 and jacketWarm.direction or -jacketWarm.direction
            local boundary=direction>0 and (NUM_SLOTS-CENTER-1) or -CENTER
            local found=0
            for distance=1,JACKET_PREFETCH.scan do
                local it=Item(V+boundary+direction*distance)
                if it and it.kind=="card" and it.lv==openLv then
                    local ok,path=pcall(GetJacketPath,it.e.song)
                    if ok and type(path)=="string" and not plan.protect[path] then
                        plan.paths[#plan.paths+1]=path;plan.protect[path]=true;found=found+1
                        if found>=JACKET_PREFETCH.perSide then break end
                    end
                end
            end
        end
        jacketWarm.plan=plan
    end
    if plan.v~=V or plan.generation~=gen then jacketWarm.plan=nil;jacketWarm.activity=now;return end
    if now<plan.nextAt then return end
    while plan.index<=#plan.paths do
        local path=plan.paths[plan.index];plan.index=plan.index+1
        local began=GetTimeSinceStart()
        local ok,result=pcall(DDRSelectJacketPrefetch,path,plan.protect)
        if not ok or result~="retained" then
            local ended=GetTimeSinceStart()
            local elapsed=ended-began
            if ok and result=="loaded" then
                jacketWarm.cost=jacketWarm.cost and jacketWarm.cost*0.75+elapsed*0.25 or elapsed
            end
            local spacing=(not ok or elapsed>JACKET_PREFETCH.slowCost) and JACKET_PREFETCH.slowSpacing or JACKET_PREFETCH.spacing
            plan.nextAt=ended+spacing
            return -- at most one native load attempt per update
        end
    end
end

-- Paint the fixed white square first, then prepare one card per update.
-- The card definition owns the measured frame/badge animation after preparation.
-- A single native read still blocks; the previous drawn size remains on screen.
local function RevealOpenedFolder(lv, headerFrom)
	Refresh(false, lv)
	local header
	if headerFrom then
		local sl = slots[SlotIndexOf(V)]
		if sl and sl.kind == "barOpen" then
			local x,y = Pos(V)
			header = {slot=sl,x=x,y=y,seconds=0.10}
			sl.frame:stoptweening():xy(headerFrom.x,headerFrom.y)
			sl.barOpen:playcommand("EventFolderOpenPrepare")
		end
	end
	local queue = {}
	for _, sl in ipairs(slots) do if sl.pendingReveal then queue[#queue + 1] = sl end end
	table.sort(queue, function(a, b) return math.abs(a.v - V) < math.abs(b.v - V) end)
	local prepared = #queue
	if (prepared == 0 and not header) or not wheelFrame then return end
	local request = { generation = gen, stage = "paint", frames = 0, index = 1 }
	folderReveal = request
	wheelFrame:SetUpdateFunction(function(actor, dt)
		if folderReveal ~= request then return end
		if courseActive or gen ~= request.generation or phase ~= "list" then
			CancelFolderReveal()
			Refresh(false)
			return
		end
		if popupOpen then return end
		if request.stage == "paint" then
			-- Entry animation may still hide the wheel when the first folder opens.
			if actor:GetDiffuseAlpha() < 0.99 then return end
			request.frames = request.frames + 1
			-- Allow one draw of the initial square, then prepare and grow immediately.
			if request.frames < 2 then return end
			if header then
				local delay=0.20
				header.slot.frame:sleep(delay):accelerate(header.seconds):xy(header.x,header.y)
				header.slot.barOpen:playcommand("EventFolderOpen", {Delay=delay,Seconds=header.seconds})
			end
			-- Keep jacket loading independent of the header delay.
			request.stage = "grow"
		end
		if request.stage == "grow" then
			local batchStart = GetTimeSinceStart()
			while request.index <= prepared do
				local sl = queue[request.index]
				local wasSetting = LEVEL_WHEEL_SETTING
				LEVEL_WHEEL_SETTING = true
				local ok, err = pcall(FillSlot, sl, Item(sl.v), sl.v, sl.focus)
				LEVEL_WHEEL_SETTING = wasSetting
				if not ok then T("[FolderReveal] load error: " .. tostring(err)) end
				request.index = request.index + 1
				if GetTimeSinceStart()-batchStart >= FOLDER_REVEAL_LOAD_BUDGET then break end
			end
			if request.index <= prepared then return end
		end
		folderReveal = nil
		actor:SetUpdateFunction(nil)
		for _, sl in ipairs(slots) do
			if sl.pendingReveal then
				sl.pendingReveal = nil
				sl.card:playcommand("WheelRevealFinish")
			end
		end
	end)
end



-- Normal screen entry (CAUTION / next stage): prepare only song cards while the
-- existing wheel fade runs, then release their usual folder-opening appearance.
local function RevealEntryJackets()
	local count=0
	for _,sl in ipairs(slots) do
		if sl.kind=="card" then
			sl.card:playcommand("WheelJacketsEntryPrepare")
			sl.pendingReveal=true;count=count+1
		end
	end
	if count==0 or not wheelFrame then return end
	local request={generation=gen,began=GetTimeSinceStart()}
	folderReveal=request
	T("[JacketEntry] prepare cards="..count)
	wheelFrame:SetUpdateFunction(function(actor,dt)
		if folderReveal~=request then return end
		if courseActive or gen~=request.generation or phase~="list" then
			CancelFolderReveal();Refresh(false);return
		end
		if popupOpen or GetTimeSinceStart()-request.began<.60 then return end
		folderReveal=nil;actor:SetUpdateFunction(nil)
		for _,sl in ipairs(slots) do
			if sl.pendingReveal then
				sl.pendingReveal=nil
				sl.card:playcommand("WheelJacketsEntryFinish")
			end
		end
		T("[JacketEntry] finish cards="..count)
	end)
end

-- Closing event folders: move only the header; reveal the banner at its final location.
local function AnimateClosedFolder(headerFrom)
	local sl=slots[SlotIndexOf(V)]
	if not sl or sl.kind~="folder" or not wheelFrame then return end
	local x,y=Pos(V)
	local from=headerFrom or {x=x,y=y}
	local scale=2.2*FolderBanner.EVENT_SCALE
	local params={Seconds=.10,DeltaX=(x-from.x)/scale,DeltaY=(y-from.y)/scale}
	sl.frame:stoptweening():xy(from.x,from.y)
	sl.bar:playcommand("EventFolderClosePrepare",params)
	local request={generation=gen,stage="paint",frames=0,elapsed=0}
	folderReveal=request
	wheelFrame:SetUpdateFunction(function(actor,dt)
		if folderReveal~=request then return end
		if courseActive or gen~=request.generation or phase~="list" then
			CancelFolderReveal();Refresh(false);return
		end
		if popupOpen then return end
		if request.stage=="paint" then
			if actor:GetDiffuseAlpha()<.99 then return end
			request.frames=request.frames+1
			request.elapsed=request.elapsed+dt
			if request.frames<2 or (dt>.05 and request.elapsed<.5) then return end
			sl.frame:linear(params.Seconds):xy(x,y)
			sl.bar:playcommand("EventFolderClose",params)
			request.stage,request.elapsed="move",0
			return
		end
		request.elapsed=request.elapsed+dt
		if request.elapsed<params.Seconds then return end
		folderReveal=nil;actor:SetUpdateFunction(nil)
	end)
end

-- 開いたフォルダの曲カードへ展開演出を送る。
local function FlashSlots(pred, params)
	for _, sl in ipairs(slots) do
		if sl.v ~= nil and pred(Item(sl.v)) then
			local target = (sl.kind == "card") and sl.card or (sl.kind == "folder") and sl.bar
				or (sl.kind == "barOpen") and sl.barOpen or nil
			if target then pcall(function() target:playcommand("WheelFlash", params) end) end
		end
	end
end

-- 再構築直後の大きなdeltaで、白発光の0.30秒が一度に消費されるのを防ぐ。
-- フォルダ展開の設定値は変えず、wheelの子Update後に演出だけを開始する。
local function FlashSlotsAfterRefresh(pred, params)
	if not wheelFrame then return end
	local flashGeneration = gen
	wheelFrame:SetUpdateFunction(function(actor, dt)
		if courseActive or gen ~= flashGeneration then actor:SetUpdateFunction(nil); return end
		if dt > 0.05 then return end
		actor:SetUpdateFunction(nil)
		FlashSlots(pred, params)
	end)
end

-- ---- 開始位置 ----------------------------------------------------------------
local DIFF_ORD = {
	Difficulty_Beginner = 1, Difficulty_Easy = 2, Difficulty_Medium = 3,
	Difficulty_Hard = 4, Difficulty_Challenge = 5,
}

-- 開始する譜面を探す。lv があれば「レベル優先」(スタイル切り替え / プレイ後):
--   ① そのレベルの同じ曲・同じ難易度 → ② そのレベルの同じ曲(難易度の近いもの)→ 無ければ nil(呼び出し側がそのレベルの先頭へ)
-- lv が無ければ(Encore 等)全レベルから 同じ曲・同じ難易度 → 同じ曲
local function FindEntry(song, diff, lv)
	if data == nil or song == nil then return nil end
	local want = DIFF_ORD[diff] or 0
	if lv ~= nil then
		local best, bestD = nil, 99
		for _, e in ipairs(data.folders[lv] or {}) do
			if e.song == song then
				local d = math.abs((e.ord or 0) - want)
				if d < bestD then best, bestD = e, d end
			end
		end
		return best
	end
	local any = nil
	for _, l in ipairs(data.levels) do
		for _, e in ipairs(data.folders[l]) do
			if e.song == song then
				if e.diff == diff then return e end
				any = any or e
			end
		end
	end
	return any
end

local function NearestLevel(lv)
	if data == nil or #data.levels == 0 then return nil end
	if lv == nil then return nil end
	local best, bestD = nil, 1e9
	for _, l in ipairs(data.levels) do
		local d = math.abs(l - lv)
		if d < bestD then best, bestD = l, d end
	end
	return best
end

-- イベントIDを先に照合する。曲が外れたら同じ特集の先頭、特集が終わったら見出しに戻す。
local function FindEventCard(eventId, songDir)
	if type(eventId) ~= "string" or not data then return nil end
	for _, lv in ipairs(data.levels) do
		if data.labels[lv] == "event/" .. eventId then
			local list = data.folders[lv]
			for _, e in ipairs(list) do
				if e.song:GetSongDir() == songDir then return e end
			end
			return list[1]
		end
	end
end

local function ChooseStart()
    if PICKUP and PICKUP_INITIAL_FOLDER then
        PICKUP_INITIAL_FOLDER=nil
        openLv=data.levels[1];BuildItems()
        V=IndexOf(function(it) return it.kind=="card" and it.lv==openLv end)
            or IndexOf(function(it) return it.kind=="folder" and it.lv==openLv end) or 1
        return
    end
	-- ゲスト開始はボタン位置保持より先に、一度だけ処理する。
	-- 初回を逃した状態でも1曲目後にJ-POPへ飛ばさない(プレイ曲の復元を優先)。
	if GENRE and not GUEST_SORT_APPLIED and type(AllGuestPlayers) == "function" and AllGuestPlayers() then
		GUEST_SORT_APPLIED = true
		-- HOW TO PLAY後もLesson by DJ／エンジンの初期選択曲が残るため、曲nilを条件にしない。
		T("開始(ゲスト判定) stage=" .. tostring(GAMESTATE:GetCurrentStageIndex()) .. " last=" .. tostring(GENRE_SORT_LAST ~= nil))
		if GAMESTATE:GetCurrentStageIndex() == 0 and GENRE_SORT_LAST == nil then
			local genre = Language() == "jp_" and "J-POP" or "洋楽"
			for i, label in ipairs(data and data.labels or {}) do
				if label == genre and data.folders[i] and #data.folders[i]>0 then
					openLv = i
					BuildItems()
					V = IndexOf(function(it) return it.kind == "card" and it.lv == i end) or 1
					T("開始(ゲスト初回) " .. genre)
					return
				end
			end
		end
	end
	local master = RANK_PN or GAMESTATE:GetMasterPlayerNumber()
	local song, diff, lv, why = nil, nil, nil, "なし"
	-- GALAXY の Encore: 鳳(→ Scripts/07 Galaxy.lua)
	local encore = false
	if type(GalaxyEncorePickWanted) == "function" then
		local ok, w = pcall(GalaxyEncorePickWanted)
		encore = ok and w == true
	end
	if encore and type(GalaxyFindEncoreSong) == "function" then
		local ok, s = pcall(GalaxyFindEncoreSong)
		if ok and s then
			song, why = s, "Encore"
			ENCORE_TARGET_SONG = s
			if type(GalaxyEncoreDifficultyShort) == "function" then
				diff = "Difficulty_" .. GalaxyEncoreDifficultyShort()
			else pcall(function() diff = GAMESTATE:GetPreferredDifficulty(master) end) end
		end
	end
	if EVENT and not encore then
		local saved
		if PROFILE_SELECT_RESTORE and PROFILE_SELECT_RESTORE.category == CATEGORY then
			saved = PROFILE_SELECT_RESTORE
			PROFILE_SELECT_RESTORE, PROFILE_SELECT_RESTORE_APPLIED = nil, true
		elseif not fromSort then
			saved = EVENT_SORT_LAST
		end
		if saved then
			local e = FindEventCard(saved.eventId, saved.songDir)
			if e and master and e.song:GetSongDir() == saved.songDir and DIFF_ORD[saved.diff] then
				GAMESTATE:SetPreferredDifficulty(master, saved.diff)
			end
			openLv = e and e.meter or nil
			BuildItems()
			V = (e and IndexOf(function(it) return it.kind == "card" and it.e == e end))
				or IndexOf(function(it) return it.kind == "folder" end) or 1
			return
		end
	end
	if song == nil and PROFILE_SELECT_RESTORE and PROFILE_SELECT_RESTORE.category == CATEGORY then
		local saved = PROFILE_SELECT_RESTORE
		PROFILE_SELECT_RESTORE, PROFILE_SELECT_RESTORE_APPLIED = nil, true
		for _, candidate in ipairs(DDRSelectableSongs()) do
			if candidate:GetSongDir() == saved.songDir then song = candidate; break end
		end
		if song then
			diff, lv, why = saved.diff, saved.lv, "プロファイル"
			if lv ~= nil and not FindEntry(song, diff, lv) then lv = nil end
		end
	end
	-- ENCOREの初期対象曲がある場合は、古いボタン位置より対象カードを優先する。
	-- 通常のボタン操作はそのボタンに留める（入場後の画面内ソートはSwitchSort）。
	if song == nil and PENDING_CATEGORY == CATEGORY and MODEMENU_PENDING == nil then
		openLv = nil
		BuildItems()
		V = IndexOf(function(it) return it.kind == "cat" and it.name == CATEGORY end) or 1
		T("開始(ソートボタン) " .. CATEGORY)
		return
	end
	local last
	if EVENT then last = nil
	elseif PICKUP then last = PICKUP_SORT_LAST elseif SELECTION then last = SELECTION_SORT_LAST elseif RANK then last = RANK_SORT_LAST[RANK_PN] elseif GENRE then last = GENRE_SORT_LAST elseif BPM then last = BPM_SORT_LAST elseif VERSION then last = VERSION_SORT_LAST elseif TITLE then last = TITLE_SORT_LAST else last = LEVEL_SORT_LAST end
	if song == nil and not fromSort and last ~= nil then
		song, diff, lv, why = last.song, last.diff, last.lv, "前回"
	end
	if song == nil then
		song = GAMESTATE:GetCurrentSong()
		local steps = master and GAMESTATE:GetCurrentSteps(master)
		if steps then diff = steps:GetDifficulty() else pcall(function() diff = GAMESTATE:GetPreferredDifficulty(master) end) end
		why = "カーソルの曲"
		-- 今の譜面のレベル(LEVEL CONVERT の換算を含む)
		if song and steps and data then
			for _, l in ipairs(data.levels) do
				for _, e in ipairs(data.folders[l]) do
					if e.steps == steps or (SONG_SORT and e.song == song) then lv = l break end
				end
				if lv then break end
			end
		end
	end
	if RANK then lv = nil end -- 記録更新で前回とランクが変わっても、その譜面を探す。
	local e = FindEntry(song, diff, lv)
	if e then
		openLv = e.meter
		BuildItems()
		V = IndexOf(function(it) return it.kind == "card" and it.e == e end) or 1
		T(string.format("開始(%s) Lv%d %s %s", why, e.meter, e.song:GetDisplayFullTitle(), ToEnumShortString(e.diff)))
		return
	end
	-- 曲が無い: そのレベルの先頭(スタイル切り替えで同じ曲が無いとき)/ それも無ければ先頭のフォルダ
	local l = NearestLevel(lv)
	if l ~= nil and lv ~= nil and l == lv then
		openLv = l
		BuildItems()
		V = IndexOf(function(it) return it.kind == "card" and it.lv == l end) or 1
		T("開始(" .. why .. ") Lv" .. l .. " の先頭")
		return
	end
	openLv = nil
	BuildItems()
	V = IndexOf(function(it) return it.kind == "folder" and (l == nil or it.lv == l) end)
		or IndexOf(function(it) return it.kind == "cat" and it.name == CATEGORY end) or 1
	T("開始(" .. why .. ") フォルダ")
end

-- ---- 試聴と BGM(選曲画面の SelectBGM と同じ作法。実体は常駐の _SelectBGM.lua) ----
local function ChooseBGMPath()
	if type(SelectMusicBGMPath) == "function" then
		local ok, p = pcall(SelectMusicBGMPath)
		if ok then
			if p == nil or p == "" then return nil end
			if type(p) == "string" then return p end
		end
	end
	if type(StreamingMode) == "function" and StreamingMode() then return nil end
	return THEME:GetPathS("", FALLBACK_BGM)
end
local function SuppressPreview()
	if type(GalaxySuppressSongPreview) ~= "function" then return false end
	local ok, v = pcall(GalaxySuppressSongPreview)
	return ok and v == true
end
local function StopPreview(token)
	MESSAGEMAN:Broadcast("SelectPreview", { op = "stop", who = SCREEN_NAME, token = token or SELECT_BGM_GEN })
	return true
end

-- ---- 遷移 --------------------------------------------------------------------
local function GoScreen(next, why)
	locked = true
	SELECT_MUSIC_QUICK_OUT = true
	T("-> " .. tostring(next) .. " (" .. tostring(why) .. ")")
	local top = SCREENMAN:GetTopScreen()
	top:SetNextScreenName(next)
	top:StartTransitioningScreen("SM_GoToNextScreen")
end

-- ---- 自前の ModeMenu ----------------------------------------------------------
-- 開いているカテゴリのボタンを押すと、ホイールをソートボタンだけにする(本家。エンジンの ModeMenu の代わり)。
-- ボタンを選ぶとそのソートへ(この画面のカテゴリなら元の一覧に戻る)。Back は入ってきたカテゴリへ戻る。
local function SameItem(a, b)
	if a == nil or b == nil or a.kind ~= b.kind then return false end
	if a.kind == "card" then return a.e == b.e end
	if a.kind == "folder" then return a.lv == b.lv end
	return a.name == b.name
end

-- quiet = true: 一覧を組むだけ(画面の InitCommand から。描画と同期は OnCommand が行う)
local function EnterModeMenu(from, quiet)
	modeSaved = { openLv = openLv, it = Item(V) }
	modeMenu, modeFrom = true, from
	MODEMENU_OPEN_CATEGORY = from
	openLv = nil
	BuildItems()
	V = IndexOf(function(it) return it.name == from end) or 1
	T("ModeMenu に入る(" .. tostring(from) .. ")")
	if quiet then return end
	SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort"))
	Refresh(false)
	SyncFocus()
end

local function LeaveModeMenu(sound)
	local sv = modeSaved
	modeMenu, modeFrom, modeSaved = false, nil, nil
	MODEMENU_OPEN_CATEGORY = nil
	openLv = sv and sv.openLv or nil
	BuildItems()
	V = (sv and IndexOf(function(it) return SameItem(it, sv.it) end)) or IndexOf(function(it) return it.kind == "cat" and it.name == CATEGORY end) or 1
	if modeOther then
		-- 別の画面から来て、この画面のカテゴリのまま一覧を出す = ここで初めてこのカテゴリになる
		modeOther = false
		if type(SaveLastCategory) == "function" then SaveLastCategory(CATEGORY) end
	end
	T("ModeMenu を出る")
	if sound then SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort")) end
	Refresh(false)
	SyncFocus()
end

-- 曲ソートのデータ構築。コース／段位はSwitchCourseで既存UIを載せ替える。
local function LiveSortBuilder(name)
	if name == "CatGenre" and GENRE_SORT_ENABLE then return GenreSortBuild end
	if name == "CatBpm" and BPM_SORT_ENABLE then return BpmSortBuild end
	if name == "CatVersion" and VERSION_SORT_ENABLE then return VersionSortBuild end
	if name == "CatTitle" and TITLE_SORT_ENABLE then return TitleSortBuild end
	if name == "CatEvent" and EVENT_SORT_ENABLE then return EventSortBuild end
	if name == "CatPickup" and PICKUP_SORT_ENABLE then return PickupSortBuild end
	if name == "CatSelection" and SELECTION_SORT_ENABLE then return SelectionSortBuild end
	if RANK_SORT_ENABLE and RankSortPlayer(name) then
		local pn = RankSortPlayer(name)
		return function() return RankSortBuild(pn) end
	end
	if name == "CatLevel" and LevelSortAllUse() then
		return function() LevelSortAllReset(); return LevelSortAllBuild() end
	end
	return nil
end

-- keepSong = ↔で再ソート: 可能なら現在曲／難易度を開いて合わせる。
-- カテゴリ操作では押したボタンへ留める。背景・パネル・タイマー・入力登録は作り直さない。
local function SameSortData(a, b)
	if not a or not b or a.st ~= b.st or #a.levels ~= #b.levels then return false end
	for i, lv in ipairs(a.levels) do
		if lv ~= b.levels[i] or (a.labels and a.labels[lv]) ~= (b.labels and b.labels[lv]) then return false end
		local x, y = a.folders[lv], b.folders[lv]
		if not x or not y or #x ~= #y then return false end
		for j, entry in ipairs(x) do
			local other = y[j]
			if entry.song ~= other.song or entry.steps ~= other.steps or entry.diff ~= other.diff
				or entry.meter ~= other.meter then return false end
		end
	end
	return true
end
local function SwitchSort(name, keepSong)
	if not LIVE_SORT_SWITCH then return false end
	if name == "CatEvent" and (not EVENT_SORT_ENABLE or not CanSelectCategory(name)) then
		name, keepSong = "CatVersion", false
	end
	local builder = LiveSortBuilder(name)
	if type(builder) ~= "function" then return false end
	local ok, nextData = pcall(function() return FilterCatalog(builder()) end)
	if not ok or type(nextData) ~= "table" or type(nextData.levels) ~= "table" or type(nextData.folders) ~= "table" then
		T("画面内ソートの構築失敗(現在一覧を維持) " .. tostring(name) .. ": " .. tostring(nextData))
		return true
	end
	local song = GAMESTATE:GetCurrentSong()
	local pn = (RANK_SORT_ENABLE and RankSortPlayer(name)) or GAMESTATE:GetMasterPlayerNumber()
	local steps = pn and GAMESTATE:GetCurrentSteps(pn)
	local diff = steps and steps:GetDifficulty() or (pn and GAMESTATE:GetPreferredDifficulty(pn))
	local it = Item(V)
	local wasCourse = courseActive
	local unchanged = not wasCourse and name == CATEGORY and SameSortData(data, nextData)
	if keepSong and it and it.kind == "card" and not EVENT then
		unchanged = unchanged and it.e.diff == diff and it.e.steps == steps
	end
	if keepSong and unchanged then
		-- The popup has no cancel: selecting the same sort must preserve the entire view.
		T("[SortKeep] same sort/chart: cursor and open folder retained " .. tostring(name))
		return true
	end
	if not wasCourse and it and it.kind == "cat" then
		categoryPhase = ((CategoryRight(V) and 1 or 0) - it.ck) % 2
	end
	if wasCourse then
		LeaveCourse()
		GAMESTATE:SetCurrentPlayMode("PlayMode_Regular")
		setenv("sMode", "Normal")
	end
	LEVEL_SORT_ACTIVE = true
	ConfigureCategory(name)
	data, LEVEL_SORT_VIEW = nextData, nextData
	folderLampCache = {}
	modeMenu, modeFrom, modeSaved, modeOther = false, nil, nil, false
	MODEMENU_OPEN_CATEGORY, MODEMENU_PENDING = nil, nil
	CATEGORY_COLUMN_PHASE, PENDING_CATEGORY = nil, nil
	openLv, pressed = nil, {}
	local entry
	if keepSong then
		if EVENT and not wasCourse and it and it.kind == "card" and it.e.eventId then
			entry = FindEventCard(it.e.eventId, it.e.song:GetSongDir())
		else
			entry = FindEntry(song, diff, nil)
		end
	end
	if entry then openLv = entry.meter end
	BuildItems()
	V = (entry and IndexOf(function(x) return x.kind == "card" and x.e == entry end))
		or IndexOf(function(x) return x.kind == "cat" and x.name == CATEGORY end) or 1
	if type(SaveLastCategory) == "function" then SaveLastCategory(CATEGORY) end
	SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort"))
	Refresh(false)
	SyncFocus()
	if wasCourse then
		MESSAGEMAN:Broadcast("SelectionSongView", { Active = true })
		MESSAGEMAN:Broadcast("SelectionLayoutChanged", { Course = false, Animate = true })
	end
	-- ソート種別だけ変わり曲が同じ場合も、情報欄・左右の難易度を更新する。
	MESSAGEMAN:Broadcast("CurrentSongChanged")
	for _, player in ipairs(Humans()) do MESSAGEMAN:Broadcast("CurrentSteps" .. ToEnumShortString(player) .. "Changed") end
	-- ↔再ソートも、フォルダ展開と同じ白い層の40%→100%拡大を使う。
	if not unchanged then
		FlashSlotsAfterRefresh(function(x) return x.kind ~= "cat" end, keepSong and { open = true } or nil)
	end
	T("画面内ソート -> " .. CATEGORY .. (entry and " (現在曲を復元)" or " (ソートボタン)"))
	return true
end

local layoutWatchActor, retiringSerial = nil, 0
local retiringNames = {}
local function ShowSongParts(visible)
	if not songViewActor then return end
	for _,name in ipairs({ "LevelWheel", "SongInfo", "SongTwoPart", "Footer" }) do
		local actor=songViewActor:GetChild(name)
		if actor then actor:visible(visible) end
	end
end
local function QueueCourseLayout(animate)
	local view=courseView
	local function Begin()
		if not courseActive or courseView~=view then return end
		view:playcommand("SelectionCourseLayout")
		MESSAGEMAN:Broadcast("SelectionLayoutChanged", { Course=true, Animate=animate })
		T("[SelectionTransition] course layout started animate=" .. tostring(animate))
	end
	if not animate or not layoutWatchActor then Begin(); return end
	SELECTION_LAYOUT_BUSY=true
	layoutWatchActor:SetUpdateFunction(function(actor,dt)
		if not courseActive or courseView~=view then actor:SetUpdateFunction(nil); return end
		if dt>0.05 then return end
		actor:SetUpdateFunction(nil)
		Begin()
	end)
end
local function RemoveRetiringCourses()
	if courseContainer then
		for _, name in ipairs(retiringNames) do courseContainer:RemoveChild(name) end
	end
	retiringNames = {}
end

LeaveCourse = function(immediate, keepPanel, keepNotice)
	if layoutWatchActor then layoutWatchActor:SetUpdateFunction(nil) end
	local hadCourse = courseActive
	if courseView then
		courseView:playcommand("SelectionCourseExit", { KeepCoursePanel = keepPanel, KeepOptionNotice = keepNotice })
		if layoutWatchActor and not immediate then
			-- 曲目と注意書きだけを残す。入力は既に解除済み。
			retiringSerial = retiringSerial + 1
			local name = "RetiringCourse" .. retiringSerial
			courseView:name(name)
			retiringNames[#retiringNames + 1] = name
		else courseContainer:RemoveChild("CourseView") end
	end
	courseView, courseActive, SELECTION_COURSE_ACTIVE = nil, false, nil
	COURSE_FOLDER_FOCUS, COURSE_OPEN_DAN = false, false
	if courseContainer then courseContainer:visible(#retiringNames > 0) end
	if songViewActor then songViewActor:visible(true) end
	ShowSongParts(true)
	if hadCourse then MESSAGEMAN:Broadcast("CourseRowChanged", { Category = false }) end
end

-- 画面自体は保持し、入力の所有権と曲／コース専用の表示だけを入れ替える。
SwitchCourse = function(name, stayButton, keepCourse, initial, styleFocus)
	if COURSE_GROUP_ENABLE and name == "Dan" then name = "Course" end
	if not SELECTION_COURSE_ENABLE or (name ~= "Course" and name ~= "Dan") then return false end
	if type(CanSelectCategory) == "function" and not CanSelectCategory(name) then return true end
	if not courseContainer or not songViewActor then return false end
	local oldCourse = GAMESTATE:GetCurrentCourse() or lastSongViewCourse
	local wasCourse, oldName = courseActive, SELECTION_COURSE_ACTIVE
	local it = Item(V)
	if not courseActive and it and it.kind == "cat" then
		categoryPhase = ((CategoryRight(V) and 1 or 0) - it.ck) % 2
	end
	LeaveCourse(false, wasCourse, wasCourse and oldName == name)
	StopPreview()
	MESSAGEMAN:Broadcast("SelectionSongView", { Active = false })
	courseActive, SELECTION_COURSE_ACTIVE = true, name
	LEVEL_SORT_ACTIVE = false
	CUSTOM_SONG_CATEGORY = name
	SELECTION_COURSE_PLAYING = nil
	GAMESTATE:SetCurrentPlayMode("PlayMode_Nonstop")
	setenv("sMode", name == "Dan" and "Dan" or "Extended")
	GAMESTATE:SetCurrentSong(nil)
	for _, pn in ipairs(Humans()) do GAMESTATE:SetCurrentSteps(pn, nil) end
	-- Keep the outgoing difficulty wrapper visible until its exit tween ends.
	songViewActor:visible(true)
	ShowSongParts(false)
	courseContainer:visible(true)
	CATEGORY_COLUMN_PHASE = categoryPhase
	PENDING_CATEGORY = stayButton and name or nil
	phase, locked, popupOpen, pressed = "list", false, false, {}
	local dan = name == "Dan"
	SELECTION_COURSE_CONFIG = {
		Embedded = true, ScreenName = SCREEN_NAME,
		AnimateLayout = not initial,
		KeepCoursePanel = wasCourse, KeepOptionNotice = wasCourse and oldName == name,
		SuppressInitialAppear = wasCourse and oldName == name and not styleFocus,
        StyleCardLayout = styleFocus and styleFocus.CardLayout,
		GroupFolders = COURSE_GROUP_ENABLE == true,
		Group = dan and "Dan" or nil, ExcludeGroup = not COURSE_GROUP_ENABLE and not dan and "Dan" or nil,
		OptionsScreen = dan and "ScreenPlayerOptionsDan" or "ScreenPlayerOptions",
		NextScreen = "ScreenStageInformation",
		PrevScreen = (type(Branch) == "table" and Branch.TitleMenu) and Branch.TitleMenu() or "ScreenTitleMenu",
		MusicScreen = "ScreenSelectMusic", TrailDifficulty = "Difficulty_Medium",
		SortByDanRank = dan, DiffMode = dan and "fixed" or "select", OptionLock = dan,
		LogTag = dan and "DanSelect" or "CourseSelect", SelfItem = name,
		CrossItem = dan and "Course" or "Dan",
		CrossScreen = dan and "ScreenSelectCourse" or "ScreenSelectDan",
		InitialCourse = keepCourse and oldCourse or nil,
		InitialGroup = styleFocus and styleFocus.OpenGroup or (keepCourse and COURSE_GROUP_LAST or nil),
		RestoreGroupState = styleFocus ~= nil,
		InitialFolder = styleFocus and styleFocus.FocusFolder,
		InitialCategory = styleFocus and styleFocus.FocusCategory or nil,
		OnReady = function(actor) courseView = actor end,
		OnCategory = function(target, kind, column, keep)
			MESSAGEMAN:Broadcast("SelectionCategoryRequested", { Name = target, Kind = kind, ColumnPhase = column, KeepSong = keep })
		end,
		OnPlay = function() phase, locked = "chosen", true end,
		OnStyle = function(focus)
			MESSAGEMAN:Broadcast("SelectionStyleRequested", focus)
		end,
	}
	local ok, err = pcall(function()
		local added = courseContainer:AddChildFromPath(THEME:GetPathB("", "_SelectionCourse"))
		-- 動的ロードではroot InitのOnReadyを取得手段にしない。実際の子Actorを名前で取る。
		courseView = courseContainer:GetChild("CourseView")
		if not courseView then
			error("CourseViewを取得できません added=" .. tostring(added))
		end
		courseView:playcommand("SelectionCourseEnter")
		courseView:playcommand("On")
	end)
	SELECTION_COURSE_CONFIG = nil
	if not ok then
		T("コース表示の構築失敗: " .. tostring(err))
		LeaveCourse(true)
		-- エンジンがエラー時に追加する無名の代替Actorも専用コンテナ内から除く。
		courseContainer:RemoveAllChildren()
		retiringNames = {}
		GAMESTATE:SetCurrentPlayMode("PlayMode_Regular")
		setenv("sMode", "Normal")
		LEVEL_SORT_ACTIVE, CUSTOM_SONG_CATEGORY = true, CATEGORY
		CATEGORY_COLUMN_PHASE, PENDING_CATEGORY = nil, nil
		Refresh(false); SyncFocus()
		MESSAGEMAN:Broadcast("SelectionSongView", { Active = true })
		MESSAGEMAN:Broadcast("SelectionLayoutChanged", { Course = false, Animate = false })
		return true
	end
	if type(SaveLastCategory) == "function" then SaveLastCategory(name) end
	QueueCourseLayout(not initial)
	if not styleFocus then SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort")) end
	T("画面内コース -> " .. name)
	return true
end

local HandleCategory
local function ModeMenuChoose(name)
	if name == CATEGORY then
		categoryPhase = ((CategoryRight(V) and 1 or 0) - Item(V).ck) % 2
		if modeOther then
			-- A course menu saved the old song cursor (often the Course button).
			-- Selecting a song sort must focus that sort, not restore that cursor.
			if SwitchSort(name, false) then return end
			modeSaved = { openLv=nil, it=Item(V) }
		end
		LeaveModeMenu(true)
		return
	end
	HandleCategory(name)
end

-- Back: 入ってきたカテゴリへ戻る(この画面のカテゴリなら一覧へ。別の画面から来たならその画面へ)
local function ModeMenuBack()
	if modeFrom == nil or modeFrom == CATEGORY then LeaveModeMenu(true) return end
	HandleCategory(modeFrom)
end

HandleCategory = function(name)
	if name == CATEGORY then
		-- First close the open song folder, keeping the category button focused.
		if openLv ~= nil then
			openLv = nil
			BuildItems()
			V = IndexOf(function(it) return it.kind == "cat" and it.name == CATEGORY end) or 1
			SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "collapse"))
			Refresh(false)
			SyncFocus()
			T("[SortButton] folder closed; next press opens mode menu")
			return
		end
		-- With no song folder open, the next press removes wide bars.
		EnterModeMenu(CATEGORY, false)
		return
	end
	if SwitchSort(name, false) then return end
	if SwitchCourse(name, true, false) then return end
	if Item(V) and Item(V).kind == "cat" then
		CATEGORY_COLUMN_PHASE = ((CategoryRight(V) and 1 or 0) - Item(V).ck) % 2
	end
	if name == "CatGenre" and GENRE_SORT_ENABLE then GenreSortGo(); return end
	if name == "CatBpm" and BPM_SORT_ENABLE then BpmSortGo(); return end
	if name == "CatVersion" and VERSION_SORT_ENABLE then VersionSortGo(); return end
	if name == "CatTitle" and TITLE_SORT_ENABLE then TitleSortGo(); return end
	if name == "CatEvent" and EVENT_SORT_ENABLE then EventSortGo(); return end
	if name == "CatPickup" and PICKUP_SORT_ENABLE then PickupSortGo(); return end
	if name == "CatSelection" and SELECTION_SORT_ENABLE then SelectionSortGo(); return end
	if RANK_SORT_ENABLE and RankSortPlayer(name) then RankSortGo(name); return end
	if name == "CatLevel" and LevelSortAllUse() then
		CUSTOM_SONG_CATEGORY = "CatLevel"
		SetPendingCategory(name)
		SelectQuickMark("genre -> level")
		GoScreen(SCREEN_NAME, name)
		return
	end
	local screen = CATEGORY_SCREENS and CATEGORY_SCREENS[name]
	if screen then
		-- コース / 段位(選曲画面のカスタム項目と同じ: playmode,nonstop + setenv,sMode)
		SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort"))
		GAMESTATE:SetCurrentPlayMode("PlayMode_Nonstop")
		setenv("sMode", (name == "Dan") and "Dan" or "Extended")
		SetPendingCategory(name)
		GoScreen(screen, "category " .. name)
		return
	end
	-- 他のソート: 選曲画面へ行き、あちらでソートを当てる(コース画面のカテゴリと同じ経路)。
	-- エンジンの ChangeSort が並び替え音を鳴らすので、同じソートへ戻るときだけこちらで鳴らす
	local engineWillPlay = false
	pcall(function()
		local want = CategorySortOrder(name)
		engineWillPlay = (want ~= nil and want ~= GAMESTATE:GetSortOrder())
	end)
	if not engineWillPlay then SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort")) end
	GAMESTATE:SetCurrentPlayMode("PlayMode_Regular")
	if type(SetPendingCategory) == "function" then SetPendingCategory(name) end
	if type(SelectQuickMark) == "function" then SelectQuickMark("level -> music " .. tostring(name)) end
	GoScreen("ScreenSelectMusic", "category " .. name)
end

-- 曲カードで決定 → 難易度パネル
local function DecideCard()
	local it = Item(V)
	if not it or it.kind ~= "card" then return end
	if not StagePolicyReady() or not DDRStageValidateSelection(it.e.song, "card") then return end
	-- A foot-panel difficulty change may select another chart while this level card stays focused.
	-- Keep each player's actual Steps instead of resetting them to the card's original chart.
	SyncFocus(true, true)
	phase = "diff"
	SOUND:PlayOnce(THEME:GetPathS("Common", "start"))
	local selected = GAMESTATE:GetCurrentSteps(GAMESTATE:GetMasterPlayerNumber())
	T(string.format("決定 Lv%d %s %s", it.e.meter, it.e.song:GetDisplayFullTitle(),
		ToEnumShortString(selected and selected:GetDifficulty() or it.e.diff)))
	MESSAGEMAN:Broadcast("StartSelectingSteps")
	-- 選曲画面ではエンジンが TwoPartTimerSeconds(残り 10 秒未満なら 20 秒)に置き直す。同じことをする
	if type(MenuTimerAdjustForDiff) == "function" and myScreen then MenuTimerAdjustForDiff(myScreen, SCREEN_NAME) end
end

local function ToggleFolder(lv)
	local opening = (openLv ~= lv)
	local headerFrom
	local eventFolder = (SELECTION or PICKUP or EVENT) and FolderBanner and FolderBanner.ENABLE
		and data and FolderBanner.PathFor(data.labels[lv])
	if eventFolder then
		if opening then
			local x,y=Pos(V)
			headerFrom={x=x,y=y}
		else
			for _,sl in ipairs(slots) do
				if sl.kind=="barOpen" and sl.v and Item(sl.v).lv==lv then
					headerFrom={x=sl.frame:GetX(),y=sl.frame:GetY()};break
				end
			end
		end
	end
	openLv = opening and lv or nil
	BuildItems()
	V = IndexOf(function(it) return it.kind == "folder" and it.lv == lv end) or 1
	SOUND:PlayOnce(THEME:GetPathS("MusicWheel", opening and "expand" or "collapse"))
	if opening then RevealOpenedFolder(lv, headerFrom)
	else
		Refresh(false)
		if eventFolder then AnimateClosedFolder(headerFrom) end
	end
	SyncFocus()
end

local function Decide()
	local it = Item(V)
	if not it then return end
	if it.kind == "folder" then ToggleFolder(it.lv)
	elseif it.kind == "cat" then if modeMenu then ModeMenuChoose(it.name) else HandleCategory(it.name) end
	else DecideCard() end
end

-- カーソル移動音(2026-10-30)。SOUND:PlayOnce は鳴らすたびに音のファイルを読み直すので、
-- 読み込み済みの ActorSound(下の MoveSound)で鳴らす。ScreenSortList と同じ方式。無ければ従来どおり
local moveSound = nil
local function PlayMoveSound()
	if moveSound then moveSound:play() else SOUND:PlayOnce(THEME:GetPathS("", "_MusicWheel change")) end
end

local function AfterMove()
	PlayMoveSound()
	Refresh(true)
	SyncFocus()
end

-- 左右は 1 つずつ(曲の上からでも見出し・カテゴリに止まる。開いているフォルダは開いたまま。従来の選曲画面と同じ)
local function MoveLR(d)
	V = V + d
	AfterMove()
end

-- 上下(選曲画面の InputHandler と同じ手順。曲の上なら 1 行 = 3 つ、行き先が曲でなければ手前へ戻す)
local function MoveUD(d)
    local current=Item(V)
    if d>0 and current and current.kind=="card" and current.k and current.n then
        local nextRow=math.floor((current.k-1)/3)*3+4
        if nextRow<=current.n then
            local target=math.min(nextRow+(current.k-1)%3,current.n)
            V=V+target-current.k
        else
            V=V+current.n-current.k+1 -- first wide bar after this folder's cards
        end
        AfterMove()
        return
    end
	if IsCard(V) then
		V = V + 3 * d
		if d > 0 and not IsCard(V) then
			-- Clamp to the rightmost card of an incomplete next row.
			V = V - 1
			if not IsCard(V) then V = V - 1 end
		elseif not IsCard(V) then
			V = V - 2 * d
			if IsCard(V) then
				V = V + 2 * d
				if not IsCard(V) then
					V = V - d
					if IsCard(V) then V = V + d end
				end
			end
		end
	else
		V = V + d
	end
	AfterMove()
end

-- 上下同時押しで開いているフォルダを閉じる(選曲画面ではエンジンがしていること)
local function FlushPendingMove()
	local p = pendingLR
	pendingLR = nil
	if not p then return end
	if p.axis == "ud" then MoveUD(p.dir) else MoveLR(p.dir) end
end

local function CloseFolder()
	if openLv == nil then return end
	ToggleFolder(openLv)
end

-- ---- フットパネル 2 回踏みの難易度変更(③ 2026-10-07)-----------------------------
-- 曲の上: その曲の隣の難易度へ(カードも並びもそのまま。並べ直しは ↔ で「レベルから選ぶ」を選んだとき)
-- 曲以外の上: 選択中の難易度(PreferredDifficulty)だけ動かす。難易度パネルのカーソルがそこへ動く
local FOOT_DIFF_ENABLE = true
local FOOT_DIFF_DIR    = { Up = -1, Down = 1 }   -- パネルの上が BEGINNER なので Up = 易しく
local FOOT_DIFF_TIME   = 0.8
local FOOT_DIFF_DEDUPE = 0.08
local footLast, footDev, footDevTime = {}, nil, 0

local function FootDiffChange(pn, dir)
	local it = Item(V)
	local cur = nil
	pcall(function() cur = GAMESTATE:GetPreferredDifficulty(pn) end)
	if it and it.kind == "card" then
		local stSteps = GAMESTATE:GetCurrentSteps(pn)
		local now = stSteps and stSteps:GetDifficulty() or it.e.diff
		local st = GAMESTATE:GetCurrentStyle():GetStepsType()
		local byDiff = {}
		for _, sp in ipairs(it.e.song:GetStepsByStepsType(st) or {}) do
			if DIFF_ORD_LV[sp:GetDifficulty()] and (not PICKUP or PickupAllows(it.e.song,sp,pn,it.e.pickup)) then byDiff[sp:GetDifficulty()] = sp end
		end
		local i = (DIFF_ORD_LV[now] or 1) + dir
		while i >= 1 and i <= #DIFF_LIST_LV and byDiff[DIFF_LIST_LV[i]] == nil do i = i + dir end
		if i < 1 or i > #DIFF_LIST_LV then return end
		local d = DIFF_LIST_LV[i]
		pcall(function() GAMESTATE:SetCurrentSteps(pn, byDiff[d]) end)
		pcall(function() GAMESTATE:SetPreferredDifficulty(pn, d) end)
		PlayDiffSound(dir)
		if SONG_SORT then gen = gen + 1; Refresh(false) end
		T("2 回踏みで難易度変更(曲) " .. ToEnumShortString(pn) .. " -> " .. ToEnumShortString(d))
		return
	end
	local i = (DIFF_ORD_LV[cur] or 3) + dir
	local minI = 1
	if GAMESTATE:GetCurrentStyle():GetName() == "double" then minI = 2 end
	if i < minI or i > #DIFF_LIST_LV then return end
	local d = DIFF_LIST_LV[i]
	pcall(function() GAMESTATE:SetPreferredDifficulty(pn, d) end)
	PlayDiffSound(dir)
	if SONG_SORT then gen = gen + 1; Refresh(false) end
	MESSAGEMAN:Broadcast("LevelSortFocusChanged")
	T("2 回踏みで難易度変更(曲以外) " .. ToEnumShortString(pn) .. " -> " .. ToEnumShortString(d))
end

-- 入力から 2 回踏みを拾う。拾ったら true
local function FootDiffInput(event)
	if not FOOT_DIFF_ENABLE then return false end
	if event.type ~= "InputEventType_FirstPress" then return false end
	local gb = event.GameButton
	local nativeFoot = type(DDRCompatSMFamily)=="function" and DDRCompatSMFamily()
		and FOOT_DIFF_DIR[event.button] ~= nil
		and (gb == event.button or gb == "Menu" .. event.button)
	if gb ~= nil and gb ~= "" and not nativeFoot then return false end
	local pn = event.PlayerNumber
	local btn = event.button
	local dir = (type(btn) == "string") and FOOT_DIFF_DIR[btn] or nil
	if pn == nil or dir == nil or not GAMESTATE:IsPlayerEnabled(pn) then return false end
	local now = GetTimeSinceStart()
	local dev = nil
	pcall(function() dev = tostring(event.DeviceInput.button) end)
	local key = dev or (tostring(pn) .. btn)
	if key == footDev and (now - footDevTime) < FOOT_DIFF_DEDUPE then return true end
	footDev, footDevTime = key, now
	footLast[pn] = footLast[pn] or {}
	if not (footLast[pn][btn] and (now - footLast[pn][btn]) <= FOOT_DIFF_TIME) then
		footLast[pn][btn] = now
		return true
	end
	footLast[pn][btn] = nil
	FootDiffChange(pn, dir)
	return true
end

-- ↔ で「レベルから選ぶ」を選んだとき: いま選んでいる譜面のレベルのフォルダを開き、その譜面へ(ScreenSortList が LEVEL_SORT_RESORT を立てる)
local function ResortToCurrentSteps()
	if SwitchSort(CATEGORY, true) then return end
	if modeMenu then LeaveModeMenu(false) end
	if RANK then RankSortGo(CATEGORY); return end
	if SONG_SORT then ChooseStart(); Refresh(false); SyncFocus(); return end
	local song = GAMESTATE:GetCurrentSong()
	local master = GAMESTATE:GetMasterPlayerNumber()
	local steps = master and GAMESTATE:GetCurrentSteps(master) or nil
	SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort"))
	if song == nil or steps == nil or data == nil then return end
	local lv = steps:GetMeter()
	if type(LevelConvertMeter) == "function" then
		local ok, v = pcall(LevelConvertMeter, steps, song)
		if ok and type(v) == "number" then lv = v end
	end
	local target = nil
	for _, e in ipairs(data.folders[lv] or {}) do
		if e.song == song and e.diff == steps:GetDifficulty() then target = e break end
	end
	if target == nil then return end
	openLv = lv
	BuildItems()
	V = IndexOf(function(it) return it.kind == "card" and it.e == target end) or 1
	Refresh(false)
	FlashSlots(function(it) return it.kind == "card" and it.lv == lv end, { open = true })
	SyncFocus()
	T("↔ で並べ直し Lv" .. tostring(lv) .. " " .. ToEnumShortString(steps:GetDifficulty()))
end

-- ---- ポップアップ ------------------------------------------------------------
local function PopupOpened(kind)
	popupOpen = kind
	pendingLR = nil
	pressed = {}
	MESSAGEMAN:Broadcast("LevelSortPreviewHoldChanged")
	MESSAGEMAN:Broadcast("LevelSortPopupOpened")
end

local function OpenOptions()
	optionsVisualReturned=false
	MESSAGEMAN:Broadcast("SongOptionsVisualHide")
	if type(MenuTimerOptionsBonus) == "function" and myScreen then MenuTimerOptionsBonus("SelectLevel wheel", myScreen) end
	SCREENMAN:AddNewScreenToTop("ScreenPlayerOptions")
	PopupOpened("options")
	return true
end

-- 入力コールバックが戻ってから一覧を更新する。Screen／共通パネル／Timerは保持。
local function StyleToggle()
	local style = GAMESTATE:GetCurrentStyle()
	if not style or style:GetName() == "versus" or locked or phase ~= "list" or popupOpen then return false end
	if SELECTION_STYLE_ENABLE == false then
		setenv("ForceStyle", style:GetName() == "double" and "single" or "double")
		locked = true
		SCREENMAN:SetNewScreen(SCREEN_NAME)
		return true
	end
	MESSAGEMAN:Broadcast("SelectionStyleRequested", {})
	return true
end

local styleDifficultyMemory = { single = {}, double = {} } -- Same-song selection for each player/style.

-- Style changes replace Steps objects even when the same jackets stay in place.
-- Compare song identities and actual card positions, excluding wide bars and chart metadata.
local function StyleCardLayout()
	local result = {}
	if #items == 0 then return result end
	ClampView()
	local lap = math.floor((V - 1) / #items) * #items
	for i, it in ipairs(items) do
		if it.kind == "card" then
			local x, y = Pos(lap + i)
			result[#result + 1] = { song = it.e.song, x = x, y = y }
		end
	end
	return result
end
local function SameStyleCardLayout(a, b)
	if #a ~= #b then return false end
	for i, card in ipairs(a) do
		local other = b[i]
		if card.song ~= other.song or math.abs(card.x - other.x) > 0.01
			or math.abs(card.y - other.y) > 0.01 then return false end
	end
	return true
end

local function ApplyStyleInternal(request)
	local style = GAMESTATE:GetCurrentStyle()
	local cur = style and style:GetName()
	if cur ~= "single" and cur ~= "double" then return false end
	local target = cur == "double" and "single" or "double"
	local oldData, selected, savedMenu = data, Item(V), modeSaved
	local closeFolder = PICKUP and openLv ~= nil
	local oldCategory = CATEGORY
	local oldCategories = catNames
	local oldCardLayout = not courseActive and StyleCardLayout() or nil
	local oldSong = GAMESTATE:GetCurrentSong()
		or (selected and selected.kind == "card" and selected.e.song)
		or (savedMenu and savedMenu.it and savedMenu.it.kind == "card" and savedMenu.it.e.song)
	local master = RANK_PN or GAMESTATE:GetMasterPlayerNumber()
	local steps = master and GAMESTATE:GetCurrentSteps(master)
	local diff = steps and steps:GetDifficulty() or (master and GAMESTATE:GetPreferredDifficulty(master))
	local oldSteps, oldTrails, oldPrefs = {}, {}, {}
	local targetDiffs = {}
	for _, pn in ipairs(Humans()) do
		oldSteps[pn], oldTrails[pn] = GAMESTATE:GetCurrentSteps(pn), GAMESTATE:GetCurrentTrail(pn)
		oldPrefs[pn] = GAMESTATE:GetPreferredDifficulty(pn)
		local remembered = styleDifficultyMemory[target][pn]
		targetDiffs[pn] = oldSong and remembered and remembered.song == oldSong and remembered.diff
			or (oldSteps[pn] and oldSteps[pn]:GetDifficulty()) or oldPrefs[pn]
	end
	local function Rollback()
		GAMESTATE:SetCurrentStyle(cur)
		for _, pn in ipairs(Humans()) do
			GAMESTATE:SetPreferredDifficulty(pn, oldPrefs[pn])
			GAMESTATE:SetCurrentSteps(pn, oldSteps[pn])
			GAMESTATE:SetCurrentTrail(pn, oldTrails[pn])
		end
		MESSAGEMAN:Broadcast("SelectionStyleChanged")
	end
	local ok, err = pcall(function()
		GAMESTATE:SetCurrentStyle(target)
		for _, pn in ipairs(Humans()) do
			local wanted = targetDiffs[pn]
			if not oldSong and target == "double" and wanted == "Difficulty_Beginner" then wanted = "Difficulty_Easy" end
			GAMESTATE:SetPreferredDifficulty(pn, wanted)
		end
	end)
	if not ok then Rollback(); T("画面内スタイル失敗: " .. tostring(err)); return false end
	if courseActive then
		if request.ColumnPhase ~= nil then categoryPhase = request.ColumnPhase end
		local name = SELECTION_COURSE_ACTIVE
		SwitchCourse(name, false, true, false, request)
		if not courseActive then Rollback(); SyncFocus(); return false end
	else
		if EVENT and not CanSelectCategory("CatEvent") then
			ConfigureCategory("CatVersion")
			closeFolder = true
		elseif PICKUP and not PickupStyleAllowed() then
			-- Focus the next available sort beside Pickup, rather than restoring a song in an unrelated folder.
			local nextCategory
			for i, name in ipairs(oldCategories) do
				if name == "CatPickup" then
					for offset = 1, #oldCategories - 1 do
						local candidate = oldCategories[(i + offset - 1) % #oldCategories + 1]
						if CanSelectCategory(candidate) then nextCategory = candidate; break end
					end
					break
				end
			end
			ConfigureCategory(nextCategory or "CatVersion")
			closeFolder = true
		end
		local builder = LiveSortBuilder(CATEGORY)
		local built, nextData = pcall(function() return FilterCatalog(builder()) end)
		if not built or type(nextData) ~= "table" or type(nextData.levels) ~= "table" or type(nextData.folders) ~= "table" then
			ConfigureCategory(oldCategory)
			Rollback(); T("スタイル一覧の構築失敗(元のスタイルを維持): " .. tostring(nextData)); return false
		end
		data, LEVEL_SORT_VIEW = nextData, nextData
		folderLampCache, pressed = {}, {}
		catNames = LevelSortCategoryNames()
		if oldCategory == "CatEvent" and not EVENT then
			if modeFrom == oldCategory then modeFrom, MODEMENU_OPEN_CATEGORY = CATEGORY, CATEGORY end
			if type(SaveLastCategory) == "function" then SaveLastCategory(CATEGORY) end
		end
		local function NewFolder(lv)
			if lv == nil then return nil end
			if LABEL_SORT and oldData and oldData.labels then
				local label = oldData.labels[lv]
				for _, newLv in ipairs(data.levels) do if data.labels[newLv] == label then return newLv end end
				return nil
			end
			return data.folders[lv] and lv or nil
		end
		local function NearestChart(oldItem)
			if not oldItem or oldItem.kind ~= "card" then return nil end
			if EVENT then return FindEventCard(oldItem.e.eventId, oldItem.e.song:GetSongDir()) end
			local best, distance = nil, math.huge
			for _, lv in ipairs(data.levels) do
				for _, e in ipairs(data.folders[lv]) do
					if e.song == oldItem.e.song then
						local wanted = oldItem.e.song == oldSong and targetDiffs[master] or oldItem.e.diff or diff
						local d = math.abs((DIFF_ORD[e.diff] or 0) - (DIFF_ORD[wanted] or 0))
						if d < distance then best, distance = e, d end
					end
				end
			end
			return best
		end
		-- ModeMenuを開いたままの切替でも、Backの復元先を新Stepsへ差し替える。
		if savedMenu then
			local e = NearestChart(savedMenu.it)
			savedMenu.openLv = e and e.meter or NewFolder(savedMenu.openLv)
			if e then savedMenu.it = { kind = "card", e = e }
			elseif EVENT and savedMenu.it and savedMenu.it.kind ~= "cat" then
				local lv = savedMenu.it.kind == "folder" and NewFolder(savedMenu.it.lv)
				if not lv then savedMenu.openLv = nil end
				savedMenu.it = { kind = "folder", lv = lv or data.levels[1] }
			elseif savedMenu.it and savedMenu.it.kind == "folder" then
				savedMenu.it = { kind = "folder", lv = NewFolder(savedMenu.it.lv) }
			end
		end
		local lostEvent = EVENT and selected and selected.kind ~= "cat" and not NewFolder(selected.lv)
		if lostEvent then openLv = nil end
		if closeFolder then
			openLv = nil
			selected = { kind = "cat", name = CATEGORY }
			if savedMenu then savedMenu.openLv, savedMenu.it = nil, selected end
		end
		local e = not closeFolder and not modeMenu and NearestChart(selected) or nil
		openLv = not closeFolder and (e and e.meter or NewFolder(openLv)) or nil
		BuildItems()
		V = (e and IndexOf(function(it) return it.kind == "card" and it.e == e end))
			or (lostEvent and IndexOf(function(it) return it.kind == "folder" end))
			or (selected and selected.kind == "card" and openLv and IndexOf(function(it) return it.kind == "card" and it.lv == openLv end))
			or (selected and selected.kind == "folder" and IndexOf(function(it) return it.kind == "folder" and it.lv == NewFolder(selected.lv) end))
			or (selected and selected.kind == "cat" and IndexOf(function(it) return it.kind == "cat" and it.name == selected.name end))
			or IndexOf(function(it) return it.kind == "cat" and it.name == CATEGORY end) or 1
		-- Compare against the pre-style difficulty below; SyncFocus must not sound an intermediate preference.
		Refresh(false); SyncFocus(true)
		MESSAGEMAN:Broadcast("CurrentSongChanged")
		for _, pn in ipairs(Humans()) do MESSAGEMAN:Broadcast("CurrentSteps" .. ToEnumShortString(pn) .. "Changed") end
		local reordered = not SameStyleCardLayout(oldCardLayout, StyleCardLayout())
		if reordered then
			SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort"))
			FlashSlotsAfterRefresh(function(it) return it.kind == "card" end, nil)
		end
		local sounded = false
		for _, pn in ipairs(Humans()) do
			local before = oldSteps[pn] and oldSteps[pn]:GetDifficulty() or oldPrefs[pn]
			local now = GAMESTATE:GetCurrentSteps(pn)
			local after = now and now:GetDifficulty() or GAMESTATE:GetPreferredDifficulty(pn)
			local delta = (DIFF_ORD_LV[after] or 0) - (DIFF_ORD_LV[before] or 0)
			if DIFF_SOUND_ON_MOVE and not sounded and before ~= nil and after ~= nil and delta ~= 0 then
				PlayDiffSound(delta)
				sounded = true
			end
		end
		T("[StyleAppearance] reordered=" .. tostring(reordered) .. " difficultySound=" .. tostring(sounded))
		if oldSong then
			for _, pn in ipairs(Humans()) do
				styleDifficultyMemory[cur][pn] = { song = oldSong,
					diff = (oldSteps[pn] and oldSteps[pn]:GetDifficulty()) or oldPrefs[pn] }
			end
		end
	end
	setenv("ForceStyle", nil)
	MESSAGEMAN:Broadcast("SelectionStyleChanged")
	MESSAGEMAN:Broadcast("WideLampRefresh")
	T("画面内スタイル -> " .. cur .. " / " .. target)
	return true
end

local function ApplyStyle(request)
    local previous = DDR_SELECT_STYLE_REFRESH
    DDR_SELECT_STYLE_REFRESH = true
    local ok, result = pcall(ApplyStyleInternal, request)
    DDR_SELECT_STYLE_REFRESH = previous
    if not ok then error(result, 0) end
    return result
end

local function HandleShortcut(action, pn)
	if action == "DifficultyEasier" or action == "DifficultyHarder" then
		if pn and GAMESTATE:IsHumanPlayer(pn) then
			FootDiffChange(pn, action == "DifficultyEasier" and -1 or 1)
		end
		return true
	end
	if action == "StyleToggle" then return StyleToggle() end
	if action == "OptionsPopup" then return OpenOptions() end
	if action == "PaneDetail" or action == "PaneScores" or action == "PaneNoPane" then
		local code = (action == "PaneDetail") and "OpenPanes1" or (action == "PaneScores") and "OpenPanes3" or "ClosePanes"
		MESSAGEMAN:Broadcast("Code", { Name = code, PlayerNumber = pn })
		return true
	end
	if action == "CategoryPopup" then
		SCREENMAN:AddNewScreenToTop("ScreenSortList")
		PopupOpened("sortlist")
		return true
	end
	return false
end

-- ---- 入力 --------------------------------------------------------------------
local function OnInput(event)
    jacketWarm.activity=GetTimeSinceStart();jacketWarm.plan=nil
	local gb = event.GameButton
	local held = event.PlayerNumber and pressed[event.PlayerNumber] or {}
	if event.PlayerNumber then pressed[event.PlayerNumber] = held end
	if type(ShortcutUpdatePressed) == "function" then ShortcutUpdatePressed(held, event)
	elseif gb and gb ~= "" then held[gb] = event.type ~= "InputEventType_Release" and true or nil end
	if event.type == "InputEventType_Release" then
		if held.previewRepeats and held.previewRepeats[gb] then
			held.previewRepeats[gb] = nil
			MESSAGEMAN:Broadcast("LevelSortPreviewHoldChanged")
		end
		return false
	end
	if SELECTION_LAYOUT_BUSY then return false end
	if courseActive then return false end
	if gb == "Start" and event.type == "InputEventType_FirstPress" then
		T("[SelectConfirmInput] phase=" .. tostring(phase) .. " locked=" .. tostring(locked)
			.. " popup=" .. tostring(popupOpen) .. " player=" .. tostring(event.PlayerNumber))
	end
	if locked or phase ~= "list" or popupOpen then return false end
	local top = SCREENMAN:GetTopScreen()
	if top == nil or top:GetName() ~= SCREEN_NAME then return false end
	if #items == 0 then return false end
	local axis = (gb == "MenuLeft" or gb == "MenuRight") and "lr"
		or ((gb == "MenuUp" or gb == "MenuDown") and "ud" or nil)
	local direction = (gb == "MenuLeft" or gb == "MenuUp") and -1
		or ((gb == "MenuRight" or gb == "MenuDown") and 1 or nil)
    if direction then jacketWarm.direction=direction end
	if direction and event.type == "InputEventType_FirstPress" and pendingLR
		and pendingLR.axis == axis and pendingLR.dir ~= direction and pendingLR.pn == event.PlayerNumber
		and GetTimeSinceStart() <= pendingLR.due
        and (axis ~= "lr" or (pendingLR.sortAllowed and type(ShortcutSortInputAllowed) == "function" and ShortcutSortInputAllowed(event))) then
		pendingLR = nil
		if axis == "ud" then CloseFolder(); return true end
		return HandleShortcut("CategoryPopup", event.PlayerNumber)
	end

	if gb == "Start" then
		FlushPendingMove()
		-- 長押し(Repeat)は難易度パネル(TwoPartDiff)が受けてオプションを開く
		if event.type == "InputEventType_FirstPress" then Decide() end
		return true
	end

	local action, spn = nil, nil
	if type(ShortcutFind) == "function" then action, spn = ShortcutFind(SHORTCUTS, event, held, true) end
	if action then pendingLR = nil end
	-- A shortcut press changes difficulty once; held/repeat events are consumed.
	if (action == "DifficultyEasier" or action == "DifficultyHarder")
		and event.type ~= "InputEventType_FirstPress" then return true end
	if action and HandleShortcut(action, spn) then return true end
	if pendingLR and not direction then FlushPendingMove() end

	if FootDiffInput(event) then return true end
	if event.PlayerNumber == nil or gb == nil or gb == "" then return false end
	if not GAMESTATE:IsPlayerEnabled(event.PlayerNumber) then return false end

	if (gb == "MenuUp" and held["MenuDown"]) or (gb == "MenuDown" and held["MenuUp"]) then
		pendingLR = nil
		if event.type == "InputEventType_FirstPress" then CloseFolder() end
		return true
	end
	if direction then
		if event.type == "InputEventType_Repeat" then
			held.previewRepeats = held.previewRepeats or {}
			if not held.previewRepeats[gb] then
				held.previewRepeats[gb] = true
				MESSAGEMAN:Broadcast("LevelSortPreviewHoldChanged")
			end
		end
		if pendingLR then
			FlushPendingMove()
			if event.type == "InputEventType_Repeat" then return true end
		end
		if event.type == "InputEventType_FirstPress" then
			pendingLR = { axis = axis, dir = direction, pn = event.PlayerNumber, due = GetTimeSinceStart() + LR_CHORD_GRACE,
                sortAllowed = type(ShortcutSortInputAllowed) == "function" and ShortcutSortInputAllowed(event) }
		elseif axis == "ud" then MoveUD(direction) else MoveLR(direction) end
		return true
	end
	return false
end

-- ---- 時間切れ ----------------------------------------------------------------
local function PickCardForTimeout()
	-- A filtered category may be empty while another category has eligible songs.
	-- Fall back to the complete level catalog instead of leaving the timer at zero.
	if not data or not data.levels or #data.levels==0 then
		SwitchSort("CatLevel", true)
	end
	local it = Item(V)
	local lv = nil
	if it and it.kind == "folder" then lv = it.lv
	elseif openLv ~= nil then lv = openLv
	elseif data and data.levels[1] then lv = data.levels[1] end
	if lv == nil then return false end
	if openLv ~= lv then openLv = lv BuildItems() end
	V = IndexOf(function(x) return x.kind == "card" and x.lv == lv end) or V
	Refresh(false)
	SyncFocus()
	return IsCard(V)
end

local function Expire()
	if phase == "list" then
		if modeMenu then LeaveModeMenu(false) end
		if not IsCard(V) and not PickCardForTimeout() then return end
		T("時間切れ: 曲を決定して難易度パネルへ")
		DecideCard()
		if phase ~= "diff" then return end
		-- 止めたタイマーを動かす(難易度パネルの秒数。AdjustForDiff が置き直していなければここで置く)
		local sec = MenuTimerSeconds and MenuTimerSeconds(myScreen)
		if sec ~= nil and sec < 1 and type(MenuTimerSet) == "function" and type(MenuTimerDiffSeconds) == "function" then
			MenuTimerSet(MenuTimerDiffSeconds(), myScreen, "level 時間切れの後の難易度パネル")
		end
	elseif phase == "diff" then
		T("時間切れ: 難易度パネルで確定")
		MESSAGEMAN:Broadcast("TwoPartTimeUp")
	end
end

-- ==============================================================================
local wheel = Def.ActorFrame{
	Name = "LevelWheel",
    SongOptionsVisualHideMessageCommand=function(s)
        if not courseActive and phase=="list" then SelectionOptionsBlink(s) end
    end,
    SongOptionsVisualReturnMessageCommand=function(s)
        if courseActive or phase~="list" then return end
        if s.selectionOptionsBlink then s:SetUpdateFunction(nil);s.selectionOptionsBlink=nil end
        s:stoptweening():visible(true):diffusealpha(1)
        Refresh(false)
        FlashSlotsAfterRefresh(function(it) return it and it.kind~="cat" end)
        for _,sl in ipairs(slots) do
            if sl.kind=="cat" then SelectionOptionsCategoryReturn(sl.cat) end
        end
    end,
	InitCommand = function(s)
		wheelFrame = s
		s:xy(WHEEL_X, WHEEL_Y):zoom(WHEEL_ZOOM):fov(WHEEL_FOV)
		pcall(function() s:SetDrawByZPosition(true) end)
	end,
	OnCommand = function(s)
		s:stoptweening()
		if fromSort then
			-- 並び替えとして来た: 並び替えの間だけ隠して即座に出す(白発光だけが見える。選曲画面と同じ)
			s:diffusealpha(0):sleep(ENTRY_HIDE_SORT):diffusealpha(1)
		else
			-- 通常の入場(metrics [ScreenSelectMusic] MusicWheelOnCommand と同じ)
			s:diffusealpha(0):sleep(0.4):linear(0.2):diffusealpha(1)
		end
	end,
	StartSelectingStepsMessageCommand = function(s)
		s:stoptweening():diffuse(1,1,1,1):sleep(0.05):diffuse(1,1,1,0):sleep(0.05):diffuse(1,1,1,1):sleep(0.05)
			:diffuse(1,1,1,0):sleep(0.05):diffuse(1,1,1,1):sleep(0.05):diffuse(1,1,1,0):sleep(0.05)
			:linear(0.05):diffusealpha(0)
	end,
	SongUnchosenMessageCommand = function(s)
		s:stoptweening():diffusealpha(0):sleep(0.4):linear(0.2):diffusealpha(1)
	end,
}
for i = 1, NUM_SLOTS do
	wheel[#wheel + 1] = Def.ActorFrame{
		InitCommand = function(s)
			local sl = { index = i, frame = s }
			sl.card    = s:GetChild("Card")
			sl.bar     = s:GetChild("Bar")
			sl.barOpen = s:GetChild("BarOpen")
			sl.cat     = s:GetChild("Cat")
			slots[i] = sl
			s:visible(true)
		end,
		LoadActor(THEME:GetPathG("MusicWheelItem", "Song NormalPart")) .. { Name = "Card" },
		LoadActor(THEME:GetPathG("MusicWheelItem", "SectionCollapsed NormalPart")) .. { Name = "Bar" },
		LoadActor(THEME:GetPathG("MusicWheelItem", "SectionExpanded NormalPart")) .. { Name = "BarOpen" },
		LoadActor(THEME:GetPathG("MusicWheelItem", "Custom NormalPart")) .. { Name = "Cat" },
	}
end

-- ---- パネル(選曲画面の overlay と同じ並び・位置) ----
local diff, Radar, Shock = Def.ActorFrame{}, Def.ActorFrame{}, Def.ActorFrame{}
-- Draw the mine icon inside the radar layer, above its fill. SongView is an
-- earlier sibling of Radar, so an icon there is covered regardless of its own Z.
Shock.InitCommand = function(s) s:draworder(1) end
Radar.InitCommand = function(s) s:SortByDrawOrder() end
-- TargetScore自身が参加側を列挙する。VERSUSでも一度だけ生成し、コースと共有。
local Target = loadfile(THEME:GetPathB("ScreenSelectMusic", "overlay/TargetScore/default.lua"))({ SharedSelection = true })
Radar.SelectionLayoutChangedMessageCommand = function(s, p)
	local timing = SELECTION_LAYOUT
	s:stoptweening()
	if not p.Animate then s:diffusealpha(p.Course and 0 or 1); return end
	if p.Course then s:linear(timing.RadarFade):diffusealpha(0)
	else s:sleep(timing.PanelDelay):linear(timing.RadarFade):diffusealpha(1) end
end
for _, pn in pairs(GAMESTATE:GetEnabledPlayers()) do
	diff[#diff + 1] = Def.ActorFrame{
		Name="SongDifficulty" .. ToEnumShortString(pn),
		SelectionLayoutChangedMessageCommand=function(s,p)
			local shift=(pn==PLAYER_1 and -1 or 1)*SELECTION_LAYOUT.SideShift
			s:stoptweening()
			if not p.Animate then s:x(p.Course and shift or 0):diffusealpha(p.Course and 0 or 1);return end
			if p.Course then s:accelerate(SELECTION_LAYOUT.PanelSlide):x(shift):diffusealpha(0)
			else s:x(shift):diffusealpha(0):sleep(SELECTION_LAYOUT.PanelDelay):decelerate(SELECTION_LAYOUT.PanelSlide):x(0):diffusealpha(1) end
		end,
		loadfile(THEME:GetPathB("ScreenSelectMusic", "overlay/Difficulty"))(pn) .. {
			InitCommand = function(s) s:xy(pn == PLAYER_1 and SCREEN_LEFT + 94 or SCREEN_RIGHT - 94, _screen.cy - 97):zoom(0.667) end,
			LevelSortEntryAnimMessageCommand = function(s) s:playcommand("On") end,
		},
	}
	Radar[#Radar + 1] = loadfile(THEME:GetPathB("ScreenSelectMusic", "overlay/RadarHandler"))(pn) .. {
		InitCommand = function(s) s:xy(pn == PLAYER_1 and SCREEN_LEFT + 86 or SCREEN_RIGHT - 86, _screen.cy + 24):zoom(0.667) end,
	}
	Shock[#Shock + 1] = loadfile(THEME:GetPathB("ScreenSelectMusic", "overlay/ShockArrows/default.lua"))(pn) .. {
		InitCommand = function(s) s:xy(pn == PLAYER_1 and SCREEN_LEFT + 86 or SCREEN_RIGHT - 86, _screen.cy + 36):zoom(0.667) end,
	}
end

Radar[#Radar + 1] = Shock

local TwoPart = Def.ActorFrame{
	Name = "SongTwoPart",
	StartSelectingStepsMessageCommand = function(s)
        s:stoptweening()
        if s:GetChild("TwoPartDiff") then
            s:RemoveChild("TwoPartDiff")
        end
        if StagePolicyReady() and DDRStageValidateSelection(GAMESTATE:GetCurrentSong(), "panel-open") then
            s:AddChildFromPath(THEME:GetPathB("ScreenSelectMusic", "overlay/TwoPartDiff"))
        else s:queuecommand("RejectSelection") end
    end,
    RejectSelectionCommand=function() MESSAGEMAN:Broadcast("SongUnchosen") end,
	SongUnchosenMessageCommand = function(s) s:sleep(0.2):queuecommand("Remove") end,
	RemoveCommand = function(s) s:RemoveChild("TwoPartDiff") end,
}

-- ---- 本体(入力・状態・タイマー・BGM) ----
local brain = Def.ActorFrame{
	InitCommand = function(s)
		phase, locked, popupOpen, pressed = "list", false, false, {}
		if type(DDRStageCancelPending)=="function" then DDRStageCancelPending("select-list") end
		pendingLR = nil
		s:SetUpdateFunction(function(actor, dt)
			if pendingLR and GetTimeSinceStart() >= pendingLR.due then
				local p = pendingLR
				pendingLR = nil
				if phase == "list" and not locked and not popupOpen and not courseActive
					and not SELECTION_LAYOUT_BUSY and SCREENMAN:GetTopScreen()
					and SCREENMAN:GetTopScreen():GetName() == SCREEN_NAME then
					if p.axis == "ud" then MoveUD(p.dir) else MoveLR(p.dir) end
				end
			end
			JacketPrefetchTick(GetTimeSinceStart())
		end)
		modeMenu, modeFrom, modeSaved, modeOther = false, nil, nil, false
		MODEMENU_OPEN_CATEGORY = nil
		LEVEL_SORT_LIVE = LIVE_SORT_SWITCH
		LEVEL_SORT_CHANGE = nil
		SELECTION_COURSE_ACTIVE, SELECTION_COURSE_PLAYING = nil, nil
		SELECTION_LAYOUT_BUSY = false
		pendingStyle = nil
		folderLampCache = {}
		SHORTCUTS = (type(ShortcutTables) == "function") and ShortcutTables() or nil
		if EVENT_SORT_ENABLE and type(EventRefresh) == "function" then EventRefresh() end
		if (CUSTOM_SONG_CATEGORY == "CatEvent" or PENDING_CATEGORY == "CatEvent")
			and (not EVENT or not CanSelectCategory("CatEvent")) then
			ConfigureCategory("CatVersion")
			if PROFILE_SELECT_RESTORE and PROFILE_SELECT_RESTORE.category == "CatEvent" then
				PROFILE_SELECT_RESTORE, PROFILE_SELECT_RESTORE_APPLIED = nil, true
			end
		end
		if PICKUP and not CanSelectCategory("CatPickup") then ConfigureCategory("CatVersion") end
		catNames = (type(LevelSortCategoryNames) == "function") and LevelSortCategoryNames() or {}
		categoryPhase = CATEGORY_COLUMN_PHASE or 0
		CATEGORY_COLUMN_PHASE = nil
		if type(LevelSortAllReset) == "function" then LevelSortAllReset() end   -- 設定(LEVEL CONVERT)の変更を拾う
		-- ゲスト初回はデータのStepsを選ぶ前に難易度を決める。HOW TO PLAYの譜面とは独立。
		if GENRE and not GUEST_SORT_APPLIED and type(AllGuestPlayers) == "function" and AllGuestPlayers()
			and GAMESTATE:GetCurrentStageIndex() == 0 and GENRE_SORT_LAST == nil then
			local style = GAMESTATE:GetCurrentStyle()
			local firstDiff = style and style:GetStepsType() == "StepsType_Dance_Double" and "Difficulty_Easy" or "Difficulty_Beginner"
			for _, pn in ipairs(Humans()) do GAMESTATE:SetPreferredDifficulty(pn, firstDiff) end
			T("開始(ゲスト難易度) " .. firstDiff)
		end
		if not EVENT then data = (type(LevelSortAllBuild) == "function") and LevelSortAllBuild() or nil end
		if EVENT then data = EventSortBuild()
		elseif PICKUP then data = PickupSortBuild() elseif SELECTION then data = SelectionSortBuild() elseif RANK then data = RankSortBuild(RANK_PN) elseif GENRE then data = GenreSortBuild() elseif BPM then data = BpmSortBuild() elseif VERSION then data = VersionSortBuild() elseif TITLE then data = TitleSortBuild() end
		data = FilterCatalog(data)
		LEVEL_SORT_VIEW = data
		if data == nil then T("一覧を作れません(スタイル未確定 / Scripts が古い)") end
		ChooseStart()
		-- 別の画面(選曲 = DDR SELECTION / コース / 段位)で開いているカテゴリを押して来た: ModeMenu で始める
		local pend = MODEMENU_PENDING
		MODEMENU_PENDING = nil
		if pend ~= nil then
			modeOther = (pend ~= CATEGORY)
			EnterModeMenu(pend, true)
		end
		if type(MenuTimerBeginVisit) == "function" then MenuTimerBeginVisit(SCREEN_NAME) end
	end,
	OnCommand = function(s)
		s:queuecommand("CheckSongCandidates")
		LEVEL_SORT_ACTIVE = true
		myScreen = SCREENMAN:GetTopScreen()
		if type(TakePendingCategory) == "function" then TakePendingCategory() end
		if myScreen then myScreen:AddInputCallback(OnInput) end
		if initialCourse then
			SwitchCourse(initialCourse, initialCourseButton, not initialCourseButton, true)
			s:sleep(0.1):queuecommand("QuickDone")
			return
		end
		if type(SaveLastCategory) == "function" and not modeOther then SaveLastCategory(CATEGORY) end
		GAMESTATE:SetCurrentPlayMode("PlayMode_Regular")
		Refresh(false)
		SyncFocus()
		-- 作り直し(スタイル切り替え)では曲が前と同じなので GAMESTATE が CurrentSongChanged を出さず、
		-- 情報欄(Info)が空のまま残ることがあった(2026-10-07 実機)。入場時に 1 回だけ自分で流す
		MESSAGEMAN:Broadcast("CurrentSongChanged")
		for _, pn in ipairs(Humans()) do MESSAGEMAN:Broadcast("CurrentSteps" .. ToEnumShortString(pn) .. "Changed") end
		-- 並び替えとして来たときは全項目を白く光らせる(選曲画面の SortOn / WheelFlashAll と同じ)
		if fromSort then FlashSlots(function(it) return it.kind ~= "cat" end, nil) end
		if not fromSort then
			-- 普通に入ったとき: 選曲画面と同じ「選曲画面に入った」発声(画面名が違うのでエンジンは鳴らさない)と、
			-- 左上の難易度パネルの入場アニメーション
			if ENTRY_INTRO_VOICE then PlayIntroVoice("select music intro") end
			MESSAGEMAN:Broadcast("LevelSortEntryAnim")
			RevealEntryJackets()
		end
		s:sleep(0.1):queuecommand("QuickDone")
	end,
	SelectionCategoryRequestedMessageCommand = function(s, p)
		pendingSelection = p
		-- 古いコースActorの入力／Watchが戻ってから破棄する。
		s:queuecommand("ApplySelectionCategory")
	end,
	SelectionStyleRequestedMessageCommand = function(s, p)
		if locked or popupOpen or SELECTION_LAYOUT_BUSY or pendingStyle then return end
		pendingStyle = p or {}
		s:queuecommand("ApplySelectionStyle")
	end,
	ApplySelectionStyleCommand = function(s)
		local request = pendingStyle
		pendingStyle = nil
		if request and not locked and not popupOpen and not SELECTION_LAYOUT_BUSY then ApplyStyle(request) end
		s:queuecommand("CheckSongCandidates")
	end,
	ApplySelectionCategoryCommand = function(s)
		local p = pendingSelection
		pendingSelection = nil
		if not p or locked then return end
		if p.ColumnPhase ~= nil then categoryPhase = p.ColumnPhase end
		if p.Kind == "menu" then
			LeaveCourse()
			GAMESTATE:SetCurrentPlayMode("PlayMode_Regular")
			setenv("sMode", "Normal")
			LEVEL_SORT_ACTIVE, CUSTOM_SONG_CATEGORY = true, CATEGORY
			modeOther = true
			EnterModeMenu(p.Name, false)
			MESSAGEMAN:Broadcast("SelectionSongView", { Active = true })
			MESSAGEMAN:Broadcast("SelectionLayoutChanged", { Course = false, Animate = true })
			return
		end
		if SwitchSort(p.Name, p.KeepSong) then return end
		if SwitchCourse(p.Name, not p.KeepSong, p.KeepSong) then return end
		-- 切り分け用に無効化されたソート等は既存経路へ。
		HandleCategory(p.Name)
	end,
	CheckSongCandidatesCommand=function()
        if not courseActive and StagePolicyReady() and not DDRStageHasCandidates() then
            StopPreview()
            local target=type(DDRStageHasResults)=='function'and DDRStageHasResults()and 'ScreenEvaluationSummary'
                or (type(LogoutScreenName)=='function'and LogoutScreenName()or 'ScreenGameOver')
            GoScreen(target, "no-eligible-songs")
        end
    end,
	QuickDoneCommand = function(s)
		if type(SelectQuickDone) == "function" then SelectQuickDone() end
	end,
	OffCommand = function(s)
		pendingLR = nil
		if not courseActive and not modeMenu and type(ProfileSelectWrite) == "function" then
			local current = Item(V)
			local entry = current and current.kind == "card" and current.e or nil
			if entry then pcall(ProfileSelectWrite, CATEGORY, entry) end
		end
		MODEMENU_OPEN_CATEGORY = nil
		LEVEL_SORT_LIVE, LEVEL_SORT_CHANGE = false, nil
		SELECTION_COURSE_ACTIVE = nil
		SELECTION_LAYOUT_BUSY = false
		if myScreen then pcall(function() myScreen:RemoveInputCallback(OnInput) end) end
	end,
	PlayerJoinedMessageCommand = function(s)
		-- 途中参加は画面を作り直す(選曲画面と同じ)
		locked = true
		SCREENMAN:GetTopScreen():SetNextScreenName(SCREEN_NAME):StartTransitioningScreen("SM_GoToNextScreen")
	end,
	B2LKeypadActionMessageCommand = function(s, params)
		if SELECTION_LAYOUT_BUSY or courseActive or locked or phase ~= "list" or popupOpen then return end
		local top = SCREENMAN:GetTopScreen()
		if not top or top:GetName() ~= SCREEN_NAME then return end
		local pn = params.Side == "P1" and PLAYER_1 or params.Side == "P2" and PLAYER_2 or nil
		if not pn or not GAMESTATE:IsHumanPlayer(pn) then return end
		local action = B2LKeypadTestAction(params.Key,pn)
		if not action then return end
		pendingLR = nil
		HandleShortcut(action,pn)
	end,
	CodeMessageCommand = function(s, params)
		if SELECTION_LAYOUT_BUSY then return end
		if courseActive then return end
		if locked or phase ~= "list" or popupOpen then return end
		local top = SCREENMAN:GetTopScreen()
		if top == nil or top:GetName() ~= SCREEN_NAME then return end
		if params.Name == "Back" and modeMenu then
			ModeMenuBack()
		elseif params.Name == "Back" then
			locked = true
			StopPreview()
			T("キャンセル")
			top:Cancel()
		elseif params.Name == "SortList" then
			SCREENMAN:AddNewScreenToTop("ScreenSortList")
			PopupOpened("sortlist")
		end
	end,
	SongUnchosenMessageCommand = function(s)
		if courseActive then return end
		phase, locked = "list", false
		-- パネルで難易度を変えていたらカードの譜面に戻す
		SyncFocus()
	end,
	SongChosenMessageCommand = function(s)
		if courseActive then return end
		phase, locked = "chosen", true
		local master = RANK_PN or GAMESTATE:GetMasterPlayerNumber()
		local song = GAMESTATE:GetCurrentSong()
		local steps = master and GAMESTATE:GetCurrentSteps(master)
		for _, pn in ipairs(Humans()) do
			local st = GAMESTATE:GetCurrentSteps(pn)
			if st then pcall(function() GAMESTATE:SetPreferredDifficulty(pn, st:GetDifficulty()) end) end
		end
		if EVENT then
			local current = Item(V)
			if current and current.kind == "card" then Remember(current.e) end
			return
		end
		local lv = nil
		if steps and data then
			for _, l in ipairs(data.levels) do
				for _, e in ipairs(data.folders[l]) do if e.steps == steps or (SONG_SORT and e.song == song) then lv = l break end end
				if lv then break end
			end
		end
		Remember({ song = song, diff = steps and steps:GetDifficulty() or nil, lv = lv })
		T("曲を決定(プレイへ)")
	end,
	-- ポップアップ(オプション / ↔)が閉じたかを見る。閉じたら ↔ の行き先へ
	SelectionOptionsClosingMessageCommand=function(s)
        if popupOpen~="options" or optionsVisualReturned then return end
        optionsVisualReturned=true
        MESSAGEMAN:Broadcast("SongOptionsVisualReturn")
    end,
    LevelSortPopupOpenedMessageCommand = function(s) s:stoptweening():sleep(0.1):queuecommand("WatchPopup") end,
	WatchPopupCommand = function(s)
		if not popupOpen then return end
		local top = SCREENMAN:GetTopScreen()
		if top == nil or top:GetName() ~= SCREEN_NAME then
			s:sleep(0.1):queuecommand("WatchPopup")
			return
		end
		local kind = popupOpen
		popupOpen = false
		pressed = {}
		if kind == "options" then
            if not optionsVisualReturned then MESSAGEMAN:Broadcast("SongOptionsVisualReturn") end
            return
        end
        if kind ~= "sortlist" then return end
		local request = LEVEL_SORT_CHANGE
		LEVEL_SORT_CHANGE = nil
		if request then
			LEVEL_SORT_RESORT = false
			if SwitchSort(request, true) then return end
			if SwitchCourse(request, false, true) then return end
		end
		if LEVEL_SORT_RESORT then
			LEVEL_SORT_RESORT = false
			ResortToCurrentSteps()
			return
		end
		local dest = PENDING_COURSE_SCREEN
		PENDING_COURSE_SCREEN = nil
		if dest == nil then return end
		SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort"))
		if dest == "ScreenSelectMusic" or dest == SCREEN_NAME then
			-- ソートはポップアップが SetPendingCategory 済み
			GAMESTATE:SetCurrentPlayMode("PlayMode_Regular")
			if type(SelectQuickMark) == "function" then SelectQuickMark("sortlist level -> music") end
		else
			GAMESTATE:SetCurrentPlayMode("PlayMode_Nonstop")
			setenv("sMode", (dest == "ScreenSelectDan") and "Dan" or "Extended")
		end
		GoScreen(dest, "sortlist")
	end,
}

-- メニュータイマー(選曲画面 / コース画面と同じ: 残りを控えて画面をまたいで引き継ぐ。時間切れは 0 の直前に止めて処理)
local timerWatch = Def.Actor{
	OnCommand = function(s)
		local on = false
		pcall(function() on = PREFSMAN:GetPreference("MenuTimer") end)
		if not on or type(MenuTimerSeconds) ~= "function" then return end
		s.expired = false
		if type(MenuTimerCarryIn) == "function" then MenuTimerCarryIn(myScreen, SCREEN_NAME) end
		s:stoptweening():queuecommand("Poll")
	end,
	PollCommand = function(s)
		local top = SCREENMAN:GetTopScreen()
		local name = top and top:GetName() or ""
		if type(MenuTimerRecord) == "function" and (top == myScreen or MenuTimerIsPopupName(name)) then
			MenuTimerRecord(myScreen, SCREEN_NAME)
		end
		if top == myScreen and not locked and not courseActive and not SELECTION_LAYOUT_BUSY then
			local sec = MenuTimerSeconds(myScreen)
			local transitioning = false
			pcall(function() transitioning = top:IsTransitioning() end)
			if sec ~= nil and sec <= TIMER_EPS and not transitioning and not popupOpen and phase == "diff" then
				-- 難易度パネル: 確定するまで毎回送る(パネルがオプションを閉じた直後で受け付けないことがある。受け側は二重に確定しない)
				pcall(function() myScreen:GetChild("Timer"):pause() end)
				Expire()
			elseif sec ~= nil and sec <= TIMER_EPS and not s.expired and not transitioning and not popupOpen and phase == "list" then
				s.expired = true
				pcall(function() myScreen:GetChild("Timer"):pause() end)
				Expire()
			elseif sec ~= nil and sec > TIMER_EPS then
				s.expired = false
			end
		end
		s:sleep(0.1):queuecommand("Poll")
	end,
}

-- BGM と試聴
local SEL = nil
local bgm = Def.Actor{
	OnCommand = function(s)
		if courseActive then return end
		SELECT_BGM_GEN = (tonumber(SELECT_BGM_GEN) or 0) + 1
		SEL = { gen = SELECT_BGM_GEN, active = true, song = nil, focused = false }
		local song = GAMESTATE:GetCurrentSong()
		local suppress = SuppressPreview()
		MESSAGEMAN:Broadcast("SelectBGM", { op = "claim", path = ChooseBGMPath(), who = SCREEN_NAME, paused = (song ~= nil) and not suppress })
		s:playcommand("FocusCheck")
	end,
	SelectionSongViewMessageCommand = function(s, p)
		if p and p.Active then s:playcommand("On")
		else
			if SEL then StopPreview(SEL.gen); SEL.active = false end
		end
	end,
	LevelSortFocusChangedMessageCommand = function(s) s:playcommand("FocusCheck") end,
	LevelSortPreviewHoldChangedMessageCommand = function(s) s:playcommand("FocusCheck") end,
	FocusCheckCommand = function(s)
		if courseActive or not SEL or not SEL.active or SEL.gen ~= SELECT_BGM_GEN then return end
		if phase ~= "list" then return end
		-- Repeatが始まった時点から全プレイヤーの該当キーが離れるまで無音。
		-- pressedの初期化(ポップアップ等)でも解除され、同じ曲に戻っても再開する。
		for _, held in pairs(pressed) do
			if held.previewRepeats and next(held.previewRepeats) then
				SEL.focused = false
				StopPreview(SEL.gen)
				return
			end
		end
		local song, suppress = GAMESTATE:GetCurrentSong(), SuppressPreview()
		if SEL.focused and song == SEL.song and suppress == SEL.suppress then return end
		SEL.song, SEL.suppress, SEL.focused = song, suppress, true
		if suppress or not song then
			StopPreview(SEL.gen)
			MESSAGEMAN:Broadcast("SelectBGM", { op = "resume", who = SCREEN_NAME })
			return
		end
		local ok, err = pcall(function()
			local path = song:GetPreviewMusicPath()
			if type(DDRRandomAudioPreviewPath) == "function" then
				path = DDRRandomAudioPreviewPath(song, path)
			end
			if not path or path == "" or SELECT_PREVIEW_READY ~= true then
				StopPreview(SEL.gen)
				MESSAGEMAN:Broadcast("SelectBGM", { op = "resume", who = SCREEN_NAME })
				if SELECT_PREVIEW_READY ~= true then T("[SelectPreview] 常駐試聴がありません。新規ファイル追加後は再起動してください") end
				return
			end
			MESSAGEMAN:Broadcast("SelectBGM", { op = "suspend", who = SCREEN_NAME })
			MESSAGEMAN:Broadcast("SelectPreview", {
				op = "play", who = SCREEN_NAME, token = SEL.gen,
				path = path, start = type(DDRRandomAudioPreviewStart) == "function" and DDRRandomAudioPreviewStart(song) or song:GetSampleStart(), length = song:GetSampleLength(),
				fadeOut = PREVIEW_FADE_OUT, songDir = song:GetSongDir(),
			})
		end)
		if not ok then
			StopPreview(SEL.gen)
			MESSAGEMAN:Broadcast("SelectBGM", { op = "resume", who = SCREEN_NAME })
			T("[SelectPreview] 要求に失敗: " .. tostring(err))
		end
	end,
	OffCommand = function(s)
		if not SEL or not SEL.active then return end
		SEL.active = false
		local nextName = nil
		pcall(function() nextName = SCREENMAN:GetTopScreen():GetNextScreenName() end)
		if phase == "chosen" then
			MESSAGEMAN:Broadcast("SelectPreview", { op = "leave", who = SCREEN_NAME, token = SEL.gen })
		else StopPreview(SEL.gen) end
		if SuppressPreview() then return end
		MESSAGEMAN:Broadcast("SelectBGM", { op = "release", next = nextName, who = SCREEN_NAME })
	end,
}

local songView = Def.ActorFrame{
	Name = "SongView",
	InitCommand = function(s) songViewActor = s end,
	wheel,
	TwoPart,
	loadfile(THEME:GetPathB("ScreenSelectMusic", "overlay/Info"))() .. {
		Name = "SongInfo",
		OnCommand = function(s) s:zoom(0.667):y(57) if QuickEntry() then s:diffusealpha(1) return end s:diffusealpha(0):sleep(0.4):linear(0.05):diffusealpha(0.75):linear(0.1):diffusealpha(0.25):linear(0.1):diffusealpha(1) end,
	},
	diff,
	-- ShowFooter=false(_fallback の decorations に二重に出させない)なので Optional ではなく直接読む
	StandardDecorationFromFile("Footer", "Footer"),
}

-- 非表示ActorもCodeMessageを受け取る。コース表示中の二重オプション／パネル操作を止める。
local function GuardSongInput(definition)
	if type(definition) ~= "table" then return end
	local handler = definition.CodeMessageCommand
	if type(handler) == "function" then
		definition.CodeMessageCommand = function(s, p)
			if not courseActive and not SELECTION_LAYOUT_BUSY then handler(s, p) end
		end
	end
	for _, child in ipairs(definition) do GuardSongInput(child) end
end
GuardSongInput(songView)


return Def.ActorFrame{
	LoadActor(THEME:GetPathB("", "_SelectJacketCache.lua")),
	LoadActor(THEME:GetPathS("", "_MusicWheel change")) .. { Name = "MoveSound", SupportPan = false, InitCommand = function(s) moveSound = s end },
	OffCommand = function(s) s:finishtweening() end,
	songView,
	Def.ActorFrame{
		Name = "CourseContainer",
		InitCommand = function(s) courseContainer = s; s:visible(false) end,
	},
	-- ステージ／ターゲット／レーダーは表示切替で作り直さない。
	loadfile(THEME:GetPathB("ScreenSelectMusic", "overlay/StageDisplay"))() .. {
		OnCommand = function(s) s:zoom(0.667) if QuickEntry() then s:diffusealpha(1) return end s:diffusealpha(0):sleep(0.4):linear(0.05):diffusealpha(0.75):linear(0.1):diffusealpha(0.25):linear(0.1):diffusealpha(1) end,
	},
	Target,
	Radar,
	Def.ActorFrame{
		Name = "SelectionLayoutWatch",
		InitCommand = function(s) layoutWatchActor = s end,
		SelectionLayoutChangedMessageCommand = function(s, p)
			SELECTION_LAYOUT_BUSY = p.Animate == true
			T("レイアウト切替 -> " .. (p.Course and "Course/Dan" or "Song") .. (p.Animate and " (0.36秒)" or " (初期表示)"))
			s:stoptweening()
			if p.Animate then s:sleep(SELECTION_LAYOUT.Duration):queuecommand("LayoutReady")
			else s:playcommand("LayoutReady") end
		end,
		LayoutReadyCommand = function(s)
			RemoveRetiringCourses()
			if courseContainer then courseContainer:visible(courseActive) end
			if songViewActor then songViewActor:visible(not courseActive) end
			SELECTION_LAYOUT_BUSY = false
		end,
	},
	brain,
	timerWatch,
	bgm,
}
