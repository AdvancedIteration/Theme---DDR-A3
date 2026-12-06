-- =============================================================
-- コース選択ホイール(共有モジュール)
-- 置き場所: BGAnimations\_CourseWheel.lua
--
-- 段位認定(ScreenSelectDan)と通常コース(ScreenSelectCourse)で
-- 同じ実装を使うための共有部品。呼び出し側は次のように使う。
--
--   local t = loadfile(THEME:GetPathB("", "_CourseWheel"))({
--       ScreenName    = "ScreenSelectDan",
--       Group         = "Dan",          -- このグループだけを出す
--       ExcludeGroup  = nil,            -- または、このグループを除いて全部出す
--       OptionsScreen = "ScreenPlayerOptionsDan",
--       NextScreen    = "ScreenStageInformation",
--       PrevScreen    = "ScreenSelectMusic",
--       TrailDifficulty = "Difficulty_Medium",
--       SortByDanRank = true,
--       LogTag        = "DanSelect",
--   })
--
-- エンジンの MusicWheel はコース一覧をグループで絞れない
-- (Courses\instructions.txt と公式Wikiに "Coming soon" のまま)。
-- そのため空の画面(Class="ScreenWithMenuElements")に overlay で
-- 自前のホイールを載せている。設計は TF_Wheels の作法に倣う。
--
-- Scripts ではなく BGAnimations に置いているのは、Scripts が再起動しないと
-- 反映されないため。ここは調整が多いので画面訪問ごとに読み直せる場所に置く。
--
-- 注意: 段位 overlay をそのまま関数で包んだものなので、インデントは
-- 元のまま(関数内でも 1 段深くしていない)。差分を追いやすくするため。
-- =============================================================

-- 呼び出し側から設定テーブルを受け取る。
-- loadfile(path)(cfg) の形で渡されるので、このテーマの既存の作法
-- (options.lua や diff.lua の "local pn = ..." と同じ)に合わせている。
local cfg = ...
if cfg.GroupFolders then
	for _, name in ipairs({ "IsDanGroup", "CourseGroupLess", "CourseGroupDisplayName", "CourseDisplayTrails", "CourseCardTrail", "CourseTrailDisplayDifficulty", "CourseAllTrails" }) do
		if type(_G[name]) ~= "function" then error("[CourseGroups] " .. name .. " がありません。ゲームの再起動が必要です") end
	end
end
local inputCallback, inputScreen = nil, nil
local embeddedActive = true
local courseInitialized = false


-- ---------------- 呼び出し側から受け取る設定 ----------------
local SCREEN_NAME    = cfg.ScreenName
local GROUP          = cfg.Group          -- このグループだけを出す
local EXCLUDE_GROUP  = cfg.ExcludeGroup   -- このグループを除いて全部出す
local OPTIONS_SCREEN = cfg.OptionsScreen  -- 決定後に上へ積むオプション画面
local NEXT_SCREEN    = cfg.NextScreen     -- 難易度選択を終えたあとの行き先
local PREV_SCREEN    = cfg.PrevScreen     -- キャンセル時の戻り先(選曲画面と同じくタイトル)
-- カテゴリ「〜から選ぶ」で移る先。キャンセル先とは別物なので分けて持つ。
-- 以前は PrevScreen を兼用していたが、キャンセル先をタイトルへ変えた時点で
-- カテゴリまでタイトルへ飛んでしまうため分離した。
local MUSIC_SCREEN   = cfg.MusicScreen or "ScreenSelectMusic"
local LOG_TAG        = cfg.LogTag or "CourseWheel"
-- CATEGORY : もう一方のコース種別への入口(コース画面なら段位認定)
local CROSS_ITEM     = cfg.CrossItem
local CROSS_SCREEN   = cfg.CrossScreen
-- CATEGORY : この画面自身に対応するカテゴリ(コース画面なら "Course")。
-- 選曲画面で「いま開いているカテゴリ」に相当するもの。以前は「自分自身への項目は
-- 出さない」として省いていたが、開いているボタンも出したまま色を付ける。
-- 2026-10-08: 基本順を維持し、そのボタン直下にフォルダ・コースを挿入する。
local SELF_ITEM      = cfg.SelfItem

-- 段位はオプションが制限されるので、その告知画像を出す
local OPTION_LOCK    = cfg.OptionLock and true or false
local DIFF_MODE = cfg.DiffMode or "select"
local OPTION_LOCK_Y  = 71   -- 曲リストのフレームの下に置く位置。小さいほど上
local OPTION_LOCK_ZOOM  = 0.45  -- 基準倍率 x 実機で詰めた分
local LIST_OPEN_SECONDS = 0.15  -- 収録曲リストと同じ開き時間(Graphics/ScreenSelectMusic CourseContentsList.lua)
local LIST_SLIDE_X      = -24   -- 開くときに横から寄る量
local COURSE_INFO_ORDER = 70 -- SongInformation above the difficulty panels.
local COURSE_DIFF_ORDER = 60 -- Keep panels above side frames (40/50).
-- IMPORTANT: このファイルは local が 200 個の上限に近い(エンジンは 1 個でも超えると読み込み失敗)。
-- local を足すならテーブルへ。事前検査は Lua 5.4 の load でも行う(Tools_luacheck の 5.1 は上限超過を見逃す)。
local CoursePrefetch = {
    -- 停止中の先読み。画面のすぐ外で次に入ってくる行(上下各1)の
    -- バナーを、止まっている間に1枚ずつ読み込む。行(13)とその画像の持ち方は従来のまま。
    -- 画面外の行が持っている古い画像を先に入れ替えるだけで、キャッシュや保持枠は増やさない。
    PREFETCH              = true, -- false で先読みを止める(従来どおり移動時に読み込む)
    PREFETCH_AFTER_MOVE   = 0.17, -- 移動後の待ち(スクロール0.15秒+1フレーム)
    PREFETCH_AFTER_APPEAR = 0.60, -- 入場・フォルダ展開の白発光(約0.3秒)が終わるまでの待ち
    PREFETCH_STABLE_DT    = 0.05, -- これ以下の更新が2回続いたら1枚読む
    quietUntil = 0, stable = 0, prefetchDone = false, prefetchDid = false, rows = nil,
}
-- 行の表示を作り直したら先読みをやり直す。seconds の間は読み込まない。
function CoursePrefetch.Quiet(seconds)
    local P=CoursePrefetch
    P.quietUntil=math.max(P.quietUntil,GetTimeSinceStart()+seconds)
    P.stable=0;P.prefetchDone=false
end
local function LoadCourseBanner(sprite, course)
    sprite:LoadFromCourse(course)
end

local wheelShift=0 -- virtual cursor for recycled row actors


-- カテゴリボタンの見た目は選曲ホイールと共通
local CategoryStyleChunk = loadfile(THEME:GetPathG("","MusicWheelItem/CategoryStyle.lua"))
local CS = CategoryStyleChunk and CategoryStyleChunk()

-- CATEGORY : 文字の代わりにロゴを出すカテゴリ(CategoryStyle.lua の LOGO_OF)。
-- コース / 段位のホイールは内部名(e.category)が取れるので、そのまま突き合わせる。
local CAT_LOGOS = {}   -- { { name = 内部名, path = パス }, ... }
local function CatLogoPath(name)
	for _, g in ipairs(CAT_LOGOS) do
		if g.name == name then return g.path end
	end
	return nil
end
if CS and type(CS.LOGO_OF) == "table" and type(CS.LogoPath) == "function" then
	for name in pairs(CS.LOGO_OF) do
		local ok, path = pcall(function() return CS.LogoPath(name) end)
		if ok and path then CAT_LOGOS[#CAT_LOGOS + 1] = { name = name, path = path } end
	end
end

-- 一覧に出すコースを選ぶ
local function MatchGroup(g)
	if cfg.GroupFolders then return not IsDanGroup(g) or CanSelectDan() end
	if GROUP then return g == GROUP end
	if EXCLUDE_GROUP then return g ~= EXCLUDE_GROUP end
	return true
end

-- カード意匠は次の 2 つに合わせてある。数値を変えるとコース選択画面とズレる。
--   Graphics\MusicWheelItem Course NormalPart\default.lua  … カードの中身
--   metrics.ini [CourseWheel] ItemTransformFunction        … 並べ方
-- IMPORTANT: 行の間隔は項目ごとに変わる(コース 340 / カテゴリ 105)。
-- そのため行の位置は固定値ではなく、中心から高さを積み上げて求める(RowOffsetY)。
-- 行数はカテゴリだけが並ぶ場合でも画面が埋まる数にしてある。
-- コースが並ぶ場合は大半が画面外になるので、ROW_CULL_Y を超えた行は描かない。
local VISIBLE_ROWS   = 13   -- 画面に出す行数(奇数にすること)
local ITEM_SPACING_X = 109  -- ItemTransformFunction の x 係数
local ITEM_SPACING_Y = 340  -- ItemTransformFunction の y 係数
local CATEGORY_STEP_Y = 105 -- カテゴリ 1 個ぶんの間隔(選曲画面のホイールと同値)
local CATEGORY_GAP_Y = 45 -- ソートボタンと一覧の境界(通常選曲のCAT_GAP_HEAD/TAIL)
local ROW_CULL_Y      = 800 -- これを超えて離れた行は描かない(バナーも読まない)
local CARD_ZOOM      = 1.65 -- card / high / line 画像(632x172)の拡大率
local FOCUS_ZOOM     = 1.15 -- 選択中カードの拡大率
local BANNER_W       = 889  -- scaletoclipped の値
local BANNER_H       = 172
local CURSOR_X       = 525  -- 左右カーソル矢印の位置

-- ホイール全体に掛かる指定。metrics.ini [ScreenSelectMusic] の
-- MusicWheelOnCommand=zoom,0.4;SetDrawByZPosition,true;fov,60 と同値。
-- _fallback の [ScreenSelectCourse] が Fallback="ScreenSelectMusic" のため、
-- コース選択画面のホイールもこの指定を継承している。
local WHEEL_ZOOM = 0.4
local WHEEL_FOV  = 60

-- 入場時にホイールが中央から縦に開くアニメーション(2026-09-05 追加)。
-- 選曲画面の**並び替え**と同じ見せ方にするためのもの。値の出どころは
--   metrics.ini [MusicWheel] MusicWheelItemSortOnCommand=zoomy,0;linear,0.15;zoomy,1
-- で、コース/段位の画面も「並び替えの一種」として見せる方針に沿う。
-- 0 にすると従来どおり即座に出る。
local WHEEL_OPEN_SECONDS = 0    -- 2026-09-10: 縦に開く/閉じる入退場はやめ、下の白発光に置き換えた(0 = 無効)
-- 登場の白発光(2026-09-10。選曲画面のカードと同じ)。画面に入ったとき、見えている行のカードに
-- card 画像の複製へ glow(加算の白)+ ぼかしたハロー(Graphics/MusicWheelItem/flash_course.png)を
-- 掛け、FLASH_HOLD だけ保ってから FLASH_SECONDS で消す。
local COURSE_APPEAR_SPEED = 1.1
local FLASH_ENABLE   = true
local FLASH_SECONDS  = 0.20 / COURSE_APPEAR_SPEED
local FLASH_HOLD     = 0.10 / COURSE_APPEAR_SPEED
local HALO_ENABLE    = true
local HALO_ALPHA     = 1.0

-- 曲フォルダ展開と同じ、40%→100%を0.10秒、白→絵を0.20秒。
-- バナー読み込み・初回Redrawが済んだ次の更新から開始し、準備中に発光を消費しない。
local OPEN_ZOOM_FROM = 0.4
local OPEN_ZOOM_SECONDS = 0.12 / COURSE_APPEAR_SPEED
local OPEN_ZOOM_HOLD = 0.02 / COURSE_APPEAR_SPEED
local FRAME_FOLLOW_DELAY = 0.03 / COURSE_APPEAR_SPEED
local BANNER_POP_SECONDS = 0.04 / COURSE_APPEAR_SPEED
local function CourseFlash(s, zx, zy, halo)
	if not FLASH_ENABLE then return end
	s:stoptweening():zoomx(zx * OPEN_ZOOM_FROM):zoomy(zy * OPEN_ZOOM_FROM)
	if halo then s:diffusealpha(HALO_ALPHA) else s:glow(1,1,1,1) end
	s:sleep(OPEN_ZOOM_HOLD):linear(OPEN_ZOOM_SECONDS):zoomx(zx):zoomy(zy)
		:sleep(FLASH_HOLD):linear(FLASH_SECONDS)
	if halo then s:diffusealpha(0) else s:glow(1,1,1,0) end
end

local CENTER_ROW = math.ceil(VISIBLE_ROWS / 2)

-- ---------------- コース一覧の取得 ----------------

-- 段位で遊ぶ譜面は .crs に書かれたものそのもの。
-- エンジンはコース難易度ごとに Trail を作り、記載の難易度からずらす。
-- 実機ログ [DanTrails] で確認した対応:
--   trail=Easy   … 記載より 1 段下の譜面
--   trail=Medium … 記載どおり            ← これを使う
--   trail=Hard   … 記載より 1 段上の譜面
-- 例) 5th DAN(.crs=hard)は Medium が Hard 譜面 13/14、
--     Hard は Challenge 譜面 17 になっていた。
-- 「最も高い難易度」を選ぶと本来より 1 段上を掴んでしまう。
local DAN_TRAIL_DIFFICULTY = cfg.TrailDifficulty or "Difficulty_Medium"

-- 現在のスタイルで遊べる Trail を返す(無ければ nil)。
-- .crs 記載どおりの Trail を選ぶ。見つからなければ最初の 1 本で妥協する。
local function TrailFor(course)
	local style = GAMESTATE:GetCurrentStyle()
	if not style then return nil end
	local st = style:GetStepsType()
	local ok, trails = pcall(function() return CourseAllTrails(course) end)
	if not ok or not trails then return nil end

	local fallback = nil
	for _, tr in ipairs(trails) do
		local ok2, trSt = pcall(function() return tr:GetStepsType() end)
		if ok2 and trSt == st then
			if tr:GetDifficulty() == DAN_TRAIL_DIFFICULTY then return tr end
			fallback = fallback or tr
		end
	end
	return fallback
end

-- コースが Single 用か Double 用かを名前から読む。
--
-- IMPORTANT: .crs の #SONG:曲名:難易度 は StepsType を持たないため、
-- エンジンは Single/Double 両方の Trail を自動生成する。
-- Trail 側から見分ける手段は無く、名前の印だけが手がかりになる。
--   1) コース名の (Single) / (Double)   … 段位はこちら
--   2) 無ければファイル名の SP- / DP-  … 予備
-- どちらも無ければ nil を返し、どのスタイルでも出す(通常コースはこちら)。
local function CourseStyleTag(course)
	local title = ""
	pcall(function() title = tostring(course:GetDisplayFullTitle()) end)
	local low = title:lower()
	if low:match("%(doubles?%)") then return "double" end
	if low:match("%(singles?%)") then return "single" end

	-- 印が無いときだけファイル名を見る。
	-- GetCourseDir がファイルパスを返すかはログで確認する。
	local dir = ""
	pcall(function() dir = tostring(course:GetCourseDir()) end)
	Trace(string.format("[" .. LOG_TAG .. "] no style tag: %s dir=%s", title, dir))
	local name = dir:lower():gsub("\\", "/"):match("([^/]+)$") or ""
	if name:match("%(doubles?%)") then return "double" end
	if name:match("%(singles?%)") then return "single" end
	if name:find("^dp[-_]") then return "double" end
	if name:find("^sp[-_]") then return "single" end
	if cfg.GroupFolders and IsDanCourseObject(course) then return "single" end
	return nil
end

-- 今のスタイルが Double か
local function StyleIsDouble()
	local style = GAMESTATE:GetCurrentStyle()
	if not style then return false end
	local st = ""
	pcall(function() st = tostring(style:GetStepsType()) end)
	return st:lower():find("double", 1, true) ~= nil
end

-- 段位グループのコースを集める
local function LoadDanCourses()
	local list = {}

	-- グループ指定があるならまずそれで取得を試みる
	local ok, courses = false, nil
	if GROUP then
		ok, courses = pcall(function()
			return SONGMAN:GetCoursesInGroup(GROUP, false)
		end)
	end

	-- 取れなければ全コースからグループ名で絞る
	if not ok or type(courses) ~= "table" or #courses == 0 then
		courses = {}
		local ok2, all = pcall(function() return SONGMAN:GetAllCourses(false) end)
		if ok2 and all then
			for _, c in ipairs(all) do
				local okg, g = pcall(function() return c:GetGroupName() end)
				if okg and MatchGroup(g) then courses[#courses+1] = c end
			end
		end
	end

	-- 現在のスタイルで遊べるものだけ残す。
	-- 名前に Single/Double の印があるコースは、印が合うときだけ出す。
	local wantDouble = StyleIsDouble()
	for _, c in ipairs(courses) do
		local tag = (not cfg.GroupFolders or IsDanCourseObject(c)) and CourseStyleTag(c) or nil
		if DDRIsCourseAvailable(c) and (tag == nil or (tag == "double") == wantDouble) then
			local tr = TrailFor(c)
			if tr then
				list[#list+1] = { course = c, trail = tr }
			end
		end
	end

	-- 段位の順に並べる。DanRankValue は Scripts\03 DanRecord.lua のもの。
	-- 使えない場合はコース名順にフォールバックする。
	local haveRank = cfg.SortByDanRank
		and (type(DanRankValue) == "function" and type(DanKeyFromTitle) == "function")
	-- Cache values only for this sort, never native Trail pointers across visits.
	local titles,ranks={},{}
	local function Title(course)
		local value=titles[course]
		if value==nil then value=course:GetDisplayFullTitle();titles[course]=value end
		return value
	end
	local function Rank(course,title)
		local value=ranks[course]
		if value==nil then value=DanRankValue(DanKeyFromTitle(title));ranks[course]=value end
		return value
	end
	table.sort(list, function(a, b)
		local ta = Title(a.course)
		local tb = Title(b.course)
		if haveRank then
			local ra = Rank(a.course,ta)
			local rb = Rank(b.course,tb)
			if ra ~= rb then return ra < rb end
		end
		return ta < tb
	end)

	Trace(string.format("[" .. LOG_TAG .. "] group=%s courses=%d style=%s",
		tostring(GROUP or ("not " .. tostring(EXCLUDE_GROUP))), #list,
		tostring(GAMESTATE:GetCurrentStyle() and GAMESTATE:GetCurrentStyle():GetStepsType())))

	return list
end

-- STYLE_CHANGE : 画面を作り直してスタイルを切り替える方式の受け取り側。
-- 選曲画面(ScreenSelectMusic overlay/default.lua)と同じ作法。
-- IMPORTANT: 一覧を作る前に適用すること。あとから適用すると
-- Single/Double の分離が切り替え前のスタイルで走ってしまう。
local storedStyle = getenv("ForceStyle")
if storedStyle then
	pcall(function() GAMESTATE:SetCurrentStyle(storedStyle) end)
	setenv("ForceStyle", nil)
	Trace("[" .. LOG_TAG .. "] style applied: " .. tostring(storedStyle))
end

local Courses = LoadDanCourses()
local courseEntries = Courses
local groups, groupNames, openGroup = {}, {}, nil
if cfg.GroupFolders then
	for _, entry in ipairs(courseEntries) do
		local name = entry.course:GetGroupName() or ""
		if not groups[name] then groups[name] = {}; groupNames[#groupNames+1] = name end
		groups[name][#groups[name]+1] = entry
	end
	table.sort(groupNames, CourseGroupLess)
	for name, entries in pairs(groups) do
		if IsDanGroup(name) then table.sort(entries, function(a,b)
			local ra, rb = DanRankValue(DanKeyFromTitle(a.course:GetDisplayFullTitle())), DanRankValue(DanKeyFromTitle(b.course:GetDisplayFullTitle()))
			if ra ~= rb then return ra < rb end
			return a.course:GetDisplayFullTitle() < b.course:GetDisplayFullTitle()
		end) end
	end
	if cfg.RestoreGroupState then
		if cfg.InitialGroup and groups[cfg.InitialGroup] then openGroup = cfg.InitialGroup end
	elseif cfg.InitialCourse then
		local name = cfg.InitialCourse:GetGroupName() or ""
		if groups[name] then openGroup = name end
	elseif cfg.InitialGroup and groups[cfg.InitialGroup] then openGroup = cfg.InitialGroup end
end
local function UpdateGroupMode()
	if not cfg.GroupFolders then return end
	OPTION_LOCK = openGroup ~= nil and IsDanGroup(openGroup)
	COURSE_OPEN_DAN = OPTION_LOCK
	DIFF_MODE = OPTION_LOCK and "fixed" or "select"
	OPTIONS_SCREEN = OPTION_LOCK and "ScreenPlayerOptionsDan" or "ScreenPlayerOptions"
	COURSE_GROUP_LAST = openGroup
end
UpdateGroupMode()
local categoryCount, selfCategoryIndex = 0, 0
local categoryPhase = 0
local hasCourseEntries = #Courses > 0

-- CATEGORY : ModeMenu と同じ基本順で、自分のカテゴリ直後にコース一覧を挿入する。
-- 本家は曲選択画面からコースを選べるが、OutFox はモードの違う項目を
-- 同じホイールに混ぜられない。その代わりとして、コース/段位の画面からも
-- 同じカテゴリを選べるようにし、選んだら選曲画面へ戻ってソートを当てる。
-- 並び順と内訳は Scripts/04 DanSelect.lua の MODEMENU_ORDER。
local function BuildCourseItems()
	wheelShift=0
	local entries = courseEntries
	if cfg.GroupFolders then
		entries = {}
		for _, name in ipairs(groupNames) do
			entries[#entries+1] = { folder = name }
			if openGroup == name then for _, entry in ipairs(groups[name]) do entries[#entries+1] = entry end end
		end
	end
	local n = 0
	if CS ~= nil and type(MODEMENU_ORDER) == "table" then
		Courses = {}
		for _, name in ipairs(MODEMENU_ORDER) do
			if name == SELF_ITEM or type(CanSelectCategory) ~= "function" or CanSelectCategory(name) then
				Courses[#Courses + 1] = { category = name, isSelf = name == SELF_ITEM,
					screen = name == CROSS_ITEM and CROSS_SCREEN or nil, catIndex = n }
				n = n + 1
				if name == SELF_ITEM then
					selfCategoryIndex = n - 1
					for _, entry in ipairs(entries) do Courses[#Courses + 1] = entry end
				end
			end
		end
	else Courses = entries end
	Trace("[" .. LOG_TAG .. "] categories=" .. tostring(n))
	categoryCount = n
end
BuildCourseItems()

local Cur = 1
-- 基本順の先頭はカテゴリなので、初期カーソルは従来どおり最初のコースへ。
for i, entry in ipairs(Courses) do if not entry.category then Cur = i break end end
local Locked = false   -- 遷移中は入力を止める

-- 画面内のフェーズ。難易度選択を独立画面にせず同一画面のフェーズにしている。
-- 本家およびエンジンの TwoPartSelection と同じ構造で、こうしないと
-- 難易度選択中に背景(バナー・info・収録曲リスト)が消えてしまう。
--   list    … コース選択(ホイール操作)
--   options … オプションをポップアップで積んでいる間
--   diff    … 難易度選択
local Phase = "list"

-- MENU_TIMER : タイマーの状態(2026-09-23。→ docs/menu-timer.md)。BGAnimation は使い回されるので InitCommand で戻す。
local TimerExpired    = false  -- 0 を検知して処理済み(次に 0 より大きくなるまで再処理しない)
local PendingExpire   = false  -- ポップアップの下で 00 になった(閉じたら処理する)
local TimerReadFailed = false  -- 残り秒数が読めない環境だと 1 度だけ記録
local TimerScreen     = nil    -- この画面の Screen(ポップアップ中は GetTopScreen が別物になるので控える)
local TimerStartedAt  = nil    -- 読めない環境向けの自前の計測
-- HOLD : 難易度パネルで Start を押した時刻(プレイヤー別)。離す / 長押しの判定に使う
local StartHold = {}

-- 難易度選択で使う意匠は BGAnimations\ScreenSelectMusic overlay\TwoPartDiff\ から借りる。
-- 位置と zoom はあちらの genScrollerFrame と同値。
-- Graphics ではなく BGAnimations 配下なので GetPathB で引くこと
-- (GetPathG だとエラーにならず「GRAPHIC MISSING」が描かれるだけで気づきにくい)。
local DIFF_SCREEN = "ScreenSelectMusic"
local DIFF_DIR    = "overlay/TwoPartDiff/"
local DIFF_ZOOM   = 0.667
-- 難易度選択の枠は参加プレイヤーごとに 1 枚(選曲画面の TwoPartDiff と同じ置き方: P1=SCREEN_LEFT+302 / P2=SCREEN_RIGHT-302)。
-- 2P だけが参加しているときは自然に右側だけが出る。
-- 以前は 1 枚だけを SIDE_P2 で左右に振り分けていたが、VERSUS で 2 人が別々の難易度を
-- 選べるようプレイヤー別にした(2026-09-04)。
local function DiffX(pn)
	return (pn == PLAYER_2) and (SCREEN_RIGHT - 302) or (SCREEN_LEFT + 302)
end
-- スロットの横ずらしの向き(TwoPartDiff の getXSpacing と同じ: P1 は左へ、P2 は右へ)
local function DiffXSign(pn)
	return (pn == PLAYER_2) and 1 or -1
end
-- 曲目リストの原点。フレーム(P1: SCREEN_LEFT+101 / P2: SCREEN_RIGHT-101)の中心から +52。
-- リストの中身は曲名が左寄せ・Lv が右側と非対称なので、鏡映ではなくフレームとの相対位置を保つ。
-- VERSUS では参加プレイヤーごとに出す(以前は 1 枚だけで、LIST_X が 1P 側固定だった。2026-09-04)。
local function ListX(pn)
	return (pn == PLAYER_2 and (SCREEN_RIGHT - 101) or (SCREEN_LEFT + 101)) + 52
end
local DIFF_Y      = SCREEN_CENTER_Y - 10
-- 難易度選択の並べ方(TwoPartDiff の Y_SPACING / X_SPACING と同値)
local DIFF_Y_SPACING = 139
local DIFF_X_SPACING = 25

-- 難易度の並び順。TwoPartDiff の diffOrder と同じ。
-- カテゴリの上でもフットパネルの 2 回踏みで難易度を変える(false で従来 = 変えられない)
local CATEGORY_DIFF_CHANGE = true

local DIFF_ORDER = {
	"Difficulty_Beginner",
	"Difficulty_Easy",
	"Difficulty_Medium",
	"Difficulty_Hard",
	"Difficulty_Challenge",
}

-- "fixed"  … 段位。CHALLENGE 1 択で移動できない
-- "select" … 通常コース。実際に存在する難易度から選ぶ
-- DIFF_MODE はフォルダ開閉時に UpdateGroupMode で切り替える。

-- フットパネルは踏み間違いを避けるため、通常プレイと同じくダブルタップで動かす
-- (TwoPartDiff の DOUBLE_TAP_TIME と同値)。
local DOUBLE_TAP_TIME = 0.8

-- IMPORTANT: この画面(ScreenWithMenuElements)では、フットパネルの入力は
-- event.GameButton が空文字で届く(GameButton に入るのはメニューボタンだけ)。
-- ゲームボタン名は **event.button** に入っている(Up / Down / Left / Right。
-- Scripts/05 Shortcut.lua の ShortcutMatch と同じ経路。2P のテンキー KP 8/2/4/6 も同じ)。
-- 以前は DeviceInput.button を 1P の矢印キーに固定した対応表で引いていたため、
-- 2P のフットパネルが無反応だった(実機 2026-09-04)。対応表は保険として残す。
local FOOT_BUTTONS = { Up = true, Down = true, Left = true, Right = true }
local DEVICE_TO_BUTTON = {
	["DeviceButton_up"]    = "Up",
	["DeviceButton_down"]  = "Down",
	["DeviceButton_left"]  = "Left",
	["DeviceButton_right"] = "Right",
}

-- 同じ踏み込みが数ミリ秒差で 2 回届く(実機ログで確認)。
-- そのままだとダブルタップ判定が 1 回の踏み込みで成立してしまうため、まとめる。
local DEDUPE_SECONDS = 0.08
local lastDevice, lastDeviceTime = nil, 0

-- STYLE_CHANGE : MenuDown + MenuRight で Single <-> Double を切り替える。
-- 操作と方式は選曲画面(ScreenSelectMusic decorations/InputHandler.lua)と同じ。
--
-- 画面ごと作り直すのは、Single/Double の分離で一覧の中身そのものが
-- 変わるため。スタイルは setenv で渡し、読み込み直後に適用する。
--
-- IMPORTANT: フットパネルの Down/Right は見ない。この画面では
-- ダブルタップでの難易度変更に割り当てているため(→ docs/course-wheel.md)。
local pressed = {}
local pressedByPlayer = {}
local PendingNav = nil
local NAV_CHORD_SECONDS = 0.05
local function FlushNavigation(self)
	local p = PendingNav
	PendingNav = nil
	if p then self.pn = p.pn; self:playcommand(p.btn) end
end
-- SHORTCUT : ショートカットの割り当て(Scripts/05 Shortcut.lua)。InitCommand で読み直す
local SHORTCUTS = nil

local function CourseCardLayout()
    local out = {}
    for _, e in ipairs(Courses) do
        out[#out+1] = {course=e.course, category=e.category, folder=e.folder}
    end
    return out
end
local function SameCourseCardLayout(a,b)
    if not a or #a~=#b then return false end
    for i,e in ipairs(a) do
        local f=b[i]
        if e.course~=f.course or e.category~=f.category or e.folder~=f.folder then return false end
    end
    return true
end

local function HandleStyleChange()
	if Locked or Phase ~= "list" then return false end
	-- 同時押しの判定はここでは行わない(Scripts/05 Shortcut.lua の StyleToggle が成立したときだけ呼ばれる)

	local style = GAMESTATE:GetCurrentStyle()
	if not style then return false end
	local cur = style:GetName()
	if cur == "versus" then return false end
	if cfg.Embedded and cfg.OnStyle and SELECTION_STYLE_ENABLE ~= false then
		local entry = Courses[Cur]
		cfg.OnStyle({ FocusCategory = entry and entry.category, FocusFolder = entry and entry.folder,
			ColumnPhase = categoryPhase, OpenGroup = openGroup, CardLayout = CourseCardLayout() })
		return true
	end

	local target = (cur == "double") and "single" or "double"
	Trace("[" .. LOG_TAG .. "] style change: " .. cur .. " -> " .. target)
	pressed = {}
	setenv("ForceStyle", target)
	if cfg.Embedded then
		CUSTOM_SONG_CATEGORY = SELF_ITEM
		PENDING_CATEGORY = nil -- スタイル再入場はボタン操作ではなく現在コースの復元
	end
	SCREENMAN:SetNewScreen(SCREEN_NAME)
	return true
end

local DIFF_DECIDE_SECONDS = 1.0 -- OK/PLEASE WAIT を見せてから遷移するまで(TwoPartDiff の outdelay と同値)
-- HOLD : 難易度パネルの決定は選曲画面(TwoPartDiff の START_LOCK)と同じ作法(2026-09-23)。
--   Start の FirstPress … その人の OK を出す(決定)。まだ進まない
--   Release(短押し)  … 参加者全員が決定済みならプレイへ(DiffGo)
--   Repeat(長押し)   … START_HOLD_TIME 以上押し続けたら、その人の決定を取り消してオプションを積む
--   決定済みの人がもう一度押した(VERSUS で相手待ち)… 同じくオプションを積む(TwoPartDiff の repress と同じ)
-- コース一覧(list)は従来どおり押した瞬間に難易度パネルへ(選曲画面のホイールと同じ)。
-- WHEEL_HOLD(2026-10-07 ユーザー指定): list で押した Start を離さずに START_HOLD_TIME 押し続けたら、
--   そのコースで決定扱い(難易度パネル)→ オプション → 閉じたら難易度パネル(選曲画面のホイールと同じ)。
--   旧仕様「list の押しっぱなしは長押しに数えない」は撤回した。カテゴリの上では何もしない(並び替え / 画面遷移だけ)。
local START_HOLD_TIME = 0.5      -- TwoPartDiff と同値
local WHEEL_HOLD_OPTIONS = true
local ListStartPress = nil       -- { pn, t } list で Start を押した(EnterDiffPhase が長押しの起点にする)
-- メニュータイマー。エンジンの残り秒数は Lua から読めなかった(実機ログで確認)ので、
-- metrics の秒数を読んで自前で計測する。表示はエンジンのタイマーがそのまま出す。
-- MenuTimer 設定が OFF のときは 0 にして何もしない。
local TIMER_SECONDS = 0
pcall(function()
	if PREFSMAN:GetPreference("MenuTimer") then
		TIMER_SECONDS = tonumber(THEME:GetMetric(SCREEN_NAME, "TimerSeconds")) or 0
	end
end)
local OPTIONS_POLL_SECONDS = 0.1 -- オプションが閉じたかを見に行く間隔
local TIMER_POLL_SECONDS   = 0.1 -- MENU_TIMER : エンジンのタイマーの残りを読む間隔

-- 効果音・BGM は通常の選曲画面と同じものを使う。
--   ホイール移動 … ScreenSelectMusic decorations/InputHandler.lua と同じ _MusicWheel change
--                   (metrics の "MusicWheel change" は _silent なので別物)
--   BGM          … 選曲画面と同じ判断(Scripts/07 Galaxy.lua の SelectMusicBGMPath():
--                   GALAXY / 通常 _systembgm2 (loop) / STREAM MODE なら nil = 鳴らさない)。
--                   IMPORTANT: "ScreenSelectMusic music (loop)" の redir は 2026-09-10 から
--                   常に _silent(エンジンの選曲 BGM を無音に固定)なので、そこから引かない。
-- 2026-10-30: 鳴らすたびにファイルを読み直さないよう、読み込み済みの ActorSound(t の WheelSound)で鳴らす。
--   ファイル直下の local はちょうど 200 個なので、増やさずテーブルに持つ
local WHEEL_SOUND = { path = THEME:GetPathS("", "_MusicWheel change"), actor = nil }
local function CourseBgmPath()
	if type(SelectMusicBGMPath) == "function" then
		local ok, p = pcall(SelectMusicBGMPath)
		if ok then
			if p == nil or p == "" then return nil end
			return p
		end
	end
	if type(StreamingMode) == "function" and StreamingMode() then return nil end
	return THEME:GetPathS("", "_systembgm2 (loop)")
end

-- 添字を一覧の範囲内に丸める(端でループ)
local function Wrap(i)
	local n = #Courses
	if n == 0 then return 1 end
	while i > n do i = i - n end
	while i < 1 do i = i + n end
	return i
end

-- ---------------- 行の位置 ----------------
-- 項目ごとに高さが違うため、隣り合う項目の中心間の距離は「両者の高さの平均」。
-- 中心(Cur)から順に積み上げて、各行の縦位置を出す。
local function EntryHeight(e)
	if e ~= nil and (e.category or e.folder ~= nil) then return CATEGORY_STEP_Y end
	return ITEM_SPACING_Y
end

local function StepDistance(a, b)
	local ea, eb = Courses[a], Courses[b]
	local gap = cfg.GroupFolders and ea and eb and ((ea.category ~= nil) ~= (eb.category ~= nil))
		and CATEGORY_GAP_Y or 0
	return (EntryHeight(ea) + EntryHeight(eb)) / 2 + gap
end

local function CategoryRight(offset)
	local e = Courses[Wrap(Cur + offset)]
	local ordinal = e.catIndex
	if hasCourseEntries then
		if ordinal > selfCategoryIndex then ordinal = ordinal - categoryCount end
	else
		ordinal = ordinal + math.floor((Cur + offset - 1) / #Courses) * categoryCount
	end
	return (ordinal + categoryPhase) % 2 == 1
end

-- 中心から offset 個ぶん離れた行の縦位置
local function RowOffsetY(offset)
	if #Courses == 0 then return offset * ITEM_SPACING_Y end
	local y, i = 0, Cur
	local step = (offset >= 0) and 1 or -1
	for _ = 1, math.abs(offset) do
		local j = Wrap(i + step)
		y = y + step * StepDistance(i, j)
		i = j
	end
	return y
end

-- 斜めのレールに乗せるための横位置(縦と同じ比率で動かす)
local function RailX(y)
	if cfg.Embedded then return y * 30 / 105 end
	return y * ITEM_SPACING_X / ITEM_SPACING_Y
end

local function RowOnScreen(y)
	return math.abs(y) <= ROW_CULL_Y
end

-- 直前の移動で実際に動いた距離。スクロール演出が読む。
local ScrollDist = ITEM_SPACING_Y

-- ---------------- GAMESTATE 同期 ----------------
-- ScreenSelectCourse の overlay 群(info / diff / CourseContentsList)は
-- GAMESTATE:GetCurrentCourse() / GetCurrentTrail() を読んで描画する。
-- 段位画面は自前リストでカーソルをローカル変数 Cur で持つため、
-- そのままでは既存の意匠を流用できない。
-- カーソルが動くたびに GAMESTATE を選択中のコースへ合わせ、
-- 各 overlay が反応するメッセージを送出しておく。
local function SyncGameState()
	if #Courses == 0 then return end
	local e = Courses[Cur]
	-- カテゴリ項目はコースを持たない。触ると nil 参照になる。
	if e == nil or e.category or e.folder ~= nil then return end
	if cfg.GroupFolders then setenv("sMode", IsDanCourseObject(e.course) and "Dan" or "Extended") end

	GAMESTATE:SetCurrentCourse(e.course)
	for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
		pcall(function() GAMESTATE:SetCurrentTrail(pn, e.trail) end)
	end

	-- エンジンが同名メッセージを送るかはこの環境で未確認のため明示的に送る。
	-- 二重送出になっても Set 系は GAMESTATE を読み直すだけなので害は無い。
	MESSAGEMAN:Broadcast("CurrentCourseChanged")
	-- overlay/info.lua のコース名は CurrentSongChanged を待っている。
	MESSAGEMAN:Broadcast("CurrentSongChanged")
	for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
		MESSAGEMAN:Broadcast("CurrentTrail" .. ToEnumShortString(pn) .. "Changed")
	end

	Trace("[" .. LOG_TAG .. "] sync: " .. tostring(e.course:GetDisplayFullTitle()))
end

-- 画面のアクターが生成される前に GAMESTATE を確定させておく。
-- overlay/info.lua は GetCurrentCourse() を無条件に参照するため、
-- コース未設定のまま Set が走るとハードエラーで起動が止まる。
SyncGameState()

-- ---------------- 段位の禁止オプションを強制する ----------------
-- IMPORTANT: オプション画面(ScreenPlayerOptionsDan)は **任意表示** になったため、
-- 一度も開かなければ制限が当たらない。プロファイルに MIRROR や CUT が
-- 残っていると、そのまま段位認定で遊べてしまう。
-- そこでプレイへ移る直前に必ず当て直す。
--
-- 文字列は metrics.ini [ScreenOptionsMaster] の <行名>DanDefault と同一。
-- 行を増減したらここも合わせること。
--   TurnDanDefault   = "mod,no turn"     回転オフ
--   CutDanDefault    = "mod,no little"   タイミング別カットなし
--   FreezeDanDefault = "mod,no noholds"  フリーズあり
--   JumpDanDefault   = "mod,no nojumps"  同時踏みあり
--   ゲージ           = "bar,failimmediate"(Scripts/03 OptionRow.lua の OptionRowGauge)
local DAN_FORCED_MODS = "no turn,no little,no dizzyholds,no noholds,no nojumps,bar,failimmediate"   -- dizzyholds = CUT2 の目印

local function EnforceDanModifiers()
	if not (IsDanCourse and IsDanCourse()) then return end
	for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
		pcall(function() GAMESTATE:ApplyPreferredModifiers(pn, DAN_FORCED_MODS) end)
	end
	-- フレアはテーマ独自のグローバルなので別途落とす
	-- (ApplyPreferredModifiers はエンジンのゲージ種別しか変えない)。
	FlareMode = nil
	Trace("[" .. LOG_TAG .. "] dan mods forced: " .. DAN_FORCED_MODS)
end

-- ---------------- カテゴリにカーソルがあるときの空表示 ----------------
-- カテゴリ項目はコースを持たないので SyncGameState は何もしない。
-- そのままだと INFORMATION・難易度一覧・収録曲リスト・ターゲットスコアに
-- **直前に選んでいたコースの内容が残り続ける**(実機で指摘あり)。
-- 選曲画面は曲以外にカーソルがあると GetCurrentSong() が nil になって
-- 各パネルが自分で消えるが、こちらは GAMESTATE を触らない方針なので
-- 値ではなくこのメッセージで出し分ける。
--
-- IMPORTANT: GAMESTATE:SetCurrentCourse(nil) で消す手は使わない。
-- overlay/info.lua が GetCurrentCourse() を無条件参照しており、ハードエラーになる。
local function CategoryFocused()
	local e = Courses[Cur]
	return (e ~= nil and (e.category ~= nil or e.folder ~= nil))
end

local function BroadcastRowKind()
	if cfg.GroupFolders then COURSE_FOLDER_FOCUS = CategoryFocused() end
	MESSAGEMAN:Broadcast("CourseRowChanged", { Category = CategoryFocused() })
end

-- ---------------- スクロール ----------------
-- 行の位置は固定で中身だけ入れ替わるため、そのままだと瞬時に切り替わる。
-- 入れ替えた直後にホイール全体を 1 枠分ずらし、元の位置へ戻すことで
-- カードが流れて見えるようにする。
-- 所要時間は metrics.ini [MusicWheel] SwitchSeconds=0.15 に合わせている。
local SWITCH_SECONDS = 0.15

-- dir = +1 で次のコースへ。中身は 1 枠分うしろへ動くので、
-- 見かけを合わせるにはホイールを +1 枠ずらした位置から戻せばよい。
local function ScrollWheel(s, dir)
	s:finishtweening()
	local dy = dir * ScrollDist * WHEEL_ZOOM
	local centerY = SCREEN_CENTER_Y + (cfg.Embedded and 25 or 0)
	s:xy(SCREEN_CENTER_X + RailX(dy), centerY + dy)
	s:linear(SWITCH_SECONDS):xy(SCREEN_CENTER_X, centerY)
end

-- オプション画面を開いた理由。閉じたあとの行き先が変わる。
--   "start"  … 決定から開いた → 難易度選択へ進む
--   "select" … / キーから開いた → コース選択に戻るだけ
local OptionsFrom = "list"
-- ↔ ポップアップを開いたときのフェーズ。閉じたらここへ戻る。
local SortListFrom = "list"

-- カーソル移動の入口。表示更新とスクロール演出をまとめる。
-- 難易度まわりの実体は下で定義しているので前方宣言しておく。
-- Lua は宣言より前の local を参照できないため、これが無いと nil 呼び出しになる。
-- (下の定義側は local を付けずにこの変数へ代入している)
local BuildDiffList, ApplyDiffTrail
local function BroadcastGroup()
	if cfg.GroupFolders then MESSAGEMAN:Broadcast("CourseGroupChanged", { Dan = OPTION_LOCK }) end
end
local function ToggleGroup(self, name)
	if not cfg.GroupFolders or not groups[name] then return end
	if openGroup == name then openGroup = nil else openGroup = name end
	UpdateGroupMode()
	BuildCourseItems()
	for i, entry in ipairs(Courses) do if entry.folder == name then Cur = i break end end
	Trace(string.format("[CourseGroups] open=%s focus=%s dan=%s items=%d",
		tostring(openGroup), tostring(name), tostring(OPTION_LOCK), #Courses))
	SOUND:PlayOnce(THEME:GetPathS("MusicWheel", openGroup and "expand" or "collapse"))
	BroadcastGroup()
	BroadcastRowKind()
	BuildDiffList()
	self:playcommand("Redraw")
    CoursePrefetch.Quiet(CoursePrefetch.PREFETCH_AFTER_APPEAR)
	if openGroup then self:playcommand("GroupAppear") end
end
-- HOLD : 難易度パネルの Start(押す / 長押し / 離す)。実体は DiffDecide の後ろで定義する
local DiffStartPress, DiffStartRepeat, DiffStartRelease

local function Move(self, dir)
	if #Courses == 0 or Phase ~= "list" then return end
    local previousBatch=DDR_COURSE_FOCUS_BATCH
    DDR_COURSE_FOCUS_BATCH=true
    local moveOK,moveError=pcall(function()
	wheelShift=wheelShift+dir
	local prev = Cur
	Cur = Wrap(Cur + dir)
	-- 行の高さが項目ごとに違うので、見かけを合わせるには実際の距離が要る
	ScrollDist = StepDistance(prev, Cur)
	if WHEEL_SOUND.actor then WHEEL_SOUND.actor:play() else SOUND:PlayOnce(WHEEL_SOUND.path) end
	-- IMPORTANT: SyncGameState より先に流すこと。
	-- コースへ戻るときは「カテゴリではない」を先に伝えてから
	-- SyncGameState の CurrentTrail*Changed で中身を組み直させる。
	-- 逆順にすると、組み直したあとに表示が消される。
	BroadcastRowKind()
	SyncGameState()
	-- コースが変わったら難易度一覧も作り直す。
	-- 覚えている難易度が新しいコースにもあれば、それが選ばれる。
	BuildDiffList()
	ApplyDiffTrail()
    -- Target rows read the final course and both selected Trails once, now.
    MESSAGEMAN:Broadcast("CourseFocusChanged")
	self:playcommand("Redraw")
	self:playcommand(dir > 0 and "ScrollNext" or "ScrollPrev")
    CoursePrefetch.Quiet(CoursePrefetch.PREFETCH_AFTER_MOVE)
    end)
    DDR_COURSE_FOCUS_BATCH=previousBatch
    if not moveOK then error(moveError,0) end
end

-- MENU_TIMER : 先頭のコースの添字(カテゴリ以外)。無ければ nil
local function FirstCourseIndex()
	if cfg.GroupFolders and openGroup == nil and groupNames[1] then
		openGroup = groupNames[1]
		UpdateGroupMode(); BuildCourseItems(); BroadcastGroup()
	end
	for i, e in ipairs(Courses) do
		if e ~= nil and e.course then return i end
	end
	return nil
end

-- MENU_TIMER : カーソルを指定の項目へ飛ばす(スクロール演出なし)。時間切れでカテゴリの上にいたとき用。
-- IMPORTANT: BuildDiffList / ApplyDiffTrail は前方宣言の local なので、この関数はその宣言より後ろに置く。
local function JumpToCourse(self, idx)
	if #Courses == 0 then return end
	Cur = Wrap(idx)
	Trace("[" .. LOG_TAG .. "] menu timer: カテゴリの上なので先頭のコースへ " .. tostring(Cur))
	BroadcastRowKind()
	SyncGameState()
	BuildDiffList()
	ApplyDiffTrail()
	self:playcommand("Redraw")
    CoursePrefetch.Quiet(CoursePrefetch.PREFETCH_AFTER_MOVE)
end

-- ---------------- 入力 ----------------
-- TF_Wheels と同じ方式。押されたボタン名の Command を playcommand する。
-- SHORTCUT : 成立した操作を実行する。消費したら true。
local DiffMove
local function HandleShortcut(self, action, pn)
    if action=="DifficultyEasier" or action=="DifficultyHarder" then
        if DiffMove then DiffMove(self,action=="DifficultyEasier" and -1 or 1,pn) end
        return true
    end
	if action == "TargetUp" or action == "TargetDown" then
		if not ShortcutScoresPaneOpen(pn) then return false end
		MESSAGEMAN:Broadcast("SelectionTargetMove", { PlayerNumber = pn, Direction = action == "TargetUp" and 1 or -1 })
		return true
	end
	if action == "StyleToggle" then return HandleStyleChange() end
	if action == "OptionsPopup" then
		if Locked or (Phase ~= "list" and Phase ~= "diff") then return false end
		-- 表示するだけでは決定音を鳴らさない。確定で閉じる音はオプション画面側。
		self:playcommand("OpenOptions")
		return true
	end
	if action == "PaneDetail" or action == "PaneScores" or action == "PaneNoPane" then
		-- 以前は metrics の Code。受け側(TargetScore の CodeMessageCommand)は同じ名前で動く。
		local code = (action == "PaneDetail") and "OpenPanes1" or (action == "PaneScores") and "OpenPanes3" or "ClosePanes"
		MESSAGEMAN:Broadcast("Code", { Name = code, PlayerNumber = pn })
		return true
	end
	if action == "CategoryPopup" then
		self:playcommand("OpenSortList")
		return true
	end
	return false
end

local function InputHandler(self)
	return function(event)
		if not embeddedActive or SELECTION_LAYOUT_BUSY then return false end
		local pn = event.PlayerNumber
		-- Unjoined sides still emit mapped inputs. Keep them out of navigation and held-key state.
		if pn and not GAMESTATE:IsHumanPlayer(pn) then return false end
		local t = ToEnumShortString(event.type)
		-- SHORTCUT : テーマ独自の操作(Scripts/05 Shortcut.lua)。
		-- 未割当キーは PlayerNumber 無しで届くので、下の PlayerNumber 判定より先に見る。
		-- pressed(同時押しの既定用)はゲームボタンがあるときだけ先に更新しておく。
		local gbName = event.GameButton
		if type(ShortcutUpdatePressed) == "function" then ShortcutUpdatePressed(pressed, event)
		elseif gbName and gbName ~= "" then pressed[gbName] = event.type ~= "InputEventType_Release" and true or nil end
		if event.PlayerNumber then
			local held = pressedByPlayer[event.PlayerNumber] or {}
			pressedByPlayer[event.PlayerNumber] = held
			if type(ShortcutUpdatePressed) == "function" then ShortcutUpdatePressed(held, event)
			elseif gbName and gbName ~= "" then held[gbName] = event.type ~= "InputEventType_Release" and true or nil end
		end
		if t == "FirstPress" and not Locked and (Phase == "list" or Phase == "diff") then
			local held = event.PlayerNumber and pressedByPlayer[event.PlayerNumber] or nil
			local action, spn = ShortcutFind(SHORTCUTS, event, held, false)
			if action then PendingNav = nil end
			if action and HandleShortcut(self, action, spn) then return true end
		end
		if not event.PlayerNumber then return end
		if Locked or Phase == "options" then return end
		self.pn = event.PlayerNumber
		-- フットパネルは GameButton が空で届くので、event.button(ゲームボタン名)から割り出す。
		local btn = event.GameButton
		if btn == nil or btn == "" then
			local dev
			pcall(function() dev = tostring(event.DeviceInput.button) end)
			local gb = event.button
			btn = (type(gb) == "string" and FOOT_BUTTONS[gb]) and gb or (dev and DEVICE_TO_BUTTON[dev])
			if not btn then return end

			-- 同じ踏み込みの二重受信を捨てる(デバイスボタン単位。P1 と P2 は別デバイスボタンなので混ざらない)
			local now = GetTimeSinceStart()
			local key = dev or (tostring(event.PlayerNumber) .. btn)
			if key == lastDevice and (now - lastDeviceTime) < DEDUPE_SECONDS then return end
			lastDevice, lastDeviceTime = key, now
			if t == "FirstPress" then
				Trace("[" .. LOG_TAG .. "] foot " .. btn .. " pn=" .. tostring(event.PlayerNumber)
					.. " dev=" .. tostring(dev) .. " phase=" .. tostring(Phase))
			end
		end

		-- STYLE_CHANGE : ホイール操作より先に同時押しを見る。
		if t == "Release" then
			pressed[btn] = nil
			-- HOLD : 難易度パネルで Start を離した(短押しなら決定を確定する)
			if btn == "Start" and Phase == "diff" then DiffStartRelease(self, event.PlayerNumber) end
			return
		end
		pressed[btn] = true
		-- (スタイル切替は上のショートカット判定で行う)
		if cfg.GroupFolders and Phase == "list" then
			local nav = btn == "MenuUp" or btn == "MenuDown" or btn == "MenuLeft" or btn == "MenuRight"
			local opposite = PendingNav and PendingNav.pn == event.PlayerNumber and
				((btn == "MenuUp" and PendingNav.btn == "MenuDown") or (btn == "MenuDown" and PendingNav.btn == "MenuUp"))
			if t == "FirstPress" and opposite and GetTimeSinceStart() <= PendingNav.due then
				PendingNav = nil; self:playcommand("CloseCourseFolder"); return true
			end
			local held = pressedByPlayer[event.PlayerNumber] or {}
			if (btn == "MenuUp" and held.MenuDown) or (btn == "MenuDown" and held.MenuUp) then
				PendingNav = nil
				if t == "FirstPress" then self:playcommand("CloseCourseFolder") end
				return true
			end
			if nav then
				if PendingNav then FlushNavigation(self); if t == "Repeat" then return true end end
				if t == "FirstPress" then PendingNav = { btn=btn, pn=event.PlayerNumber, due=GetTimeSinceStart()+NAV_CHORD_SECONDS }
				elseif t == "Repeat" then self:playcommand(btn) end
				return true
			end
			FlushNavigation(self)
		end

		-- HOLD : 難易度パネルの Start は押す / 長押しを分けて扱う(TwoPartDiff と同じ)
		if btn == "Start" and Phase == "diff" then
			if t == "FirstPress" then
				DiffStartPress(self, event.PlayerNumber)
			elseif t == "Repeat" then
				DiffStartRepeat(self, event.PlayerNumber)
			end
			return
		end

		-- 難易度選択中は Repeat を捨てる。フットパネルのダブルタップ判定が
		-- 長押しのリピートで誤作動するため。
		if t == "FirstPress" or (t == "Repeat" and Phase ~= "diff") then
			if btn == "Start" and t == "FirstPress" and Phase == "list" then
				ListStartPress = { pn = event.PlayerNumber, t = GetTimeSinceStart() }
			end
			self:playcommand(btn)
		end
	end
end

-- ---------------- 行アクター(カード) ----------------
-- Graphics\MusicWheelItem Course NormalPart\default.lua の構成を、
-- 自前リストから駆動できる形に置き換えたもの。
-- あちらはエンジンが SetMessage で params を渡すが、こちらは
-- Courses/Cur を直接読むため Redraw で描き替える。
-- Compile each card module once, then execute it for a fresh per-player definition.
local courseGradeFactory=assert(loadfile(THEME:GetPathG("MusicWheelItem", "Course NormalPart/grade.lua")))
local courseDiffFactory=assert(loadfile(THEME:GetPathG("MusicWheelItem", "Course NormalPart/diff.lua")))
local function Row(i)
	local offset = i - CENTER_ROW
	local function UpdateOffset() offset=((i-1-wheelShift)%VISIBLE_ROWS)+1-CENTER_ROW end
	local bannerZoomX, bannerZoomY

	-- この行がいま表示すべき項目(一覧が空なら nil)
	local function RawEntry()
		UpdateOffset()
		if #Courses == 0 then return nil end
		return Courses[Wrap(Cur + offset)]
	end

	-- コースの項目(カテゴリなら nil)。既存の描画はすべてこちらを見る。
	local function Entry()
		local e = RawEntry()
		if e ~= nil and (e.category or e.folder ~= nil) then return nil end
		return e
	end

	-- カテゴリの項目(コースなら nil)
	local function CatEntry()
		local e = RawEntry()
		if e ~= nil and e.category then return e end
		return nil
	end

	local card = Def.ActorFrame{
		-- フォルダ展開は新しく出たコースカードだけ。既存ワイドバーは光らせない。
		CourseFolderPrepareCommand = function(s)
            if Entry() and RowOnScreen(RowOffsetY(offset)) then s:playcommand("CoursePrepareAppear") end
        end,
        CourseFolderAppearCommand = function(s)
			if Entry() and RowOnScreen(RowOffsetY(offset)) then s:playcommand("CourseAppear") end
		end,
		InitCommand = function(s)
			s:xy(offset * ITEM_SPACING_X, offset * ITEM_SPACING_Y)
			s:z(1 - math.abs(offset))
		end,
		RedrawCommand = function(s)
			UpdateOffset()
			local y = RowOffsetY(offset)
			s:xy(RailX(y), y):z(1-math.abs(offset))
			s:zoom(offset == 0 and FOCUS_ZOOM or 1)
			s:visible(Entry() ~= nil and RowOnScreen(y))
		end,

		-- バナー(カード枠より先に描く)
		Def.Banner{
            CoursePrepareAppearCommand=function(s) s:stoptweening():diffusealpha(0) end,
            CourseAppearCommand=function(s)
                bannerZoomX, bannerZoomY = bannerZoomX or s:GetZoomX(), bannerZoomY or s:GetZoomY()
                s:stoptweening():diffusealpha(0):zoomx(bannerZoomX*OPEN_ZOOM_FROM):zoomy(bannerZoomY*OPEN_ZOOM_FROM)
                    :sleep(OPEN_ZOOM_HOLD+FRAME_FOLLOW_DELAY+OPEN_ZOOM_SECONDS):diffusealpha(1)
                    :linear(BANNER_POP_SECONDS):zoomx(bannerZoomX):zoomy(bannerZoomY)
            end,
			InitCommand = function(s) s:xy(-3, -23):scaletoclipped(BANNER_W, BANNER_H) end,
			RedrawCommand = function(s)
                s:stoptweening():diffusealpha(1)
                if bannerZoomX then s:zoomx(bannerZoomX):zoomy(bannerZoomY) end
				-- 行数を増やしたので、画面外の行ではバナーを読み込まない
				local e = Entry()
				if e and RowOnScreen(RowOffsetY(offset)) then
					s:visible(true)
					if s.boundCourse~=e.course then LoadCourseBanner(s,e.course);s.boundCourse=e.course end
                    bannerZoomX,bannerZoomY=s:GetZoomX(),s:GetZoomY()
				else
					s:visible(false)
				end
			end,
			-- 停止中の先読み(画面外の行)。可視・位置は Redraw に任せる。
			CoursePrefetchCommand = function(s, p)
				if p.Role ~= "main" then return end
				UpdateOffset()
				local e = Entry()
				if offset ~= p.Offset or not e or s.boundCourse == e.course then return end
				LoadCourseBanner(s, e.course); s.boundCourse = e.course
				CoursePrefetch.prefetchDid = true
			end,
		},
		-- カード枠
		Def.Sprite{
			Texture = THEME:GetPathG("MusicWheelItem", "Course NormalPart/"..Model().."card"),
			InitCommand = function(s) s:zoom(CARD_ZOOM) end,
            CoursePrepareAppearCommand=function(s) s:stoptweening():zoom(CARD_ZOOM*OPEN_ZOOM_FROM) end,
            CourseAppearCommand=function(s)
                s:stoptweening():zoom(CARD_ZOOM*OPEN_ZOOM_FROM):sleep(OPEN_ZOOM_HOLD+FRAME_FOLLOW_DELAY)
                    :linear(OPEN_ZOOM_SECONDS):zoom(CARD_ZOOM)
            end,
		},
		-- 登場の白発光(card と同じ形の glow)。画面に入ったとき 1 回
		Def.Sprite{
			Texture = THEME:GetPathG("MusicWheelItem", "Course NormalPart/"..Model().."card"),
			InitCommand = function(s) s:zoom(CARD_ZOOM):diffusealpha(0):glow(1,1,1,0) end,
            CoursePrepareAppearCommand=function(s) s:stoptweening():zoom(CARD_ZOOM*OPEN_ZOOM_FROM):glow(1,1,1,1) end,
			CourseAppearCommand = function(s)
				CourseFlash(s, CARD_ZOOM, CARD_ZOOM, false)
			end,
		},
		HALO_ENABLE and Def.Sprite{
			Texture = THEME:GetPathG("", "MusicWheelItem/flash_course"),
			InitCommand = function(s) s:zoom(CARD_ZOOM):blend("BlendMode_Add"):diffusealpha(0) end,
            CoursePrepareAppearCommand=function(s) s:stoptweening():zoom(CARD_ZOOM*OPEN_ZOOM_FROM):diffusealpha(HALO_ALPHA) end,
			CourseAppearCommand = function(s)
				CourseFlash(s, CARD_ZOOM, CARD_ZOOM, true)
			end,
		} or Def.Actor{},

		-- 選択中だけ光る層
		Def.ActorFrame{
			InitCommand = function(s) s:visible(offset == 0) end,
			RedrawCommand=function(s) UpdateOffset();s:visible(offset==0) end,
			Def.Sprite{
				Texture = THEME:GetPathG("MusicWheelItem", "Course NormalPart/"..Model().."high"),
				InitCommand = function(s) s:zoom(CARD_ZOOM)
					s:diffuseramp():effectcolor1(color("1,1,1,0.2")):effectcolor2(color("1,1,1,1")):effectperiod(0.5)
				end,
			},
			Def.ActorFrame{
				InitCommand = function(s)
					s:diffuseramp():effectcolor1(color("1,1,1,0")):effectcolor2(color("1,1,1,1")):effectperiod(0.5)
				end,
				Def.Sprite{
					Texture = THEME:GetPathG("MusicWheelItem", "Course NormalPart/"..Model().."line"),
					InitCommand = function(s) s:zoom(CARD_ZOOM)
						s:thump(1):effectmagnitude(1.1, 1, 0):effectperiod(0.5)
					end,
				},
			},
		},

		-- コース名
		Def.BitmapText{
			Font = "_wheelnames 28px",
			InitCommand = function(s) s:y(103):zoom(1):maxwidth(260) end,
			RedrawCommand = function(s)
				local e = Entry()
				if e then
					s:settext(CourseDisplayName(e.course))
					s:strokecolor(color("0.15,0.15,0.0,0.9"))
				else
					s:settext(offset == 0 and ThemeLStr("CourseSelection", "EmptyDan") or "")
				end
			end,
		},
	}

	-- レベルバッジとグレード。コースホイール項目と同じ部品を使う。
	-- どちらもホイールから Set で渡された param.Course を保持し、
	-- 以後は GAMESTATE のメッセージで自分を更新する作りなので、
	-- 自前リストからは Redraw のたびに Set を送ってやればよい。
	-- 位置と zoom は Graphics/MusicWheelItem Course NormalPart/default.lua と同値。
	for _, pn in pairs(GAMESTATE:GetEnabledPlayers()) do
		-- IMPORTANT: 追加順がそのまま描画順(後に足したものが上)。
		-- **難易度バッヂはクリアランプより上**でなければならないので、
		-- grade を先、diff を後に足す。逆にするとランプがバッヂに被る。
		card[#card+1] = courseGradeFactory(pn)..{
			InitCommand = function(s) s:xy(3, -20):zoom(1.65) end,
			RedrawCommand = function(s)
				local e = Entry()
				if e and s.boundCourse~=e.course then s:playcommand("Set", { Course = e.course });s.boundCourse=e.course end
			end,
		}

		card[#card+1] = courseDiffFactory(pn)..{
			InitCommand = function(s) s:xy(pn == PLAYER_1 and -485 or 485, -115):zoom(1.65) end,
			RedrawCommand = function(s)
				local e = Entry()
				if e and s.boundCourse~=e.course then s:playcommand("Set", { Course = e.course });s.boundCourse=e.course end
			end,
		}
	end

	-- 左右のカーソル矢印(選択中のみ)
	for k = 1, 2 do
		card[#card+1] = Def.Sprite{
			Texture = THEME:GetPathG("", "_shared/"..Model().."cursor"),
			InitCommand = function(s)
				s:x(k == 1 and -CURSOR_X or CURSOR_X):zoom(1.85):rotationy(k == 2 and 180 or 0)
				s:visible(offset == 0)
			end,
			RedrawCommand=function(s)
				UpdateOffset()
				local focus=offset==0
				s:visible(focus)
				if s.rowFocus~=focus then
					s:stopeffect();s.rowFocus=focus
					if focus then
					s:bounce():effectmagnitude(k == 1 and 12 or -12, 0, 0):effectperiod(1)
					end
				end
			end,
		}
	end

	-- CategoryStyle が読めなかったらカードだけ返す(画面を無反応にしない)。
	-- Texture() / Label() はテーブル構築時に評価されるので、組み立てる前に判定する。
	if CS == nil then return card end

	-- CATEGORY : カテゴリ項目のボタン。絵と数値は選曲ホイールと共通
	-- (Graphics/MusicWheelItem/CategoryStyle.lua)。
	-- コースカードとは排他で、どちらか一方だけが見える。
	local cat = Def.ActorFrame{
        CourseOptionsVisualReturnMessageCommand=function(s)
            if embeddedActive and (Phase=="list" or (Phase=="options" and OptionsFrom=="list")) then SelectionOptionsCategoryReturn(s) end
        end,
		InitCommand = function(s)
			s:xy(offset * ITEM_SPACING_X, offset * ITEM_SPACING_Y)
			s:z(1 - math.abs(offset))
			s:visible(false)
		end,
		RedrawCommand = function(s)
			local e = CatEntry()
			local y = RowOffsetY(offset)
			s:visible(e ~= nil and RowOnScreen(y))
			if e ~= nil then
				-- 一覧で分断された列も、周回の継ぎ目では詰めて左右交互にする。
				local side = CategoryRight(offset) and 1 or -1
				s:xy(RailX(y) + side * CS.COLUMN_X, y):z(1-math.abs(offset))
			end
		end,

		Def.ActorFrame{
			InitCommand = function(s) s:y(CS.BUTTON_Y):zoom(CS.BUTTON_ZOOM) end,
			Def.Sprite{ Texture = CS.Texture("normal") },
			Def.Sprite{
				Texture = CS.Texture("selected"),
				InitCommand = function(s) s:zoom(offset == 0 and 1 or 0) end,
				-- CATEGORY : カーソルが乗っているとき **と、この画面自身の項目**に色を付ける
				-- (Gold なら水色 / White なら黄色 = selected の絵そのもの)。
				-- 光りもの(下の Highlights)とカーソル矢印は offset == 0 のときだけなので、
				-- 「開いているだけ」と「カーソルが乗っている」は見分けが付く。
				RedrawCommand = function(s)
					local e = CatEntry()
					s:zoom((offset == 0 or (e ~= nil and e.isSelf)) and 1 or 0)
				end,
			},
		},

		-- 選択中だけ光る層
		Def.ActorFrame{
			InitCommand = function(s) s:visible(offset == 0):zoom(CS.HIGH_ZOOM):y(CS.HIGH_Y) end,
			RedrawCommand=function(s) UpdateOffset();s:visible(offset==0) end,
			Def.Sprite{
				Texture = CS.Texture("high"),
				InitCommand = function(s)
					s:diffuseramp():effectcolor1(color("1,1,1,0.2")):effectcolor2(color("1,1,1,1")):effectperiod(0.5)
				end,
			},
			Def.ActorFrame{
				InitCommand = function(s)
					s:diffuseramp():effectcolor1(color("1,1,1,0")):effectcolor2(color("1,1,1,1")):effectperiod(0.5)
				end,
				Def.Sprite{
					Texture = CS.Texture("line"),
					InitCommand = function(s) s:thump(1):effectmagnitude(1.1, 1, 0):effectperiod(0.5) end,
				},
			},
		},

		LoadFont((CS.DisplayFont and CS.DisplayFont()) or CS.FONT)..{
			InitCommand = function(s) s:zoom(CS.TEXT_ZOOM):maxwidth(CS.TEXT_MAXWIDTH) end,
			RedrawCommand = function(s)
				local e = CatEntry()
				-- ロゴを出すカテゴリ(DDR SELECTION)では文字を出さない
				if e ~= nil and CatLogoPath(e.category) then s:settext("") return end
				if e ~= nil then s:settext((CS.DisplayLabel or CS.Label)(e.category)) end
				-- 背景が色付き(カーソル中 / この画面自身)のときは黒文字
				local on = (offset == 0) or (e ~= nil and e.isSelf)
				s:diffuse(on and Color("Black") or Color("White"))
			end,
		},
	}

	-- 文字の代わりのロゴ(2026-09-20 ユーザー指定)。**ボタンより少し大きく描いてはみ出させる**。
	-- 大きさ・位置は CategoryStyle.lua の LOGO_W / LOGO_Y。
	-- IMPORTANT: 矢印と同じく **cat へ直に足す**(入れ子にしない = Redraw が確実に届く)。
	for _, g in ipairs(CAT_LOGOS) do
		cat[#cat + 1] = Def.Sprite{
			Texture = g.path,
			InitCommand = function(s)
				s:y(CS.LOGO_Y or -8):visible(false)
				local w = s:GetWidth()
				if w and w > 0 then s:zoom((CS.LOGO_W or 546) / w) end
			end,
			RedrawCommand = function(s)
				local e = CatEntry()
				s:visible(e ~= nil and e.category == g.name)
			end,
		}
	end

	-- 左右のカーソル矢印(選択中のみ)
	for k = 1, 2 do
		cat[#cat + 1] = Def.Sprite{
			Texture = THEME:GetPathG("", "_shared/"..Model().."cursor"),
			InitCommand = function(s)
				s:x(k == 1 and -CS.CURSOR_X or CS.CURSOR_X)
				s:zoom(CS.CURSOR_ZOOM):rotationy(k == 2 and 180 or 0)
				s:visible(offset == 0)
			end,
			RedrawCommand=function(s)
				UpdateOffset()
				local focus=offset==0
				s:visible(focus)
				if s.rowFocus~=focus then
					s:stopeffect();s.rowFocus=focus
					if focus then
					s:bounce():effectmagnitude(k == 1 and CS.CURSOR_MAG or -CS.CURSOR_MAG, 0, 0)
					s:effectperiod(CS.CURSOR_PERIOD)
					end
				end
			end,
		}
	end

	local folder = Def.Actor{}
	if cfg.GroupFolders then folder = Def.ActorFrame{
		RedrawCommand = function(s)
			local e = RawEntry()
			local y = RowOffsetY(offset)
			s:visible(e ~= nil and e.folder ~= nil and RowOnScreen(y))
			s:xy(RailX(y), y)
			if not e or e.folder == nil then return end
			local opened = openGroup == e.folder
			local p = { Index = Cur + offset, HasFocus = offset == 0, Text = CourseGroupDisplayName(e.folder),
				CustomSongCategory = "Course", CourseFolder = true }
			local previousSetting = LEVEL_WHEEL_SETTING
			LEVEL_WHEEL_SETTING = true
			for _, childName in ipairs({"Closed", "Opened"}) do
				local child = s:GetChild(childName)
				child:visible((childName == "Opened") == opened)
				if (childName == "Opened") == opened then
					child:playcommand("Set", p); child:playcommand("SetMessage", p)
				end
			end
			LEVEL_WHEEL_SETTING = previousSetting
		end,
		CourseAppearCommand = function(s)
			local e = RawEntry()
			if not cfg.StyleCardLayout and e and e.folder ~= nil then s:playcommand("WheelFlash") end
		end,
		loadfile(THEME:GetPathG("", "MusicWheelItem SectionCollapsed NormalPart.lua"))() .. { Name = "Closed" },
		loadfile(THEME:GetPathG("", "MusicWheelItem SectionExpanded NormalPart.lua"))() .. { Name = "Opened" },
	} end
	return Def.ActorFrame{ card, cat, cfg.GroupFolders and folder or Def.Actor{} }
end

-- ---------------- キャンセル ----------------
-- ScreenSelectCourse decorations/default.lua と同じ作法に揃える。
-- あちらは SetPrevScreenName + PlayMode_Regular + Cancel() で
-- 選曲画面へ正常に戻れている(実機確認済み)。
-- SetNextScreenName + StartTransitioningScreen は「前進」扱いのため
-- キャンセル経路としては同等ではない。
--
-- コースが GAMESTATE に残ること自体は問題ではない。
-- コース選択画面もスクロール中に CurrentCourse をセットしているが、
-- Cancel() で正常に戻れている。
local function CancelToPrev(reason)
	if Locked then return end
	Locked = true

	GAMESTATE:SetCurrentPlayMode("PlayMode_Regular")

	-- どの入力経路で発火したか、解除後の状態と併せて記録する。
	local function Safe(f) local ok, v = pcall(f); return ok and tostring(v) or "?" end
	-- prev= はテーマが指定した戻り先、top= は今のトップ画面。
	-- 積まれた画面から SetNewScreen で来た場合、Cancel() は指定を無視して
	-- 下の画面へポップするため、ログでどちらが起きたか切り分けられるようにする。
	Trace(string.format(
		"[" .. LOG_TAG .. "] cancel(%s): prev=%s top=%s playmode=%s hasCourse=%s IsCourseMode=%s",
		reason,
		tostring(PREV_SCREEN),
		Safe(function() return SCREENMAN:GetTopScreen():GetName() end),
		Safe(function() return GAMESTATE:GetPlayMode() end),
		Safe(function() return GAMESTATE:GetCurrentCourse() ~= nil end),
		Safe(function() return GAMESTATE:IsCourseMode() end)))

	SCREENMAN:GetTopScreen():Cancel()
end

-- ---------------- 難易度の状態 ----------------
-- DiffList    … 表示順に並べた { diff=難易度, trail=Trail, slot=1..n }。両プレイヤーで共有
--               (VERSUS でも StepsType は同じなので Trail の集合は同一)。
-- DiffSel     … DiffList 上の選択位置。プレイヤー別(DiffSel[pn])
-- DiffDecided … 難易度を決定済みか。プレイヤー別(DiffDecided[pn])
-- 選曲画面の TwoPartDiff(selection[pn] / keyset[pn])と同じ持ち方。
local DiffList    = {}
local DiffSel     = {}
local DiffDecided = {}

-- 直前に選んだ難易度。コースを移動しても引き継ぐ(選曲画面と同じ考え方)。プレイヤー別。
local DiffPreferred = {}
-- 左の難易度一覧(ScreenSelectCourse overlay/diff.lua)がカテゴリの上でカーソルを出すために読む
COURSE_PREF_DIFF = DiffPreferred
-- 通常の選曲画面 ⇔ コース画面で難易度を引き継ぐ(2026-10-04)。
-- 入るときは GAMESTATE の PreferredDifficulty から始め、変えたら書き戻す。
-- 書き戻すときは CurrentSteps も空にする(選曲画面へ戻ったとき、エンジンが残った譜面ではなく
-- PreferredDifficulty で選ぶように。→ ScreenSelectMusic overlay/Difficulty/default.lua)。
local DIFF_SHARE_WITH_MUSIC = true
local function SharePreferred(pn, d)
	if not DIFF_SHARE_WITH_MUSIC or DIFF_MODE ~= "select" or d == nil then return end
	pcall(function() GAMESTATE:SetPreferredDifficulty(pn, d) end)
	pcall(function() GAMESTATE:SetCurrentSteps(pn, nil) end)
end
if DIFF_SHARE_WITH_MUSIC and DIFF_MODE == "select" then
	for _, p in ipairs(GAMESTATE:GetHumanPlayers()) do
		local ok, d = pcall(function() return GAMESTATE:GetPreferredDifficulty(p) end)
		if ok and d ~= nil then DiffPreferred[p] = tostring(d) end
	end
end

-- pn が省略されたときの補完(self.pn が無い経路 = メニュータイマー等)
local function DiffPn(pn)
	if pn ~= nil then return pn end
	local ok, m = pcall(function() return GAMESTATE:GetMasterPlayerNumber() end)
	if ok and m ~= nil then return m end
	return PLAYER_1
end

local function IsHumanPlayer(pn)
	for _, p in ipairs(GAMESTATE:GetHumanPlayers()) do
		if p == pn then return true end
	end
	return false
end

-- 参加者全員が難易度を決定済みか
local function AllDiffDecided()
	for _, p in ipairs(GAMESTATE:GetHumanPlayers()) do
		if not DiffDecided[p] then return false end
	end
	return true
end

local function DiffMeterOf(entry)
	if not entry or not entry.trail then return 0 end
	if type(CourseTrailMaxMeter) == "function" then
		return CourseTrailMaxMeter(entry.trail)
	end
	local m = 0
	pcall(function() m = entry.trail:GetMeter() end)
	return m
end

local function DiffEntryOf(diff)
	for _, x in ipairs(DiffList) do
		if x.diff == diff then return x end
	end
	return nil
end

local function DiffSelectedEntry(pn)
	return DiffList[DiffSel[DiffPn(pn)] or 1]
end

local function DiffSelectedDiff(pn)
	local x = DiffSelectedEntry(pn)
	return x and x.diff
end

local function DiffSelectedSlot(pn)
	local x = DiffSelectedEntry(pn)
	return x and x.slot or 1
end

local function DiffSelectedTrail(pn)
	local x = DiffSelectedEntry(pn)
	return x and x.trail
end

-- 選択中の難易度を GAMESTATE に反映する。
-- 左の難易度パネルや収録曲リストはこれで追従する。
-- pn を渡すとそのプレイヤーだけ、省略すると参加者全員(従来の呼び出し)。
function ApplyDiffTrail(pn)
	if pn == nil then
		for _, p in ipairs(GAMESTATE:GetHumanPlayers()) do ApplyDiffTrail(p) end
		return
	end
	local trail = DiffSelectedTrail(pn)
	if not trail then return end
	pcall(function() GAMESTATE:SetCurrentTrail(pn, trail) end)
	MESSAGEMAN:Broadcast("CurrentTrail" .. ToEnumShortString(pn) .. "Changed")
end

-- 選択中コースの難易度一覧を作る。
-- 段位(fixed)は CHALLENGE 1 枚だけ。実際に遊ぶ Trail は .crs 記載どおりのもの。
function BuildDiffList()
	DiffList, DiffSel = {}, {}
	local players = GAMESTATE:GetHumanPlayers()
	for _, p in ipairs(players) do DiffSel[p] = 1 end

	local e = Courses[Cur]
	if not e or e.category or e.folder ~= nil then return end

	if DIFF_MODE == "fixed" then
		DiffList[1] = { diff = "Difficulty_Challenge", trail = e.trail, slot = 1 }
		return
	end

	local style = GAMESTATE:GetCurrentStyle()
	if not style then return end
	local st = style:GetStepsType()

	local byDiff = {}
	pcall(function()
		if type(CourseDisplayTrails) == "function" then byDiff = CourseDisplayTrails(e.course, st)
		else for _, tr in ipairs(CourseAllTrails(e.course)) do
			if tr:GetStepsType() == st then byDiff[tr:GetDifficulty()] = tr end
		end end
	end)

	-- コースの既定 Trail(e.trail)の位置。覚えている難易度が無いプレイヤーはここに乗る
	local defaultSel = 1
	for _, d in ipairs(DIFF_ORDER) do
		if byDiff[d] then
			DiffList[#DiffList+1] = { diff = d, trail = byDiff[d], slot = #DiffList + 1 }
			if byDiff[d] == e.trail then defaultSel = #DiffList end
		end
	end

	-- 1 つも取れなければ、リスト構築時に選んだ Trail で 1 枚だけ出す
	if #DiffList == 0 then
		local d = type(CourseTrailDisplayDifficulty) == "function" and CourseTrailDisplayDifficulty(e.trail) or "Difficulty_Medium"
		DiffList[1] = { diff = d, trail = e.trail, slot = 1 }
		defaultSel = 1
	end

	-- プレイヤーごとに選択位置を決める。
	-- 直前に選んだ難易度がこのコースにもあれば、そちらを優先する。
	for _, p in ipairs(players) do
		DiffSel[p] = defaultSel
		if type(CourseCardTrail) == "function" then
			local _, diff = CourseCardTrail(e.course, p)
			for i, x in ipairs(DiffList) do if x.diff == diff then DiffSel[p] = i; break end end
		end
		if DiffPreferred[p] then
			for i, x in ipairs(DiffList) do
				if x.diff == DiffPreferred[p] then DiffSel[p] = i break end
			end
		end
	end
end

-- 難易度カーソルの移動。GAMESTATE も同時に更新するので、
-- 左の難易度パネルや収録曲リストもそのまま追従する。
-- 動かすのは pn(省略時は押したプレイヤー self.pn、それも無ければマスター)の分だけ。
-- VERSUS で相手の選択は動かさない。決定済みのプレイヤーは動かせない。
DiffMove = function(self, dir, pn)
	if DIFF_MODE ~= "select" then return end
	pn = DiffPn(pn or self.pn)
	if not IsHumanPlayer(pn) then return end
	if DiffDecided[pn] then return end
	-- カテゴリの上でも難易度を変えられる(選曲画面のフォルダの上と同じ。2026-10-04)。
	-- 覚えるだけで、コースに乗ったときに BuildDiffList がこの難易度で開く。
	if CATEGORY_DIFF_CHANGE and CategoryFocused() then
		local order = {}
		local dbl = false
		pcall(function() dbl = GAMESTATE:GetCurrentStyle():GetStyleType() == "StyleType_OnePlayerTwoSides" end)
		for _, d in ipairs(DIFF_ORDER) do
			if not (dbl and d == "Difficulty_Beginner") then order[#order + 1] = d end
		end
		local cur = DiffPreferred[pn]
		if cur == nil then
			pcall(function() local tr = GAMESTATE:GetCurrentTrail(pn) if tr then cur = tr:GetDifficulty() end end)
		end
		local idx = nil
		for i, d in ipairs(order) do if d == cur then idx = i break end end
		if idx == nil then idx = 1 for i, d in ipairs(order) do if d == "Difficulty_Medium" then idx = i end end end
		local ni = idx + dir
		if ni < 1 or ni > #order then return end
		DiffPreferred[pn] = order[ni]
		SharePreferred(pn, order[ni])
		SOUND:PlayOnce(THEME:GetPathS("", "ScreenSelectMusic difficulty harder"))
		MESSAGEMAN:Broadcast("CourseCategoryDiffChanged", { Player = pn })
		Trace("[" .. LOG_TAG .. "] カテゴリで難易度 " .. ToEnumShortString(pn) .. " -> " .. tostring(order[ni]))
		return
	end
	local n = #DiffList
	if n <= 1 then return end

	local newSel = (DiffSel[pn] or 1) + dir
	if newSel < 1 or newSel > n then return end
	DiffSel[pn] = newSel

	SOUND:PlayOnce(THEME:GetPathS("", "ScreenSelectMusic difficulty harder"))

	DiffPreferred[pn] = DiffSelectedDiff(pn)
	SharePreferred(pn, DiffPreferred[pn])
	ApplyDiffTrail(pn)
	Trace("[" .. LOG_TAG .. "] diff move " .. ToEnumShortString(pn) .. " -> " .. tostring(DiffPreferred[pn]))

	self:playcommand("DiffLayout")
end

-- フットパネルは同方向を DOUBLE_TAP_TIME 秒以内に 2 回踏んだときだけ動かす。
-- 計時はプレイヤー別(self.pn は入力ハンドラが playcommand の直前に入れている)。
-- 共有にすると VERSUS で 1P と 2P が続けて踏んだだけで成立してしまう。
local lastFootTime = {}
local function FootDiff(self, key, dir)
	local pn = self.pn or PLAYER_1
	lastFootTime[pn] = lastFootTime[pn] or { Up = 0, Down = 0 }
	local now = GetTimeSinceStart()
	if now - lastFootTime[pn][key] <= DOUBLE_TAP_TIME then
		lastFootTime[pn][key] = 0
		DiffMove(self, dir, pn)
	else
		lastFootTime[pn][key] = now
	end
end

-- 難易度の決定(プレイヤー別)。選曲画面の TwoPartDiff(keyset[pn] + "OK"..pn)と同じ流れ。
-- OK / PLEASE WAIT はそのプレイヤーの枠(DiffFrameP1 / P2)だけに出し、
-- 参加者全員が決めた時点で Locked にしてプレイへ進む。
-- 1 人プレイなら 1 回の決定で即座に進む(従来どおり)。
-- silent = true のとき決定音を鳴らさない(メニュータイマー切れで 2 人ぶん続けて決めるとき、
-- 同じ音が同一フレームで 2 回重なるのを避ける。レビューで確定 2026-09-04)。
-- 参加者全員が決定済みならプレイへ進む(OK アニメーションを見せてから遷移する)。進めたら true。
local function TryDiffGo(self)
	if Locked then return false end
	if not AllDiffDecided() then return false end
	Locked = true
	-- 難易度パネルを消すのは全員が決めてから(2026-10-02。決定した瞬間に消すと VERSUS で相手待ちの側だけ先に消えた。選曲画面と同じ)
	for _, p in ipairs(GAMESTATE:GetHumanPlayers()) do
		local frame = self:GetChild("DiffFrame" .. ToEnumShortString(p))
		if frame then frame:playcommand("DiffFadeOut") end
	end
	self:sleep(DIFF_DECIDE_SECONDS):queuecommand("DiffGo")
	return true
end

-- go = true のとき、全員決定済みならそのままプレイへ(フット中央 / メニュータイマー)。
-- HOLD : 手元の Start は go を付けず、離した瞬間(DiffStartRelease)で TryDiffGo する。
local function DiffDecide(self, pn, silent, go)
	pn = DiffPn(pn)
	if not IsHumanPlayer(pn) then return end
	if DiffDecided[pn] then return end
	DiffDecided[pn] = true

	-- 選び直された難易度をプレイに反映する
	ApplyDiffTrail(pn)
	if not silent then SOUND:PlayOnce(THEME:GetPathS("Common", "start")) end
	Trace("[" .. LOG_TAG .. "] diff decided " .. ToEnumShortString(pn) .. " " .. tostring(DiffSelectedDiff(pn)))

	local frame = self:GetChild("DiffFrame" .. ToEnumShortString(pn))
	if frame then frame:playcommand("DiffDecide") end

	if go then TryDiffGo(self) end
end

-- HOLD : 決定の取り消し(長押し / 再押下でオプションを開くとき)。OK / PLEASE WAIT を消して選び直せる状態に戻す
local function DiffUndecide(self, pn)
	if not DiffDecided[pn] then return end
	DiffDecided[pn] = false
	local frame = self:GetChild("DiffFrame" .. ToEnumShortString(pn))
	if frame then frame:playcommand("DiffUndecide") end
	Trace("[" .. LOG_TAG .. "] diff undecided " .. ToEnumShortString(pn))
end

-- HOLD : 難易度パネルで Start を押した。OK を出すだけで、まだ進まない(離した瞬間に進む)。
-- 決定済みの人がもう一度押したら(VERSUS で相手待ち)決定を取り消してオプションを積む。
function DiffStartPress(self, pn)
	pn = DiffPn(pn)
	if Locked or not IsHumanPlayer(pn) then return end
	if DiffDecided[pn] then
		StartHold[pn] = nil
		Trace("[" .. LOG_TAG .. "] diff repress -> options " .. ToEnumShortString(pn))
		-- 本家どおり全員の決定を取り消す(2026-10-02。相手の OK が残ったまま操作不能になっていた)
		for _, p in ipairs(GAMESTATE:GetHumanPlayers()) do DiffUndecide(self, p) end
		self:playcommand("OpenOptions")
		return
	end
	StartHold[pn] = GetTimeSinceStart()
	DiffDecide(self, pn)
end

-- HOLD : 押しっぱなしの Repeat。START_HOLD_TIME 以上なら決定を取り消してオプションを積む
function DiffStartRepeat(self, pn)
	pn = DiffPn(pn)
	if Locked then return end
	local t0 = StartHold[pn]
	if not t0 then return end
	if GetTimeSinceStart() - t0 < START_HOLD_TIME then return end
	StartHold[pn] = nil
	Trace("[" .. LOG_TAG .. "] diff hold -> options " .. ToEnumShortString(pn))
	-- 本家どおり全員の決定を取り消す(2026-10-02。相手の OK が残ったまま操作不能になっていた)
	for _, p in ipairs(GAMESTATE:GetHumanPlayers()) do DiffUndecide(self, p) end
	self:playcommand("OpenOptions")
end

-- HOLD : 離した。短押しなら(全員決定済みのとき)プレイへ
function DiffStartRelease(self, pn)
	pn = DiffPn(pn)
	local t0 = StartHold[pn]
	if not t0 then return end
	StartHold[pn] = nil
	if Locked then return end
	local held = GetTimeSinceStart() - t0
	Trace(string.format("[" .. LOG_TAG .. "] diff release %s held=%.2f decided=%s all=%s",
		ToEnumShortString(pn), held, tostring(DiffDecided[pn] and true or false), tostring(AllDiffDecided())))
	if held < START_HOLD_TIME and DiffDecided[pn] then TryDiffGo(self) end
end

-- ---------------- 画面 ----------------
local t = Def.ActorFrame{
	-- BGAnimations は訪問ごとに読み直されるとは限らず、ファイル外側の local は
	-- 前回値が残る(CLAUDE.md)。決定後に立てた Locked を持ち越すと、
	-- オプション画面から戻ったときに操作を受け付けなくなる。
	-- 1 訪問 1 回で確実に走る InitCommand で戻す。
	-- STYLE_CHANGE : 押下状態も同じ理由で持ち越さない。
	-- DiffDecided(難易度の決定済み)も同じ理由で戻す。残るとコース選択中のフット 2 回タップが
	-- 2 回目の訪問で効かなくなる(DiffMove が決定済みプレイヤーを無視するため)。
	InitCommand = function(self)
		if cfg.Embedded and courseInitialized then return end
		courseInitialized = true
		if cfg.Embedded and cfg.OnReady then cfg.OnReady(self) end
		Locked = false; pressed = {}; pressedByPlayer = {}; DiffDecided = {}; SHORTCUTS = ShortcutTables()
		PendingNav = nil
		categoryPhase = CATEGORY_COLUMN_PHASE or 0
		CATEGORY_COLUMN_PHASE = nil
		-- ソートボタンから来た場合だけ、その位置を保持してコース一覧を下に出す。
		if PENDING_CATEGORY == SELF_ITEM then
			for i, entry in ipairs(Courses) do if entry.isSelf then Cur = i break end end
			if type(TakePendingCategory) == "function" then TakePendingCategory() end
			Trace("[" .. LOG_TAG .. "] 開始(ソートボタン) " .. tostring(SELF_ITEM))
		elseif cfg.InitialCourse then
			local found = false
			for i, entry in ipairs(Courses) do if entry.course == cfg.InitialCourse then Cur = i; found = true; break end end
			if not found and cfg.GroupFolders and openGroup then
				local key = DanKeyFromTitle(cfg.InitialCourse:GetDisplayFullTitle())
				for i, entry in ipairs(Courses) do
					if entry.course and entry.course:GetGroupName() == openGroup
						and (not key or DanKeyFromTitle(entry.course:GetDisplayFullTitle()) == key) then Cur = i; break end
				end
			end
		end
		if cfg.InitialCategory then
			for i, entry in ipairs(Courses) do if entry.category == cfg.InitialCategory then Cur = i break end end
		end
		if cfg.InitialFolder ~= nil then
			for i, entry in ipairs(Courses) do if entry.folder == cfg.InitialFolder then Cur = i break end end
		end
		LEVEL_SORT_ACTIVE = false   -- 新レベルソートから来ても、コース / 段位は対象外(→ Scripts/07 LevelSortAll.lua)
		-- HOLD / MENU_TIMER : 同じ理由で持ち越さない(→ docs/menu-timer.md)
		StartHold = {}
		TimerExpired, PendingExpire = false, false
		if not cfg.Embedded and type(MenuTimerBeginVisit) == "function" then MenuTimerBeginVisit(SCREEN_NAME) end
	end,

	OnCommand = function(self)
		self:SortByDrawOrder()
		inputScreen = SCREENMAN:GetTopScreen()
		if inputCallback then pcall(function() inputScreen:RemoveInputCallback(inputCallback) end) end
		inputCallback = InputHandler(self)
		inputScreen:AddInputCallback(inputCallback)
		SCREENMAN:GetTopScreen():SetPrevScreenName(PREV_SCREEN)
		SyncGameState()
		BroadcastGroup()
		BroadcastRowKind()
		BuildDiffList()
		-- 入ったときも覚えている難易度の Trail を当てる(2026-10-04: 選曲画面から EXPERT で来ても
		-- 最初のコースだけ既定の難易度のままで、カーソルを動かすまで変わらなかった)
		ApplyDiffTrail()
		self:playcommand("Redraw")
        CoursePrefetch.Quiet(CoursePrefetch.PREFETCH_AFTER_APPEAR)
		-- 重い読み込みの直後は次のdeltaも大きくなる。queuecommandだけでは
		-- 子のUpdateがそのdeltaを使い、登場演出を一度に消費し得る。
		-- 通常のdeltaへ戻った更新の末尾（子のUpdate後）から開始する。
		if cfg.StyleCardLayout then
            local reordered = not SameCourseCardLayout(cfg.StyleCardLayout, CourseCardLayout())
            Trace("[" .. LOG_TAG .. "] style reordered=" .. tostring(reordered))
            if not reordered then return end
            SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort"))
        elseif cfg.SuppressInitialAppear then return end
		self:playcommand("CoursePrepareAppear")
        self:SetUpdateFunction(function(actor, dt)
			if not embeddedActive then actor:SetUpdateFunction(nil); return end
			if dt > 0.05 then return end
			actor:SetUpdateFunction(nil)
            CoursePrefetch.Quiet(CoursePrefetch.PREFETCH_AFTER_APPEAR)
			actor:playcommand("CourseAppear")
			Trace("[" .. LOG_TAG .. "] [WheelAppearance] course start dt=" .. tostring(dt))
		end)
	end,

	-- 移動
	B2LKeypadActionMessageCommand = function(self, params)
		if not params or not embeddedActive or Locked or SELECTION_LAYOUT_BUSY
			or (Phase ~= "list" and Phase ~= "diff") then return end
		local top = SCREENMAN:GetTopScreen()
		if not top or top ~= inputScreen or top:IsTransitioning() then return end
		local pn = params.Side == "P1" and PLAYER_1 or params.Side == "P2" and PLAYER_2 or nil
		if pn and GAMESTATE:IsHumanPlayer(pn) then
            local action=B2LKeypadTestAction(params.Key,pn)
            if action=="DifficultyEasier" or action=="DifficultyHarder" then HandleShortcut(self,action,pn) end
        end
	end,

	MenuUpCommand    = function(self) if Phase == "diff" then DiffMove(self, -1) else Move(self, -1) end end,
	MenuDownCommand  = function(self) if Phase == "diff" then DiffMove(self,  1) else Move(self,  1) end end,
	MenuLeftCommand  = function(self) self:playcommand("MenuUp") end,
	MenuRightCommand = function(self) self:playcommand("MenuDown") end,
	CloseCourseFolderCommand = function(self)
		if Phase == "list" and openGroup ~= nil then ToggleGroup(self, openGroup) end
	end,
	GroupAppearCommand = function(self)
        self:playcommand("CourseFolderPrepare")
		self:SetUpdateFunction(function(actor, dt)
			if not embeddedActive then actor:SetUpdateFunction(nil); return end
			if dt > 0.05 then return end
			actor:SetUpdateFunction(nil); CoursePrefetch.Quiet(CoursePrefetch.PREFETCH_AFTER_APPEAR); actor:playcommand("CourseFolderAppear")
		end)
	end,

	-- フットパネルはカーソル移動には使わない。
	-- コース選択中・難易度選択中とも、ダブルタップで難易度だけを変える
	-- (選曲画面と同じ考え方。あちらも browsing 中に足で難易度を変えられる)。
	UpCommand    = function(self) FootDiff(self, "Up",   -1) end,
	LeftCommand  = function(self) FootDiff(self, "Up",   -1) end,
	DownCommand  = function(self) FootDiff(self, "Down",  1) end,
	RightCommand = function(self) FootDiff(self, "Down",  1) end,

	-- 決定。list ではオプションを積み、diff ではプレイへ進む。
	StartCommand = function(self)
		if Locked then return end

		if Phase == "list" then
			if #Courses == 0 then return end
			local e = Courses[Cur]
			if e and e.folder ~= nil then
				ListStartPress = nil
				ToggleGroup(self, e.folder)
				return
			end

			-- CATEGORY : 並び替えのカテゴリなら選曲画面へ戻し、あちらでソートを当てる。
			-- CancelToPrev は PlayMode_Regular に戻してから前画面へ帰る処理で、
			-- 通常のキャンセルと同じ経路なのでそのまま使える。
			if e ~= nil and e.category then
				if cfg.Embedded then
					local columnPhase = ((CategoryRight(0) and 1 or 0) - e.catIndex) % 2
					cfg.OnCategory(e.category, e.isSelf and "menu" or "sort", columnPhase, false)
					return
				end
				CATEGORY_COLUMN_PHASE = ((CategoryRight(0) and 1 or 0) - e.catIndex) % 2
				if e.isSelf then
					-- CATEGORY : いま開いているカテゴリ(= この画面自身)を押した場合。
					-- 選曲画面ではここで「開いているフォルダを全部閉じる」が、
					-- コース/段位の一覧はフラットで閉じるものが無いので何もしない。
					-- 押したことは分かるよう音だけ鳴らす。
					-- 2026-10-08: 自前の ModeMenu(ScreenSelectLevel のソートボタンだけの状態)へ並び替えとして移る。
					-- そこで「コースから選ぶ」/「段位認定」を選ぶか Back で、この画面へ戻る。
					SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort"))
					if MODEMENU_CUSTOM ~= false then
						Locked = true
						GAMESTATE:SetCurrentPlayMode("PlayMode_Regular")
						MODEMENU_PENDING = e.category
						if type(SelectQuickMark) == "function" then SelectQuickMark("course -> modemenu") end
						Trace("[" .. LOG_TAG .. "] category(self) -> 自前の ModeMenu " .. tostring(e.category))
						SCREENMAN:GetTopScreen():SetNextScreenName("ScreenSelectLevel")
							:StartTransitioningScreen("SM_GoToNextScreen")
					else
						Trace("[" .. LOG_TAG .. "] category(self) -> 何もしない " .. tostring(e.category))
					end
				elseif e.screen then
					-- もう一方のコース種別へ移る(コース ⇔ 段位)。
					-- どちらもコースモードのままなので playmode は変えない。
					Locked = true
					SetPendingCategory(e.category)
					SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort"))
					Trace("[" .. LOG_TAG .. "] category -> screen " .. tostring(e.screen))
					SCREENMAN:SetNewScreen(e.screen)
				elseif RANK_SORT_ENABLE and type(RankSortPlayer) == "function" and RankSortPlayer(e.category) then
					Locked = true
					GAMESTATE:SetCurrentPlayMode("PlayMode_Regular")
					RankSortGo(e.category)
				elseif e.category == "CatPickup" and PICKUP_SORT_ENABLE then
                        PickupSortGo()
                    elseif e.category == "CatSelection" and SELECTION_SORT_ENABLE and type(SelectionSortGo) == "function" then
					Locked = true
					GAMESTATE:SetCurrentPlayMode("PlayMode_Regular")
					SelectionSortGo()
				elseif e.category == "CatTitle" and TITLE_SORT_ENABLE and type(TitleSortGo) == "function" then
					Locked = true
					GAMESTATE:SetCurrentPlayMode("PlayMode_Regular")
					Trace("[" .. LOG_TAG .. "] category -> title directly")
					TitleSortGo()
				elseif e.category == "CatVersion" and VERSION_SORT_ENABLE and type(VersionSortGo) == "function" then
					Locked = true
					GAMESTATE:SetCurrentPlayMode("PlayMode_Regular")
					Trace("[" .. LOG_TAG .. "] category -> version directly")
					VersionSortGo()
				elseif e.category == "CatBpm" and BPM_SORT_ENABLE and type(BpmSortGo) == "function" then
					Locked = true
					GAMESTATE:SetCurrentPlayMode("PlayMode_Regular")
					Trace("[" .. LOG_TAG .. "] category -> bpm directly")
					BpmSortGo()
				elseif e.category == "CatGenre" and GENRE_SORT_ENABLE and type(GenreSortGo) == "function" then
					-- ジャンルは共用の自前画面へ直接移る。従来の選曲画面を挟まない。
					Locked = true
					GAMESTATE:SetCurrentPlayMode("PlayMode_Regular")
					Trace("[" .. LOG_TAG .. "] category -> genre directly")
					GenreSortGo()
				elseif e.category == "CatLevel" and type(LevelSortAllUse) == "function" and LevelSortAllUse() then
					-- LEVEL_SORT_ALL : 新レベルソートの画面へ(→ Scripts/07 LevelSortAll.lua)。
					-- 選曲画面へ戻すときと同じく並び替えの一種として前進する(音は並び替え音)
					Locked = true
					GAMESTATE:SetCurrentPlayMode("PlayMode_Regular")
					if type(SetPendingCategory) == "function" then SetPendingCategory("CatLevel") end
					SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort"))
					Trace("[" .. LOG_TAG .. "] category -> ScreenSelectLevel")
					SCREENMAN:GetTopScreen():SetNextScreenName("ScreenSelectLevel")
						:StartTransitioningScreen("SM_GoToNextScreen")
				elseif type(SetPendingCategory) == "function" then
					-- 並び替えの一種として扱う。Cancel() だとエンジンのキャンセル音
					-- (退場音)が鳴り、選曲画面側も「戻ってきた」演出になるため、
					-- 行き先を明示して前進で移り、音は並び替えと同じものを鳴らす。
					Locked = true
					GAMESTATE:SetCurrentPlayMode("PlayMode_Regular")
					SetPendingCategory(e.category)
					-- IMPORTANT: **エンジンの MusicWheel:ChangeSort は自分で
					-- Sounds/MusicWheel sort.ogg を鳴らす。** 到着後に選曲画面の
					-- ApplyCategorySort が ChangeSort を呼ぶので、ここでも鳴らすと
					-- **切り替え時と切り替え後の 2 回**になる(2026-09-09 実機で発生)。
					-- 退場アニメーションで out に 0.15 秒の予算ができるまでは、
					-- 1 回目が即座に切れていたので 1 回に聞こえていた。
					-- ログの見分け方: Music thread = こちら / Main Thread = エンジン
					-- (直後に `MusicWheel sorting took` が出る)。
					-- 同じソートへ戻るときだけは ChangeSort が失敗して**エンジンが
					-- 鳴らさない**ので、そのときはこちらで鳴らす(無音にしない)。
					local engineWillPlay = false
					pcall(function()
						local want = CategorySortOrder(e.category)
						engineWillPlay = (want ~= nil and want ~= GAMESTATE:GetSortOrder())
					end)
					if not engineWillPlay then
						SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort"))
					end
					Trace("[" .. LOG_TAG .. "] sort 音 engineWillPlay=" .. tostring(engineWillPlay))
					Trace("[" .. LOG_TAG .. "] category -> sort " .. tostring(e.category))
					SCREENMAN:GetTopScreen():SetNextScreenName(MUSIC_SCREEN)
						:StartTransitioningScreen("SM_GoToNextScreen")
				else
					-- Scripts/ はゲーム起動時に一度しか読まれない。
					-- 起動後に Scripts を更新した場合、ここに来て何も起きなくなる。
					Trace("[" .. LOG_TAG .. "] SetPendingCategory が無い。"
						.. "Scripts/04 DanSelect.lua が古い(ゲームの再起動が必要)")
				end
				return
			end

			-- コースモードとして開始する。段位コースは Nonstop のままなので
			-- ゲージは通常どおり(段位ゲージ)になる。
			if not DDRIsCourseAvailable(e.course) then return end
			GAMESTATE:SetCurrentPlayMode("PlayMode_Nonstop")
			GAMESTATE:SetCurrentCourse(e.course)

			-- 難易度はコース選択中に選んだものを引き継ぐ。
			-- ここで e.trail(そのコースの既定)を入れ直すと選択が失われ、
			-- 左の難易度パネルのカーソルだけ既定に戻ってしまう。
			ApplyDiffTrail()

			for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
				pcall(function() PROFILEMAN:SaveProfile(pn) end)
			end

			Trace("[" .. LOG_TAG .. "] start: " .. tostring(e.course:GetDisplayFullTitle()))
			SOUND:PlayOnce(THEME:GetPathS("Common", "start"))

			-- 決定したら難易度選択へ直行する。
			-- IMPORTANT: 以前はここでオプション画面を積んでいたが、本家は
			-- 決定でオプションが強制表示されるわけではなく、通常の選曲画面と同じ
			-- 「決定 → 難易度 → プレイ」だった(実機で確認)。
			-- オプションは / キーでいつでも開ける(SelectCommand)。
			self:playcommand("EnterDiffPhase")

		elseif Phase == "diff" then
			-- HOLD : 手元の Start はここへ来ない(InputHandler が DiffStartPress / Release へ分ける)。
			-- ここに来るのはフット中央(CenterCommand)= 従来どおり押した瞬間に決めて進む。
			DiffDecide(self, self.pn, false, true)
		end
	end,
	CenterCommand = function(self) self:playcommand("Start") end,

	-- 難易度選択フェーズへ入る。決定からもオプションを閉じたあとからも通る。
	EnterDiffPhaseCommand = function(self)
		Phase = "diff"
		DiffDecided = {}
		StartHold = {}
		-- WHEEL_HOLD : list で押した Start をそのまま押し続けていれば長押しとして数える(決定はしていない)
		if WHEEL_HOLD_OPTIONS and ListStartPress and GetTimeSinceStart() - ListStartPress.t < 0.2 then
			StartHold[ListStartPress.pn] = ListStartPress.t
		end
		ListStartPress = nil
		BuildDiffList()
		ApplyDiffTrail()
		Locked = false
		-- MENU_TIMER : 残りが 10 秒未満なら 20 秒に(選曲画面でエンジンがしていることと同じ。→ Scripts/05 MenuTimer.lua)
		if type(MenuTimerAdjustForDiff) == "function" then MenuTimerAdjustForDiff(TimerScreen, SCREEN_NAME) end
		-- TwoPartDiff はファイル読み込み時に PlayAnnouncer("select level") している。
		SOUND:PlayAnnouncer("select level")
		self:playcommand("EnterDiff")
	end,

	-- オプション画面を積む。閉じたら開く前のフェーズへ戻るだけ。
	-- IMPORTANT: コマンドは必ず <名前>Command で定義すること。
	-- 接尾辞を落とすと playcommand から一致せず、何も起きないまま黙って素通りする。
	OpenOptionsCommand = function(self)
		cfg.optionsVisualReturned=false
		PendingNav = nil
		if Phase ~= "list" and Phase ~= "diff" then return end
        -- Native ITGmania/SM OptionRow asserts when a course player has no Trail.
        -- Folder/category focus can leave an unplayable current course behind.
        if type(ProductFamily)=="function" and ProductFamily()=="ITGmania" then
            for _,pn in ipairs(GAMESTATE:GetHumanPlayers()) do
                if not GAMESTATE:GetCurrentTrail(pn) then
                    Trace("[CourseOptionsGuard] no current trail; options not opened "..tostring(pn))
                    SOUND:PlayOnce(THEME:GetPathS("Common","invalid"))
                    return
                end
            end
        end
		MESSAGEMAN:Broadcast("CourseOptionsVisualHide")
		OptionsFrom = Phase          -- 閉じたときに戻るフェーズ
		Phase = "options"
		-- HOLD : 押しっぱなしのキーの Release はポップアップに吸われて届かない(既知)ので、押下状態を捨てる
		pressed = {}; pressedByPlayer = {}
		StartHold = {}
		-- MENU_TIMER : 残り 10 秒以内なら 1 訪問 1 回だけ +10。積む前(最前面がまだこの画面のうち)に呼ぶ
		if type(MenuTimerOptionsBonus) == "function" then MenuTimerOptionsBonus(SCREEN_NAME .. " " .. OptionsFrom, TimerScreen) end
		SCREENMAN:AddNewScreenToTop(OPTIONS_SCREEN)
		self:sleep(OPTIONS_POLL_SECONDS):queuecommand("WatchOptions")
	end,

	-- オプションを開く操作はショートカット(OptionsPopup、既定 Select)に移した。
	-- ここで開くと割り当てを変えても / キーで開いてしまうので、何もしない。
	SelectCommand = function(self) end,

    CheckCourseAudioCommand=function(self)
        if not self.courseAudioJob then return end
        local ready=DDRRandomAudioRestorePoll(self.courseAudioJob)
        if ready==nil then self:sleep(0.05):queuecommand("CheckCourseAudio");return end
        self.courseAudioJob=nil
        if ready then self:playcommand("DiffGo")
        else
            Locked=false;DiffDecided=false
            SCREENMAN:SystemMessage("RandomAudio: original audio could not be restored.")
        end
    end,

	DiffGoCommand = function(self)
        if self.courseAudioJob then return end
        if type(DDRRandomAudioRestore)=="function" then
            local restore=DDRRandomAudioRestore()
            if restore==false then
                Locked=false;DiffDecided=false
                SCREENMAN:SystemMessage("RandomAudio: original audio could not be restored.")
                return
            end
            if type(restore)=="table" then
                self.courseAudioJob=restore
                self:queuecommand("CheckCourseAudio")
                return
            end
        end
		EnforceDanModifiers()
		-- コースはフレア不可。オプションを開かずに来てもここで NORMAL に落とす(Scripts/03 OptionRow.lua)
		if type(GaugeEnforceCourseNoFlare) == "function" then GaugeEnforceCourseNoFlare() end
		if cfg.Embedded then
			SELECTION_COURSE_PLAYING = true
			if cfg.OnPlay then cfg.OnPlay() end
		end
		SCREENMAN:GetTopScreen():SetNextScreenName(NEXT_SCREEN)
			:StartTransitioningScreen("SM_GoToNextScreen")
	end,

	-- 取り消し。diff ではコース選択に戻るだけで、画面は抜けない。
	BackCommand = function(self) self:playcommand("DanBack") end,
	CodeMessageCommand = function(self, params)
		if not params or not embeddedActive or SELECTION_LAYOUT_BUSY then return end
		if params.PlayerNumber and not GAMESTATE:IsHumanPlayer(params.PlayerNumber) then return end
		if params.Name == "Back" then self:playcommand("DanBack") return end
		-- CATEGORY : ↔ 同時押しのポップアップ。選曲画面と同じ操作にする。
		-- あちらは MusicWheel に付いたコマンドで開いているが、
		-- この画面には MusicWheel が無いのでここで開く。
		if params.Name == "SortList" or params.Name == "SortList2" then
			self:playcommand("OpenSortList")
		end
	end,

	-- ポップアップを上に積む。中身は選曲画面と同じ ScreenSortList。
	-- 決定された内容は PENDING_COURSE_SCREEN に積まれて返ってくるので、
	-- 閉じたのを見張って遷移する(積み下ろしではメッセージが飛ばないため)。
	-- 2026-09-23 ユーザー指定: 難易度パネル(diff)の間は ↔ を無効にする(コース一覧でだけ開ける)
	OpenSortListCommand = function(self)
		PendingNav = nil
		if Locked then return end
		if Phase ~= "list" then return end
		SortListFrom = Phase
		Phase = "sortlist"
		Trace("[" .. LOG_TAG .. "] open sort list")
		SCREENMAN:AddNewScreenToTop("ScreenSortList")
		self:sleep(OPTIONS_POLL_SECONDS):queuecommand("WatchSortList")
	end,

	WatchSortListCommand = function(self)
		if Phase ~= "sortlist" then return end

		local top = SCREENMAN:GetTopScreen()
		if top and top:GetName() == SCREEN_NAME then
			pressed = {}; pressedByPlayer = {}
			if cfg.Embedded then
				local request = LEVEL_SORT_CHANGE
				LEVEL_SORT_CHANGE = nil
				Phase = (SortListFrom == "diff") and "diff" or "list"
				if request then cfg.OnCategory(request, "sort", nil, true) end
				return
			end
			local dest = PENDING_COURSE_SCREEN
			PENDING_COURSE_SCREEN = nil
			Phase = (SortListFrom == "diff") and "diff" or "list"

			if dest == nil then
				Trace("[" .. LOG_TAG .. "] sort list closed (no choice)")
				return
			end

			Locked = true
			if dest == MUSIC_SCREEN or dest == "ScreenSelectLevel" then
				-- 並び替え。カテゴリボタンと同じ扱いで選曲画面へ前進する
				-- (SetPendingCategory はポップアップ側が済ませている)。
				GAMESTATE:SetCurrentPlayMode("PlayMode_Regular")
				SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort"))
				Trace("[" .. LOG_TAG .. "] sort list -> " .. tostring(dest))
				top:SetNextScreenName(dest):StartTransitioningScreen("SM_GoToNextScreen")
			else
				-- もう一方のコース種別へ。どちらもコースモードのまま。
				SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort"))
				Trace("[" .. LOG_TAG .. "] sort list -> screen " .. tostring(dest))
				SCREENMAN:SetNewScreen(dest)
			end
			return
		end

		self:sleep(OPTIONS_POLL_SECONDS):queuecommand("WatchSortList")
	end,
	DanBackCommand = function(self)
		if Locked then return end
		if Phase == "diff" then
			Phase = "list"
			-- Locked でない間の取り消しは両プレイヤーぶん取り消す(片方が決定済みでも)
			DiffDecided = {}
			StartHold = {}
			Trace("[" .. LOG_TAG .. "] diff cancel")
			self:playcommand("ExitDiff")
		else
			CancelToPrev("CodeMessage")
		end
	end,

	-- 積んだオプション画面が閉じたことの検知。
	--
	-- IMPORTANT: ScreenChangedMessageCommand は画面の積み下ろしでは飛ばない
	-- (実機ログで確認。画面に入った時の 1 回しか発火しなかった)。
	-- そのためメッセージに頼らず、トップ画面が自分に戻るのを監視する。
	-- 積まれている間は下の画面の更新が止まる可能性があるが、その場合でも
	-- 閉じた直後に保留していた sleep が再開するので検知できる。
	-- メニュータイマーが切れたときの決定。実際の計測は子アクター
	-- MenuTimerWatch が行う(下記)。ここは受け口だけ。
	CourseWheelTimerExpiredMessageCommand = function(self)
		if Locked then return end
		Trace("[" .. LOG_TAG .. "] menu timer expired -> decide (phase=" .. tostring(Phase) .. ")")
		if Phase == "diff" then
			-- まだ決めていないプレイヤー全員ぶん決めて、そのままプレイへ(self.pn には依存しない)。
			-- 決定音は最初の 1 人ぶんだけ鳴らす(2 人同時だと同じ音が重なる)。
			local played = false
			for _, p in ipairs(GAMESTATE:GetHumanPlayers()) do
				if not DiffDecided[p] then
					DiffDecide(self, p, played)
					played = true
				end
			end
			StartHold = {}
			TryDiffGo(self)
			return
		end
		if Phase ~= "list" then return end
		-- MENU_TIMER : カテゴリの上で切れたら先頭のコースへ移してから決める
		-- (そのまま Start すると並び替えや画面遷移になってしまう)。コースが 1 本も無ければ何もしない。
		if CategoryFocused() then
			local first = FirstCourseIndex()
			if not first then
				Trace("[" .. LOG_TAG .. "] menu timer: コースが無いので何もしない")
				return
			end
			JumpToCourse(self, first)
		end
		self:playcommand("Start")
	end,

	WatchOptionsCommand = function(self)
		if Phase ~= "options" then return end

		local top = SCREENMAN:GetTopScreen()
		local name = top and top:GetName() or "?"
		if name == SCREEN_NAME then
			Trace("[" .. LOG_TAG .. "] options closed, back to " .. tostring(OptionsFrom))
			Locked = false
			pressed = {}; pressedByPlayer = {}
			StartHold = {}
			-- 開く前のフェーズへ戻すだけ。difficulty の画面はそのまま残っている
			-- (積んだだけでアンロードされていない)ので出し直さない。
			Phase = (OptionsFrom == "diff") and "diff" or "list"
			if not cfg.optionsVisualReturned then MESSAGEMAN:Broadcast("CourseOptionsVisualReturn") end
			return
		end

		self:sleep(OPTIONS_POLL_SECONDS):queuecommand("WatchOptions")
	end,

}

-- Explicit layers keep course information above difficulty panels.
-- Row reuse retains the original Banner actors, without an extra texture cache.
if cfg.GroupFolders then
	t[#t+1] = Def.ActorFrame{
		Name = "CourseInputPulse",
		InitCommand = function(s)
			s:SetUpdateFunction(function(actor, dt)
				if not embeddedActive then PendingNav = nil; return end
				if PendingNav and GetTimeSinceStart() >= PendingNav.due then
					if not Locked and Phase == "list" and not SELECTION_LAYOUT_BUSY
						and SCREENMAN:GetTopScreen() == inputScreen then FlushNavigation(actor:GetParent())
					else PendingNav = nil end
				end
			end)
		end,
	}
end

-- コース選択画面ではホイールは画面本体、info / stage はオーバーレイなので
-- 必ず info / stage が上に来る。その重なりに合わせてホイールを先に足す。
-- ---------------- ホイール本体 ----------------
-- コース選択画面は decorations で MusicWheel に
-- zbuffer(true):SetDrawByZPosition(true) を掛けてカードを奥行き順に描いている。
-- 自前リストでも同じ扱いにする。
-- t 全体に掛けるとステージ表示や情報パネルの重なりまで z 順になるため、
-- カード専用のコンテナに閉じ込める。
local Wheel = Def.ActorFrame{
    CourseOptionsVisualHideMessageCommand=function(s)
        if embeddedActive and Phase=="list" then
            s:SetUpdateFunction(nil)
            SelectionOptionsBlink(s)
            Trace(string.format("[SelectionOptionsVisual] course-list-hide t=%.3f", GetTimeSinceStart()))
        end
    end,
    CourseOptionsVisualReturnMessageCommand=function(s)
        if not embeddedActive or not (Phase=="list" or (Phase=="options" and OptionsFrom=="list")) then return end
        if s.selectionOptionsBlink then s:SetUpdateFunction(nil);s.selectionOptionsBlink=nil end
        s:stoptweening():visible(true):diffusealpha(1)
        Trace(string.format("[SelectionOptionsVisual] course-list-return t=%.3f", GetTimeSinceStart()))
        s:playcommand("CoursePrepareAppear")
        s:playcommand("CourseAppear")
    end,

	InitCommand = function(s)
		s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y + (cfg.Embedded and 25 or 0))
		CoursePrefetch.rows = s
		s:zoom(WHEEL_ZOOM):fov(WHEEL_FOV)
		s:zbuffer(true):SetDrawByZPosition(true)
	end,
	-- 入場: 中央から縦に開く(選曲画面の並び替えと同じ見せ方)。
	-- IMPORTANT: zoom() は縦横をまとめて設定するので使わない。横は InitCommand の
	-- WHEEL_ZOOM のままにして、縦だけ 0 から戻す。
	-- スクロールで割り込まれても ScrollWheel が finishtweening() するので破綻しない。
	OnCommand = function(s)
		s:SetUpdateFunction(nil)
		s:visible(true):diffusealpha(1)
		if WHEEL_OPEN_SECONDS > 0 then
			if cfg.Embedded then s:zoomy(WHEEL_ZOOM)
			else s:zoomy(0):linear(WHEEL_OPEN_SECONDS):zoomy(WHEEL_ZOOM) end
		end
	end,
	-- Advance one flash edge per update, even if a frame overruns the 50ms interval.
	EnterDiffCommand = function(s)
		s:stoptweening():zoomy(WHEEL_ZOOM):diffusealpha(1):visible(true)
		local started = GetTimeSinceStart()
		local nextEdge, edge = started + 0.05, 0
		s:SetUpdateFunction(function(wheel)
			local now = GetTimeSinceStart()
			if now < nextEdge then return end
			edge = edge + 1
			wheel:visible(edge % 2 == 0)
			if edge == 5 then
				wheel:diffusealpha(0)
				wheel:SetUpdateFunction(nil)
				Trace(string.format("[%s] wheel diff blink completed: %d edges in %.0fms",
					LOG_TAG, edge, (now - started) * 1000))
			else
				nextEdge = now + 0.05
			end
		end)
	end,
	ExitDiffCommand = function(s)
		s:SetUpdateFunction(nil)
		s:stoptweening():zoomy(WHEEL_ZOOM):visible(true):diffusealpha(0):sleep(0.4):linear(0.2):diffusealpha(1)
	end,
	-- 退場: 入場の逆(縦に閉じる)。ScreenSelectCourse out.lua /
	-- ScreenSelectDan out.lua が同じ WHEEL_OPEN_SECONDS だけ待つので再生され切る。
	-- IMPORTANT: out に時間予算が無い(以前の .redir = _none)と、書いても再生される
	-- 前に画面が消える。**out.lua と対で維持すること。**
	-- 曲を決定して進むときは EnterDiff で既に alpha 0 なので見えない(= 意図どおり)。
	OffCommand = function(s)
		s:SetUpdateFunction(nil)
		if WHEEL_OPEN_SECONDS > 0 then
			s:stoptweening():linear(WHEEL_OPEN_SECONDS):zoomy(0)
		end
	end,
	ScrollNextCommand = function(s) ScrollWheel(s,  1) end,
	ScrollPrevCommand = function(s) ScrollWheel(s, -1) end,
}
for i = 1, VISIBLE_ROWS do
	Wheel[#Wheel+1] = Row(i)
end
t[#t+1] = Wheel
t[#t+1] = LoadActor(WHEEL_SOUND.path) .. { Name = "WheelSound", SupportPan = false, InitCommand = function(s) WHEEL_SOUND.actor = s end }
-- 停止中の先読み。専用の ActorFrame(ホイール / t の更新関数は登場演出が使うので触らない)。
-- 上下それぞれ「中心から外へ数えて最初に画面外になる行」がコースなら、その行のバナーを読む。
-- 移動するとその行がそのまま画面内へ入るので、Redraw では boundCourse が一致して読み込まない。
t[#t+1] = Def.ActorFrame{
    InitCommand=function(s)
        if not CoursePrefetch.PREFETCH then return end
        s:SetUpdateFunction(function(actor, dt)
            local P=CoursePrefetch
            if P.prefetchDone or not P.rows or not embeddedActive then return end
            if Locked or Phase ~= "list" or SELECTION_LAYOUT_BUSY or #Courses == 0 then return end
            if GetTimeSinceStart() < P.quietUntil then return end
            if dt > P.PREFETCH_STABLE_DT then P.stable = 0; return end
            P.stable = P.stable + 1
            if P.stable < 2 then return end
            for _, dir in ipairs({1, -1}) do
                local target
                for k = 1, CENTER_ROW - 1 do
                    if not RowOnScreen(RowOffsetY(dir * k)) then
                        local e = Courses[Wrap(Cur + dir * k)]
                        if e and e.course and not e.category and e.folder == nil then target = dir * k end
                        break
                    end
                end
                if target then
                    for _, role in ipairs({"main", "glow"}) do
                        P.prefetchDid = false
                        P.rows:playcommand("CoursePrefetch", {Offset = target, Role = role})
                        -- 1 回の更新で 1 枚まで。次は安定した更新が 2 回続いてから。
                        if P.prefetchDid then P.stable = 0; return end
                    end
                end
            end
            P.prefetchDone = true
        end)
    end,
    OffCommand=function(s)
        s:SetUpdateFunction(nil)
        CoursePrefetch.rows = nil
    end,
}

-- ---------------- コース選択画面の意匠を流用 ----------------
-- どちらも GAMESTATE:GetCurrentCourse() を読んで描画するため、
-- SyncGameState が GAMESTATE を更新していれば段位画面でもそのまま動く。
--
-- 入場アニメーションは出さない(ターゲットスコアのパネルと同じ扱い)。
-- コース/段位の画面は画面遷移ではなく並び替えの延長として見せているため、
-- 入るたびにフェードやスライドが走ると「別画面に来た」感じになってしまう。
-- 元は 0.4 秒待ってから 3 段階でフェードインしていた。
local FADE_IN = function(s) s:diffusealpha(1) end

-- 左上のステージ表示(1st / EVENT)。
-- ここはカテゴリでも出したまま(選曲画面でもステージ表示は消えない)。
if not cfg.Embedded then
t[#t+1] = loadfile(THEME:GetPathB("ScreenSelectCourse","overlay/stage"))()..{
	OnCommand = function(s) s:zoom(0.667); FADE_IN(s) end,
}
end

-- 上部の情報パネル(コース名 + BPM)
local CourseInfo = loadfile(THEME:GetPathB("ScreenSelectCourse","overlay/info"))()
local courseInfoInit=CourseInfo.InitCommand
CourseInfo.InitCommand=function(s)
	if courseInfoInit then courseInfoInit(s) end
	s:draworder(COURSE_INFO_ORDER):zoom(0.667):y(57)
    if cfg.StyleCardLayout then
        s.infoShown = not CategoryFocused()
        s:diffusealpha(s.infoShown and 1 or 0)
    end
end
t[#t+1] = CourseInfo..{
	Name = "CourseSongInformation",
	OnCommand = function(s)
        s:stoptweening():zoom(0.667):y(57)
        if cfg.StyleCardLayout then s:diffusealpha(CategoryFocused() and 0 or 1) else FADE_IN(s) end
    end,
	-- 2026-10-28: 選曲画面(ScreenSelectMusic overlay/Info/default.lua)と同じ表示・非表示。
	--   曲(=コース)が無い行へ移ると Hide の点滅で消え、戻ると Set の後に Show で出る。
	--   表示中かどうかは選曲側の AnimPlayed と同じく**その場で**書き換える(点滅途中の再判定で残像にしない)。
	--   以前は visible の即時切替だった。
	CourseRowChangedMessageCommand = function(s, p)
		if not embeddedActive then return end
        if DDR_SELECT_STYLE_REFRESH then
            local shown = not (p and p.Category)
            s.infoShown = shown
            s:stoptweening():visible(true):diffusealpha(shown and 1 or 0)
            if shown then s:queuecommand("Set") end
            return
        end
		if s.infoShown == nil then s.infoShown = true end
		if not (p and p.Category) then
			if s.infoShown == false then
				s.infoShown = true
				s:visible(true):stoptweening():queuecommand("Set"):queuecommand("Show")
			end
		elseif s.infoShown == true then
			s.infoShown = false
			s:stoptweening():queuecommand("Hide")
		end
	end,
	ShowCommand=function(s)
		s:diffusealpha(0):linear(0.05):diffusealpha(0.75)
		s:linear(0.1):diffusealpha(0.25):linear(0.1):diffusealpha(1)
	end,
	HideCommand=function(s)
		s:diffusealpha(1):sleep(0.05):diffusealpha(0):sleep(0.05):diffusealpha(0.5)
		s:sleep(0.05):diffusealpha(0):sleep(0.05):diffusealpha(0.25):sleep(0.05)
		s:linear(0.05):diffusealpha(0)
	end,
}

-- 左右のフレームと難易度パネル(位置・tween は
-- ScreenSelectCourse overlay/default.lua と同値)
for _, pn in pairs(GAMESTATE:GetEnabledPlayers()) do
	t[#t+1] = loadfile(THEME:GetPathB("ScreenSelectCourse", "overlay/diff"))(pn)..{
		InitCommand = function(s)
			s:xy(pn == PLAYER_1 and SCREEN_LEFT + 94 or SCREEN_RIGHT - 94, _screen.cy - 97)
			s:zoom(0.667)
		end,
	}

	-- 段位のみ: オプションが制限されていることの告知。
	-- 画像は言語別(Graphics/MusicWheelItem Course NormalPart/<言語>option_lock.png)。
	if OPTION_LOCK or cfg.GroupFolders then
		t[#t+1] = Def.Sprite{
			Name = "OptionNotice" .. ToEnumShortString(pn),
			Texture = THEME:GetPathG("", "MusicWheelItem Course NormalPart/"..Language().."option_lock"),
			InitCommand = function(s)
				s:draworder(50)
				s.groupDan = OPTION_LOCK
				s:xy(pn == PLAYER_1 and SCREEN_LEFT + 101 or SCREEN_RIGHT - 101, _screen.cy + OPTION_LOCK_Y)
				s:zoom(OPTION_LOCK_ZOOM)
			end,
			-- 収録曲リストと同じ動き・同じタイミング(潰れた状態から開きつつ横から寄る)
			OnCommand = function(s)
				if cfg.GroupFolders and not OPTION_LOCK then s:visible(false):diffusealpha(0); return end
				s:visible(true)
				if cfg.Embedded then
					local shift = (pn == PLAYER_1 and -1 or 1) * SELECTION_LAYOUT.SideShift
					s:stoptweening()
					if not cfg.AnimateLayout or cfg.KeepOptionNotice then s:diffusealpha(1); return end
					local x=pn==PLAYER_1 and SCREEN_LEFT+101 or SCREEN_RIGHT-101
					s:x(x+shift):diffusealpha(0)
					return
				end
				s:zoomy(0):addx(LIST_SLIDE_X)
				s:linear(LIST_OPEN_SECONDS):zoomy(OPTION_LOCK_ZOOM):addx(-LIST_SLIDE_X)
			end,
			SelectionCourseLayoutCommand=function(s)
				if not cfg.Embedded or not cfg.AnimateLayout or cfg.KeepOptionNotice then return end
				if cfg.GroupFolders and not OPTION_LOCK then return end
				local x=pn==PLAYER_1 and SCREEN_LEFT+101 or SCREEN_RIGHT-101
				s:stoptweening():sleep(SELECTION_LAYOUT.PanelDelay):decelerate(SELECTION_LAYOUT.PanelSlide):x(x):diffusealpha(1)
			end,
			CourseGroupChangedMessageCommand = function(s, p)
				if not cfg.GroupFolders or not embeddedActive or not p then return end
				local target = p.Dan == true
				if s.groupDan == target then return end
				s.groupDan = target
				local x = pn == PLAYER_1 and SCREEN_LEFT + 101 or SCREEN_RIGHT - 101
				local shift = (pn == PLAYER_1 and -1 or 1) * SELECTION_LAYOUT.SideShift
				s:stoptweening():visible(true)
				if target then
					s:x(x+shift):diffusealpha(0):decelerate(SELECTION_LAYOUT.PanelSlide):x(x):diffusealpha(1)
				else s:accelerate(SELECTION_LAYOUT.PanelSlide):x(x+shift):diffusealpha(0) end
			end,
			SelectionCourseExitCommand = function(s, p)
				if not cfg.Embedded then return end
				if p and p.KeepOptionNotice then s:stoptweening():visible(false); return end
				s:stoptweening():accelerate(SELECTION_LAYOUT.PanelSlide)
					:addx((pn == PLAYER_1 and -1 or 1) * SELECTION_LAYOUT.SideShift):diffusealpha(0)
			end,
		}
	end
end

-- 収録曲リスト。
-- ScreenSelectCourse では metrics の ShowCourseContentsList=true により
-- エンジンが生成するが、ScreenSelectDan は ScreenWithMenuElements のため
-- Graphics/ScreenSelectMusic CourseContentsList.lua を自前で載せる。
-- CurrentTrailP*Changed で更新される作りなので SyncGameState だけで動く。
-- `..{}` は同名キーを上書きするため、元ファイルの InitCommand が持っていた
-- y と zoom もここで指定し直す必要がある。
-- 参加プレイヤーごとに 1 枚(1P 左 / 2P 右)。pn を渡すと、そのプレイヤーの Trail の Lv を描く。
for _, pn in pairs(GAMESTATE:GetEnabledPlayers()) do
	-- 外側で枠と曲目を一緒に移動。内側のSet/Resetがtweenを完了しても演出は止まらない。
	local sidePanel = Def.ActorFrame{
		Name = "SidePanel" .. ToEnumShortString(pn),
		OnCommand = function(s)
			if not cfg.Embedded then return end
			local shift=(pn==PLAYER_1 and -1 or 1)*SELECTION_LAYOUT.SideShift
			s:stoptweening()
			if cfg.AnimateLayout and not cfg.KeepCoursePanel then s:x(shift):diffusealpha(0)
			else s:x(0):diffusealpha(1) end
		end,
		SelectionCourseLayoutCommand=function(s)
			if not cfg.Embedded or not cfg.AnimateLayout or cfg.KeepCoursePanel then return end
			s:stoptweening():sleep(SELECTION_LAYOUT.PanelDelay)
				:decelerate(SELECTION_LAYOUT.PanelSlide):x(0):diffusealpha(1)
		end,
		SelectionCourseExitCommand = function(s, p)
			if not cfg.Embedded then return end
			if p and p.KeepCoursePanel then s:stoptweening():visible(false); return end
			s:stoptweening():accelerate(SELECTION_LAYOUT.PanelSlide)
				:x((pn == PLAYER_1 and -1 or 1) * SELECTION_LAYOUT.SideShift):diffusealpha(0)
		end,
		Def.Sprite{
			Texture = THEME:GetPathB("ScreenSelectCourse", "overlay/"..Model().."frame"),
			InitCommand = function(s)
				s:draworder(40):xy(pn == PLAYER_1 and SCREEN_LEFT + 101 or SCREEN_RIGHT - 101, _screen.cy + 17):zoom(0.667)
			end,
		},
	}
	sidePanel[#sidePanel+1] = LoadActor(THEME:GetPathG("ScreenSelectMusic", "CourseContentsList"), pn)..{
		-- フレーム側が draworder(40) のため、それより上に出さないと隠れる。
		InitCommand = function(s) s:draworder(50):xy(ListX(pn), _screen.cy + 7):zoom(0.667) end,
		OnCommand = function(s)
			-- ScreenSelectMusic ではエンジンが Set / Show を呼んで表示を起動する。
			-- ScreenWithMenuElements にはその仕組みが無いため明示的に叩く。
			s:playcommand("Set")
			if cfg.Embedded then s:diffusealpha(1)
			else s:playcommand("Show") end

			-- 中身が構築されているかを事実として残す。
			local function Safe(f) local ok, v = pcall(f); return ok and tostring(v) or "?" end
			Trace(string.format("[" .. LOG_TAG .. "] contents(%s): items=%s course=%s trail=%s",
				ToEnumShortString(pn),
				Safe(function() return s:GetNumItems() end),
				Safe(function() return GAMESTATE:GetCurrentCourse():GetDisplayFullTitle() end),
				Safe(function() return GAMESTATE:GetCurrentTrail(pn) ~= nil end)))
		end,
		CourseRowChangedMessageCommand = function(s, p)
			if embeddedActive then
				local category = p and p.Category
				s:visible(not category)
				s:playcommand(category and "PauseScroll" or "ResetScroll")
			end
		end,
		SelectionCourseExitCommand = function(s) s:SetUpdateFunction(nil); s:stoptweening() end,
	}
	t[#t+1] = sidePanel
end

-- フッターをオーバーレイ側で描く。
-- オーバーレイは decorations より必ず上に描かれるため、decorations に任せると
-- 画面下端のカードがフッターに被さってしまう。
-- コース選択画面はホイールが画面本体の子で、FooterOnCommand=draworder,5 により
-- フッターが上に来る。その重なりを再現するため
-- metrics.ini [ScreenSelectDan] は ShowFooter=false にし、ここで最後に足す。
-- ---------------- 難易度選択(diff フェーズ) ----------------
-- パーツ・秒数・倍率・座標は ScreenSelectMusic overlay\TwoPartDiff\default.lua を
-- そのまま写している。数値を動かすと曲選択画面とズレるので注意。
--   ・枠位置       … xy(SCREEN_LEFT+302, SCREEN_CENTER_Y-10) / zoom 0.667
--   ・並べ方       … 選択中からの距離で xy(|slot|*-X_SPACING, slot*Y_SPACING)
--   ・選択中の項目 … zoom 1(非選択は 0.7)
--   ・イン         … diffusealpha(0):sleep(0.5):linear(0.1):diffusealpha(1)
--   ・アウト       … sleep(outdelay=1):linear(0.2):diffusealpha(0)
--
-- 未移植: ShockArrows(地雷の有無で出す表示)。
local DIFF_IN     = function(s) s:diffusealpha(0):sleep(0.5):linear(0.1):diffusealpha(1) end

-- 難易度パネルの六角クリアランプ(2026-10-01。選曲画面の TwoPartDiff の写し漏れを足した)。
-- 位置と大きさは TwoPartDiff と同じ(枠 84.6,-59 / zoom 0.75 の中に xy 29,13 / zoom 1.2)。
-- 光り方は共通の WideLamp.lua(本体は表示だけ、点滅はゴースト層の拡大、MFC は虹のリング)。
local HEX_LAMP_ENABLE = true
local HEX_LAMP_ZOOM   = 1.0   -- 2026-10-01(2 回目): 枠の内側を埋める(0.88 は右下に隙間)。位置は WideLamp.HexLampPos が左上基準で追従   -- TwoPartDiff と同じ(枠の内側に収める)
local HexWideLamp = nil
do
	local chunk = loadfile(THEME:GetPathG("","MusicWheelItem/WideLamp.lua"))
	local ok, m = pcall(function() return chunk and chunk() end)
	if ok and type(m) == "table" then HexWideLamp = m end
end
-- コースの記録 → 六角の画像名(_shared/grade hex/Cleared <名前>)。記録が無ければ nil。
-- 判定は Course NormalPart/grade.lua の DecideLamp と同じ(N.G. / ショックもミス)。
-- 位置はパネルの八角形の穴の中心(WideLamp.HexLampPos。穴が難易度ごとに 1px ずれている)
local function CourseHexPos(diff, lamp)
	if HexWideLamp and type(HexWideLamp.HexLampPos) == "function" then
		local ok, x, y = pcall(HexWideLamp.HexLampPos, ToEnumShortString(diff), lamp, HEX_LAMP_ZOOM)
		if ok and x then return x, y end
	end
	return 29, 13
end
local function CourseHexLamp(trail, p)
	local e = Courses[Cur]
	if not (e and e.course and trail) then return nil end
	local name
	pcall(function()
		local prof = PROFILEMAN:IsPersistentProfile(p) and PROFILEMAN:GetProfile(p) or PROFILEMAN:GetMachineProfile()
		local list = prof and prof:GetHighScoreList(e.course, trail)
		local hs = list and list:GetHighScores()
		local top = hs and hs[1]
		if top == nil then return end
		local misses = top:GetTapNoteScore("TapNoteScore_Miss") + top:GetTapNoteScore("TapNoteScore_CheckpointMiss")
			+ top:GetTapNoteScore("TapNoteScore_HitMine") + top:GetTapNoteScore("TapNoteScore_W5")
			+ top:GetHoldNoteScore("HoldNoteScore_LetGo") + top:GetHoldNoteScore("HoldNoteScore_MissedHold")
		local goods, greats = top:GetTapNoteScore("TapNoteScore_W4"), top:GetTapNoteScore("TapNoteScore_W3")
		local perfects, marv = top:GetTapNoteScore("TapNoteScore_W2"), top:GetTapNoteScore("TapNoteScore_W1")
		local modsA = string.lower(tostring(top:GetModifiers() or ""))
		local assist = string.find(modsA, "little", 1, true) or string.find(modsA, "nojumps", 1, true)
			or string.find(modsA, "noholds", 1, true) or string.find(modsA, "dizzyholds", 1, true)
		if assist and ((type(AssistFCPenalty) ~= "function") or AssistFCPenalty(top, trail) == 1) and tostring(top:GetGrade()) ~= "Grade_Failed" then
			name = "Assist"   -- アシストクリア(FC でもアシスト)
		elseif misses == 0 and top:GetScore() > 0 and (marv + perfects) > 0 then
			if (greats + perfects) == 0 then name = "MarvelousFC"
			elseif greats == 0 then name = "PerfectFC"
			elseif goods == 0 then name = "GreatFC"
			else name = "GoodFC" end
		elseif tostring(top:GetGrade()) ~= "Grade_Failed" then
			local mods = top:GetModifiers()
			name = (type(mods) == "string" and string.find(string.lower(mods), "lives", 1, true)) and "Risky" or "Cleared"
		else
			name = "Failed"
		end
	end)
	return name
end
local DIFF_OUTDLY = 1.0

-- 枠は参加プレイヤーごとに 1 枚(1P 左 / 2P 右)。名前 DiffFrameP1 / DiffFrameP2 で
-- DiffDecide がそのプレイヤーの枠だけを引く。EnterDiff / ExitDiff / DiffLayout はルートから両方へ届く。
-- (ループで包んでいるがインデントは元のまま。差分を追いやすくするため)
for _, pn in pairs(GAMESTATE:GetEnabledPlayers()) do
local DiffFrame = Def.ActorFrame{
	Name = "DiffFrame" .. ToEnumShortString(pn),
    CourseOptionsVisualHideMessageCommand=function(s)
        if embeddedActive and Phase=="diff" then SelectionOptionsBlink(s) end
    end,
    CourseOptionsVisualReturnMessageCommand=function(s)
        if embeddedActive and (Phase=="diff" or (Phase=="options" and OptionsFrom=="diff")) then
            SelectionOptionsPanelReturn(s)
        end
    end,
	InitCommand = function(s)
		s:draworder(COURSE_DIFF_ORDER):xy(DiffX(pn), DIFF_Y):zoom(DIFF_ZOOM):visible(false)
	end,
	EnterDiffCommand = function(s)
		s:finishtweening():visible(true):diffusealpha(1)
		s:playcommand("DiffLayout")
	end,
	-- キャンセル時。TwoPartDiff の SongUnchosenMessageCommand と同値。
	ExitDiffCommand = function(s)
		s:finishtweening():sleep(0.1):linear(0.2):diffusealpha(0):queuecommand("DiffHide")
	end,
	DiffHideCommand = function(s) s:visible(false):diffusealpha(1) end,
}

-- 難易度ごとに 1 枚ずつ用意し、そのコースに無い難易度は隠す。
-- 位置は「選択中からの距離」で決まるので、移動のたびに置き直す。
for order, diff in ipairs(DIFF_ORDER) do
	local panel = Def.ActorFrame{
		Name = "DiffPanel" .. order,

		DiffLayoutCommand = function(s)
			local entry = DiffEntryOf(diff)
			if not entry then s:visible(false) return end

			local slot  = entry.slot - DiffSelectedSlot(pn)
			local focus = (diff == DiffSelectedDiff(pn))

			s:visible(true)
			s:stoptweening():decelerate(0.2)
			s:zoom(focus and 1 or 0.7)
			s:xy(math.abs(slot) * DIFF_X_SPACING * DiffXSign(pn), slot * DIFF_Y_SPACING)
		end,

		-- 難易度グラフィック
		Def.ActorFrame{
			EnterDiffCommand  = DIFF_IN,
			DiffFadeOutCommand = function(s) s:sleep(DIFF_OUTDLY):linear(0.2):diffusealpha(0) end,
			-- HOLD : 決定の取り消し(長押しでオプションを開いたとき)。DiffDecide の逆
			DiffUndecideCommand = function(s) s:stoptweening():diffusealpha(1) end,
			Def.Sprite{
				Texture = THEME:GetPathB(DIFF_SCREEN, DIFF_DIR .. Model() .. ToEnumShortString(diff)),
				InitCommand = function(s) s:zoom(1):y(-2) end,
			},
		},

		-- 選択中を示す枠
		Def.Sprite{
			Texture = THEME:GetPathB(DIFF_SCREEN, DIFF_DIR .. "line"),
			InitCommand = function(s)
				s:y(-2)
				s:diffuseramp():effectcolor1(color("1,1,1,0")):effectcolor2(color("1,1,1,1")):effectperiod(0.5)
			end,
			EnterDiffCommand  = DIFF_IN,
			DiffLayoutCommand = function(s) s:visible(diff == DiffSelectedDiff(pn)) end,
		},

		-- Lv
		LoadFont("Difficulty Numbers")..{
			InitCommand       = function(s) s:xy(62, -17) end,
			DiffLayoutCommand = function(s)
				local entry = DiffEntryOf(diff)
				s:settext(entry and tostring(DiffMeterOf(entry)) or "")
			end,
			-- 片方が決定したあと Back で戻ると DiffDecide の x(40) が残るので、入り直しで戻す
			EnterDiffCommand  = function(s) s:finishtweening():x(62); DIFF_IN(s) end,
			DiffFadeOutCommand = function(s) s:sleep(DIFF_OUTDLY):linear(0.2):x(40):diffusealpha(0) end,
			DiffUndecideCommand = function(s) s:stoptweening():x(62):diffusealpha(1) end,
		},

		-- 六角のクリアランプ(TwoPartDiff と同じ位置)
		HEX_LAMP_ENABLE and Def.ActorFrame{
			InitCommand = function(s) s:xy(84.6, -59):zoom(0.75) end,
			EnterDiffCommand  = DIFF_IN,
			DiffFadeOutCommand = function(s) s:sleep(DIFF_OUTDLY):linear(0.2):diffusealpha(0) end,
			DiffUndecideCommand = function(s) s:stoptweening():diffusealpha(1) end,
			DiffLayoutCommand = function(s)
				local entry = DiffEntryOf(diff)
				s.hexLamp = entry and CourseHexLamp(entry.trail, DiffPn(pn)) or nil
				local body = s:GetChild("HexLamp")
				if body then
					if s.hexLamp then
						body:Load(THEME:GetPathG("_shared/grade hex/Cleared", s.hexLamp)):stopeffect():diffuse(color("1,1,1,1")):visible(true)
						if HexWideLamp and HexWideLamp.ApplyBodyFade then HexWideLamp.ApplyBodyFade(body, s.hexLamp) end
						body:xy(CourseHexPos(diff, s.hexLamp))
					else
						body:visible(false)
					end
				end
				s:playcommand("Refresh")   -- ゴースト層(GhostFrame の RefreshCommand)
			end,
			Def.Sprite{ Name = "HexLamp", InitCommand = function(s) s:xy(CourseHexPos(diff, nil)):zoom(HEX_LAMP_ZOOM):visible(false) end },
			(HexWideLamp and HexWideLamp.GhostFrame) and HexWideLamp.GhostFrame({ x = select(1, CourseHexPos(diff, nil)), y = select(2, CourseHexPos(diff, nil)), zoom = HEX_LAMP_ZOOM }, nil,
				function(f) local pf = f:GetParent() return pf and pf.hexLamp or nil end) or Def.Actor{},
		} or Def.Actor{},

		-- 決定時のフラッシュ
		Def.Sprite{
			Texture = THEME:GetPathB(DIFF_SCREEN, DIFF_DIR .. "flash"),
			InitCommand      = function(s) s:diffusealpha(0):y(-2) end,
			EnterDiffCommand = function(s)
				s:finishtweening():diffusealpha(0)
				s:sleep(0.3):linear(0.05):diffusealpha(1):sleep(0.05):linear(0.1):diffusealpha(0)
			end,
		},

		-- 決定時の OK / PLEASE WAIT 演出(選択中のパネルだけ)
		Def.ActorFrame{
			InitCommand = function(s) s:xy(-77, 8) end,

			Def.Sprite{
				Texture = THEME:GetPathB(DIFF_SCREEN, DIFF_DIR .. "eff"),
				InitCommand       = function(s) s:diffusealpha(0) end,
				EnterDiffCommand  = function(s) s:finishtweening():diffusealpha(0) end,
				DiffUndecideCommand = function(s) s:stoptweening():diffusealpha(0) end,
				DiffDecideCommand = function(s)
					if diff ~= DiffSelectedDiff(pn) then return end
					s:diffusealpha(1):linear(0.3):zoom(1):diffusealpha(0)
				end,
			},
			Def.Sprite{
				Texture = THEME:GetPathB(DIFF_SCREEN, DIFF_DIR .. "ok"),
				InitCommand       = function(s) s:diffusealpha(0):rotationy(-90):zoom(1.3):x(0):y(2) end,
				EnterDiffCommand  = function(s) s:finishtweening():diffusealpha(0):rotationy(-90):zoom(1.3) end,
				DiffUndecideCommand = function(s) s:stoptweening():diffusealpha(0):rotationy(-90):zoom(1.3) end,
				DiffDecideCommand = function(s)
					if diff ~= DiffSelectedDiff(pn) then return end
					s:diffusealpha(1):linear(0.1):zoom(0.9):rotationy(0)
				end,
			},
			Def.Sprite{
				Texture = THEME:GetPathB(DIFF_SCREEN, DIFF_DIR .. "wait"),
				InitCommand       = function(s) s:diffusealpha(0):rotationy(-90):zoom(1.2):y(48) end,
				EnterDiffCommand  = function(s) s:finishtweening():diffusealpha(0):rotationy(-90):zoom(1.2) end,
				DiffUndecideCommand = function(s) s:stoptweening():diffusealpha(0):rotationy(-90):zoom(1.2) end,
				DiffDecideCommand = function(s)
					if diff ~= DiffSelectedDiff(pn) then return end
					s:diffusealpha(1):linear(0.1):zoom(0.8):rotationy(0)
				end,
			},

			-- PLEASE WAIT の三点。点滅の位相をずらして流れて見せる。
			Def.Sprite{
				Texture = THEME:GetPathB(DIFF_SCREEN, DIFF_DIR .. "dot"),
				InitCommand       = function(s) s:diffusealpha(0):zoom(1):y(56):x(75) end,
				EnterDiffCommand  = function(s) s:stoptweening():diffusealpha(0) end,
				DiffUndecideCommand = function(s) s:stoptweening():diffusealpha(0) end,
				AnimateCommand    = function(s) s:sleep(0.2):diffusealpha(0):sleep(0.1):diffusealpha(1):sleep(0.1):queuecommand("Animate") end,
				DiffDecideCommand = function(s)
					if diff ~= DiffSelectedDiff(pn) then return end
					s:sleep(0.2):diffusealpha(1):playcommand("Animate")
				end,
			},
			Def.Sprite{
				Texture = THEME:GetPathB(DIFF_SCREEN, DIFF_DIR .. "dot"),
				InitCommand       = function(s) s:diffusealpha(0):zoom(1):y(56):x(85) end,
				EnterDiffCommand  = function(s) s:stoptweening():diffusealpha(0) end,
				DiffUndecideCommand = function(s) s:stoptweening():diffusealpha(0) end,
				AnimateCommand    = function(s) s:sleep(0.1):diffusealpha(0):sleep(0.2):diffusealpha(1):sleep(0.1):queuecommand("Animate") end,
				DiffDecideCommand = function(s)
					if diff ~= DiffSelectedDiff(pn) then return end
					s:sleep(0.3):diffusealpha(1):playcommand("Animate")
				end,
			},
			Def.Sprite{
				Texture = THEME:GetPathB(DIFF_SCREEN, DIFF_DIR .. "dot"),
				InitCommand       = function(s) s:diffusealpha(0):zoom(1):y(56):x(95) end,
				EnterDiffCommand  = function(s) s:stoptweening():diffusealpha(0) end,
				DiffUndecideCommand = function(s) s:stoptweening():diffusealpha(0) end,
				AnimateCommand    = function(s) s:diffusealpha(0):sleep(0.3):diffusealpha(1):sleep(0.1):queuecommand("Animate") end,
				DiffDecideCommand = function(s)
					if diff ~= DiffSelectedDiff(pn) then return end
					s:sleep(0.4):diffusealpha(1):playcommand("Animate")
				end,
			},
		},
	}

	DiffFrame[#DiffFrame+1] = panel
end

t[#t+1] = DiffFrame
end -- for pn (DiffFrame)

-- ---------------- メニュータイマー ----------------
-- (2026-09-23 に作り直し。→ docs/menu-timer.md)
-- エンジンのタイマー(画面の子 "Timer" = MenuTimer。GetChild で取れる)の残りを 0.1 秒ごとに読む。
-- exe で確定した事実:
--   ・MenuTimer は 0 になると Stop してから SM_MenuTimer を**最前面の画面**へ投げる。ポップアップ
--     (オプション / ↔)が積まれているとそちらへ届き、オプションだけが閉じて(保存される)この画面には何も来ない。
--   ・ScreenWithMenuElements は SM_MenuTimer で MenuStart を呼ぶだけで Screen::MenuStart は何もしない
--     = コース / 段位の時間切れは元からテーマの見張りが担う。
-- 00 のときの処理:
--   list    … 難易度パネルへ(EnterDiffPhase が残り 10 秒未満なら 20 秒に置き直す)。カテゴリの上なら先頭のコースへ
--   diff    … 未決定の全員を決めてプレイへ
--   options / sortlist … 閉じるのを待ち、戻ったフェーズで上のとおり(PendingExpire)
-- 残り秒数が読めない環境では metrics の秒数を自前で数える(従来どおり。+10 は効かない)。
--
-- IMPORTANT: 長い sleep をルートのアクターに積んではいけない(ルートには WatchOptions などの
-- queuecommand を後から積むため)。計測は専用の子アクターに持たせる。
t[#t+1] = Def.Actor{
	Name = "MenuTimerWatch",
	OnCommand = function(s)
		if TIMER_SECONDS <= 0 then return end
		TimerScreen = SCREENMAN:GetTopScreen()
		TimerStartedAt = GetTimeSinceStart()
		-- CARRY : 選曲 / 相手側(コース ⇔ 段位)/ スタイル切替の作り直し から来た直後なら
		-- 残り秒数と +10 の使用済みを引き継ぐ(→ docs/menu-timer.md)
		if not cfg.Embedded and type(MenuTimerCarryIn) == "function" then MenuTimerCarryIn(TimerScreen, SCREEN_NAME) end
		-- On が 2 度来ても見張りを 2 本にしない
		s:stoptweening():queuecommand("TimerPoll")
	end,
	TimerPollCommand = function(s)
		if not embeddedActive then return end
		local sec = nil
		if type(MenuTimerSeconds) == "function" then sec = MenuTimerSeconds(TimerScreen) end
		-- CARRY : 次の画面が引き継げるように、いまの残りを控える(最前面が自分かポップアップのときだけ)
		if type(MenuTimerRecord) == "function" then
			local top = SCREENMAN:GetTopScreen()
			local name = top and top:GetName() or ""
			if top == TimerScreen or MenuTimerIsPopupName(name) then MenuTimerRecord(TimerScreen, SCREEN_NAME) end
		end
		if sec == nil then
			if not TimerReadFailed then
				TimerReadFailed = true
				Trace("[" .. LOG_TAG .. "] menu timer: 残り秒数が読めないので自前で数えます(+10 / 20 秒は効きません)")
			end
			sec = TIMER_SECONDS - (GetTimeSinceStart() - (TimerStartedAt or GetTimeSinceStart()))
		end
		if sec > 0 then
			TimerExpired = false
		elseif not TimerExpired and not SELECTION_LAYOUT_BUSY then
			TimerExpired = true
			local wasList = (Phase == "list")
			if Phase == "list" or Phase == "diff" then
				MESSAGEMAN:Broadcast("CourseWheelTimerExpired")
			else
				PendingExpire = true
				Trace("[" .. LOG_TAG .. "] menu timer: 00(phase=" .. tostring(Phase) .. ")。閉じるまで待ちます")
			end
			-- 読めない環境向け: 難易度パネルへ移った分の 20 秒を自前の計測にも反映する
			if TimerReadFailed and wasList then
				TimerStartedAt = GetTimeSinceStart() - (TIMER_SECONDS - (MENUTIMER_DIFF_SECONDS or 20))
			end
		end
		if PendingExpire and (Phase == "list" or Phase == "diff") and not Locked and not SELECTION_LAYOUT_BUSY then
			PendingExpire = false
			Trace("[" .. LOG_TAG .. "] menu timer: ポップアップが閉じたので時間切れの処理をします phase=" .. tostring(Phase))
			MESSAGEMAN:Broadcast("CourseWheelTimerExpired")
		end
		s:sleep(TIMER_POLL_SECONDS):queuecommand("TimerPoll")
	end,
}

-- ---------------- BGM ----------------
-- ScreenSelectDan は ScreenWithMenuElements なので、エンジンは BGM を鳴らさない。
-- 通常の選曲画面と同じ曲を鳴らす(音源の決め方は CourseBgmPath())。
--
-- 2026-09-10: 実体は常駐レイヤーの BGAnimations/_SelectBGM.lua に移した。ここは
-- MESSAGEMAN で「この曲を鳴らして / 画面を抜ける」を頼むだけ。同じ曲が鳴っていれば常駐側が
-- 何もしないので、選曲画面 ⇔ コース / 段位、Single ⇔ Double の切替で BGM が途切れない。
-- 世代番号 SELECT_BGM_GEN は選曲画面の依頼側(SelectBGM/default.lua)と共有。
-- IMPORTANT: 依頼は InitCommand ではなく OnCommand で送る(画面は前の画面のあいだに事前準備される
-- ことがあり、Init で頼むとそこで鳴り始める。選曲画面で 2026-09-10 に実機で発生)。
t[#t+1] = Def.Actor{
	Name = "Bgm",
	OnCommand = function(s)
		SELECT_BGM_GEN = (tonumber(SELECT_BGM_GEN) or 0) + 1
		if not SELECT_BGM_PLAYER_READY then
			Trace("[" .. LOG_TAG .. "] 常駐の BGM プレイヤー(_SelectBGM.lua)が居ません。再起動が要ります")
		end
		MESSAGEMAN:Broadcast("SelectBGM", { op = "claim", path = CourseBgmPath(), who = SCREEN_NAME })
		-- 選曲画面で曲の試聴のために一時停止したまま来ることがあるので、再開も頼む(鳴っていれば何もしない)
		MESSAGEMAN:Broadcast("SelectBGM", { op = "resume", who = SCREEN_NAME })
	end,
	OffCommand = function(s)
		local nextName = nil
		pcall(function() nextName = SCREENMAN:GetTopScreen():GetNextScreenName() end)
		MESSAGEMAN:Broadcast("SelectBGM", { op = "release", next = nextName, who = SCREEN_NAME })
	end,
}

-- ---------------- ターゲットスコア ----------------
-- パネルの中身は ScreenSelectMusic のものをそのまま使う。
-- Scores / Detail とも内部で IsCourseMode() を見てコースと Trail から値を取り、
-- 表示条件も CurrentCourseChanged に対応済みなので、載せるだけで動く。
-- SyncGameState がカーソル移動のたびに CurrentCourseChanged を送るため追従する。
if not cfg.Embedded then
	t[#t+1] = LoadActor(THEME:GetPathB("ScreenSelectMusic","overlay/TargetScore"))
end

if cfg.Embedded then
	-- Initは動的ロードのthread変数スコープ外になるので、そこでもLoadingScreenに依存しない。
	t[#t+1] = LoadActor(THEME:GetPathG(SCREEN_NAME, "Footer")) .. {
		Name = "Footer",
		InitCommand = function(self)
			self:name("Footer")
			ActorUtil.LoadAllCommandsAndSetXY(self, SCREEN_NAME)
		end,
	}
else
	t[#t+1] = StandardDecorationFromFile("Footer", "Footer")
end

-- カテゴリの空表示を画面に入った時点で 1 回反映する。
-- コースが 1 本も無い環境では最初からカテゴリに乗る。
-- IMPORTANT: 受け側より後に OnCommand が走るよう、t の一番最後に置くこと。
-- IMPORTANT: ルート(t)の OnCommand は届かないことがあるため子から流す。
t[#t+1] = Def.Actor{ OnCommand = function(s) BroadcastRowKind() end }


-- 同じScreen内で表示を外すときは、入力コールバックと監視を必ず無効化する。
-- 画面遷移のOffアニメーション／BGM停止は行わず、hostがそのまま次の表示へ切り替える。
if cfg.Embedded then
	for i, definition in ipairs(t) do
		-- GetChildrenで無名の兄弟が同じキーにならないよう、一意の名前を付ける。
		if type(definition) == "table" and not definition.Name then definition.Name = "CoursePart" .. i end
	end
	-- 動的追加時はroot Initに依存しない。子のInitを再実行せず、rootの状態だけ初期化する。
	t.SelectionCourseEnterCommand = t.InitCommand
	t.SelectionCourseExitCommand = function(self)
		embeddedActive, Locked, Phase = false, true, "inactive"
		if inputScreen and inputCallback then
			pcall(function() inputScreen:RemoveInputCallback(inputCallback) end)
			inputCallback = nil
		end
		self:stoptweening()
		local watch = self:GetChild("MenuTimerWatch")
		if watch then watch:stoptweening() end
		-- 削除まで残すのは左右の退場パネルだけ。ホイール／難易度／Footerは即座に隠す。
		for name, child in pairs(self:GetChildren()) do
			if not string.find(name, "^SidePanel") and not string.find(name, "^OptionNotice") then
				child:visible(false)
			end
		end
	end
end
t[#t+1]=Def.Actor{
    SelectionOptionsClosingMessageCommand=function(self)
        if not embeddedActive or Phase~="options" or cfg.optionsVisualReturned then return end
        cfg.optionsVisualReturned=true
        MESSAGEMAN:Broadcast("CourseOptionsVisualReturn")
    end,
}
return t
