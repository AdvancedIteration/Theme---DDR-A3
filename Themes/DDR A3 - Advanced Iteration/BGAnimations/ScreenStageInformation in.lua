-- DDR SELECTION : 1st-5th のオプション制限を ModsLevel_Song に当てる
-- (プロファイルにも次の曲にも残らない層。→ Scripts/07 DDRSelection.lua)
-- 2026-09-22: オプション画面の変更は次の曲へ引き継ぐ(本家どおり)ので、控えへ戻す処理はやめた。
-- プレー中の左右キーの速度は曲ごとに 1x から。
-- 前曲の版スキンによるNORMAL化を解除してから、今回の強制オプションを当てる。
if type(DDRSelectionRestoreGauge) == "function" then DDRSelectionRestoreGauge() end
DDRSELECTION_PLAY_XMOD = {}
if type(DDRSelectionApplyForcedOptions) == "function" then
	for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do DDRSelectionApplyForcedOptions(pn) end
end
-- 適正レベル測定(Steps to the Star): 控えを取り、x1 / NORMAL ゲージを強制(→ Scripts/07 LCYL.lua)
if type(LCYLApply) == "function" then
	for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do LCYLApply(pn) end
end
-- A(2026-09-24): 過去スキンで FLARE を選んでいたら Normal ゲージに変換(ScreenGameplay init より前)
if type(DDRSelectionForceNormalGauge) == "function" then pcall(DDRSelectionForceNormalGauge) end

-- ガイドライン(小節線)は **metrics [NoteField] ShowBeatBars** で決まる。
-- IMPORTANT: `NoteField:set_beat_bars(false)` は**消す方向に効かない**(→ docs/game-setting.md)ので、
--   オプション制限で OFF にするにはメトリックそのものを作り直すしかない。
--   あれは起動時と THEME:ReloadMetrics() のときしか評価されない static な ThemeMetric なので、
--   **値が変わるときだけ**読み直させる(毎曲やると CustomWheelItemNames まで作り直すので避ける)。
-- 2026-10-01: GuidelineMetric は常に false(線は decorations/Guideline がプレイヤー別に出す)なので、
--   ここは通常何もしない。保険として残置。
if type(GuidelineMetric) == "function" then
	local ok, want = pcall(GuidelineMetric)
	if ok and GUIDELINE_METRIC_APPLIED ~= want then
		Trace(string.format("[Guideline] メトリックを読み直します %s -> %s",
			tostring(GUIDELINE_METRIC_APPLIED), tostring(want)))
		THEME:ReloadMetrics()
		GUIDELINE_METRIC_APPLIED = want
	end
end
for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
	if type(ValidatePlayerNoteSkin) == "function" then
		ValidatePlayerNoteSkin(pn, "StageInformation")
	elseif GetUserPref("NTOption") == "On" then GetPlayerNoteSkin(pn) end
end

-- in トランジションの長さ。**これが終わった瞬間にエンジンが次の画面(ScreenGameplay)を事前に読み込む**
-- (2026-09-22 実機ログ: 画面に入って 2.1 秒後に Loading screen "ScreenGameplay"、主スレッドが 2.36 秒止まった)。
-- DDR SELECTION の導入ムービーがあるときは、動画が止まらないよう**ドアが閉じ切った後**まで延ばす。
local IN_SECONDS = 2.1
local IN_PREP_AFTER_INTRO = 1.0   -- INTRO(ドアが閉じ始める時刻)から何秒後に読み込ませるか
-- 版ごとの上乗せ(秒)。ドアが閉じた後もまだ動きがある版は、その動きが終わってから読み込ませる。
-- 2026-09-22: Extreme は黒くなった後にステージ名が上がり下線が開閉する(INTRO + 0.85〜1.27)。
--   読み込みの停止(約 4 秒)が重なって下線が「一度止まる」ように見えた。
-- 2026-09-22: SuperNOVA2 はドアを 0.7 秒遅らせ、雷 / バナー / 帯がドアが閉じて 0.3 秒後(INTRO + 1.8〜2.0)に動く → その後で読み込ませる
-- 2026-09-22(2 回目): SuperNOVA2 はステージ名と飾りをドアが閉じて 1 秒後(INTRO + 2.5〜2.76)にしたので 1.9
-- 2026-09-24: Extreme はステージ名と下線を 0.5 秒遅らせたので 0.6 → 1.1
local IN_PREP_ADD = { Extreme = 1.1, SuperNOVA2 = 1.9 }
if type(DDRSelectionDetect) == "function" then pcall(DDRSelectionDetect) end
if type(DDRSelectionIntroDelay) == "function" then
	local ok, d = pcall(DDRSelectionIntroDelay)
	if ok and type(d) == "number" and d > 0 then
		local skin = (type(DDRSelectionSkin) == "function") and DDRSelectionSkin() or nil
		IN_SECONDS = math.max(IN_SECONDS, d + IN_PREP_AFTER_INTRO + ((skin and IN_PREP_ADD[skin]) or 0))
		-- 時刻を DDRSELECTION_STAGEIN_TIMING で持つ版(2026-09-22: X2)は、ステージ名が滑り込み終わった後(stage + 0.6)に読み込ませる。
		-- 読み込みの間は画面が止まるので、何も動いていない「ステージ名が出そろった後」に置く(そのぶん保持が長く見える)
		local T = (type(DDRSelectionStageInTiming) == "function") and DDRSelectionStageInTiming(skin) or nil
		if T and T.stage then IN_SECONDS = d + T.stage + 0.6 end
		Trace(string.format("[DDRSelection] 事前読み込みを %.2f 秒後へ(導入ムービー)", IN_SECONDS))
	end
end

return Def.ActorFrame{
	LoadActor(THEME:GetPathB("ScreenStageInformation","decorations/Announcer"));
    OnCommand=function(s) s:sleep(IN_SECONDS) end,
};
