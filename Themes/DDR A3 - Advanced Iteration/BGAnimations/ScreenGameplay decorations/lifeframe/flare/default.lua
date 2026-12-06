local pn = ...
local pnStr = ToEnumShortString(pn)

-- 判定の累計値(前回JudgmentMessageCommand時点)。差分計算に使う。
local lastCounts = { W2 = 0, W3 = 0, W4 = 0, W5 = 0, Miss = 0 }

-- 選択中レベルのゲージ(1本)。表示用・将来のクリア判定用に、判定と並行して保持し続ける。
local fixedGauge = { value = 100 }

-- 現在の判定累計との差分を取得する
local function GetJudgmentDelta(pss)
	local cur = {
		W2 = pss:GetTapNoteScores('TapNoteScore_W2') or 0,
		W3 = pss:GetTapNoteScores('TapNoteScore_W3') or 0,
		W4 = pss:GetTapNoteScores('TapNoteScore_W4') or 0,
		W5 = pss:GetTapNoteScores('TapNoteScore_W5') or 0,
		Miss = pss:GetTapNoteScores('TapNoteScore_Miss') or 0,
	}
	local delta = {}
	for k, v in pairs(cur) do
		delta[k] = v - (lastCounts[k] or 0)
	end
	lastCounts = cur
	return delta
end

return Def.ActorFrame{
	JudgmentMessageCommand = function(s, params)
		if params.Player ~= pn then return end
		local level
		if type(FlareModeForPlayer) == "function" then level = FlareModeForPlayer(pn) else level = FlareMode end
		if not level then return end

		local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats(pn)
		if not pss then return end

		local delta = GetJudgmentDelta(pss)
		ApplyJudgmentToFlareGauge(delta, fixedGauge, level)
		setenv("FlareCurrentValue_" .. pnStr, fixedGauge.value)
	end,
}
