ManualExtraStageLevel = 0

-- EXTRA_SKIP : 前セッションの残りを持ち越さない(→ ScreenEvaluation decorations/SkipExtra)
SkipExtraArmed = false
SkipExtraStarBackup = nil
SkipExtraUsed = false

-- FLARE : フレアクリア記録のキャッシュを捨てる(→ Scripts/02 DDRProfileData.lua)。
-- プレイヤー番号をキーに 1 回だけ読み込むグローバルなので、捨てないと
-- **ゲーム中にプロファイルを切り替えたとき、選曲画面に前の人のフレアバッジが出たままになる**。
-- IMPORTANT: Scripts/ ではなくここに置く。この画面はプレイ開始時に必ず 1 回通る。
FlareClearCache = {}
GUEST_SCREEN_FILTER = {}   -- ゲストのフィルター(セッションごと。→ 04 Other.lua FilterReadPref)
-- 適正レベル測定の控えが前のセッションから残っていたら戻す(→ Scripts/07 LCYL.lua)
if type(LCYLRestore) == "function" then pcall(LCYLRestore, "SelectStyle") end
-- 適正レベル測定のゲスト救済の状態もセッションごとに戻す(→ Scripts/07 LCYL.lua)
if type(LCYLRescueReset) == "function" then pcall(LCYLRescueReset, "SelectStyle") end
if type(GuestHowToPlayReset) == "function" then pcall(GuestHowToPlayReset, "SelectStyle") end

-- CATEGORY : ↔ ポップアップからの遷移先の積み残しを消す
-- (→ BGAnimations/ScreenSortList overlay/default.lua)
PENDING_COURSE_SCREEN = nil

-- GUEST : ゲストのジャンルソート開始はセッションの最初の 1 回だけ(→ Scripts/07 Card.lua)
GUEST_SORT_APPLIED = false
if type(PickupResetSession)=="function" then PickupResetSession() end

-- LEVEL_SORT_ALL : 新レベルソートの「最後に見ていた譜面」は前のセッションから持ち越さない(→ Scripts/07 LevelSortAll.lua)
LEVEL_SORT_LAST = nil
GENRE_SORT_LAST = nil
BPM_SORT_LAST = nil
VERSION_SORT_LAST = nil
TITLE_SORT_LAST = nil
SELECTION_SORT_LAST = nil
LEVEL_SORT_ACTIVE = false
RANK_SORT_LAST = {}
COURSE_GROUP_LAST = nil
COURSE_FOLDER_FOCUS = false
COURSE_OPEN_DAN = false
PROFILE_SELECT_RESTORE = nil
PROFILE_SELECT_RESTORE_APPLIED = false
MODEMENU_PENDING = nil   -- 自前の ModeMenu へ移る途中で抜けた回の残りを捨てる

-- GALAXY : リザルト以降の条件のスナップショットを捨てる(→ Scripts/07 Galaxy.lua)。
-- 残すと、次のセッションの THANK YOU に前回の条件が持ち越される。
if type(GalaxyResetSession) == "function" then GalaxyResetSession() end

-- DDR SELECTION : エンジンの Preferred ソートの一覧を DDR A3 の PreferredSongs.txt から読み直す。
-- **別のテーマで起動してから DDR A3 へ切り替えた回**は、起動時に読まれたあちらの一覧のまま
-- なので DDR SELECTION がフォルダ無しの全曲(バージョンソートに見える)になる(2026-09-16 実機)。
-- → Scripts/07 DDRSelection.lua。テーマごとに 1 回だけ実行される。
if type(DDRSelectionApplyPreferredSongs) == "function" then DDRSelectionApplyPreferredSongs() end
-- 2026-09-24: スキルアタックのデータ(sa_top.lua / sa_dancers.lua)と設定をセッションごとに読み直す。
--   ゲームを起動したまま Tools_skillattack.bat で取り直しても、次のログインから再起動なしで効く
if type(SkillAttackReload) == "function" then SkillAttackReload() end
if type(LevelConvertScanTrace) == "function" then LevelConvertScanTrace() end
if type(LevelSortAllTrace) == "function" then pcall(LevelSortAllTrace) end
if type(SkillAttackDancersReload) == "function" then SkillAttackDancersReload() end
if type(SkillAttackPrefsChanged) == "function" then SkillAttackPrefsChanged() end
if type(DDRSelectionRestoreAnnouncer) == "function" then pcall(DDRSelectionRestoreAnnouncer, "SelectStyle") end

-- ネイティブの Extra Stage 機構は必ず切る(→ Scripts/02 DDRProfileData.lua)。
-- 他のテーマで ON にされたまま戻ってきたときの設定漏れをここで拾う。
if type(EnforceNoNativeExtraStage) == "function" then EnforceNoNativeExtraStage() end

return Def.ActorFrame{
	Def.Actor{
		InitCommand=function()
			if type(DDRStageResetSession)=="function" then DDRStageResetSession() end
		end,
	};
	LoadActor(THEME:GetPathS("","_swoosh in.ogg"))..{
		OnCommand=function(s) s:sleep(0.2):queuecommand("Play") end,
		PlayCommand=function(s) s:play() end,
	};
	-- Only newly-created profiles carry this marker. Loaded before metric refresh.
	Def.Actor{
		InitCommand=function()
			if type(DDRApplyNewProfileDefaults) == "function" then DDRApplyNewProfileDefaults() end
		end,
	};
	-- PLAYER_NAME : 記録に刻まれる名前をプロファイルの表示名に揃える(→ docs/player-name.md)。
	-- プロファイルは直前の ScreenSelectProfile で読み込み済み。
	-- ルートの OnCommand は届かないことがあるので子の InitCommand から呼ぶ。
	Def.Actor{
		InitCommand=function(s)
			if type(ApplySessionHighScoreName) == "function" then ApplySessionHighScoreName("SelectStyle") end
		end,
	};
	-- GUEST : ゲストのプレイ前オプションを初期値から始める(2026-10-04。→ Scripts/07 Card.lua の GuestSessionBegin)。
	-- プロファイルが読み込み済みの子の InitCommand で行う(ゲストかどうかの判定が要るため)。
	Def.Actor{
		InitCommand=function(s)
			if type(GuestSessionBegin) == "function" then
				local ok, err = pcall(GuestSessionBegin, "SelectStyle")
				if not ok then Trace("[Card] GuestSessionBegin の例外: " .. tostring(err)) end
			end
			if type(GaugeRestoreProfileSession) == "function" then
				local ok, err = pcall(GaugeRestoreProfileSession)
				if not ok then Trace("[Gauge] 初回ロード失敗: " .. tostring(err)) end
			end
		end,
	};
	-- GOLDEN LEAGUE : 期間が終わっていれば精算し、演出(ドア)とバッジを今のクラスに追従させる。
	-- → docs/golden-league.md
	--
	-- IMPORTANT: **ここが精算の唯一の置き場所。** プレイ中やリザルトで走らせないこと。
	--   ① この画面はプレイ開始時に必ず 1 回通る
	--   ② プロファイルは直前の ScreenSelectProfile で読み込み済み
	--   ③ 演出ローダーが IsGoldenLeague() を見るより前に pref を書ける
	-- IMPORTANT: この下にある METRICS の再評価より**前**に置くこと。
	--   SyncLeaguePref() が pref を書いた結果を、同じ訪問の ReloadMetrics で拾わせる。
	Def.Actor{
		InitCommand=function(s)
			if type(LeagueLoginAllPlayers) ~= "function" then
				Trace("[League] LeagueLoginAllPlayers がありません。Scripts/07 League.lua を読むには再起動が要ります")
				return
			end
			local ok, err = pcall(LeagueLoginAllPlayers)
			if not ok then Trace("[League] ログイン処理の例外: " .. tostring(err)) end
		end,
	};
	-- METRICS : プロファイルを見る metrics の Lua 式をここで**評価し直す**。
	--
	-- IMPORTANT: **metrics.ini の Lua 式は画面訪問ごとには評価されない。**
	--   メトリック読み込み時に一度だけ評価してキャッシュされる(2026-09-09 に実機ログで確定。
	--   ScreenGameplay を通っても `[Guideline] metric` が 1 行も出ず、SYSTEM SETTING を出た
	--   瞬間だけ 7 回まとめて出た = あちらの SaveSelections の THEME:ReloadMetrics() が起点)。
	--   よって**起動直後(ログイン前)の値が焼き付く**。プロファイルを読む式
	--   (`GuidelineMetric` / `JudgmentsUnderFieldMetric`)は、そのままだと共通設定に
	--   フォールバックした値のまま固定され、**SYSTEM SETTING を触った回だけ直る**という
	--   紛らわしい症状になる(ガイドラインで実際に起きた)。
	--
	-- IMPORTANT: **この画面はプレイ開始時に必ず 1 回通り、プロファイルは直前の
	--   ScreenSelectProfile で読み込み済み**なので、ここが唯一の正しい置き場所。
	--   消すとガイドラインと判定表示優先度が同時に壊れる。
	Def.Actor{
		InitCommand=function(s)
			local ok, err = pcall(function() THEME:ReloadMetrics() end)
			Trace("[Metrics] ログイン後の再評価 ok=" .. tostring(ok)
				.. (ok and "" or (" err=" .. tostring(err))))
			-- ガイドラインのメトリックが「いま何で焼かれているか」を控える。
			-- ScreenStageInformation in.lua が、値が変わるときだけ読み直すのに使う。
			if type(GuidelineMetric) == "function" then
				local ok2, v = pcall(GuidelineMetric)
				GUIDELINE_METRIC_APPLIED = ok2 and v or nil
			end
		end,
	};
};
