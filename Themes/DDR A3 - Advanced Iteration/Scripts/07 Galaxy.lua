-- ---- GALAXY STAGE(本家 A3 のイベント BABY-LON'S GALAXY の意匠)------------------
-- DIY Extra / Encore Extra(ManualExtraStageLevel = 1 / 2)のあいだ、選曲画面と
-- リザルト画面の BGM と背景を GALAXY STAGE のものに差し替える。
-- 解禁システムや惑星画面、ゲージ制限は再現しない(レイアウトは通常の選曲画面のまま)。
--
-- 進出方式は SYSTEM SETTING の "EXTRA STAGE TYPE"(NORMAL / GALAXY)で事前に決める
-- (本家の「ギャラクシープレー」= 支払形式での事前選択に相当。確認画面は出さない)。
-- NORMAL のときはこのファイルの関数がすべて「従来どおり」を返す。
--
-- BGM と背景の対応(2026-09-10 に改訂。Extra 以降にしか適用しない):
--   Extra の選曲        … BGM1 + galaxy 背景
--   Encore の選曲       … BGM2 + galaxy 背景
--   Extra のリザルト     … _result galaxy + _result 背景
--   Encore のリザルト    … フレア Ⅵ 以上でクリアなら _result babylon、それ以外は _result galaxy
--   トータルリザルト     … 直前のリザルトから継続(常駐プレイヤーが鳴らし続ける)
--   FINAL までのリザルト … 従来どおり(_systembgm3 + gold 背景)
--
-- IMPORTANT: **リザルト以降を GalaxyActive() で判定してはいけない。**
--   FINAL のリザルトでは decorations が Extra 進出を確定させて ManualExtraStageLevel を
--   0 → 1 に上げるため、まだ Extra を遊んでいないのに GALAXY 扱いになる(2026-09-10 実機で発生)。
--   遊んだ段は GalaxyMarkStagePlayed() がゲームプレイの開始時に控える。
--
-- 消費側(判断はすべて画面訪問ごと。ファイル先頭で決めない):
--   BGAnimations/ScreenSelectMusic decorations/SelectBGM/default.lua … 選曲 BGM(SelectMusicBGMPath)
--   BGAnimations/_CourseWheel.lua                                   … コース / 段位画面の BGM(同上)
--   BGAnimations/ScreenSelectMusic background/default.lua           … 選曲の背景(GalaxyBackgroundPath)
--   BGAnimations/_ResultBGM.lua(常駐)                             … リザルト系の BGM(ResultScreenBGMPath)
--   BGAnimations/ScreenEvaluation background.lua                    … リザルトの背景
--                                                                     (ResultConditionBackgroundPath)
--     IMPORTANT: エンジンの Lua 音源(Sounds/xxx.lua)は使わない。AfterMusicChange が
--     「再生中の .ogg のパス」と「Init 時に解決した .lua のパス」を比較して一致せず、
--     ホイールを動かすたびに StopMusic するため(2026-09-10 実機 + exe で確定)。
--     IMPORTANT: リザルトの BGM を画面の ActorSound で鳴らしてはいけない。
--     **トータルリザルトには背景レイヤーが読み込まれない**ので無音になる。→ _ResultBGM.lua
--
-- IMPORTANT: Scripts/ なので変更は再起動しないと反映されない。消費側は
-- type(SelectMusicBGMPath) == "function" で存在を確かめてから呼ぶこと。

-- ---- 調整値 ------------------------------------------------------------------
-- 段階 1(仕組みの確認)用だった。true にすると GALAXY を選んでいれば
-- Extra でなくても 1st ステージから BGM1 が鳴る。通常は false。
GALAXY_BGM_ALWAYS = false

-- 実機確認用の強制値。GALAXY の演出だけが見る(本物の Extra 進出 ManualExtraStageLevel には触らない)。
--    0 … 実際の ManualExtraStageLevel を使う(本番)
--    1 … Extra 扱い / 2 … Encore 扱い(固定)
--   -1 … ステージ番号で擬似的に上げる: 1st = 通常 / 2nd = Extra(BGM1)/ 3rd 以降 = Encore(BGM2)。
--        9 スター + FINAL クリアを踏まずに、3 曲のセッション 1 回で 通常 → BGM1 → BGM2 を
--        選曲・リザルトの両方で確認できる。
-- IMPORTANT: 確認が済んだら 0 に戻す(再起動が要る)。
GALAXY_DEBUG_FORCE_LEVEL = 0

-- 各演出の個別スイッチ(切り分け用。false でその演出だけ従来どおり)
GALAXY_RESULT_BGM_ENABLE  = true    -- リザルトの BGM
GALAXY_BACKGROUND_ENABLE  = true    -- 選曲 / リザルトの背景
GALAXY_SUMMARY_TOO        = true    -- トータルリザルト(ScreenEvaluationSummary)にも同じ BGM と背景を出す

-- ログ([Galaxy])。BGM の決定は「前回と違うとき」だけ出す。
GALAXY_TRACE = true

-- 素材の名前(前方一致で 1 件に絞れる名前にしてある)
GALAXY_BGM1 = "_galaxy bgm1"          -- Sounds/_galaxy bgm1 (loop).ogg
GALAXY_BGM2 = "_galaxy bgm2"          -- Sounds/_galaxy bgm2 (loop).ogg
GALAXY_BACKGROUND = "_galaxy background"   -- BGAnimations/ScreenWithMenuElements background/_galaxy background.mp4
GALAXY_SELECT_BGM_NORMAL = "_systembgm2 (loop)"   -- 従来の選曲画面 BGM(旧 redir と同じ)

-- ---- SYSTEM SETTING: EXTRA STAGE TYPE ---------------------------------------
EXTRA_STAGE_TYPE_VALUES = { "NORMAL", "GALAXY" }

-- 保存先 Save/UserPrefs/<テーマ名>/ExtraStageType.cfg。無ければ NORMAL で作る
-- (ReadPrefFromFile は無いファイルを読むたびにエラーログを吐くため)。
function ExtraStageTypePref()
	local v = ReadPrefFromFile("ExtraStageType")
	if v == nil then
		v = "NORMAL"
		WritePrefToFile("ExtraStageType", v)
		Trace("[Galaxy] ExtraStageType を初期化しました: " .. v)
	end
	for _, name in ipairs(EXTRA_STAGE_TYPE_VALUES) do
		if v == name then return v end
	end
	return "NORMAL"
end

function IsGalaxyExtra()
	return ExtraStageTypePref() == "GALAXY"
end

-- GALAXY の演出が見る「いまのステージ」(0 = 通常 / 1 = Extra / 2 = Encore)。
function GalaxyStageLevel()
	local force = tonumber(GALAXY_DEBUG_FORCE_LEVEL) or 0
	if force > 0 then return force end
	if force < 0 then
		local idx = 0
		pcall(function() idx = tonumber(GAMESTATE:GetCurrentStageIndex()) or 0 end)
		if idx < 0 then idx = 0 end
		if idx > 2 then idx = 2 end
		return idx
	end
	return tonumber(ManualExtraStageLevel) or 0
end

-- いま GALAXY の見た目・音にすべきか。
function GalaxyActive()
	if not IsGalaxyExtra() then return false end
	if GALAXY_BGM_ALWAYS then return true end
	return GalaxyStageLevel() >= 1
end

-- GALAXY の BGM 名。Encore(2)なら BGM2、それ以外は BGM1。
function GalaxyBGMName(level)
	level = tonumber(level) or GalaxyStageLevel()
	if level >= 2 then return GALAXY_BGM2 end
	return GALAXY_BGM1
end

local function DebugTag()
	return " type=" .. tostring(ExtraStageTypePref())
		.. " level=" .. tostring(GalaxyStageLevel())
		.. " always=" .. tostring(GALAXY_BGM_ALWAYS)
		.. " force=" .. tostring(GALAXY_DEBUG_FORCE_LEVEL)
end

local lastSelectBGM = nil

-- 選曲画面の BGM のフルパス。SelectBGM/default.lua と _CourseWheel.lua が InitCommand で読む。
-- STREAM MODE(SYSTEM SETTING の OptionRowStreamMode = On)のときは nil = 鳴らさない
-- (旧: Scripts/04 Other.lua の SelectMusicBGM() が redir を _silent に書き替えていたものの置き換え)。
-- 前方一致で解決するので、無ければ空文字が返る → 従来の BGM に倒す。
function SelectMusicBGMPath()
	if type(StreamingMode) == "function" and StreamingMode() then
		if GALAXY_TRACE and lastSelectBGM ~= "stream" then
			Trace("[Galaxy] 選曲 BGM = なし(STREAM MODE)")
			lastSelectBGM = "stream"
		end
		return nil
	end
	local name = GALAXY_SELECT_BGM_NORMAL
	local why = "normal"
	if GalaxyActive() then
		name = GalaxyBGMName()
		why = "galaxy"
	end
	local path = THEME:GetPathS("", name, true)
	if path == nil or path == "" then
		Trace("[Galaxy] 音源が見つかりません: " .. tostring(name) .. " → 従来の BGM に戻します")
		name = GALAXY_SELECT_BGM_NORMAL
		path = THEME:GetPathS("", name)
	end
	if GALAXY_TRACE and lastSelectBGM ~= path then
		Trace("[Galaxy] 選曲 BGM = " .. tostring(name) .. " (" .. why .. DebugTag() .. ")")
		lastSelectBGM = path
	end
	return path
end

-- 【2026-09-10 から未使用】改訂前にリザルトで使っていた GALAXY BGM。
-- いまリザルトが使うのは ResultScreenBGMPath()。切り戻し用に残してある。
-- リザルト画面の BGM のフルパス。GALAXY でなければ nil(呼び出し側が従来の BGM を鳴らす)。
-- screenName は "ScreenEvaluation" / "ScreenEvaluationSummary"(Var "LoadingScreen")。
function ResultBGMPath(screenName)
	if not GALAXY_RESULT_BGM_ENABLE or not GalaxyActive() then return nil end
	if screenName == "ScreenEvaluationSummary" and not GALAXY_SUMMARY_TOO then return nil end
	local name = GalaxyBGMName()
	local path = THEME:GetPathS("", name, true)
	if path == nil or path == "" then
		Trace("[Galaxy] リザルト BGM の音源が見つかりません: " .. tostring(name))
		return nil
	end
	if GALAXY_TRACE then
		Trace("[Galaxy] リザルト BGM = " .. tostring(name) .. " (" .. tostring(screenName) .. DebugTag() .. ")")
	end
	return path
end

-- GALAXY の背景(動画)のフルパス。GALAXY でなければ nil(呼び出し側が従来の背景を出す)。
-- ファイルの有無は FILEMAN で確かめる(無いパスを Load すると起動を止めるダイアログになる)。
function GalaxyBackgroundPath(screenName)
	if not GALAXY_BACKGROUND_ENABLE or not GalaxyActive() then return nil end
	if screenName == "ScreenEvaluationSummary" and not GALAXY_SUMMARY_TOO then return nil end
	local dir = THEME:GetCurrentThemeDirectory() .. "BGAnimations/ScreenWithMenuElements background/"
	local file = nil
	for _, ext in ipairs({ ".mp4", ".avi", ".mov", ".mkv", ".png", ".jpg" }) do
		if FILEMAN:DoesFileExist(dir .. GALAXY_BACKGROUND .. ext) then
			file = dir .. GALAXY_BACKGROUND .. ext
			break
		end
	end
	if not file then
		Trace("[Galaxy] 背景が見つかりません: " .. dir .. GALAXY_BACKGROUND .. ".*")
		return nil
	end
	return file
end


-- ---- リザルト以降の条件(2026-09-10 追加)------------------------------------
-- Extra / Encore を遊んだ回だけ、リザルトから先の BGM と背景を差し替える。
-- 通常ステージと EXTRA STAGE TYPE = NORMAL のときは何も変えない。
--
--   Extra のリザルト                              … "galaxy"(_result galaxy)
--   Encore のリザルト(フレア Ⅵ 以上でクリア)     … "babylon"(_result babylon)
--   Encore のリザルト(それ以外)                  … "galaxy"
--
-- IMPORTANT: 「いま遊んだのが Extra か Encore か」を ManualExtraStageLevel から
--   リザルトで読んではいけない。ScreenEvaluation decorations の InitCommand が
--   Encore 進出を確定させて 1 → 2 に上げるので、Extra のリザルトでも 2 に見える
--   (選曲 BGM が Extra のリザルトから BGM2 になるのは、その性質を意図して使っている)。
--   そこで**ゲームプレイの開始時に控える**(GalaxyMarkStagePlayed)。
--
-- IMPORTANT: ScreenGameOver は ResetGameState=true なので GAMESTATE と STATSMAN は
--   使えないが、**素の Lua グローバルは消えない**(ManualExtraStageLevel が同じ前提で
--   動いている)。よってスナップショットは素のグローバルで足りる。
--   セッションの開始で捨てるのは BGAnimations/ScreenSelectStyle in.lua。

GALAXY_RESULT_BGM_OK  = "_result babylon"     -- Sounds/_result babylon (loop).ogg
GALAXY_RESULT_BGM_NG  = "_result galaxy"      -- Sounds/_result galaxy (loop).ogg
GALAXY_RESULT_BACKGROUND = "_result background"  -- BGAnimations/ScreenWithMenuElements background/

-- セッションのスナップショット。nil = まだ何も遊んでいない(起動直後の THANK YOU)。
GALAXY_RESULT = nil

-- セッション開始で捨てる。
function GalaxyResetSession()
	GALAXY_RESULT = nil
	GALAXY_IN_EFFECT = nil
	ENCORE_TARGET_SONG = nil
	if GALAXY_TRACE then Trace("[GalaxyResult] セッションのスナップショットを捨てました") end
end

-- ゲームプレイの開始時に「いま遊んでいるステージ」を控える。
function GalaxyMarkStagePlayed()
	local lv = 0
	pcall(function() lv = GalaxyStageLevel() end)
	GALAXY_RESULT = GALAXY_RESULT or {}
	GALAXY_RESULT.playedLevel = lv
	GALAXY_RESULT.condition   = nil   -- リザルトで決め直す
	if GALAXY_TRACE then
		Trace("[GalaxyResult] プレー開始 playedLevel=" .. tostring(lv) .. DebugTag())
	end
end

-- フレアゲージが Ⅵ 以上か(ScreenEvaluation decorations の Encore 進出判定と同じ式)。
local function FlareAtLeastVI()
	for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
		local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats(pn)
		if pss and not pss:GetFailed() then
			local level
			if type(FlareModeForPlayer) == "function" then level = FlareModeForPlayer(pn) else level = FlareMode end
			if type(FloatingSelected) == "function" and FloatingSelected(pn) then
				level = type(FloatingResultLevel) == "function" and FloatingResultLevel(pn) or nil
			end
			if level == "EX" or (tonumber(level) or 0) >= 6 then return true end
		end
	end
	return false
end

-- リザルト(ScreenEvaluationNormal)で条件を確定させる。以降の画面はこれを読むだけ。
function GalaxyMarkResult()
	GALAXY_RESULT = GALAXY_RESULT or {}
	local lv = tonumber(GALAXY_RESULT.playedLevel) or 0
	local cleared = false
	pcall(function() cleared = not STATSMAN:GetCurStageStats():AllFailed() end)
	local flareOk = FlareAtLeastVI()

	local cond = nil
	if IsGalaxyExtra() and lv >= 1 then
		if lv >= 2 and flareOk and cleared then
			cond = "babylon"
		else
			cond = "galaxy"
		end
	end
	GALAXY_RESULT.cleared   = cleared
	GALAXY_RESULT.flare     = FlareMode
	GALAXY_RESULT.condition = cond

	if GALAXY_TRACE then
		Trace("[GalaxyResult] リザルトの条件 = " .. tostring(cond)
			.. " playedLevel=" .. tostring(lv)
			.. " cleared=" .. tostring(cleared)
			.. " flare=" .. tostring(FlareMode)
			.. " flareVI=" .. tostring(flareOk)
			.. DebugTag())
	end
end

-- リザルト以降の条件名。"babylon" / "galaxy" / nil(従来どおり)。
function ResultConditionName()
	if GALAXY_RESULT == nil then return nil end
	return GALAXY_RESULT.condition
end

-- 条件に対応する BGM のフルパス。条件が無い / 音源が無いときは nil
-- (呼び出し側が従来の BGM に倒す)。screenName は Var "LoadingScreen"。
function ResultConditionBGMPath(screenName)
	local cond = ResultConditionName()
	if cond == nil then return nil end
	if screenName == "ScreenEvaluationSummary" and not GALAXY_SUMMARY_TOO then return nil end
	local name = (cond == "babylon") and GALAXY_RESULT_BGM_OK or GALAXY_RESULT_BGM_NG
	local path = THEME:GetPathS("", name, true)
	if path == nil or path == "" then
		Trace("[GalaxyResult] 音源が見つかりません: " .. tostring(name) .. " → 従来の BGM に戻します")
		return nil
	end
	return path
end

-- リザルト系画面で鳴らす BGM のフルパス。常駐プレイヤー(BGAnimations/_ResultBGM.lua)が読む。
-- 条件が無ければ従来の _systembgm3。STREAM MODE なら nil = 鳴らさない。
GALAXY_RESULT_BGM_NORMAL = "_systembgm3 (loop)"   -- 従来のリザルト BGM
GALAXY_LOGOUT_BGM_NORMAL = "_systembgm5 (loop)"   -- 従来のログアウト画面 BGM

-- ログアウト画面(データ保存 〜 保存終了)。ここは babylon のときだけ継続する。
GALAXY_LOGOUT_SCREENS = {
	ScreenDataSaveSummary = true,
	ScreenDataSaveSummaryEnd = true,
}

function ResultScreenBGMPath(screenName)
	if type(StreamingMode) == "function" and StreamingMode() then return nil end
	if GALAXY_LOGOUT_SCREENS[screenName or ""] then
		-- IMPORTANT: エンジンの Sounds/ScreenDataSaveSummary music.redir は _silent にしてある。
		--   条件によって鳴らし分けるには、テーマ側で 1 本にまとめるしかない
		--   (redir は静的なので条件で切り替えられず、両方鳴らすと二重になる)。
		if ResultConditionName() == "babylon" then
			local p = ResultConditionBGMPath(screenName)
			if p ~= nil and p ~= "" then return p end
		end
		return THEME:GetPathS("", GALAXY_LOGOUT_BGM_NORMAL)
	end
	local p = ResultConditionBGMPath(screenName)
	if p ~= nil and p ~= "" then return p end
	return THEME:GetPathS("", GALAXY_RESULT_BGM_NORMAL)
end

-- 条件に対応する背景のフルパス。条件が無い / ファイルが無いときは nil
-- (呼び出し側が従来の背景に倒す)。無いパスを Load すると起動を止めるダイアログになるので
-- FILEMAN で存在を確かめる。
--
-- IMPORTANT: BGM と背景は対になる(2026-09-10 ユーザー確定)。
--   galaxy(Extra のリザルト / Encore が未達成)… _galaxy background
--   babylon(Encore をフレア Ⅵ 以上でクリア)   … _result background
function ResultConditionBackgroundPath(screenName)
	if not GALAXY_BACKGROUND_ENABLE then return nil end
	local cond = ResultConditionName()
	if cond == nil then return nil end
	local name = (cond == "babylon") and GALAXY_RESULT_BACKGROUND or GALAXY_BACKGROUND
	local dir = THEME:GetCurrentThemeDirectory() .. "BGAnimations/ScreenWithMenuElements background/"
	for _, ext in ipairs({ ".mp4", ".avi", ".mov", ".mkv", ".png", ".jpg" }) do
		if FILEMAN:DoesFileExist(dir .. name .. ext) then return dir .. name .. ext end
	end
	Trace("[GalaxyResult] 背景が見つかりません: " .. dir .. name .. ".*")
	return nil
end

-- THANK YOU FOR PLAYING(ScreenGameOver)の背景。
-- **リザルト / トータルリザルトと同じ動画**を出す(2026-09-11 ユーザー指定):
--   babylon(Encore をフレア Ⅵ 以上でクリア)→ _result background / galaxy → _galaxy background。
--   条件が無い回(通常プレー / NORMAL 設定)は nil = 呼び出し側が標準背景を出す。
-- IMPORTANT: 2026-09-10 の「babylon のときだけ」は撤回した。galaxy の回だけ THANK YOU が標準背景に戻り、
--   リザルトと連動していなかった(ユーザー報告)。
function ThankYouBackgroundPath()
	return ResultConditionBackgroundPath("ScreenGameOver")
end

-- リザルトから次の選曲画面へ移るときの演出(2026-09-10 ユーザー要望)。GALAXY 設定のときだけ。
--
--   FINAL のリザルト → Extra の選曲   … ドアを閉じて 3 秒。**背景動画が切り替わるのをドアの裏で隠す**
--   Extra のリザルト → Encore の選曲  … 画面全体を白へフェードし、白から Encore の選曲が現れる
--
-- IMPORTANT: **どちらも playedLevel で見分ける。** ManualExtraStageLevel はリザルトの装飾が
--   その場で 1 つ上げるため、「いま遊んだのがどの段か」には使えない
--   (FINAL のリザルトで 1 に、Extra のリザルトで 2 になる)。
-- IMPORTANT: 次の段へ進出していないとき(スター不足 / Extra で失敗)は次がトータルリザルトなので、
--   ManualExtraStageLevel が上がったかも必ず確かめる。

-- FINAL のリザルト → Extra の選曲。ドアを閉じる。
function GalaxyExtraDoorNeeded()
	if not IsGalaxyExtra() then return false end
	if GALAXY_RESULT == nil then return false end
	if (tonumber(GALAXY_RESULT.playedLevel) or 0) ~= 0 then return false end
	return (tonumber(ManualExtraStageLevel) or 0) >= 1
end

-- Extra のリザルト → Encore の選曲。白へフェードする。
function GalaxyEncoreWhiteNeeded()
	if not IsGalaxyExtra() then return false end
	if GALAXY_RESULT == nil then return false end
	if (tonumber(GALAXY_RESULT.playedLevel) or 0) ~= 1 then return false end
	return (tonumber(ManualExtraStageLevel) or 0) >= 2
end

-- GALAXY 中(Extra / Encore)の選曲画面では曲の試聴を鳴らさず、BGM1 / BGM2 を流し続ける
-- (2026-09-10 ユーザー要望)。試聴を始めるのはエンジンなので、**始めさせない**
-- (下の GalaxySampleMusicPreviewModeMetric。metrics.ini [ScreenSelectMusic] SampleMusicPreviewMode)。
-- 消費側: ScreenSelectMusic decorations/SelectBGM/default.lua(suspend / resume を送らない +
-- 保険の DimMusic)。
function GalaxySuppressSongPreview()
	return GalaxyActive()
end

-- ---- 試聴を始めさせない(2026-09-11。exe の逆アセンブルで確定)----------------------
-- metrics.ini [ScreenSelectMusic] SampleMusicPreviewMode がこの関数を呼ぶ。
-- GALAXY 中は 'SampleMusicPreviewMode_ScreenMusic' を返す。エンジン(ScreenSelectMusic::AfterMusicChange の
-- モード 2 の枝)は曲の試聴パスの代わりに**画面 BGM のパス**(m_sPathToMusic = GetPathS("ScreenSelectMusic",
-- "music") = Sounds/ScreenSelectMusic music (loop).redir → _silent → _missing → Sounds/_missing.ogg の
-- 1.12 秒の無音)を試聴として鳴らす。曲の音は 1 サンプルも鳴らないので、BGM1 / BGM2 がそのまま流れ続ける。
-- MenuStart は StartToPreview(1)のときだけ試聴を強制するので、Start でも鳴らない。
--
-- IMPORTANT: DimMusic で消す案は原理的に間に合わない(同日 exe で確定)。
--   ・DimMusic(vol, sec) の第 2 引数は「下げた音量を**保つ**秒数」で、フェードの速さは
--     **再生中の音自身の FadeOutSeconds**(試聴なら SampleMusicFadeOutSeconds = 1.5 秒)で決まる
--   ・新しい音が始まると StartMusic がフェード状態を 0(NONE)に戻し、新しい音は音量 1.0 で始まる
--   → 「一瞬聞こえてから 1.5 秒かけて下がる」は仕様どおりの挙動だった
--
-- IMPORTANT: この式は **ScreenSelectMusic の Init で評価される**(ThemeMetric::Load → GetMetric → Lua)。
--   実際に使われる ScreenSelectMusic は毎曲 ScreenProfileSave の後に**作り直されている**
--   (MainLog で「Loading screen: ScreenSelectMusic」が事前準備と本番の 2 回出る。
--   [ScreenProfileSave] に PersistScreens が無いので事前準備分が捨てられる)。
--   したがって FINAL のリザルトで ManualExtraStageLevel が 1 になった**後**に評価され、
--   THEME:ReloadMetrics() は要らない。**ScreenProfileSave に PersistScreens を足すとこの前提が崩れる。**
-- IMPORTANT: 評価のたびに [Galaxy] の行を 1 つ出す(いつ・どの値で評価されたかの証拠。GALAXY_TRACE)。
GALAXY_PREVIEW_MODE_SUPPRESS = "SampleMusicPreviewMode_ScreenMusic"
GALAXY_PREVIEW_MODE_NORMAL   = "SampleMusicPreviewMode_Normal"

function GalaxySampleMusicPreviewModeMetric()
	local mode = GALAXY_PREVIEW_MODE_NORMAL
	local ok, suppress = pcall(GalaxySuppressSongPreview)
	if ok and suppress == true then mode = GALAXY_PREVIEW_MODE_SUPPRESS end
	if GALAXY_TRACE then
		Trace("[Galaxy] SampleMusicPreviewMode metric -> " .. mode .. DebugTag())
	end
	return mode
end

-- ---- Encore の選曲画面(GALAXY 限定。2026-09-11 ユーザー指定)--------------------------
-- Encore の選曲画面に入ったら、**直前にプレイした難易度**のレベルソートにして「鳳」にカーソルを乗せる(固定はしない)。
-- 「鳳」が無ければ、現在のスタイルでその難易度のレベルが最も高い曲。対象曲はホイールのカードで曲名を赤字にする。
-- (2026-09-11 の初版は EXPERT 固定だった。同日ユーザー要望で「難易度は直前にプレイしたものに合わせる」に変更)
--
-- 対象曲の条件(ユーザー確定。リミックス版を弾き、どの環境でも同じ 1 曲を指すため):
--   #TITLE == "鳳" かつ #TITLETRANSLIT == "Hou" かつ アーティストが かめりあ / Camellia、
--   かつ SP と DP の両方に EXPERT があり、Beginner は SP にだけある。
-- 同名曲が複数あるとき(同じ譜面を別グループにも置いている等)は、現在のスタイルに EXPERT がある曲 →
-- グループ名に "A3" を含む曲 → EXPERT のレベルが高い曲 → 一覧の先頭、の順で 1 つに絞る。ログに候補数を出す。
--
-- IMPORTANT: ネイティブの Extra 用の曲固定(SongManager::GetExtraStageInfo / [GameState] LockExtraStageSelection)は
--   エンジンが Extra と認識しているときしか動かず(このテーマの Extra は DIY)、しかもホイールをロックするので使わない。
-- 消費側: ScreenSelectMusic decorations/InputHandler.lua(EncorePick)/ Graphics/MusicWheelItem Song NormalPart(赤字)/
--         ScreenEvaluation decorations(Encore 進出時に GalaxyEncorePrepare で難易度を EXPERT に)
ENCORE_PICK_ENABLE    = true
ENCORE_SONG_TITLE     = "鳳"
ENCORE_SONG_TRANSLIT  = "Hou"
ENCORE_SONG_ARTISTS   = { "かめりあ", "Camellia" }
ENCORE_TITLE_COLOR    = "#FF2A2A"     -- 対象曲のカードの曲名の色
ENCORE_FORCE_EXPERT   = false         -- true にすると初版どおり難易度を EXPERT に強制(ソートも EXPERT)
ENCORE_SETTLE_WAIT    = 0.3           -- 並び替えの後、SelectSong の前に IsSettled を見てからさらに待つ秒数
ENCORE_TARGET_SONG    = nil           -- 直近に選んだ対象曲(Song オブジェクト)。赤字の判定に使う

local function Lower(v) return string.lower(tostring(v or "")) end

-- 「鳳」の判定。曲名 3 点 + 譜面構成
local function IsEncoreTitleSong(song)
	local ok, r = pcall(function()
		if tostring(song:GetMainTitle()) ~= ENCORE_SONG_TITLE then return false end
		if Lower(song:GetTranslitMainTitle()) ~= Lower(ENCORE_SONG_TRANSLIT) then return false end
		local artistOk = false
		for _, a in ipairs(ENCORE_SONG_ARTISTS) do
			if Lower(song:GetDisplayArtist()) == Lower(a) or Lower(song:GetTranslitArtist()) == Lower(a) then artistOk = true end
		end
		if not artistOk then return false end
		if not song:HasStepsTypeAndDifficulty("StepsType_Dance_Single", "Difficulty_Hard") then return false end
		if not song:HasStepsTypeAndDifficulty("StepsType_Dance_Double", "Difficulty_Hard") then return false end
		if not song:HasStepsTypeAndDifficulty("StepsType_Dance_Single", "Difficulty_Beginner") then return false end
		if song:HasStepsTypeAndDifficulty("StepsType_Dance_Double", "Difficulty_Beginner") then return false end
		return true
	end)
	return ok and r == true
end

local function CurrentStepsType()
	local st = "StepsType_Dance_Single"
	pcall(function() st = tostring(GAMESTATE:GetCurrentStyle():GetStepsType()) end)
	return st
end

local function DiffMeter(song, st, diff)
	local m = -1
	pcall(function()
		if song:HasStepsTypeAndDifficulty(st, diff) then
			m = tonumber(song:GetOneSteps(st, diff):GetMeter()) or -1
		end
	end)
	return m
end
local function HardMeter(song, st) return DiffMeter(song, st, "Difficulty_Hard") end

-- 直前にプレイした難易度(短い名前 Beginner / Easy / Medium / Hard / Challenge)。
-- エンジンはプレイした譜面の難易度を PreferredDifficulty に残すので、選曲画面の入場時にそれを読む。
function GalaxyEncoreDifficultyShort()
	if ENCORE_FORCE_EXPERT then return "Hard" end
	local d = nil
	pcall(function()
		local pn = GAMESTATE:GetMasterPlayerNumber()
		local pd = GAMESTATE:GetPreferredDifficulty(pn)
		if pd then d = ToEnumShortString(pd) end
	end)
	if d == nil or d == "Edit" then d = "Hard" end
	return d
end

-- この画面で Encore の選曲(ソート + カーソル)を行うか。選曲画面は「これから遊ぶ段」なので GalaxyStageLevel でよい。
function GalaxyEncorePickWanted()
	if not ENCORE_PICK_ENABLE then return false end
	if not IsGalaxyExtra() then return false end
	return GalaxyStageLevel() >= 2
end

-- 直前にプレイした難易度のレベルソート(スタイル別)。例: SortOrder_HardMeter / SortOrder_DoubleChallengeMeter
function GalaxyEncoreSortOrder()
	local d = GalaxyEncoreDifficultyShort()
	if string.find(Lower(CurrentStepsType()), "double") then return "SortOrder_Double" .. d .. "Meter" end
	return "SortOrder_" .. d .. "Meter"
end

-- 対象曲を探す。戻り値: song(無ければ nil), 理由の文字列, 候補数
function GalaxyFindEncoreSong()
	local st = CurrentStepsType()
	local all = {}
	pcall(function() all = SONGMAN:GetAllSongs() end)
	local cands = {}
	for _, song in ipairs(all) do
		if IsEncoreTitleSong(song) and type(DDRStageCanSelect)=="function" and DDRStageCanSelect(song,2) then cands[#cands + 1] = song end
	end
	local n = #cands
	local function better(a, b)
		local ha, hb = HardMeter(a, st) >= 0, HardMeter(b, st) >= 0
		if ha ~= hb then return ha end
		local ga = string.find(tostring(a:GetGroupName()), "A3") ~= nil
		local gb = string.find(tostring(b:GetGroupName()), "A3") ~= nil
		if ga ~= gb then return ga end
		return HardMeter(a, st) > HardMeter(b, st)
	end
	-- 安定に選ぶ(table.sort ではなく先頭から比較して勝ち残り)
	local pick = nil
	for _, c in ipairs(cands) do
		if pick == nil or better(c, pick) then pick = c end
	end
	if pick and HardMeter(pick, st) >= 0 then
		return pick, "鳳", n
	end
	-- 無ければ現在のスタイルで「直前にプレイした難易度」のレベルが最も高い曲
	local diff = "Difficulty_" .. GalaxyEncoreDifficultyShort()
	local best, bestM = nil, -1
	for _, song in ipairs(all) do
		local m = (type(DDRStageCanSelect)=="function" and DDRStageCanSelect(song,2)) and DiffMeter(song, st, diff) or -1
		if m > bestM then best, bestM = song, m end
	end
	local why = pick and "鳳に現在のスタイルの EXPERT が無い" or "鳳が無い"
	return best, why .. " -> " .. diff .. " 最高 Lv" .. tostring(bestM), n
end

-- ホイールのカードが曲名を赤字にするかどうか
function GalaxyIsEncoreTargetSong(song)
	if ENCORE_TARGET_SONG == nil or song == nil then return false end
	local ok, same = pcall(function() return song:GetSongDir() == ENCORE_TARGET_SONG:GetSongDir() end)
	return ok and same == true
end

-- Encore へ進出した瞬間(リザルト)に呼ぶ。
--   ・対象曲を GAMESTATE:SetPreferredSong に入れる。次の選曲画面の MusicWheel::BeginScreen → SelectSongOrCourse は
--     Preferred の曲を最優先で選ぶ(exe 0x3d3420。Preferred → Current → コース の順)ので、**画面が現れた瞬間から
--     鳳がカーソルの上**になり、前の曲のジャケットが一瞬見える隙間が無くなる(2026-09-11 ユーザー報告への対応)。
--     並び替え(ChangeSort)は「並び替え前に選んでいた曲」を新しいソートでも選び直す(MusicWheel::UpdateSwitch)ので、
--     その後の EncorePick の並び替えでも鳳のまま。
--   ・ENCORE_FORCE_EXPERT のときだけ難易度を EXPERT にする(既定は直前にプレイした難易度を引き継ぐ)。
function GalaxyEncorePrepare()
	if not ENCORE_PICK_ENABLE or not IsGalaxyExtra() then return end
	local song, how, n = nil, "?", 0
	local ok, s1, s2, s3 = pcall(GalaxyFindEncoreSong)
	if ok then song, how, n = s1, s2, s3 end
	ENCORE_TARGET_SONG = song
	if song ~= nil then
		local okPref = pcall(function() GAMESTATE:SetPreferredSong(song) end)
		if GALAXY_TRACE then
			Trace(string.format("[Encore] 次の選曲画面の初期曲 = %s/%s(%s。候補 %d 件)SetPreferredSong ok=%s",
				tostring(song:GetGroupName()), tostring(song:GetMainTitle()), tostring(how), tonumber(n) or 0, tostring(okPref)))
		end
	end
	if not ENCORE_FORCE_EXPERT then return end
	for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
		pcall(function() GAMESTATE:SetPreferredDifficulty(pn, "Difficulty_Hard") end)
	end
	if GALAXY_TRACE then Trace("[Encore] 次の選曲画面の難易度を EXPERT にしました") end
end

-- 選曲画面のホイールがいま対象曲の上にいるか(GAMESTATE の曲で見る)
function GalaxyEncoreOnTarget()
	if ENCORE_TARGET_SONG == nil then return false end
	local cur = nil
	pcall(function() cur = GAMESTATE:GetCurrentSong() end)
	return GalaxyIsEncoreTargetSong(cur)
end


-- ============================================================================
-- Extra / Encore の赤ドアと、非 GALAXY Encore の CONSTANT 強制(2026-09-12 ユーザー指定)
-- ============================================================================
-- 赤ドア(Graphics/_doors/Extra/)を使うか。閉じる側(ScreenStageInformation decorations/Doors)と
-- 開く側(ScreenGameplay decorations/Doors)の両方がこれを見る。
--   最終決定(2026-09-12 ユーザー):
--     Encore(2)          … 必ず赤
--     GALAXY の Extra(1)  … 必ず赤
--     NORMAL の Extra(1)  … フレアゲージなら赤(= ATTACK 演出と連動)。LIFE4 / RISKY / NORMAL ゲージは従来のモデル色
--   コースは対象外
function IsExtraDoorRed()
	if GAMESTATE:IsCourseMode() then return false end
	local lv = tonumber(ManualExtraStageLevel) or 0
	if lv >= 2 then return true end
	if lv == 1 and (IsGalaxyExtra() or FlareMode ~= nil) then return true end
	return false
end

-- Encore Extra で OPTION SET が A3 のとき CONSTANT を強制 ON(ENCORE_CONSTANT_MS)。オプション画面には出さない。
-- SYSTEM SETTING の OPTION SET が A3(CONSTANT の行を出さない)でも効かせる。
-- オプション画面には出さない(行の増減はしない)。プロファイルの設定は書き換えない。
ENCORE_CONSTANT_FORCE = true
ENCORE_CONSTANT_MS    = 1000
function EncoreConstantForced()
	if not ENCORE_CONSTANT_FORCE then return false end
	if GAMESTATE:IsCourseMode() then return false end
	if (tonumber(ManualExtraStageLevel) or 0) ~= 2 then return false end
	-- 2026-10-06 ユーザー指定: OPTION SET が A3(CONSTANT の行が無い)のときだけ強制。
	-- GRANDPRIX / ALL は本人の CONSTANT 設定に従う。GALAXY かどうかは問わない。
	if type(IsConstantOptionEnabled) == "function" and IsConstantOptionEnabled() then return false end
	return true
end
