-- フレアゲージ関連のグローバル関数・データ定義。
-- ScreenGameplay(判定受信)・プレイ中アイコン・リザルトバッジなど、
-- 複数の画面から共通で呼び出せるようにScripts側に置いている。

-- World基準のフレアゲージ減少率テーブル(%)。
-- PERFECT列はEXのみ設定(EXだけPERFECTでも減少する)。他レベルはMARVELOUS/PERFECTともに無減少。
FLARE_TABLE = {
	EX  = { PERFECT = 1,    GREAT = 2,    GOOD = 10,   MISS = 30 },
	["9"] = {                GREAT = 2,    GOOD = 10,   MISS = 30 },
	["8"] = {                GREAT = 1.64, GOOD = 8.2,  MISS = 26 },
	["7"] = {                GREAT = 1.28, GOOD = 6.4,  MISS = 22 },
	["6"] = {                GREAT = 0.92, GOOD = 4.6,  MISS = 18 },
	["5"] = {                GREAT = 0.74, GOOD = 3.7,  MISS = 16 },
	["4"] = {                GREAT = 0.29, GOOD = 1.45, MISS = 11 },
	["3"] = {                GREAT = 0.1,  GOOD = 0.75, MISS = 4.5 },
	["2"] = {                GREAT = 0.1,  GOOD = 0.63, MISS = 3 },
	["1"] = {                GREAT = 0.1,  GOOD = 0.5,  MISS = 1.5 },
}

-- 選択可能なレベルの並び(オプション行・アイコン選択等で使う)
FLARE_ORDER = { "EX", "9", "8", "7", "6", "5", "4", "3", "2", "1" }

FLARE_COLORS = {
	["1"] = "#4270FF",
	["2"] = "#5BC9FF",
	["3"] = "#5FFF75",
	["4"] = "#FFFF44",
	["5"] = "#FF5F32",
	["6"] = "#FF4557",
	["7"] = "#FF4090",
	["8"] = "#FF6DFF",
	["9"] = "#FF4EFF",
	["EX"] = nil,
}

-- A3搭載当初の配色。Legacyのstream/base/Flare1..9を参考に、
-- 白い発光部を除いた高彩度画素から代表色を抽出(2026-10-13)。画像は使用しない。
FLARE_COLORS_A3 = {
	["1"] = "#FFD510",
	["2"] = "#FFC119",
	["3"] = "#FFA525",
	["4"] = "#FF8C2F",
	["5"] = "#FF663D",
	["6"] = "#FF4557",
	["7"] = "#FF4386",
	["8"] = "#FF41CC",
	["9"] = "#FD3FFF",
}

-- OPTION SETの現在値で解決する。起動時に固定せず、設定変更後のプレーに反映。
-- EXの虹色・DANGERのグレーは描画側の共通処理で扱う。
function GetFlareGaugeColor(level, optionSet)
	if optionSet == nil then
		optionSet = type(OptionSetPref) == "function" and OptionSetPref() or "A3"
	end
	local palette = optionSet == "A3" and FLARE_COLORS_A3 or FLARE_COLORS
	return palette[tostring(level)]
end

-- 現在選択中のフレアレベル。
-- setenv/getenvはmetrics.ini側の関数呼び出しから見えないことが判明したため、
-- AttackPerfectFullCombo()と同じ「ただのグローバル変数」方式にしている。
-- nil = フレアゲージ未選択(NORMAL等)。それ以外("1"~"9","EX") = 選択中のレベル。
FlareMode = nil

-- metrics の増減値はプレイヤー番号を受け取れない。個別フレア使用中は
-- エンジンを通常ゲージの値にし、フレア側だけ Player:SetLife で上書きする。
function PersonalFlareActive()
	if type(FlareModeForPlayer) ~= "function" then return false end
	for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
		if FlareModeForPlayer(pn) then return true end
	end
	return false
end

PERSONAL_FLARE_STATE = PERSONAL_FLARE_STATE or {}

function FixedFlareSelected(pn)
	local n = type(GAUGE_FLARE_SEL) == "table" and GAUGE_FLARE_SEL[pn] or nil
	return type(n) == "number" and n >= 1 and n <= 10 and FlareModeForPlayer(pn) ~= nil
end

-- 通常ゲージのエンジン増減が先に 0 に達しても、Lua 側のフレア残量がある間は落とさない。
function FixedFlareWantFail(pn)
	if not FixedFlareSelected(pn) then return nil end
	local st = PERSONAL_FLARE_STATE[pn]
	return st and st.value <= 0 and "FailType_Immediate" or "FailType_Off"
end

-- 1本のゲージに対し、判定差分(delta.W2/W3/W4/W5/Miss)に応じた減少を適用する。
-- gaugeState は { value = <0~100> } という形のテーブル。
-- (表示用・将来のクリア判定用に、判定と並行してLua側でも保持し続けるために使う)
function ApplyJudgmentToFlareGauge(delta, gaugeState, level)
	local t = FLARE_TABLE[level]
	if not (t and gaugeState) then return end

	if t.PERFECT and delta.W2 and delta.W2 > 0 then
		gaugeState.value = gaugeState.value - (t.PERFECT * delta.W2)
	end
	if delta.W3 and delta.W3 > 0 then
		gaugeState.value = gaugeState.value - (t.GREAT * delta.W3)
	end
	if delta.W4 and delta.W4 > 0 then
		gaugeState.value = gaugeState.value - (t.GOOD * delta.W4)
	end
	-- BOO(W5)はMISSと同じ扱い
	local missCount = (delta.W5 or 0) + (delta.Miss or 0)
	if missCount > 0 then
		gaugeState.value = gaugeState.value - (t.MISS * missCount)
	end

	if gaugeState.value < 0 then gaugeState.value = 0 end
end

-- metrics.ini [LifeMeterBar] の共通初期値・増減値。
-- 呼び出しにプレイヤー番号が渡されないため、個別フレア中は通常ゲージの値を返す。
-- 固定フレアは PersonalFlare、FLOATING は FloatingFlare が各プレイヤーへ書く。
--
-- 各関数は、フレアゲージ未選択時は_fallbackの既定値(LifePercentChangeXxxの元の値)を
-- そのまま返し、NORMAL等の通常ゲージの挙動を一切変えないようにしている。
-- FLARE_TABLE はテーマ側の個別残量計算にも使う。
--
-- 【重要】この関数群は曲開始時に1回だけ評価され、エンジン側にキャッシュされる
-- (判定のたびに再評価されるわけではないことを実験で確認済み)。そのため
-- 「曲を通して固定のレベル」であるこの実装には問題ないが、曲中にレベルが
-- 変化するような仕組み(FLOATING FLARE等)はこの方式では実現できない。

-- =============================================================
-- 段位認定ゲージ(DAN)の判定別増減。%を0..1(ゲージ全体=1.0)に換算。
-- 独自調査仕様:満タン開始・空で失敗。回復 MARVELOUS/PERFECT/OK +0.4% /
-- GREAT +0.2%。減少 MISS -4.8%(連続2発目以降は本来 -3.6%)。GOODは増減なし。
--
-- 【静的近似】GetFlare* は曲開始時に1回だけ評価される静的値のため、
--   ・DANGER補正(ゲージ<30%で回復+25%・ミス減半分)
--   ・連続ミスの逓減(2発目以降 -3.6%)
-- という動的仕様は反映できない。エンジンゲージ(=曲またぎ保持・失敗・本体表示)は
-- この静的値で一貫駆動し、DANGERは「表示色(<30%で赤)」のみ再現する方針。
-- 厳密なDANGER補正/連続ミス逓減が必要になったら、Lua影ゲージ方式を別途検討する。
local DAN = {
	W1         =  0.004,  -- MARVELOUS  +0.4%
	W2         =  0.004,  -- PERFECT    +0.4%
	W3         =  0.002,  -- GREAT      +0.2%
	W4         =  0.000,  -- GOOD       増減なし
	W5         = -0.048,  -- BOO        = MISS 扱い
	Miss       = -0.048,  -- MISS       -4.8%(連続 -3.6% は静的では非対応)
	Held       =  0.004,  -- ホールドOK  +0.4%(OK扱い)
	LetGo      = -0.048,  -- ホールド失敗 = MISS 扱い
	MissedHold = -0.048,  -- ホールド見逃し = MISS 扱い
	Initial    =  1.0,    -- 満タン開始
	Danger     =  0.30,   -- DANGER に入るゲージ量(通常ゲージは _fallback の 0.20)
}

-- 通常ゲージの DANGER 閾値(_fallback [LifeMeterBar] DangerThreshold の既定値)。
local NORMAL_DANGER = 0.20

local function GetNativePercentChange(judgmentKey)
	if not FlareMode then return nil end
	local t = FLARE_TABLE[FlareMode]
	if not t then return nil end
	local pct = t[judgmentKey]
	if not pct then return 0 end -- そのレベルではこの判定は無減少(MARVELOUS/PERFECT等)
	return -(pct / 100)
end

function GetFlarePercentChangeW1() -- MARVELOUS
	if LCYLActive and LCYLActive() then return LCYL_GAUGE.Change end -- 適正レベル測定(Scripts/07 LCYL.lua)
	if IsDanCourse and IsDanCourse() then return DAN.W1 end
	if PersonalFlareActive() then return 0.008 end -- P1/P2 の実値はそれぞれ SetLife で書く
	if FloatingActive and FloatingActive() then return 0 end -- FLOATING はテーマが SetLife で書く(Scripts/07 FloatingFlare.lua)
	if not FlareMode then return 0.008 end
	return 0 -- フレアはMARVELOUSで常に無減少
end
function GetFlarePercentChangeW2() -- PERFECT: EXのみ減少
	if LCYLActive and LCYLActive() then return LCYL_GAUGE.Change end -- 適正レベル測定(Scripts/07 LCYL.lua)
	if IsDanCourse and IsDanCourse() then return DAN.W2 end
	if PersonalFlareActive() then return 0.008 end -- P1/P2 の実値はそれぞれ SetLife で書く
	if FloatingActive and FloatingActive() then return 0 end -- FLOATING はテーマが SetLife で書く(Scripts/07 FloatingFlare.lua)
	if not FlareMode then return 0.008 end
	return GetNativePercentChange("PERFECT")
end
function GetFlarePercentChangeW3() -- GREAT
	if LCYLActive and LCYLActive() then return LCYL_GAUGE.Change end -- 適正レベル測定(Scripts/07 LCYL.lua)
	if IsDanCourse and IsDanCourse() then return DAN.W3 end
	if PersonalFlareActive() then return 0.004 end -- P1/P2 の実値はそれぞれ SetLife で書く
	if FloatingActive and FloatingActive() then return 0 end -- FLOATING はテーマが SetLife で書く(Scripts/07 FloatingFlare.lua)
	if not FlareMode then return 0.004 end
	return GetNativePercentChange("GREAT")
end
function GetFlarePercentChangeW4() -- GOOD
	if LCYLActive and LCYLActive() then return LCYL_GAUGE.Change end -- 適正レベル測定(Scripts/07 LCYL.lua)
	if IsDanCourse and IsDanCourse() then return DAN.W4 end
	if PersonalFlareActive() then return 0.000 end -- P1/P2 の実値はそれぞれ SetLife で書く
	if FloatingActive and FloatingActive() then return 0 end -- FLOATING はテーマが SetLife で書く(Scripts/07 FloatingFlare.lua)
	if not FlareMode then return 0.000 end
	return GetNativePercentChange("GOOD")
end
function GetFlarePercentChangeW5() -- BOO(MISSと同じ扱い)
	if type(DDRSelectionNoAlmostActive) == "function" and DDRSelectionNoAlmostActive() then return GetFlarePercentChangeMiss() end
	if LCYLActive and LCYLActive() then return LCYL_GAUGE.Change end -- 適正レベル測定(Scripts/07 LCYL.lua)
	if IsDanCourse and IsDanCourse() then return DAN.W5 end
	if PersonalFlareActive() then return -0.040 end -- P1/P2 の実値はそれぞれ SetLife で書く
	if FloatingActive and FloatingActive() then return 0 end -- FLOATING はテーマが SetLife で書く(Scripts/07 FloatingFlare.lua)
	if not FlareMode then return -0.040 end
	return GetNativePercentChange("MISS")
end
function GetFlarePercentChangeMiss() -- MISS
	if LCYLActive and LCYLActive() then return LCYL_GAUGE.Change end -- 適正レベル測定(Scripts/07 LCYL.lua)
	if IsDanCourse and IsDanCourse() then return DAN.Miss end
	if PersonalFlareActive() then return -0.080 end -- P1/P2 の実値はそれぞれ SetLife で書く
	if FloatingActive and FloatingActive() then return 0 end -- FLOATING はテーマが SetLife で書く(Scripts/07 FloatingFlare.lua)
	if not FlareMode then return -0.080 end
	return GetNativePercentChange("MISS")
end

-- ホールド成功時、フレアゲージ中は一切回復させない(0固定)。
-- ホールド失敗(LetGo)・ホールド見逃し(MissedHold)は、正式なフレア基準値が
-- 見当たらないため、暫定的にMISSと同じ扱いにしている。
function GetFlarePercentChangeHeld()
	if LCYLActive and LCYLActive() then return LCYL_GAUGE.Change end -- 適正レベル測定(Scripts/07 LCYL.lua)
	if IsDanCourse and IsDanCourse() then return DAN.Held end
	if PersonalFlareActive() then return 0.008 end -- P1/P2 の実値はそれぞれ SetLife で書く
	if FloatingActive and FloatingActive() then return 0 end -- FLOATING はテーマが SetLife で書く(Scripts/07 FloatingFlare.lua)
	if not FlareMode then return 0.008 end
	return 0
end
function GetFlarePercentChangeLetGo()
	if LCYLActive and LCYLActive() then return LCYL_GAUGE.Change end -- 適正レベル測定(Scripts/07 LCYL.lua)
	if IsDanCourse and IsDanCourse() then return DAN.LetGo end
	if PersonalFlareActive() then return -0.080 end -- P1/P2 の実値はそれぞれ SetLife で書く
	if FloatingActive and FloatingActive() then return 0 end -- FLOATING はテーマが SetLife で書く(Scripts/07 FloatingFlare.lua)
	if not FlareMode then return -0.080 end
	return GetNativePercentChange("MISS")
end
function GetFlarePercentChangeMissedHold()
	if LCYLActive and LCYLActive() then return LCYL_GAUGE.Change end -- 適正レベル測定(Scripts/07 LCYL.lua)
	if IsDanCourse and IsDanCourse() then return DAN.MissedHold end
	if PersonalFlareActive() then return 0.000 end -- P1/P2 の実値はそれぞれ SetLife で書く
	if FloatingActive and FloatingActive() then return 0 end -- FLOATING はテーマが SetLife で書く(Scripts/07 FloatingFlare.lua)
	if not FlareMode then return 0.000 end
	return GetNativePercentChange("MISS")
end

-- ライフゲージの初期値。フレアゲージ選択時は100%(1.0)からスタートする。
-- 未選択時は_fallbackの既定値(0.5=50%)のまま。
function GetFlareInitialValue()
	if LCYLActive and LCYLActive() then return LCYL_GAUGE.Initial end -- 適正レベル測定(Scripts/07 LCYL.lua)
	if IsDanCourse and IsDanCourse() then return DAN.Initial end
	if PersonalFlareActive() then return 0.5 end -- NORMAL 側の初期値。フレア側は開始時に 1.0 を書く
	if not FlareMode then return 0.5 end
	return 1.0
end

-- DANGER に入るゲージ量。段位認定ゲージだけ通常より高い位置で DANGER になる。
--
-- IMPORTANT: これをエンジンに渡すことが要点。DANGER の見た目(ゲージの赤化)を
-- テーマ側で GetLife() < 0.30 と判定すると、ゲージだけが先に赤くなり、
-- HealthState_Danger で動く演出(縄・DANGER 文字・DangerFilter・アナウンサー)は
-- 0.20 まで出ない、という食い違いになる。閾値はエンジンに 1 本化して、
-- 表示は全部 HealthStateChangedMessageCommand から流す。
function GetDangerThreshold()
	if LCYLActive and LCYLActive() then return LCYL_GAUGE.Danger end -- 適正レベル測定(Scripts/07 LCYL.lua)
	if IsDanCourse and IsDanCourse() then return DAN.Danger end
	return NORMAL_DANGER
end
