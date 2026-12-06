-- FLOATING FLARE の値の計算(段階 1。2026-10-06)。
-- 仕組み(動画実測で確定。→ docs/level-sort-all.md「FloatingFlare の動画実測」):
--   EX〜I の 10 本のゲージを曲の頭から全部 100 で持ち、判定のたびに各レベルの
--   FLARE_TABLE の値で全部を同時に減らす。表示するのは 0 より大きい最も高いレベル。
--   全部 0 以下になったら Failed(I が 0 ちょうどでも落ちる)。
-- 段階 2(2026-10-07): 判定ごとに値を計算して Player:SetLife でゲージへ書く。
--   エンジン側は共通の通常ゲージ増減値で動くため、次フレームに計算済みの値で上書きする。
--   失敗の種類は I 以外 = FailType_Off(落ちない)/ I と全滅 = FailType_Immediate
--   (decorations の失敗の種類の見張りが FloatingWantFail(pn) を先に見る)。
-- 見た目(色・アイコン・グレー)とオプション行は段階 3 / 4。
-- VERSUS はプレイヤーごとに状態を持つ(FLOATING_STATE[pn])。
-- VERSUS では FLOATING を選んだプレイヤーだけに適用する。

FLOATING_FLARE_TRACE  = true
FLOATING_FLARE_ENABLE = true   -- false で FLOATING を丸ごと無効(従来どおり)

-- pn -> true(段階 4 のオプション行が書く)
FLOATING_SEL = FLOATING_SEL or {}

-- 判定の名前 -> FLARE_TABLE の列
local JUDGE_COL = {
	TapNoteScore_W2 = "PERFECT",
	TapNoteScore_W3 = "GREAT",
	TapNoteScore_W4 = "GOOD",
	TapNoteScore_W5 = "MISS",
	TapNoteScore_Miss = "MISS",
	HoldNoteScore_LetGo = "MISS",
	HoldNoteScore_MissedHold = "MISS",
}

FLOATING_STATE = FLOATING_STATE or {}

-- 新しい状態(全レベル 100)
function FloatingNew()
	local st = { value = {}, level = "EX", failed = false }
	for _, L in ipairs(FLARE_ORDER) do st.value[L] = 100 end
	return st
end

-- 0 より大きい最も高いレベル(無ければ nil)
local function TopLevel(st)
	for _, L in ipairs(FLARE_ORDER) do
		if st.value[L] > 0 then return L end
	end
	return nil
end

-- 判定 1 つを当てる。col は "PERFECT"/"GREAT"/"GOOD"/"MISS"、n は回数(省略 1)。
-- 戻り値: 今のレベル(nil = Failed)
function FloatingApply(st, col, n)
	n = n or 1
	if not (st and col) or st.failed then return st and st.level end
	for _, L in ipairs(FLARE_ORDER) do
		local t = FLARE_TABLE[L]
		local d = t and t[col]
		if d and d > 0 then st.value[L] = st.value[L] - d * n end
	end
	local top = TopLevel(st)
	if top then st.level = top else st.failed = true; st.level = nil end
	return st.level
end

-- 判定の名前(TapNoteScore_* / HoldNoteScore_*)から当てる。対象外は何もしない
function FloatingApplyJudge(st, judge)
	local col = JUDGE_COL[judge]
	if col then return FloatingApply(st, col, 1) end
	return st and st.level
end

-- 今のレベルのゲージ量(0..1。Failed なら 0)
function FloatingLife(st)
	if not st or st.failed or not st.level then return 0 end
	return math.max(0, math.min(100, st.value[st.level])) / 100
end

function FloatingReset(pn)
	FLOATING_STATE[pn] = FloatingNew()
	return FLOATING_STATE[pn]
end

-- ============================================================
-- 段階 2: 誰が FLOATING か
-- ============================================================
local function FloatingExcluded()
	if GAMESTATE:IsCourseMode() then return true end
	if LCYLActive and LCYLActive() then return true end
	if type(DDR_SELECTION_ACTIVE) == "table" then return true end
	return false
end

-- そのプレイヤー自身が FLOATING を選んでいるか
function FloatingSelected(pn)
	if type(IsFloatingFlareEnabled) == "function" and not IsFloatingFlareEnabled() then return false end
	if FLOATING_SEL[pn] then return true end
	if type(GAUGE_FLARE_SEL) == "table" and GAUGE_FLOATING_SEL and GAUGE_FLARE_SEL[pn] == GAUGE_FLOATING_SEL then return true end
	return false
end

-- 誰か 1 人でも FLOATING を選んでいるか
function FloatingActive()
	if not FLOATING_FLARE_ENABLE then return false end
	if FloatingExcluded() then return false end
	for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
		if FloatingSelected(pn) then return true end
	end
	return false
end

-- このプレイヤー自身のゲージが FLOATING で動くか(バーのゲージのみ)
function IsFloatingPlayer(pn)
	if not FloatingActive() or not FloatingSelected(pn) then return false end
	local life = nil
	pcall(function()
		life = GAMESTATE:GetPlayerState(pn):GetPlayerOptions("ModsLevel_Current"):LifeSetting()
	end)
	return life == "LifeType_Bar"
end

-- 失敗の種類の上書き。FLOATING でなければ nil(従来どおり)
-- 2026-10-30: I でもテーマの値が 0 になるまではエンジンに落とさせない(固定フレアの FixedFlareWantFail と同じ)。
--   以前は I で Immediate にしていたが、エンジンが自分で減らす量(metrics は通常ゲージの値)が FLARE I より大きく、
--   I が残っているのにエンジンが先に落とし、落ちた後に I の残りがゲージに残っていた(実機ログ: I=0.062 / エンジン 0)。
--   落とすのは全滅したとき: FloatingFlare(decorations)の Push が Immediate にしてから 0 を書く。
function FloatingWantFail(pn)
	if not IsFloatingPlayer(pn) then return nil end
	local st = FLOATING_STATE[pn]
	if st and st.failed then return "FailType_Immediate" end
	return "FailType_Off"
end

-- リザルトで記録するレベル(FLOATING でなければ nil)
function FloatingResultLevel(pn)
	-- リザルトではCurrentのライフ設定が切り替わり得る。プレイ中に生成した状態を正とする。
	local st = FLOATING_STATE[pn]
	if not st or st.failed then return nil end
	if FLOATING_FLARE_TRACE and not st.resultTraced then
		st.resultTraced = true
		Trace("[Floating] リザルト " .. ToEnumShortString(pn)
			.. " level=" .. tostring(st.level)
			.. " currentBar=" .. tostring(IsFloatingPlayer(pn)))
	end
	return st.level
end

-- ============================================================
-- 段階 3: DANGER の演出はグレー化とセット(2026-10-07 ユーザー確定)= II 以上では出さない。
-- エンジンの HealthState はゲージ 20% 未満で Danger になるので、受け手(縄・文字・赤フィルター・
-- ゲージの DANGER 層)が HealthStateChanged の頭でこれを通して Alive に読み替える。
-- I に下がった瞬間は FloatingFlare(decorations)がエンジンの今の HealthState を配り直す。
-- ============================================================
function FloatingDangerSuppressed(pn)
	if not IsFloatingPlayer(pn) then return false end
	local st = FLOATING_STATE[pn]
	return st ~= nil and not st.failed and st.level ~= "1"
end

-- param をそのまま返すか、HealthState を Alive に替えた写しを返す(共有の表は書き換えない)
function FloatingHealthParam(param)
	if type(param) ~= "table" then return param end
	local hs = param.HealthState
	if hs ~= "HealthState_Danger" and hs ~= "HealthState_Danger_NoComment" then return param end
	local pn = param.PlayerNumber
	if not pn or not FloatingDangerSuppressed(pn) then return param end
	local t = {}
	for k, v in pairs(param) do t[k] = v end
	t.HealthState = "HealthState_Alive"
	return t
end
