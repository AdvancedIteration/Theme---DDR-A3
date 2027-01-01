-- =============================================================
-- フリーズアローを「離してよい時間」を DDR A3 のプレイ中だけ SYSTEM SETTING の値にする(2026-09-23。2026-10-08 に段階化)。
-- → docs/hold-shock-investigation-opus.md 末尾「② の実装」
--
-- エンジンの式(exe で確定): 離してよい時間 = TimingWindowSecondsHold x TimingWindowScale + TimingWindowAdd
--   (Player::GetWindowSeconds。倍率は Preference「TimingWindowScale」の値そのもの)。
--   押し直すと毎回リセットされ、離している時間がこれを超えた瞬間に N.G.。
--
-- IMPORTANT: TimingWindowSecondsHold は **全テーマ共通の設定**(Save/Preferences.ini)で、
--   エンジンは終了時にメモリ上の値をそのまま書き出す。書き換えたまま戻さないと他のテーマにも効く。
--   そこで次の 3 つで「このテーマのプレイ中だけ」に閉じ込める:
--     ① ゲームプレイに入るとき(HoldWindowApply)… 元の値を控えてから書き換える
--     ② ゲームプレイ以外の画面に移ったとき(HoldWindowRestore。常駐レイヤーの ScreenChanged)… 元に戻す
--     ③ テーマ読み込み時(このファイルの末尾)… プレイ中に終了 / 落ちた回の後始末
--   控えは Save/UserPrefs/DDR A3/HoldWindowOriginal.cfg(テーマ別)。空 = 書き換えていない。
-- =============================================================

HOLD_WINDOW_ENABLE  = true   -- false で何もしない(元の値のまま。切り分けの第一手)
HOLD_WINDOW_TRACE   = false
-- 離してよい時間(秒)。SYSTEM SETTING の FREEZE ARROW ASSIST(2026-10-11 に OFF / ON(任意の秒数)へ作り直し)。
--   OFF = 本家の 0.25 秒 / ON = ユーザーがダイヤルで決めた秒数(HOLD_WINDOW_MIN 〜 HOLD_WINDOW_MAX、0.01 刻み)。
--   保存先: UserPref "HoldWindowOn"("On" / "Off")と "HoldWindowSec"("1.50" の文字列)。
--   OFF にしても秒数は残す(次に ON にしたときダイヤルの初期値になる)。
--   旧 3 択(UserPref "HoldWindow" = Default / Assist / LongAssist)は、新しい pref が無いときだけ読み替える
--   (Default -> OFF / Assist -> ON 0.40 / LongAssist -> ON 3.00)。旧 pref は消さない。
-- 設定の画面: ScreenGameSettingSystem overlay.lua(ダイヤルのポップアップ)/ 行: OptionRowHoldWindow(03 OptionRow.lua)
HOLD_WINDOW_OFF_SEC    = 0.25   -- OFF のとき(本家。ユーザー確認)
HOLD_WINDOW_MIN        = 0.26
HOLD_WINDOW_MAX        = 5.00
HOLD_WINDOW_ON_DEFAULT = 0.40   -- 初めて ON にしたときのダイヤルの初期値
local LEGACY_SEC = { Assist = 0.4, LongAssist = 3.0 }

local function ReadUserPref(key)
	local v = nil
	pcall(function() if ReadPrefFromFile(key) ~= nil then v = GetUserPref(key) end end)
	return v
end
local function LegacyLevel()
	local v = ReadUserPref("HoldWindow")
	if v == "Assist" or v == "LongAssist" then return v end
	return nil
end

-- 0.01 刻みに丸める
function HoldWindowRound(sec)
	sec = tonumber(sec)
	if not sec then return nil end
	return math.floor(sec * 100 + 0.5) / 100
end
function HoldWindowInRange(sec)
	sec = HoldWindowRound(sec)
	return sec ~= nil and sec >= HOLD_WINDOW_MIN - 1e-9 and sec <= HOLD_WINDOW_MAX + 1e-9
end

function HoldWindowEnabled()
	local v = ReadUserPref("HoldWindowOn")
	if v == "On" then return true end
	if v == "Off" then return false end
	return LegacyLevel() ~= nil
end

-- ON のときに使う秒数(OFF でも保存してある値。無ければ旧設定 / 初期値)
function HoldWindowUserSec()
	local v = HoldWindowRound(ReadUserPref("HoldWindowSec"))
	if v and HoldWindowInRange(v) then return v end
	local lv = LegacyLevel()
	if lv then return LEGACY_SEC[lv] end
	return HOLD_WINDOW_ON_DEFAULT
end

function HoldWindowSeconds()
	if HoldWindowEnabled() then return HoldWindowUserSec() end
	return HOLD_WINDOW_OFF_SEC
end

function HoldWindowSetEnabled(on)
	WritePrefToFile("HoldWindowOn", on and "On" or "Off")
end
-- ダイヤルで決めた秒数を保存して ON にする。範囲外は false
function HoldWindowSetSec(sec)
	sec = HoldWindowRound(sec)
	if not HoldWindowInRange(sec) then return false end
	WritePrefToFile("HoldWindowSec", string.format("%.2f", sec))
	HoldWindowSetEnabled(true)
	if HOLD_WINDOW_TRACE then Trace(string.format("[HoldWindow] 設定 ON %.2f 秒", sec)) end
	return true
end

-- 旧名(他から呼ばれていた場合のため)
function HoldWindowLevel() return HoldWindowEnabled() and "On" or "Off" end

local PREF   = "TimingWindowSecondsHold" -- native preference in both 0.4.19 and 0.5
local MARKER = "HoldWindowOriginal"
local EPS    = 0.0005

local function T(s) if HOLD_WINDOW_TRACE then Trace("[HoldWindow] " .. s) end end

local function Num(name)
	local v = nil
	pcall(function() v = tonumber(PREFSMAN:GetPreference(name)) end)
	return v
end

-- 設定に書く値 = (目標秒 - Add) / Scale。Scale が取れない / 0 以下なら 1 とみなす
function HoldWindowTarget()
	local scale = Num("TimingWindowScale") or 1
	if scale <= 0 then scale = 1 end
	local add = Num("TimingWindowAdd") or 0
	return (HoldWindowSeconds() - add) / scale
end

-- 控え(元の値)。メモリに持ち、ファイルはテーマ読み込み時と書き換えたときだけ触る
-- (無いファイルを読むたびにエンジンが [FileUtils] Error をログに出すため)
HOLD_WINDOW_SAVED = nil

local function WriteMarker(v)
	pcall(function() WritePrefToFile(MARKER, v == nil and "" or string.format("%.6f", v)) end)
end

-- ゲームプレイに入るとき。何度呼んでもよい(控えは最初の 1 回だけ取る)
function HoldWindowApply(where)
	if not HOLD_WINDOW_ENABLE then return end
	local cur = Num(PREF)
	if cur == nil then T("設定が読めません(" .. tostring(where) .. ")") return end
	local target = HoldWindowTarget()
	if math.abs(cur - target) <= EPS then return end   -- 既に目標値(= 控えも済んでいる)
	if HOLD_WINDOW_SAVED == nil then
		HOLD_WINDOW_SAVED = cur
		WriteMarker(cur)
	end
	PREFSMAN:SetPreference(PREF, target)
	local actual = Num(PREF)
	if actual == nil or math.abs(actual - target) > EPS then
		T("ERROR: write verification failed " .. PREF .. " actual=" .. tostring(actual) .. " target=" .. tostring(target))
		return
	end
	T(string.format("%s: %s %.4f -> %.4f(実効 %.3f 秒)", tostring(where), PREF, cur, target, HoldWindowSeconds()))
end

-- ゲームプレイ以外に移ったとき / テーマ読み込み時。控えがあれば戻す
function HoldWindowRestore(where)
	local orig = HOLD_WINDOW_SAVED
	if orig == nil then return end
	local cur = Num(PREF)
	-- IMPORTANT: 今の値がこのテーマの目標値のときだけ戻す。
	--   別の値なら、その後に別の場所(他テーマの設定画面など)で変えられた値なので触らない。
	if cur ~= nil and math.abs(cur - HoldWindowTarget()) <= EPS then
		PREFSMAN:SetPreference(PREF, orig)
		T(string.format("%s: %s を %.4f に戻しました", tostring(where), PREF, orig))
	else
		T(string.format("%s: 今の値 %s は目標値ではないので戻さず、控えだけ捨てます", tostring(where), tostring(cur)))
	end
	HOLD_WINDOW_SAVED = nil
	WriteMarker(nil)
end

-- ③ プレイ中に終了 / 落ちた回の後始末(Scripts はテーマ読み込み時に 1 回評価される)
do
	local s = nil
	pcall(function() s = ReadPrefFromFile(MARKER) end)
	if s == nil then WriteMarker(nil) end   -- 初回はファイルを作っておく(次回から読み込みエラーを出さない)
	HOLD_WINDOW_SAVED = tonumber(s)
	HoldWindowRestore("テーマ読み込み")
end
