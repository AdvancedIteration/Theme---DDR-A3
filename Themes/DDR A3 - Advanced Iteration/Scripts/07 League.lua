-- ---- GOLDEN LEAGUE(期間ごとの活動量でクラスが上下する仕組み)---------------
--
-- 本家 DDR A3 の期間イベント GOLDEN LEAGUE の意匠を、オフライン・単独プレイ向けに
-- 翻訳したもの。**本家の再現ではない**(本家の中核はオンラインのクラス内順位で、
-- それはオフラインに存在しないため「順位」ではなく「閾値」に置き換えてある)。
-- 設計・決定事項・潰した案はすべて docs/golden-league.md に集約してある。
-- 触る前に必ずそちらを読むこと。
--
-- このファイルが持っているもの:
--   段階 1  加点     … 1 ステージぶんのリーグスコアを本家の式で求めてプロファイルへ足す
--   段階 2  設定     … SYSTEM SETTING の GOLDEN LEAGUE / LEAGUE PERIOD の読み書き
--   段階 3  精算     … 期間の終わりにクラスを 1 段だけ動かし、演出とバッジを追従させる
-- 表示(ログイン/ログアウトのパネル、リザルトの帯)は段階 4。ここには無い。
--
-- IMPORTANT: **加点はリザルト、精算はログイン。** 混ぜないこと。
--   期間の途中でクラスが変わると、演出ローダー(読み込み時に 1 回だけ IsGoldenLeague() を
--   見る)と食い違って、ドアだけ前のクラスのまま出る。
--
-- IMPORTANT: このファイルは Scripts/ にあるので、**足した関数を使うには再起動が要る**。
--   消費側(ScreenEvaluation decorations/LeagueSaver)は type(...) == "function" で
--   確認してから呼び、欠けていたら何もしないに落としてある。
--
-- IMPORTANT: Scripts/04 Other.lua の League() / GoldenLeague() は **Off のとき nil を返す**。
--   演出側 10 か所がその戻り値を文字列連結しているので、**あれを書き換えると起動が止まる**。
--   ここからは読むだけで、書き戻しはしない(→ docs/golden-league.md K-1)。

-- === 調整値 =================================================================
-- ユーザーが実機の体感で追い込む値。本文中に数値を散らさない。

LEAGUE_TRACE = false                 -- [League] タグのログ。落ち着いたら false でよい
LEAGUE_ENABLE = true                -- false で加点そのものを止める(切り分け用)
LEAGUE_REQUIRE_PREF = true          -- true で「SYSTEM SETTING の GOLDEN LEAGUE が Off なら加点しない」
                                    -- (段階 2 で false から切り替えた。判定は LeagueEnabled())
LEAGUE_COURSE_MULTIPLIER = 4        -- 本家: コースプレーはスコアを 4 倍(コース 1 回 = 加算 1 回)
LEAGUE_EXCLUDE_AUTOPLAY = true      -- Autoplay を使った回は加点しない

-- 期間の選択肢(段階 2 の LEAGUE PERIOD 行で選ぶ)。既定は 2 週。
-- IMPORTANT: 日数ベースと曲数ベースは**決まるものが別物**。
--   1〜4 週 … どれだけ遊んだか(量)。遊ばない期間は進むので降格する
--   60〜240 曲 … 1 曲あたりどれだけ稼いだか(質)。遊ばない間は期間が進まない
LEAGUE_PERIODS = {
	{ key = "1W",   weeks = 1 },
	{ key = "2W",   weeks = 2 },
	{ key = "3W",   weeks = 3 },
	{ key = "4W",   weeks = 4 },
	{ key = "60S",  songs = 60,  weeks = 1 },
	{ key = "120S", songs = 120, weeks = 2 },
	{ key = "240S", songs = 240, weeks = 4 },
}
LEAGUE_PERIOD_DEFAULT = "2W"

-- クラス。**昇順**で持つ(0 = 所属なし)。
-- IMPORTANT: プロファイルの既存フィールド League は **0=NONE / 1=Gold / 2=Silver / 3=Bronze の
--   逆順**なので、そのまま足し引きしてはいけない。変換は段階 3 で 2 関数に閉じる
--   (→ docs/golden-league.md K-4)。
LEAGUE_RANK_NONE   = 0
LEAGUE_RANK_BRONZE = 1
LEAGUE_RANK_SILVER = 2
LEAGUE_RANK_GOLD   = 3
LEAGUE_RANK_NAMES  = { [0] = "NONE", [1] = "Bronze", [2] = "Silver", [3] = "Gold" }

-- 閾値 = LeagueBase x 期間の週数 x 係数。
--   ADVANCE[r] … クラス r から 1 つ上へ上がるのに要るポイント
--   KEEP[r]    … クラス r に留まるのに要るポイント(下回ると 1 段降格)
-- IMPORTANT: 昇格ラインと維持ラインを別に持つ(本家の 1000 位 / 2001 位のヒステリシスに相当)。
LEAGUE_FACTOR_ADVANCE = { [0] = 0.10, [1] = 0.50, [2] = 1.20 }
LEAGUE_FACTOR_KEEP    = { [1] = 0.10, [2] = 0.35, [3] = 0.90 }

LEAGUE_CALIBRATE_ENABLE = false     -- 基準値(LeagueBase)の自動校正。**段階 5 で true にする**
                                    -- IMPORTANT: 段階 3 では false のままにすること。
                                    -- 校正が入ると閾値が「その人の初回期間の実績」で決まるので、
                                    -- テスト目的の 1〜2 曲で期間を閉じると基準値が極端に低くなり、
                                    -- 以後どう遊んでも GOLD に貼り付く(R-5)。
                                    -- 段階 3 の確認は既定の基準値で行う。

-- 1 週あたりの基準ポイント。**初回の 1 期間だけこの既定値で走り、その期間の実績を
-- そのまま基準値にして以後は固定する**(LeagueBase)。
-- IMPORTANT: 素朴な「直近の移動平均」にしてはいけない。閾値が直近平均の関数だと、
--   たくさん遊ぶと基準が上がって昇格できず、遊ばなくなると基準が下がって降格しない。
--   どちらの向きでも追いかけっこになってクラスが動かなくなる(→ docs/golden-league.md)。
LEAGUE_BASE_DEFAULT = 187500

-- 曲数制のみ。値は常に60曲相当で保存し、期間変更で難易度を変えない。
LEAGUE_SONG_ADVANCE_DEFAULT = 150000
LEAGUE_SONG_KEEP_DEFAULT = 120000
LEAGUE_SONG_ADVANCE_MIN = 100000
LEAGUE_STRONG_PERIODS = 2
LEAGUE_STRONG_MARGIN = 0.10
LEAGUE_LOWER_KEEP_RATIO = 0.60
LEAGUE_LOWER_KEEP_GAP60 = 1000

local function LeagueRoundBorder(value)
	return math.ceil((value - 0.0000001) / 1000) * 1000
end

local function LeaguePeriodByKey(key)
	for _, period in ipairs(LEAGUE_PERIODS) do
		if period.key == key then return period end
	end
	return nil
end

local function LeagueHasSeason(data)
	return type(data) == "table" and (tonumber(data.LeagueSeasonStart) ~= nil
		or (tonumber(data.LeagueSeasonScore) or 0) > 0
		or (tonumber(data.LeagueSeasonSongs) or 0) > 0)
end

-- === 日付 ===================================================================
-- Year() / MonthOfYear()(**0 始まり**)/ DayOfMonth() はエンジンのグローバル。
-- _fallback/Scripts/02 Utilities.lua の Date.Today() が同じものを使っている。
-- IMPORTANT: DDR A3 内での使用実績はゼロなので、**段階 1 の実機ログで取れることを確定させる**。

-- 紀元からの通算日(1970-01-01 = 0)。月をまたぐ引き算のために要る。
-- Howard Hinnant の days_from_civil。m は **1 始まり**で渡すこと。
function LeagueDayNumber(y, m, d)
	y = tonumber(y); m = tonumber(m); d = tonumber(d)
	if not (y and m and d) then return nil end
	if m <= 2 then y = y - 1 end
	local era = math.floor(y / 400)
	local yoe = y - era * 400
	local mp = (m + 9) % 12
	local doy = math.floor((153 * mp + 2) / 5) + d - 1
	local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
	return era * 146097 + doe - 719468
end

-- 今日の通算日。取れなければ nil(呼ぶ側は nil を許すこと)。
function LeagueToday()
	if type(Year) ~= "function" or type(MonthOfYear) ~= "function" or type(DayOfMonth) ~= "function" then
		return nil
	end
	local ok, day = pcall(function()
		return LeagueDayNumber(Year(), MonthOfYear() + 1, DayOfMonth())
	end)
	if ok then return day end
	return nil
end

local function TraceToday()
	if LEAGUE_TRACE ~= true then return end
	local y  = (type(Year) == "function") and Year() or nil
	local mo = (type(MonthOfYear) == "function") and MonthOfYear() or nil
	local dm = (type(DayOfMonth) == "function") and DayOfMonth() or nil
	local wd = (type(Weekday) == "function") and Weekday() or nil
	local hh = (type(Hour) == "function") and Hour() or nil
	local mi = (type(Minute) == "function") and Minute() or nil
end

-- === 設定(SYSTEM SETTING)===================================================
--
-- 行は 2 つ。どちらも UserPref(マシン共通)で、**プロファイルは一切読まない**。
--   GOLDEN LEAGUE  … Off / On / Bronze / Silver / Gold
--   LEAGUE PERIOD  … 1週 / 2週 / 3週 / 4週 / 60曲 / 120曲 / 240曲
--
-- IMPORTANT: **`LEAGUE RESET` は SYSTEM SETTING に置けない。**
--   リーグのポイントとクラスは**プロファイル別**なのに、SYSTEM SETTING はタイトルから入る
--   = 誰もログインしていない。読めば既定値、書けば黙って false になる
--   (→ docs/game-setting.md「SYSTEM SETTING の SCREEN FILTER がプロファイルを読んでいた」と同じ罠)。
--   **PLAYER SETTING 側に置く**(段階 2b)。
--
-- IMPORTANT: **`On`(自動)を `OptionRowGoldenLeague.cfg` に書いてはいけない**(R-4)。
--   あの cfg は演出側 10 か所が読む「どのリーグの絵を出すか」の値で、
--   `League()` / `GoldenLeague()` は Off / Bronze / Silver / Gold しか解さない。
--   自動かどうかは**別の cfg**(LeagueAuto)に持ち、演出 pref は段階 3 の
--   SyncLeaguePref() がログイン時に書き戻す。

LEAGUE_PREF_AUTO   = "LeagueAuto"     -- "On" / "Off"。ON(自動)かどうか
LEAGUE_PREF_PERIOD = "LeaguePeriod"   -- LEAGUE_PERIODS の key("2W" 等)

local function ReadPref(name, default)
	if ReadPrefFromFile(name) == nil then
		WritePrefToFile(name, default)
		return default
	end
	local v = GetUserPref(name)
	if v == nil or v == "" then return default end
	return v
end

-- ON(自動)か。true なら演出のクラスは LeagueRank から決まる(段階 3)。
function LeagueAutoPref()
	return ReadPref(LEAGUE_PREF_AUTO, "Off") == "On"
end

function SetLeagueAutoPref(on)
	WritePrefToFile(LEAGUE_PREF_AUTO, on and "On" or "Off")
end

-- SYSTEM SETTING の GOLDEN LEAGUE 行が Off か。
-- IMPORTANT: GoldenLeague() は Off のとき **nil** を返す(= else 節が無い)。
function LeaguePrefIsOff()
	if type(GoldenLeague) ~= "function" then return true end
	local ok, v = pcall(GoldenLeague)
	if not ok then return true end
	return v == nil
end

-- "Off" | "On" | "Bronze" | "Silver" | "Gold"
function LeagueMode()
	if LeagueAutoPref() then return "On" end
	if LeaguePrefIsOff() then return "Off" end
	local ok, v = pcall(GoldenLeague)
	return (ok and v) or "Off"
end

-- 集計するか。**Off のときだけ止める。**
-- IMPORTANT: `not LeaguePrefIsOff()` で判定してはいけない。ON(自動)で所属なしのときは
--   演出 pref が Off になるので、それだと**BRONZE へ上がるための集計が始まらない**。
function LeagueEnabled()
	-- IMPORTANT: Doors:Bronze / Silver / Gold は**ドアの見た目だけ**の設定(2026-09-18 ユーザー確定)。
	-- 集計・精算・ログイン画面のパネル・リザルトの帯は、すべてここで止める。
	-- 演出は League() / GoldenLeague() が pref を直接読むので、false でもドアは出る。
	return LeagueMode() == "On"
end

-- 期間。戻り値は LEAGUE_PERIODS の要素(key / weeks / songs)。
function LeaguePeriodInfo(data)
	-- 引数なしはSYSTEM SETTINGの次期設定。今期の判定・表示には必ずdataを渡す。
	if LeagueHasSeason(data) then
		local current = LeaguePeriodByKey(data.LeagueSeasonPeriod)
		if current then return current end
	end
	local key = ReadPref(LEAGUE_PREF_PERIOD, LEAGUE_PERIOD_DEFAULT)
	for _, e in ipairs(LEAGUE_PERIODS) do
		if e.key == key then return e end
	end
	for _, e in ipairs(LEAGUE_PERIODS) do
		if e.key == LEAGUE_PERIOD_DEFAULT then return e end
	end
	return LEAGUE_PERIODS[1]
end

function LeaguePeriodKey()
	return LeaguePeriodInfo().key
end

function SetLeaguePeriodKey(key)
	if not LeaguePeriodByKey(key) then return false end
	local oldKey = LeaguePeriodKey()
	if key == oldKey then return true end
	-- 旧セーブには今期の期間が無い。共通設定を書き換える前に、休止中の人も
	-- 含めて現在の期間だけを固定する。精算・点数・ランクの変更は行わない。
	for index = 0, PROFILEMAN:GetNumLocalProfiles() - 1 do
		local id = PROFILEMAN:GetLocalProfileIDFromIndex(index)
		local data = id and LoadDDRProfileDataByProfileID(id)
		if LeagueHasSeason(data) and not LeaguePeriodByKey(data.LeagueSeasonPeriod) then
			data.LeagueSeasonPeriod = oldKey
			if not SaveDDRProfileDataByProfileID(id, data) then
				Trace("[League] 期間を保存できないため設定変更を中止 id=" .. tostring(id))
				return false
			end
		end
	end
	return WritePrefToFile(LEAGUE_PREF_PERIOD, key) ~= false
end

local function LeagueEnsureSeason(data)
	if not LeagueHasSeason(data) or not LeaguePeriodByKey(data.LeagueSeasonPeriod) then
		local key = LeaguePeriodKey()
		if data.LeagueSeasonPeriod ~= key then
			data.LeagueSeasonPeriod = key
			return true
		end
	end
	return false
end

local function LeagueSongBorders(data)
	local advance = math.max(LEAGUE_SONG_ADVANCE_MIN,
		tonumber(data and data.LeagueSongAdvance60) or LEAGUE_SONG_ADVANCE_DEFAULT)
	local keep = tonumber(data and data.LeagueSongKeep60) or LEAGUE_SONG_KEEP_DEFAULT
	return advance, math.min(keep, advance - 1000)
end

local function LeagueUpdateSongBorders(data, rank, newRank, score, period)
	local advance, keep = LeagueSongBorders(data)
	local normalized = score * 60 / period.songs
	-- 各ランクを初めて遊ぶ期間は従来値。終了実績は昇降格しても残し、
	-- 次にそのランクを遊ぶ期間から使う（初期値による下限は設けない）。
	if rank == 1 then
		data.LeagueBronzeKeep60 = LeagueRoundBorder(normalized * LEAGUE_LOWER_KEEP_RATIO)
	elseif rank == 2 then
		data.LeagueSilverKeep60 = LeagueRoundBorder(normalized * LEAGUE_LOWER_KEEP_RATIO)
	end
	if rank == 2 and newRank == 3 then
		advance = math.max(LEAGUE_SONG_ADVANCE_MIN, LeagueRoundBorder(normalized * 1.10))
	elseif rank == 3 and newRank == 2 then
		advance = math.max(LEAGUE_SONG_ADVANCE_MIN, LeagueRoundBorder(normalized))
		keep = math.min(keep, LeagueRoundBorder(advance * 0.80))
	end
	if rank == 3 and newRank == 3 and normalized + 0.0000001 >= keep * (1 + LEAGUE_STRONG_MARGIN) then
		data.LeagueStrongCount = (tonumber(data.LeagueStrongCount) or 0) + 1
		data.LeagueStrongMin60 = math.min(tonumber(data.LeagueStrongMin60) or normalized, normalized)
		if data.LeagueStrongCount >= LEAGUE_STRONG_PERIODS then
			-- 超過率の低い方をそのまま上乗せ = 連続期の最低点を次期の維持線にする。
			keep = LeagueRoundBorder(data.LeagueStrongMin60)
			if keep >= advance then advance = LeagueRoundBorder(keep / 0.80) end
			data.LeagueStrongCount, data.LeagueStrongMin60 = nil, nil
		end
	else
		data.LeagueStrongCount, data.LeagueStrongMin60 = nil, nil
	end
	data.LeagueSongAdvance60, data.LeagueSongKeep60 = advance, keep
end

-- === 1 ステージぶんのリーグスコア ===========================================
-- 本家(bemaniwiki)の式:
--     1 曲ごと: floor(SCORE / 1000) + EX SCORE
--     コース  : 上記を 4 倍(コース 1 回 = 加算 1 回)
-- 失敗しても加算する(本家が「プレー内容は不問」と明記)。

-- 避けたショックアローの行数。リザルトの判定表(frame/data/default.lua)と同じ引き方。
-- IMPORTANT: **コースは通算、単曲はその曲ぶん**で関数が違う。片方だけにすると
--   コースのリザルトが最終曲ぶんしか見なくなる(→ docs/score.md)。
local function ShockAvoidedRows(pn)
	if SHOCK_FIX_ENABLE ~= true then return 0 end
	local avoided
	if GAMESTATE:IsCourseMode() then
		if type(ShockTotalAvoidedFinal) == "function" then
			avoided = ShockTotalAvoidedFinal(pn)
		end
	elseif type(ShockRowsAvoidedFinal) == "function" then
		avoided = ShockRowsAvoidedFinal(pn)
	end
	return (type(avoided) == "number") and avoided or 0
end

-- EX SCORE。**リザルト画面に出ている値と同じ式**で出す。
-- IMPORTANT: エンジンの pss:GetActualDancePoints() を使ってはいけない。
--   あちらは HitMine に -2 の重みが乗っており(テーマの metrics で 0 を指定しても効かない)、
--   「ショックを何パネル踏んだか」で値が変わる。本家はショック 1 行を 1 ノーツとして数える。
--   → docs/score.md「EX SCORE がエンジンの DP で出ていた」
function LeagueEXScore(pss, pn)
	if not pss then return 0 end
	local w1 = pss:GetTapNoteScores("TapNoteScore_W1") or 0
	local w2 = pss:GetTapNoteScores("TapNoteScore_W2") or 0
	local w3 = pss:GetTapNoteScores("TapNoteScore_W3") or 0
	local ok = (pss:GetHoldNoteScores("HoldNoteScore_Held") or 0) + ShockAvoidedRows(pn)
	return w1 * 3 + w2 * 2 + w3 * 1 + ok * 3
end

-- 戻り値: ポイント(整数), 内訳のテーブル(ログ用。取れなければ nil)
function LeagueStageScore(pn)
	local stats = STATSMAN and STATSMAN:GetCurStageStats()
	local pss = stats and stats:GetPlayerStageStats(pn)
	if not pss then return 0, nil end

	-- SCORE は 1,000,000 点満点の DDR スコア(AScoring が pss:SetScore で書いた値)。
	local score = pss:GetScore() or 0
	local ex = LeagueEXScore(pss, pn)
	local pts = math.floor(score / 1000) + ex
	local mult = 1
	if GAMESTATE:IsCourseMode() then
		mult = LEAGUE_COURSE_MULTIPLIER
		pts = pts * mult
	end

	-- 切り分け用。エンジンの DancePoints と並べて出す(→ docs/golden-league.md R-3)。
	local dp = nil
	if pss.GetActualDancePoints then
		local okdp, v = pcall(function() return pss:GetActualDancePoints() end)
		if okdp then dp = v end
	end

	return math.floor(pts), {
		score = score, ex = ex, dp = dp, mult = mult,
		failed = pss:GetFailed(),
		course = GAMESTATE:IsCourseMode(),
	}
end

-- この回に**実際にプレイした曲数**(曲数ベースの期間で消費する数)。
-- 単曲は 1。コース / 段位は遊んだ曲の数(途中で落ちたらそこまで)。
-- IMPORTANT: 以前はコースも 1 曲として数えていた(2026-10-10 本番ログ: 4 曲のコースで 37 -> 38 曲)。
--   コース x4 の加点と合わせると、コースを繰り返すほど 1 曲あたりで稼げてしまう。
-- エンジンは曲を読み込むたびに StageStats の遊んだ曲に積む(ScreenGameplay::LoadNextSong)ので
-- GetPlayedSongs の数を主に使い、PlayerStageStats の 2 つの数と比べて大きい方を採る。
function LeagueSongsPlayed(pn)
	if not GAMESTATE:IsCourseMode() then return 1, "single" end
	local stats = STATSMAN and STATSMAN:GetCurStageStats()
	local pss = stats and stats:GetPlayerStageStats(pn)
	local n, why = 0, {}
	local function try(name, f)
		local ok, v = pcall(f)
		if ok and type(v) == "table" then v = #v end
		if ok and type(v) == "number" then
			why[#why + 1] = name .. "=" .. v
			if v > n then n = v end
		end
	end
	if stats then try("PlayedSongs", function() return stats:GetPlayedSongs() end) end
	if pss then
		try("PlayedSteps", function() return pss:GetPlayedSteps() end)
		try("SongsPlayed", function() return pss:GetSongsPlayed() end)
	end
	n = math.floor(n)
	if n < 1 then n = 1 end
	return n, table.concat(why, " ")
end

-- === 加点 ===================================================================

function AddLeagueScoreForPlayer(pn)
	-- IMPORTANT: 加点しなかった回は**直前の記録を捨てる**。残すとリザルトの帯が
	--   前の曲の増分をもう一度数え上げる(LeagueBandNumbers が after == 累計 で拾ってしまう)。
	LEAGUE_LAST_ADD = LEAGUE_LAST_ADD or {}
	LEAGUE_LAST_ADD[pn] = nil

	if LEAGUE_ENABLE ~= true then return 0 end
	if not GAMESTATE:IsHumanPlayer(pn) then return 0 end

	if LEAGUE_REQUIRE_PREF == true and not LeagueEnabled() then
		if LEAGUE_TRACE then
		end
		return 0
	end

	-- 得点判定時に Autoplay 中だった回は記録しない(SaveFlareClearRecord と同じ入口)。
	if LEAGUE_EXCLUDE_AUTOPLAY == true and type(WasAutoplayUsed) == "function" and WasAutoplayUsed(pn) then
		if LEAGUE_TRACE then
		end
		return 0
	end

	local pts, d = LeagueStageScore(pn)
	if LEAGUE_TRACE then
		if d then
			Trace(string.format(
				"[League] pn=%s course=%s failed=%s score=%d ex=%d dp=%s x%d -> %d pt",
				tostring(pn), tostring(d.course), tostring(d.failed),
				d.score, d.ex, tostring(d.dp), d.mult, pts))
		else
		end
	end
	if pts <= 0 then return 0 end

	local data = LoadDDRProfileData(pn)
	if type(data) ~= "table" then return 0 end

    LeagueEnsureSeason(data)
    local period=LeaguePeriodInfo(data)
    local playedSongs,playedWhy=LeagueSongsPlayed(pn)
    local rawPoints,weight,used=pts,playedSongs,playedSongs
    local priorSongs=math.max(0,math.floor(tonumber(data.LeagueSeasonSongs) or 0))
    if period.songs then
        if type(DDRStageLeagueUnits)~="function" then return 0 end
        weight,playedWhy=DDRStageLeagueUnits()
        if type(weight)~="number" or weight<1 then
 return 0
        end
        local remaining=math.max(0,period.songs-priorSongs)
        used=math.min(weight,remaining)
        pts=math.floor(rawPoints*used/weight)
        if used==0 then return 0 end
        playedSongs=used
    end
	local before = tonumber(data.LeagueSeasonScore) or 0
	LEAGUE_LAST_ADD = LEAGUE_LAST_ADD or {}
	LEAGUE_LAST_ADD[pn] = { before=before, after=math.floor(before+pts), added=pts, raw=rawPoints, weight=weight, used=used }
	-- IMPORTANT: SerializeLuaValue は数値を tostring で書く(%.14g)。**必ず整数に丸める**。
	data.LeagueSeasonScore = math.floor(before + pts)
	data.LeagueSeasonSongs = period.songs and math.min(period.songs,priorSongs+playedSongs) or (priorSongs+playedSongs)
	if LEAGUE_TRACE then
	end

	-- 期間の開始日。**未設定のときだけ**書く(初回プレーが期間の起点になる)。
	-- IMPORTANT: 既定値を defaultDDRProfileData に置いてはいけない。DeepMergeTable が
	--   必ず値を埋めるので「未設定」を表現できなくなる
	--   (→ docs/game-setting.md「ガイドライン」の節と同じ罠)。
	local today = LeagueToday()
	if type(data.LeagueSeasonStart) ~= "number" and today then
		data.LeagueSeasonStart = today
	end

	local saved = SaveDDRProfileData(pn, data)
	if LEAGUE_TRACE then
	end
	return pts
end

-- リザルトのフック(ScreenEvaluation decorations/LeagueSaver)から 1 度だけ呼ばれる。
-- IMPORTANT: 二重加算のガードは**あえて置いていない**。同じ階層の FlareClearSaver と
--   同じく InitCommand から 1 度だけ呼ばれる作りで、その保証は nineGroup の
--   スター加算(1 訪問 1 回)と同じもの。段階 1 は実測の回なので、
--   ログの stage= と加算前後の値で「1 ステージ 1 回」を実機で確かめる。
--   もし 2 回出ていたら段階 2 でガードを足す。
function AddLeagueScoreAllPlayers()
	TraceToday()
	if LEAGUE_TRACE then
		local stage = nil
		if GAMESTATE.GetCurrentStageIndex then
			local ok, v = pcall(function() return GAMESTATE:GetCurrentStageIndex() end)
			if ok then stage = v end
		end
		local period = LeaguePeriodInfo()
		local gl = (type(GoldenLeague) == "function") and GoldenLeague() or nil
	end
	for pn in ivalues(GAMESTATE:GetEnabledPlayers()) do
		AddLeagueScoreForPlayer(pn)
	end
end

-- === 精算と昇降格(段階 3)===================================================
--
-- 期間の終わりに、今期のポイントを閾値と比べてクラスを **1 段だけ**動かす。
--   昇格: GOLD へは SILVER から、SILVER へは BRONZE から。飛び級しない
--   降格: GOLD -> SILVER -> BRONZE -> 所属なし の 1 段ずつ
--   昇格ラインと維持ラインは別(本家の 1000 位 / 2001 位のヒステリシスに相当)
--
-- IMPORTANT: **精算はログインのときに 1 回だけ走る**(ScreenSelectStyle in.lua)。
--   プレイ中やリザルトでは走らせない。期間の途中でクラスが変わると、
--   演出ローダー(読み込み時に 1 回だけ IsGoldenLeague() を見る)と食い違う。

-- クラス番号(昇順 0..3)<-> プロファイルの既存フィールド League(逆順)。
-- IMPORTANT: League は **0=NONE / 1=Gold / 2=Silver / 3=Bronze** の逆順。
--   `League + 1` と書くと昇格ではなく降格になる。変換はこの 2 関数に閉じる(K-4)。
function LeagueRankToLegacy(rank)
	rank = tonumber(rank) or 0
	if rank <= 0 then return 0 end
	return 4 - rank
end

function LeagueLegacyToRank(v)
	v = tonumber(v) or 0
	if v <= 0 or v > 3 then return 0 end
	return 4 - v
end

-- 閾値 = LeagueBase x 期間の週数 x 係数。
-- 戻り値: advance(昇格。最上位なら nil)/ keep(維持。所属なしなら nil)/ base / weeks
function LeagueBorders(rank, data)
	rank = tonumber(rank) or 0
	local base = tonumber(data and data.LeagueBase) or LEAGUE_BASE_DEFAULT
	local period = LeaguePeriodInfo(data)
	local weeks = period.weeks or 2
	local adv, keep
	if period.songs then
		local songAdvance, songKeep = LeagueSongBorders(data)
		local scale = period.songs / 60
		adv = ({ [0] = 18750, [1] = 93750, [2] = songAdvance })[rank]
		keep = ({ [1] = tonumber(data and data.LeagueBronzeKeep60) or 18750,
			[2] = tonumber(data and data.LeagueSilverKeep60) or 65625, [3] = songKeep })[rank]
		if (rank == 1 or rank == 2) and adv and keep then
			-- 前回実績は残し、復帰先の昇格線が低くなっても降格線を逆転させない。
			keep = math.max(0, math.min(keep, adv - LEAGUE_LOWER_KEEP_GAP60))
		end
		return adv and math.floor(adv * scale), keep and math.floor(keep * scale), base, weeks
	end
	if LEAGUE_FACTOR_ADVANCE[rank] then adv = math.floor(base * weeks * LEAGUE_FACTOR_ADVANCE[rank]) end
	if LEAGUE_FACTOR_KEEP[rank] then keep = math.floor(base * weeks * LEAGUE_FACTOR_KEEP[rank]) end
	return adv, keep, base, weeks
end

-- 期間が終わっているか。戻り値: 終わっていれば新しい開始日、まだなら nil。
-- IMPORTANT: 何期間ぶん放置していても**精算は 1 回だけ**。開始日を現在の期間へ寄せる。
--   3 か月放置して 3 回降格するのは体験が悪い。
local function SeasonEnded(data)
	local period = LeaguePeriodInfo(data)
	local start = tonumber(data.LeagueSeasonStart)
	if not start then return nil end

	if period.songs then
		-- 曲数ベース: N 曲遊ぶまで期間が終わらない(遊ばない間は進まない = 降格しない)
		local songs = tonumber(data.LeagueSeasonSongs) or 0
		if songs < period.songs then return nil end
		return LeagueToday() or start
	end

	local today = LeagueToday()
	if not today then return nil end   -- 日付が取れない環境では日数ベースの精算はしない
	local len = (period.weeks or 2) * 7
	local elapsed = today - start
	if elapsed < len then return nil end
	return start + len * math.floor(elapsed / len)
end

-- 期間が終わっていれば精算する。終わっていなければ nil を返して**何も書かない**。
-- 戻り値: { rank, newRank, outcome = "up"/"stay"/"down", score, advance, keep, base, weeks }
function LeagueSettleByProfileID(id)
	if not id or id == "" then return nil end
	if not LeagueEnabled() then return nil end

	local data = LoadDDRProfileDataByProfileID(id)
	if type(data) ~= "table" then return nil end
	local initialized = LeagueEnsureSeason(data)

	local newStart = SeasonEnded(data)
	if not newStart then
		if initialized then SaveDDRProfileDataByProfileID(id, data) end
		return nil
	end

	local rank = tonumber(data.LeagueRank) or 0
	local score = tonumber(data.LeagueSeasonScore) or 0
	local adv, keep, base, weeks = LeagueBorders(rank, data)

	local newRank, outcome = rank, "stay"
	if adv and score >= adv then
		newRank, outcome = rank + 1, "up"
	elseif keep and score < keep then
		newRank, outcome = rank - 1, "down"
	end
	if newRank < 0 then newRank = 0 end
	if newRank > LEAGUE_RANK_GOLD then newRank = LEAGUE_RANK_GOLD end

	-- 基準値の校正。**初回(未設定)の 1 回だけ**測って以後は固定する。
	-- IMPORTANT: 直近の移動平均にしてはいけない。閾値が直近平均の関数だと、
	--   遊ぶほど基準が上がって昇格できず、遊ばないほど下がって降格しない。
	if LEAGUE_CALIBRATE_ENABLE == true and tonumber(data.LeagueBase) == nil and weeks > 0 then
		data.LeagueBase = math.floor(score / weeks)
	end

	-- === 結果発表(段階 4c)====================================================
	-- IMPORTANT: **プロファイルに残す。** 精算した回のログアウト画面でも、
	--   次のログイン画面でも「まだ出していない結果」を拾えるようにするため。
	--   表示した側が `LeagueResultConsume(id)` で消す = **1 回しか出ない**。
	local period = LeaguePeriodInfo(data)
	local oldStart = tonumber(data.LeagueSeasonStart)
	local oldEnd
	if period.songs then
		oldEnd = LeagueToday()          -- 曲数の期間は終わった日が終了日
	elseif oldStart then
		oldEnd = oldStart + (period.weeks or 2) * 7
	end
	local seasonNo = math.floor(tonumber(data.LeagueSeasonNo) or 1)

	data.LeagueResultPending = 1
	data.LeagueResultOutcome = outcome        -- "up" / "stay" / "down"
	data.LeagueResultRank    = newRank        -- 発表するのは**精算後**のクラス
	-- IMPORTANT: **精算前のクラスも残す。** 所属なしへ落ちたとき、結果発表の
	--   クラス欄が「元のクラス -> icon_none」へ切り替わる演出に要る(2026-09-13 ユーザー指定)。
	data.LeagueResultPrevRank = rank
	data.LeagueResultScore   = math.floor(score)
	data.LeagueResultSeason  = seasonNo
	data.LeagueResultStart   = oldStart
	data.LeagueResultEnd     = oldEnd
	if period.songs then
		LeagueUpdateSongBorders(data, rank, newRank, score, period)
	else
		-- 曲数制の連続実績に日数制の期間を混ぜない。
		data.LeagueStrongCount, data.LeagueStrongMin60 = nil, nil
	end
	local nextPeriod = LeaguePeriodInfo()
	if nextPeriod.key ~= period.key then newStart = LeagueToday() or newStart end
	data.LeagueSeasonPeriod = nextPeriod.key
	if not nextPeriod.songs then
		data.LeagueStrongCount, data.LeagueStrongMin60 = nil, nil
	end

	data.LeagueRank = newRank
	data.LeaguePrevScore = math.floor(score)
	data.LeagueSeasonScore = 0
	data.LeagueSeasonSongs = 0
	data.LeagueSeasonStart = newStart
	data.LeagueSeasonNo = seasonNo + 1

	-- IMPORTANT: **バッジ(プロファイルの League)はここで更新する。**
	--   `LeagueLoginForPlayer` まで待つと、あちらが走るのは `ScreenSelectStyle`
	--   = **ログイン画面より後**なので、ログアウト画面で昇格した直後のログイン画面が
	--   前のクラスのバッジのまま出る(2026-09-13 の実機。GOLD になったのに SILVER)。
	--   League は**プロファイル別**なので VERSUS でも取り合いにならない。
	--   演出 pref(マシン共通)は従来どおり `LeagueLoginForPlayer` に任せる
	--   (ドアが出るのは `ScreenSelectStyle` より後なので間に合う)。
	-- IMPORTANT: **手動固定のときは触らない**(ユーザーが選んだ見た目)。
	if newRank ~= rank and LeagueAutoPref() then
		local legacy = LeagueRankToLegacy(newRank)
		if data.League ~= legacy then
			if data.LeagueManual == nil then data.LeagueManual = data.League end
			data.League = legacy
		end
	end

	local saved = SaveDDRProfileDataByProfileID(id, data)

	local res = {
		id = id, rank = rank, newRank = newRank, outcome = outcome,
		score = math.floor(score), advance = adv, keep = keep,
		base = base, weeks = weeks, saved = saved,
	}
	LEAGUE_RESULT = LEAGUE_RESULT or {}
	LEAGUE_RESULT[id] = res
	if LEAGUE_TRACE then
	end
	return res
end

-- 演出(ドア 10 か所)を今のクラスに追従させる。
-- IMPORTANT: **書いてよいのは ON(自動)のときだけ。** 手動固定(Bronze/Silver/Gold)は
--   ユーザーが選んだ見た目なので上書きしない。
-- IMPORTANT: 所属なしは "Off" を書く。League() が nil を返して通常のドアになる(正しい)。
-- IMPORTANT: **VERSUS では マスタープレイヤーの値しか書かない。**
--   pref はマシン共通の 1 値なのに クラスはプレイヤー別なので、全員に書かせると
--   **後から処理された方が勝つ**。2026-09-13 の実機で、所属なしの 2P が
--   BRONZE の 1P の演出 pref を `Off` に潰した。
--   「食い違うときはマスタープレイヤーに従う」はこのテーマの既定の作法
--   (→ docs/game-setting.md の JudgePriority / ガイドライン)。
function SyncLeaguePref(rank, pn)
	if not LeagueAutoPref() then return false end
	if pn ~= nil and pn ~= GAMESTATE:GetMasterPlayerNumber() then return false end
	local name = ({ [0] = "Off", [1] = "Bronze", [2] = "Silver", [3] = "Gold" })[tonumber(rank) or 0] or "Off"
	WritePrefToFile("OptionRowGoldenLeague", name)
	return true
end

-- ログインのたびに 1 回。精算 → 演出とログイン/ログアウトのバッジを追従させる。
function LeagueLoginForPlayer(pn)
	if type(PlayerLocalProfileID) ~= "function" then return nil end
	local id = PlayerLocalProfileID(pn)
	if not id then return nil end                -- ゲストは何もしない

	local res = LeagueSettleByProfileID(id)

	if not LeagueAutoPref() then
		local d0 = LoadDDRProfileDataByProfileID(id)
		if type(d0) == "table" then
			LEAGUE_SESSION_BASE = LEAGUE_SESSION_BASE or {}
			LEAGUE_SESSION_BASE[pn] = math.floor(tonumber(d0.LeagueSeasonScore) or 0)
		end
		if LEAGUE_TRACE then
		end
		return res
	end

	local data = LoadDDRProfileDataByProfileID(id)
	if type(data) ~= "table" then return res end
	local rank = tonumber(data.LeagueRank) or 0

	-- トータルリザルトの帯が数え上げる起点。**精算の後**の値を控える。
	LEAGUE_SESSION_BASE = LEAGUE_SESSION_BASE or {}
	LEAGUE_SESSION_BASE[pn] = math.floor(tonumber(data.LeagueSeasonScore) or 0)

	-- 既存の手動 League は 1 回だけ退避してから上書きする(戻せるように)。
	local legacy = LeagueRankToLegacy(rank)
	if data.League ~= legacy then
		if data.LeagueManual == nil then data.LeagueManual = data.League end
		data.League = legacy
		SaveDDRProfileDataByProfileID(id, data)
	end
	-- 演出 pref(ドア)は LeagueLoginAllPlayers が全員分を見てから 1 回だけ書く(2026-10-04)。

	if LEAGUE_TRACE then
		local adv, keep, base, weeks = LeagueBorders(rank, data)
		-- IMPORTANT: **`tostring(GoldenLeague())` と書いてはいけない。**
		--   GoldenLeague() は Off のとき else 節が無く「値を 1 つも返さない」。
		--   最後の引数に置くと 0 個に展開され `bad argument #1 to 'tostring' (value expected)`
		--   で落ちる(2026-09-13 実機。VERSUS の 2P で踏んだ)。
		--   **いったん local に受けると nil になる。**
		local gl = GoldenLeague()
	end
	return res
end

function LeagueLoginAllPlayers()
	LEAGUE_RESULT = {}
	LEAGUE_LAST_ADD = {}
	LEAGUE_SESSION_BASE = {}
	if not LeagueEnabled() then
		if LEAGUE_TRACE then Trace("[League] GOLDEN LEAGUE が Off なので精算しません") end
		return
	end
	for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
		local ok, err = pcall(LeagueLoginForPlayer, pn)
		if not ok and LEAGUE_TRACE then Trace("[League] ログイン処理の例外: " .. tostring(err)) end
	end
	-- 演出(ドア)は参加者のうち**最も高いクラス**(2026-10-04 ユーザー指定)。
	-- ゲストは所属なし(0)として数える = ゲストだけなら Off(通常のドア)。
	-- 以前はマスタープレイヤーの値だけを書き、ゲストのときは何も書かなかったので、
	-- 前回ログインした人のクラス(BRONZE 等)のドアがゲストに出ていた。
	-- 精算(LeagueLoginForPlayer)の後に読むので、ログイン時に昇降格した回もそのクラスになる。
	local best, parts = 0, {}
	for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
		local r = 0
		local id = (type(PlayerLocalProfileID) == "function") and PlayerLocalProfileID(pn) or nil
		if id then
			local d = LoadDDRProfileDataByProfileID(id)
			r = (type(d) == "table" and tonumber(d.LeagueRank)) or 0
		end
		if r > best then best = r end
		parts[#parts + 1] = ToEnumShortString(pn) .. "=" .. (id and tostring(r) or "guest")
	end
	local wrote = SyncLeaguePref(best)
	if LEAGUE_TRACE then
	end
end

-- === 表示のための値(段階 4)=================================================
--
-- リザルトの帯(GOLDEN LEAGUE / TOTAL LEAGUE SCORE)は **今期の累計**を出す。
-- **その回の獲得ぶんではない**(2026-09-13 ユーザー確定。帯の文字どおり TOTAL)。
-- カウントアップは「加算前の累計 → 加算後の累計」。
--
--   LEAGUE_LAST_ADD[pn]     … 直前のステージの { before, after, added }(加点時に書く)
--   LEAGUE_SESSION_BASE[pn] … ログイン直後(精算後)の累計。トータルリザルトの起点

-- 今期の累計(プロファイルの実値)。取れなければ nil。
function LeagueTotalForPlayer(pn)
	if type(PlayerLocalProfileID) ~= "function" then return nil end
	local id = PlayerLocalProfileID(pn)
	if not id then return nil end
	local data = LoadDDRProfileDataByProfileID(id)
	if type(data) ~= "table" then return nil end
	return math.floor(tonumber(data.LeagueSeasonScore) or 0)
end

-- リザルトの帯に出す「どこから どこまで」。
--   scope = "stage"   … 各ステージのリザルト(直前の 1 曲ぶんを数え上げる)
--   scope = "summary" … トータルリザルト(そのセッションぶんを数え上げる)
-- 戻り値: from, to。**帯を出さないときだけ nil** を返す。
function LeagueBandNumbers(pn, scope)
	if not LeagueEnabled() then return nil end
	local total = LeagueTotalForPlayer(pn)
	if not total then return nil end                -- ゲストは出さない

	if scope == "summary" then
		local base = LEAGUE_SESSION_BASE and LEAGUE_SESSION_BASE[pn]
		if type(base) ~= "number" or base > total then base = total end
		return base, total
	end

	local last = LEAGUE_LAST_ADD and LEAGUE_LAST_ADD[pn]
	if type(last) == "table" and last.after == total then
		return last.before, total
	end
	-- 加点が走らなかった回(Autoplay / 0 点 / Scripts が古い)は数え上げずに現在値だけ
	return total, total
end

-- === ログイン画面のパネル(段階 4b)=========================================

-- 通算日 -> 年月日。LeagueDayNumber の逆(Howard Hinnant の civil_from_days)。
function LeagueCivilFromDay(z)
	z = math.floor(tonumber(z) or 0) + 719468
	local era = math.floor(z / 146097)
	local doe = z - era * 146097
	local yoe = math.floor((doe - math.floor(doe / 1460) + math.floor(doe / 36524) - math.floor(doe / 146096)) / 365)
	local y = yoe + era * 400
	local doy = doe - (365 * yoe + math.floor(yoe / 4) - math.floor(yoe / 100))
	local mp = math.floor((5 * doy + 2) / 153)
	local d = doy - math.floor((153 * mp + 2) / 5) + 1
	local m = (mp < 10) and (mp + 3) or (mp - 9)
	if m <= 2 then y = y + 1 end
	return y, m, d
end

local function DateText(day)
	if type(day) ~= "number" then return "----.--.--" end
	local y, m, d = LeagueCivilFromDay(day)
	return string.format("%04d.%02d.%02d", y, m, d)
end

-- パネルが出す値を 1 つのテーブルで返す。出さないときは nil。
--   rank / className … 現在のクラス
--   score            … 今期の累計
--   target           … 次の目標(所属なし〜SILVER は昇格線、GOLD は維持線)
--   keep             … 維持線(所属なしは nil)
--   rate             … target に対する達成率(%)
--   remainText       … 「残り N 日」/「あと N 曲」
--   periodText       … 開催期間の文字列
--   seasonNo         … 第 N 回
function LeaguePanelData(id)
	if not id or id == "" then return nil end
	if not LeagueEnabled() then return nil end
	local data = LoadDDRProfileDataByProfileID(id)
	if type(data) ~= "table" then return nil end

	local rank = tonumber(data.LeagueRank) or 0
	local score = math.floor(tonumber(data.LeagueSeasonScore) or 0)
	local adv, keep = LeagueBorders(rank, data)
	-- IMPORTANT: 「次の目標」は **GOLD だけ維持線**。4 クラスを同じ 1 行で通すため
	--   (→ docs/golden-league.md「1. Rank 行 -> Rate」)。
	local target = adv or keep
	local rate = 0
	if target and target > 0 then rate = math.floor(score / target * 100) end

	local period = LeaguePeriodInfo(data)
	local start = tonumber(data.LeagueSeasonStart)
	local remainText, endDay, daysLeft, songsLeft
	if period.songs then
		local left = period.songs - (tonumber(data.LeagueSeasonSongs) or 0)
		if left < 0 then left = 0 end
		songsLeft = left
		remainText = string.format("あと %d 曲換算", left)
	else
		local len = (period.weeks or 2) * 7
		if start then endDay = start + len end
		local today = LeagueToday()
		if start and today then
			local left = start + len - today
			if left < 0 then left = 0 end
			daysLeft = left
			remainText = string.format("残り %d 日", left)
		end
	end

	local periodText
	if start then
		periodText = DateText(start) .. " ～ " .. (endDay and DateText(endDay) or "----.--.--")
	else
		periodText = "―"
	end

	-- IMPORTANT: **表示用の文字列はここで組み立て切らない。**
	--   日本語 / 英語の出し分けは `BGAnimations/_LeaguePanel.lua` が行う(BGAnimation なので
	--   Ctrl+F2 で追い込める)。ここは**生の値**も一緒に返す。
	--   `periodText` / `remainText`(日本語)は従来の消費側のために残してある。
	return {
		startDay = start,
		endDay = endDay,
		daysLeft = daysLeft,
		songsLeft = songsLeft,
		rank = rank,
		className = (rank == 0) and "---" or string.upper(LEAGUE_RANK_NAMES[rank] or "---"),
		score = score,
		target = target,
		adv = adv,
		keep = keep,
		graphMax = LeagueGraphMaximum(target, keep, adv, period.songs and period.songs / 60 or (period.weeks or 2)),
		rate = rate,
		remainText = remainText or "",
		periodText = periodText,
		seasonNo = math.floor(tonumber(data.LeagueSeasonNo) or 1),
	}
end

-- 得点比例の共通目盛り。通常は60曲相当で0〜240,000点。
-- 期間の長さに比例し、ボーダーの上にラベル用の余白が足りないとき目盛りを広げる。
LEAGUE_GRAPH_MAX60 = 240000
LEAGUE_GRAPH_STEP60 = 60000
LEAGUE_GRAPH_HEADROOM = 1.3
LEAGUE_GRAPH_MIN_GAP = 0.35             -- 近接時に確保するボーダー間隔（グラフ高さの割合）
LEAGUE_GRAPH_LOWER_MARGIN = 0.05
LEAGUE_GRAPH_UPPER_MARGIN = 0.10

function LeagueGraphMaximum(target, keep, adv, scale)
	scale = math.max(tonumber(scale) or 1, 0.000001)
	local top = LEAGUE_GRAPH_MAX60 * scale
	local highest = math.max(tonumber(target) or 0, tonumber(keep) or 0, tonumber(adv) or 0)
	if highest * LEAGUE_GRAPH_HEADROOM > top then
		local step = LEAGUE_GRAPH_STEP60 * scale
		top = math.ceil(highest * LEAGUE_GRAPH_HEADROOM / step) * step
	end
	return top
end

-- 通常は比例表示。近接時のみボーダー間を拡大し、各区間内で補間する。
-- 判定用の点数は変えず、線・赤領域・スコアに同じ表示写像を使う。
function LeagueGraphFraction(score, target, keep, adv, maximum)
	local top = tonumber(maximum) or LeagueGraphMaximum(target, keep, adv)
	if top <= 0 then return 0 end
	score = tonumber(score) or 0
	local linear = math.max(0, math.min(1, score / top))
	keep, adv = tonumber(keep), tonumber(adv)
	-- GOLD・所属なし・0点の維持線などは通常比例のまま。
	if not keep or not adv or keep <= 0 or adv <= keep or top <= adv then return linear end
	local low, high = keep / top, adv / top
	if high - low >= LEAGUE_GRAPH_MIN_GAP then return linear end
	local center = (low + high) / 2
	low, high = center - LEAGUE_GRAPH_MIN_GAP / 2, center + LEAGUE_GRAPH_MIN_GAP / 2
	if low < LEAGUE_GRAPH_LOWER_MARGIN then
		high = high + LEAGUE_GRAPH_LOWER_MARGIN - low
		low = LEAGUE_GRAPH_LOWER_MARGIN
	end
	local upper = 1 - LEAGUE_GRAPH_UPPER_MARGIN
	if high > upper then
		low = low - (high - upper)
		high = upper
	end
	if score <= 0 then return 0 end
	if score <= keep then return low * score / keep end
	if score <= adv then return low + (score - keep) / (adv - keep) * (high - low) end
	if score >= top then return 1 end
	return high + (score - adv) / (top - adv) * (1 - high)
end
-- === 結果発表(段階 4c)=====================================================

-- まだ出していない結果があれば返す。無ければ nil。
-- IMPORTANT: **`LeagueEnabled()` を条件にしない。** OFF に切り替えた後でも、
--   既に確定している結果は 1 回見せてよい(消さないと永久に残る)。
function LeagueResultData(id)
	if not id or id == "" then return nil end
	local data = LoadDDRProfileDataByProfileID(id)
	if type(data) ~= "table" then return nil end
	if tonumber(data.LeagueResultPending) ~= 1 then return nil end

	local rank = math.floor(tonumber(data.LeagueResultRank) or 0)
	return {
		outcome   = tostring(data.LeagueResultOutcome or "stay"),
		rank      = rank,
		prevRank  = math.floor(tonumber(data.LeagueResultPrevRank) or rank),
		className = (rank == 0) and "---" or string.upper(LEAGUE_RANK_NAMES[rank] or "---"),
		score     = math.floor(tonumber(data.LeagueResultScore) or 0),
		seasonNo  = math.floor(tonumber(data.LeagueResultSeason) or 1),
		startDay  = tonumber(data.LeagueResultStart),
		endDay    = tonumber(data.LeagueResultEnd),
	}
end

-- 出したので消す。**表示側が必ず呼ぶこと**(呼ばないと毎回出る)。
function LeagueResultConsume(id)
	if not id or id == "" then return false end
	local data = LoadDDRProfileDataByProfileID(id)
	if type(data) ~= "table" then return false end
	if tonumber(data.LeagueResultPending) ~= 1 then return false end
	data.LeagueResultPending = 0
	local ok = SaveDDRProfileDataByProfileID(id, data)
	if LEAGUE_TRACE then
	end
	return ok
end

-- 精算の口(結果発表のため)。**期間が終わっていれば今その場で精算する。**
-- IMPORTANT: ログアウト画面から呼ぶ。曲数の期間は「達成した回のログアウト画面」で
--   結果を出す(ユーザー指定)ので、ログインまで待てない。
--   期間が終わっていなければ何もしないので、何度呼んでも安全。
function LeagueSettleForProfileID(id)
	if not id or id == "" then return nil end
	local ok, res = pcall(LeagueSettleByProfileID, id)
	if not ok then
		Trace("[League] 精算の例外: " .. tostring(res))
		return nil
	end
	return res
end

-- プレイヤーのプロファイル ID(ログイン中のみ)。
function LeagueProfileIDForPlayer(pn)
	if type(PlayerLocalProfileID) == "function" then
		local ok, id = pcall(PlayerLocalProfileID, pn)
		if ok and id and id ~= "" then return id end
	end
	if not PROFILEMAN or not PROFILEMAN.GetProfile then return nil end
	local ok, guid = pcall(function() return PROFILEMAN:GetProfile(pn):GetGUID() end)
	if not ok or not guid or guid == "" then return nil end
	for i = 1, PROFILEMAN:GetNumLocalProfiles() do
		local id = PROFILEMAN:GetLocalProfileIDFromIndex(i - 1)
		local p = id and PROFILEMAN:GetLocalProfile(id)
		if p and p:GetGUID() == guid then return id end
	end
	return nil
end

-- === アドバンスボーダー突破(ログアウト画面のアナウンス。2026-09-17)=====================
--
-- 「この回のプレイでアドバンスボーダーに届いた」ときだけ真。
-- 起点はログイン直後の累計(LEAGUE_SESSION_BASE[pn]。精算後の値)、終点は今の累計。
--   ログイン時 < ボーダー <= 今  →  跨いだ
-- 次回は起点がボーダー以上なので自然と偽になる。消化フラグは要らない。
-- IMPORTANT: **ログアウト画面の精算(LeagueSettleForProfileID)より前に呼ぶこと。**
--   期間が終わっていると精算で今期の累計が 0 に戻り、判定できなくなる。
-- 「ボーダー」は開催中パネルの「突破!」と同じ規則(所属なし〜SILVER は昇格線 / GOLD は維持線)。
-- 戻り値: { rank, target, before, after } か nil。
function LeagueAdvanceCrossed(pn)
	if not LeagueEnabled() then return nil end
	if type(LeagueProfileIDForPlayer) ~= "function" then return nil end
	local id = LeagueProfileIDForPlayer(pn)
	if not id or id == "" then return nil end
	local before = LEAGUE_SESSION_BASE and LEAGUE_SESSION_BASE[pn]
	if before == nil then return nil end
	local data = LoadDDRProfileDataByProfileID(id)
	if type(data) ~= "table" then return nil end
	local rank = tonumber(data.LeagueRank) or 0
	local after = math.floor(tonumber(data.LeagueSeasonScore) or 0)
	local adv, keep = LeagueBorders(rank, data)
	local target = adv or keep
	if not target or target <= 0 then return nil end
	if before < target and after >= target then
		if LEAGUE_TRACE then
		end
		return { rank = rank, target = target, before = before, after = after }
	end
	return nil
end
