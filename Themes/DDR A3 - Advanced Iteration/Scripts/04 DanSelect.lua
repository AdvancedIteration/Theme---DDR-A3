-- =============================================================
-- 段位認定の導線 / 置き場所: Scripts\04 DanSelect.lua
--
-- 段位認定の選択条件とソートの導線をまとめる。
-- 2026-10-09: 段位は「コースから選ぶ」の Dan / Dan - バージョン名フォルダへ統合。
-- CanSelectDan はフォルダの表示条件として引き続き使用する。
-- 実プレイは従来どおりNonstop + IsDanCourseの制限・段位演出で扱う。
--
-- 依存: Scripts\Dan.lua … IsDanCourse
-- =============================================================

-- 段位認定を選べる条件
--   テーマカラーが Gold(White では段位を出さない)
--   1st Stage または EVENT MODE(コースモードと同条件)
--   versus プレイではない
function CanSelectDan()
	if GetCurrentModel() ~= "Gold" then return false end
	-- ゲストは段位認定を選べない(→ Scripts/07 Card.lua)
	if type(AnyGuestPlayer) == "function" and AnyGuestPlayer() then return false end
	if not (PREFSMAN:GetPreference("EventMode") or GAMESTATE:GetCurrentStageIndex() == 0) then
		return false
	end
	local style = GAMESTATE:GetCurrentStyle()
	if style and style:GetStyleType() == "StyleType_TwoPlayersTwoSides" then return false end
	return true
end

-- 通常のコースモードを選べる条件(従来どおり)
function CanSelectCourse()
	return (PREFSMAN:GetPreference("EventMode") or GAMESTATE:GetCurrentStageIndex() == 0) and true or false
end

-- =============================================================
-- CATEGORY : 並び替えのカテゴリ(本家 DDR A3 の「〜から選ぶ」)
--
-- ここの順番がそのままホイールの並び順になる。段違い 2 列の配置もこの順で決まる。
-- 名前に Cat を付けているのは、metrics の "<名前>Color" が TitleColor /
-- GroupColor のような既存メトリック名とぶつからないようにするため。
--
-- IMPORTANT: 実際の並び替えはカスタム項目のコマンドではできない。
-- "sort,X" を書いてもエンジンは無視する(実機ログで確認済み)。
-- BGAnimations/ScreenSelectMusic decorations/InputHandler.lua が
-- CategorySortOrder() を引いて ChangeSort() を呼ぶ。
-- =============================================================

-- 並びは本家に合わせる(2026-09-09 ユーザー指定)。左上から**交互に**:
--   曲名 / ジャンル / バージョン / クリアランク / BPM / レベル / コース / 段位
-- (Course と Dan は下の CustomWheelItems が末尾に足す)
-- エンジンTopGradesにはP1/P2派生が無いが、自前RankSortでは各側の個人記録を分ける。
-- CatSelection = DDR SELECTION(SortOrder_Preferred。Other/SongManager PreferredSongs.txt の 7 フォルダ。→ docs/ddr-selection.md)
CATEGORY_ITEMS = { "CatTitle", "CatGenre", "CatVersion", "CatSelection", "CatRankP1", "CatRankP2", "CatBpm", "CatLevel", "CatPickup" }

-- 並び替えではなく画面遷移になる項目
CATEGORY_SCREENS = {
	Course = "ScreenSelectCourse",
	Dan    = "ScreenSelectDan",
}

-- その項目を出してよいか。コース/段位には表示条件がある
-- (段位はテーマカラーが Gold のときだけ、など)。
-- 選曲ホイール・コース/段位のホイール・↔ 同時押しのポップアップが
-- ばらばらの判定にならないよう、ここに集約する。
COURSE_GROUP_ENABLE = true
function CanSelectCategory(name)
	if name == "CatPickup" then return type(PickupHasCandidates)=="function" and PickupHasCandidates() end
	if name == "CatRankP1" then return GAMESTATE:IsPlayerEnabled(PLAYER_1) end
	if name == "CatRankP2" then return GAMESTATE:IsPlayerEnabled(PLAYER_2) end
	if name == "Course" then return CanSelectCourse() end
	if name == "Dan"    then return COURSE_GROUP_ENABLE ~= true and CanSelectDan() end
	return true
end

-- 難易度 → レベルソートの並び順。SINGLE / DOUBLE で別系統。
-- DoubleBeginnerMeter は存在しないので DOUBLE の BEGINNER は Easy に寄せる。
local METER_SORT = {
	Beginner  = { "SortOrder_BeginnerMeter",  "SortOrder_DoubleEasyMeter" },
	Easy      = { "SortOrder_EasyMeter",      "SortOrder_DoubleEasyMeter" },
	Medium    = { "SortOrder_MediumMeter",    "SortOrder_DoubleMediumMeter" },
	Hard      = { "SortOrder_HardMeter",      "SortOrder_DoubleHardMeter" },
	Challenge = { "SortOrder_ChallengeMeter", "SortOrder_DoubleChallengeMeter" },
}

-- 「レベルから選ぶ」は選択中の難易度でフォルダ分けする(ScreenSortList と同じ考え方)
local function LevelSortOrder()
	local pn = GAMESTATE:GetMasterPlayerNumber()
	local steps = pn and GAMESTATE:GetCurrentSteps(pn)
	local diff = steps and ToEnumShortString(steps:GetDifficulty()) or "Easy"
	local pair = METER_SORT[diff] or METER_SORT.Easy

	local style = GAMESTATE:GetCurrentStyle()
	local isDouble = style ~= nil and string.find(string.lower(style:GetName()), "double") ~= nil
	return isDouble and pair[2] or pair[1]
end

-- カテゴリ名 → ソート順。並び替えではない項目(Course / Dan)は nil を返す。
--
-- CatVersion は SortOrder_Preferred ではなく Group を使う。Preferred は
-- Other/SongManager PreferredSongs.txt に列挙された曲しか出さず、この環境では
-- 200 曲中 1 曲しか一致しないため(実データで確認済み)。フォルダ名を
-- "01 - 〜" のように付ければ Group でも本家の並びを再現できる。
function CategorySortOrder(name)
	if name == "CatTitle"   then return "SortOrder_Title"     end
	if name == "CatGenre"   then return "SortOrder_Genre"     end
	if name == "CatVersion" then return "SortOrder_Group"     end
	if name == "CatSelection" then return "SortOrder_Preferred" end
	if name == "CatRank" or name == "CatRankP1" or name == "CatRankP2" then return "SortOrder_TopGrades" end
	if name == "CatBpm"     then return "SortOrder_BPM"       end
	if name == "CatLevel"   then return LevelSortOrder()      end
	return nil
end

-- ソート → カテゴリ名(該当が無ければ nil)。
local function CategoryNameForSort(so)
	so = tostring(so)
	if so == "SortOrder_Title"     then return "CatTitle"   end
	if so == "SortOrder_Genre"     then return "CatGenre"   end
	if so == "SortOrder_Group"     then return "CatVersion" end
	if so == "SortOrder_Preferred" then return "CatSelection" end
	if so == "SortOrder_TopGrades" then
		return type(RankSortResolveCategory) == "function" and RankSortResolveCategory("CatRank") or "CatRankP1"
	end
	if so == "SortOrder_BPM"       then return "CatBpm"     end
	if string.find(so, "Meter")    then return "CatLevel"   end
	return nil
end

-- 今のソートに対応するカテゴリ名(無ければ nil)。ボタンの色と、一覧の末尾へ回す判定に使う。
function CurrentCategoryName()
	return CategoryNameForSort(GAMESTATE:GetSortOrder())
end

-- IMPORTANT: **ログイン後いちばん最初の選曲画面でエンジンが使うソート**のカテゴリ名。
-- metrics.ini [GameState] DefaultSort(このテーマは "Group" = バージョンから選ぶ)。
-- エンジンはプロファイルの <SortOrder> を**セッション終了時に書くが、読み戻さない**
-- (2026-09-05 実機で確認。レベルソートで終わった次のログインがバージョンから選ぶになる)。
-- 入場時の一覧はこの値で組む。理由は CustomWheelItems() のコメントを参照。
function EntryCategoryName()
	local so = nil
	local ok = pcall(function() so = THEME:GetMetric("GameState", "DefaultSort") end)
	if not ok or so == nil or so == "" then return nil end
	so = tostring(so)
	-- メトリックは "Group" のような短い名前で入っている。Lua の列挙名に揃える。
	if string.sub(so, 1, 10) ~= "SortOrder_" then so = "SortOrder_" .. so end
	return CategoryNameForSort(so)
end

-- コース/段位の画面からカテゴリを選んだときに、選曲画面へ持ち越すための置き場。
-- あちらの画面はエンジンのホイールを持たないため、その場では ChangeSort できない。
-- 選曲画面に入った時点で BGAnimations/ScreenSelectMusic decorations/default.lua が
-- これを取り出して並び替える。
PENDING_CATEGORY = nil

function SetPendingCategory(name)
	PENDING_CATEGORY = name
end

-- 取り出したら消す(戻ってくるたびに並び替わってしまわないように)
function TakePendingCategory()
	local name = PENDING_CATEGORY
	PENDING_CATEGORY = nil
	return name
end

-- IMPORTANT: 最後にエンジンへ返した一覧。
-- metrics の CustomWheelItemNames はエンジン側でキャッシュされることがあり、
-- 呼ぶたびに違う値を返すと「エンジンが並べた項目」と食い違う。位置から項目名を
-- 割り出す側(InputHandler)と、項目数を数える側(Graphics/MusicWheelItem/GridPad.lua)は
-- この値を読むこと。CustomWheelItems() を直接呼び直してはいけない。
CUSTOM_WHEEL_ITEMS_LAST = nil

-- CATEGORY : これから開くカテゴリ(並び替えを当てる直前だけ入る)。
--
-- IMPORTANT: metrics の CustomWheelItemNames は **画面に入ったときの 1 回しか
-- 評価されない**(2026-09-05 の実機ログで確定。07:55:15 に 1 回だけ評価された後、
-- :16 / :26 / :35 と 3 回ソートが変わっても [Category] CustomWheelItems は 1 件も増えなかった)。
-- そのため「開いているカテゴリを末尾へ移す」には、並び替えの直前に
-- THEME:ReloadMetrics() で評価し直させる必要がある。その時点では
-- GAMESTATE:GetSortOrder() がまだ古い値なので、行き先をここで渡す。
-- 設定と解除は ApplyCategorySort()。
CATEGORY_OPENING = nil

-- CATEGORY : 最後に開いたカテゴリを覚えておくマシン共通 pref。
-- 置き場所は Save/UserPrefs/DDR A3/LastCategory.cfg。
--
-- IMPORTANT: **ログイン直後、CustomWheelItems() が評価される時点では
-- GAMESTATE:GetSortOrder() が nil を返す**(2026-09-05 実機ログで確定。
-- `[Category] CustomWheelItems sort=nil opened=nil`)。前回のソートが復元されるのは
-- その後なので、開いているカテゴリを末尾に置けなかった。
--
-- 入場後に当て直す手も試したが不可だった。ChangeSort は
--   * 同じソートを渡すと何もせず false
--   * 入場直後はホイールがロック中で、違うソートを渡しても false
--   * しかも**失敗しても GAMESTATE のソートだけ書き換わる**(ソートの記憶が壊れる回帰になった)
-- そのため、エンジンに頼らず**テーマ側で覚えておく**方式にした。
local CATEGORY_PREF = "LastCategory"

function SaveLastCategory(name)
	if type(name) ~= "string" or name == "" then return end
	-- ゲストだけのプレイは「前回のソート」を上書きしない(次にプロファイルで遊ぶ人の復元を崩さない)
	if type(AllGuestPlayers) == "function" and AllGuestPlayers() then return end
	pcall(function() WritePrefToFile(CATEGORY_PREF, name) end)
end

-- 覚えた値。カテゴリ名として無効なら nil。
-- IMPORTANT: ReadPrefFromFile は**ファイルが無いと毎回ログにエラーを吐く**ので、
-- 無ければ空で作ってから返す(IsConstantOptionEnabled と同じ作法)。
function LoadLastCategory()
	local v
	local ok = pcall(function() v = ReadPrefFromFile(CATEGORY_PREF) end)
	if not ok or v == nil then
		pcall(function() WritePrefToFile(CATEGORY_PREF, "") end)
		return nil
	end
	if type(RankSortResolveCategory) == "function" then
		local rank=RankSortResolveCategory(v)
		if rank then return rank end
	end
	if type(CATEGORY_ITEMS) == "table" then
		for _, name in ipairs(CATEGORY_ITEMS) do
			if v == name then return v end
		end
	end
	return nil
end

-- metrics.ini の [MusicWheel] CustomWheelItemNames から呼ばれる。
-- 選曲ホイールに出す項目名をカンマ区切りで返す。
function CustomWheelItems()
	local names = {}
	-- IMPORTANT: 2026-09-05 に「今開いているカテゴリを隠す」処理をやめた(ユーザー指示)。
	-- 本家は開いているカテゴリも**出したまま、選択中の色を付ける**。
	-- 色を付けるのは Graphics/MusicWheelItem Custom NormalPart.lua(CurrentCategoryName で判定)。
	--
	-- さらに本家は、開いているボタンを**一覧の最後**に置く。カスタム項目はホイールの
	-- 末尾に並び、ホイールは循環しているので、最後の項目の次は 1 周して最初のフォルダになる。
	-- = 「開いているソートボタンの直下からそのカテゴリの最初のフォルダが始まる」。
	-- IMPORTANT: **エンジンはソートごとに組んだ一覧をキャッシュする**(2026-09-05 実機で確定)。
	-- SM5 の MusicWheel は m_WheelItemDatas[SortOrder] を持ち、そのソートを最初に使うときだけ
	-- 組んで以後は使い回す。ReloadMetrics() でこの関数は評価し直されるが、**既に組んだ
	-- 一覧は作り直されない**(無効化する Lua API は無い。ReloadSongList は exe に存在しない)。
	-- つまり「ソート S の一覧」は S を最初に開いた瞬間の opened で固定される。カテゴリで
	-- 開く経路では opened = そのカテゴリなので常に正しいが、**画面に入った時点のソート
	-- (S0)だけは別**で、ここで opened を間違えるとそのカテゴリを選んだときだけ永久に
	-- ずれる(実機: バージョンから選ぶだけ見出しが離れる)。
	--
	-- ログイン直後はその S0 の評価中で、GetSortOrder() はまだ nil を返す。
	-- S0 は metrics.ini の DefaultSort なので、そのカテゴリを使う(→ EntryCategoryName)。
	-- 前回のソート(LastCategory)は入場後に InputHandler の RestoreSortCommand が当て直す。
	-- あちらは別のソートなので新しく一覧が組まれ、そちらも正しい並びになる。
	local opened = CATEGORY_OPENING or CurrentCategoryName() or EntryCategoryName()

	for _, name in ipairs(CATEGORY_ITEMS) do
		if name ~= opened and name ~= "CatPickup" and CanSelectCategory(name) then names[#names+1] = name end
	end
	if CanSelectCategory("Course") then names[#names+1] = "Course" end
	if CanSelectCategory("Dan")    then names[#names+1] = "Dan"    end
	if opened ~= "CatPickup" and CanSelectCategory("CatPickup") then names[#names+1] = "CatPickup" end
	-- 開いているカテゴリは最後 = 最初のフォルダの直上
	if opened ~= nil and CanSelectCategory(opened) then names[#names+1] = opened end

	CUSTOM_WHEEL_ITEMS_LAST = table.concat(names, ",")
	-- 切り分け用: ログイン直後は sort=nil で opened が EntryCategoryName() 由来になる。
	-- ここで出た並びが、そのソートのキャッシュとして画面を出るまで固定される。
	Trace(string.format("[Category] CustomWheelItems sort=%s opened=%s -> %s",
		tostring(GAMESTATE:GetSortOrder()), tostring(opened), CUSTOM_WHEEL_ITEMS_LAST))
	return CUSTOM_WHEEL_ITEMS_LAST
end

-- CATEGORY : 並び替えを当てつつ、開いたボタンをホイールの末尾
-- (= 1 周して最初のフォルダの直上)へ移す。カテゴリを開く経路 3 つの共通入口。
--   1. ホイールのカテゴリボタン       … InputHandler.lua の HandleCategory
--   2. コース/段位から戻ってきたとき  … InputHandler.lua の PendingCategoryCommand
--   3. ↔ ポップアップ                 … ScreenSortList overlay/default.lua
--
-- IMPORTANT: 一覧を作る CustomWheelItems() は metrics 経由で **画面に入った 1 回しか
-- 評価されない**(→ CATEGORY_OPENING のコメント)。ReloadMetrics() で評価し直させてから
-- ChangeSort する。効かない / 副作用が出るときは CATEGORY_REORDER を false にすれば、
-- 並び替えだけが従来どおり動く(ボタンの順序は据え置きになる)。
CATEGORY_REORDER = true

function ApplyCategorySort(mw, name, sort)
	if mw == nil or sort == nil then return false end

	-- 切り分け用の読み方(2026-09-05 に実機で確認済み):
	--   この直後に [Category] CustomWheelItems が 1 本増える = metric の再評価は効いている
	--   さらに changed=true まで出る          = ホイールも組み直された(表示が変わる)
	-- 「CustomWheelItems は増えるのに表示が変わらない」ときは ChangeSort が
	-- false を返している(下の同じソート対策を参照)。
	Trace(string.format("[Category] open name=%s sort=%s reorder=%s",
		tostring(name), tostring(sort), tostring(CATEGORY_REORDER)))

	-- 組み直しに失敗したときに戻すための、エンジンが実際に使っている順序
	local before = CUSTOM_WHEEL_ITEMS_LAST

	if CATEGORY_REORDER then
		CATEGORY_OPENING = name
		local ok, err = pcall(function() THEME:ReloadMetrics() end)
		if not ok then
			Trace("[Category] ReloadMetrics に失敗(順序は据え置き): " .. tostring(err))
		end
	end

	MESSAGEMAN:Broadcast("MusicWheelSort")

	-- IMPORTANT: **ChangeSort に「別のソート」を経由させてはいけない**(2026-09-05、実害あり)。
	-- 一度そうしたところ、失敗して false を返す場合でも **GAMESTATE のソートだけは
	-- 書き換わる**ことが実機ログで分かった。経由用に渡した SortOrder_Title が残り、
	-- 「最後に選んだソートが記憶されない」という回帰になった。ChangeSort は 1 回だけ。
	--
	-- なお ChangeSort は次の 2 つの場合に false を返して何もしない。
	--   * 同じソートを渡したとき(LuaDocumentation: "Returns true if the order was changed")
	--   * ホイールがロック中(入場直後。違うソートを渡しても false になる)
	-- そのため「入場後に同じソートを当て直して並べ直す」ことはできない。
	-- ログイン直後は下の CATEGORY_PREF(前回のカテゴリを覚えておく)で対処する。
	local changed = false
	local okSort, errSort = pcall(function() changed = mw:ChangeSort(sort) end)

	-- IMPORTANT: ここまで解除しない(metric の評価が ReloadMetrics の中か
	-- ChangeSort の中かに関わらず、正しい行き先を渡すため)。
	CATEGORY_OPENING = nil

	if not okSort then
		Trace("[Category] ChangeSort に失敗: " .. tostring(errSort))
		CUSTOM_WHEEL_ITEMS_LAST = before
		return false
	end
	if changed == false then
		-- 組み直されていない = metric とエンジンがズレている。そのままだと
		-- InputHandler の SelectedCategory() と GridPad の行揃えが壊れるので、
		-- **エンジンが実際に使っている順序**(呼ぶ前の値)へ戻す。並べ直しは諦める。
		Trace("[Category] 組み直されなかった。一覧を呼ぶ前の順序へ戻す: " .. tostring(before))
		CUSTOM_WHEEL_ITEMS_LAST = before
		return false
	end

	-- 次回ログイン時の並び順のために覚えておく(→ SaveLastCategory)
	SaveLastCategory(name)

	-- 並び替えでフォルダは閉じた状態になる。マウス操作用の開閉状態
	-- (Graphics/MusicWheelItem Song NormalPart/default.lua のグローバル curFolder)も揃える。
	curFolder = ""
	return true
end

-- CATEGORY : ModeMenu(ソートボタンのみ)に並べる項目。metrics.ini の
-- [MusicWheel] ModeMenuChoiceNames=ModeMenuItems() から呼ばれる。
--
-- IMPORTANT: **ここはテーマのカテゴリとは別の一覧**で、名前は metrics の `Choice<名前>`、
-- 表示名は Languages の `[MusicWheel] <名前>Text` から引かれる(2026-09-09 に実機で確定)。
--
-- IMPORTANT: **`Preferred` を入れてはいけない。** エンジン既定の一覧には Preferred と Group が
-- 両方入っていて、対訳が `PreferredText` = 「バージョンから選ぶ」/ `GroupText` = 「全てのグループ
-- から選ぶ」なので **同じ意味の項目が 2 つ並ぶ**。しかも中身は逆で、
-- **このテーマの「バージョンから選ぶ」は SortOrder_Group**(Preferred はこの環境では
-- 1 曲しか出ない。→ docs/category.md)。よって Group だけを残し、対訳を「バージョン」に直した。
--
-- レベルは難易度とスタイルで変わるので、CatLevel と同じ LevelSortOrder() から
-- 対応する Choice 名(EasyMeter / DoubleHardMeter など)を作る。
function ModeMenuItems()
	local meter = "EasyMeter"
	local ok, so = pcall(LevelSortOrder)
	if ok and type(so) == "string" then
		meter = (string.gsub(so, "^SortOrder_", ""))
	end
	local names = { "Title", "Genre", "Group", "TopGrades", "Bpm", meter }
	-- 新レベルソートが有効ならレベルを外す(2026-10-07 ユーザー確定。レベルは自前ホイールの画面で選ぶ)。
	-- IMPORTANT: 5 項目(奇数)になる。ボタンの重なり(→ docs/category.md)は実機で確認する
	if type(LevelSortAllUse) == "function" and LevelSortAllUse() then table.remove(names) end
	local list = table.concat(names, ",")
	Trace("[Category] ModeMenuItems -> " .. list)
	return list
end

-- 自前の ModeMenu(ScreenSelectLevel の「ソートボタンだけ」の状態。2026-10-08)に並べる項目と順番。
-- 表示条件は CanSelectCategory のまま(クリアランクは参加している側だけ / コース・段位は従来の条件)。
-- IMPORTANT: 開いているカテゴリのボタンを押すと、どの画面からでもここへ来る(選曲画面 = DDR SELECTION /
--   コース / 段位 は ScreenSelectLevel へ MODEMENU_PENDING を渡して移る)。エンジン内蔵の ModeMenu は使わない。
MODEMENU_CUSTOM = true   -- false でエンジン内蔵の ModeMenu(旧経路)に戻す(切り分け用)
MODEMENU_PENDING = nil   -- 別の画面から ScreenSelectLevel の ModeMenu へ移るときのカテゴリ名
MODEMENU_ORDER = { "CatTitle", "CatGenre", "CatVersion", "CatRankP1", "CatRankP2", "CatBpm", "CatLevel", "CatSelection", "Course", "Dan", "CatPickup" }
function ModeMenuNames()
	local names = {}
	for _, name in ipairs(MODEMENU_ORDER) do
		if CanSelectCategory(name) then names[#names + 1] = name end
	end
	return names
end

-- CATEGORY : ホイールを「ソートボタンのみ」にする(本家の挙動)。
-- 実体は**エンジン内蔵の ModeMenu**。並ぶ項目は metrics.ini [MusicWheel] の
-- ModeMenuChoiceNames で決まり、**テーマのカテゴリボタンとは別の一覧**。
-- IMPORTANT: 2026-09-05 に無効化したのは**入力方法**(`Up,Down,Up,Down` の誤爆)であって、
-- 機能そのものではない。→ docs/category.md
function ApplyModeMenuSort(mw)
	if mw == nil then return false end
	local ok, changed = pcall(function() return mw:ChangeSort("SortOrder_ModeMenu") end)
	Trace(string.format("[Category] ModeMenu へ切り替え ok=%s changed=%s",
		tostring(ok), tostring(changed)))
	if not ok then return false end
	curFolder = ""
	return changed and true or false
end

-- CATEGORY : 色の付いた(= いま開いている)ボタンをもう一度押したときの動作。
-- 並び替え直しではなく **開いているフォルダを全部閉じる**(本家と同じ。2026-09-05)。
-- 閉じる手段は Graphics/MusicWheelItem Song NormalPart/default.lua のマウス操作と同じ。
function CloseAllWheelSections(mw)
	if mw == nil then return false end
	local ok, err = pcall(function() mw:SetOpenSection("") end)
	if not ok then
		Trace("[Category] SetOpenSection に失敗: " .. tostring(err))
		return false
	end
	curFolder = ""
	return true
end

-- 段位中にライフゲージがバッテリー(残機制)へ切り替わるのを防ぐ。
--
-- Oni プレイモードでは既定のソングオプションがバッテリーになる場合があり、
-- そうなると段位ゲージが正しく動かない。段位コースを選んだ時点で
-- 明示的に Bar に戻しておく。
-- .crs 側に #LIVES を書いていない限り、この指定で上書きできる。
function EnsureDanLifeBar()
	if not IsDanCourse() then return end
	for _, level in ipairs({ "ModsLevel_Preferred", "ModsLevel_Stage", "ModsLevel_Song", "ModsLevel_Current" }) do
		pcall(function()
			local so = GAMESTATE:GetSongOptionsObject(level)
			if so and so.LifeSetting then so:LifeSetting("LifeType_Bar") end
		end)
	end
end
