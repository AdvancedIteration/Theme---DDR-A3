-- =============================================================
-- スコア関連のユーティリティ
--
-- IMPORTANT: **実際のスコアを計算しているのはこのファイルではない。**
-- 本体は Other/_StatsEngine Modules.lua の AScoring モジュールで、
-- BGAnimations/ScreenGameplay decorations/default.lua の
-- AfterStatsEngineMessageCommand が pss:SetScore() している。
-- ここにあるのは総ノーツ数の数え方と、判定数から同じ式で組み直すヘルパ。
-- 式と検証データは docs/score.md。
--
-- 2026-09-06 に**呼び出し元が 1 つも無い関数を削除**した(ユーザー承認済み)。
-- CustomScore_SM5b1 / CustomScore_SM5b2 / CustomScore_SM5a2 とその補助 4 つ /
-- GetCustomScoreMode / GetNormalScore の計 9 個。metrics.ini からの参照も無かった。
-- どれも AScoring とは別の(そして古い)式を持っていたため、
-- 「どれが本物のスコア計算か」を調べ直す原因になっていた。
-- =============================================================

-- [Radar Utility Slot]
-- 本家 DDR の「総ノーツ数」= ノーツ数 + フリーズアロー数 + ショックアロー数。
-- IMPORTANT: **Mines(ショックアロー)を必ず含める。** 以前は 3 項目だけで、
-- ショックを含む譜面ではトータルリザルトの点がステージのリザルトとずれていた。
-- Other/_StatsEngine Modules.lua の AScoring(rvMaxRawScore)と同じ 4 項目にすること。
-- SHOCK : pn を渡すと、ショックアローを **1 行 1 ノーツ**として数え直す(本家準拠)。
-- 渡さない / 行数が分からないときは従来どおり mine ノート数で数える。
function GetTotalItems(radars, pn)
	local total = radars:GetValue('RadarCategory_TapsAndHolds')
	total = total + radars:GetValue('RadarCategory_Holds')
	total = total + radars:GetValue('RadarCategory_Rolls')
	local mines = radars:GetValue('RadarCategory_Mines')
	if pn ~= nil and type(ShockCountForTotal) == "function" then
		local counted = ShockCountForTotal(pn, mines)
		if type(counted) == "number" then mines = counted end
	end
	total = total + mines
	return math.max(1,total);
end;

-- [DDR A3 Score Slot]
-- 判定数から DDR A3 のスコアを求める唯一の実装。
--   base  = 1000000 / 総ノーツ数            (端数処理なし)
--   score = floor( ( (M + OK + ショック回避) * base
--                  + P * (base - 10) + G * (base*0.6 - 10) + Gd * (base*0.2 - 10) ) / 10 ) * 10
-- 実装は Other/_StatsEngine Modules.lua の AScoring と同じ整数演算
-- (重み 5/5/3/1 と -10、最後に 10 点単位で切り捨て)。検証は docs/score.md。
function DDRScoreFromCounts(maxsteps, w1, w2, w3, w4, hd, am)
	maxsteps = math.max(1, maxsteps or 1)
	local rawScore   = 5*((w1 or 0) + (hd or 0) + (am or 0)) + 5*(w2 or 0) + 3*(w3 or 0) + 1*(w4 or 0)
	local minusScore = 10*((w2 or 0) + (w3 or 0) + (w4 or 0))
	local score = math.floor(rawScore * 100000 / (5*maxsteps)) * 10 - minusScore
	return math.max(0, score);
end;

-- [Evaluation Score Calculation Slot]
function GetEvaScore(maxsteps,pss,pn)
	-- Use the effective denominator recorded for this exact stage stats object.
	-- Do not borrow current-song corrections for historical stages in a summary.
	if type(DDRScorePolicyItems) == "function" then maxsteps = DDRScorePolicyItems(pss) or maxsteps end
	-- IMPORTANT: **プレー中に確定した pss:GetScore() が本来の値**で、ここはそれが
	-- 取れなかったときの再計算にすぎない。AScoring と同じ DDRScoreFromCounts に
	-- 寄せてあるので両者は必ず一致する。
	-- (以前はここだけ math.round + Mines を数えない maxsteps で別式だった)
	-- AllowW1 の畳み込み(w1=w1+w2)は AScoring が行っていないので廃止した。
	-- ScorePolicy がプレイ中の本体W1判定を有効化する。W2をW1へ読み替えない。
	local w1=pss:GetTapNoteScores('TapNoteScore_W1');
	local w2=pss:GetTapNoteScores('TapNoteScore_W2');
	local w3=pss:GetTapNoteScores('TapNoteScore_W3');
	local w4=pss:GetTapNoteScores('TapNoteScore_W4');
	local hd=pss:GetHoldNoteScores('HoldNoteScore_Held');
	-- IMPORTANT: **`GetTapNoteScores('TapNoteScore_AvoidMine')` は常に 0 を返す**
	-- (2026-09-08 に実機ログ [ShockProbe] で確定。判定イベントは飛ぶが
	--  PlayerStageStats には集計されない)。ここを読んでいたので、この経路だけ
	--  「避けたショックが 0 点」の値になっていた。
	-- 避けた mine ノート数は **GetRadarActual().Mines** から取れる
	-- (possible - actual = 踏んだ数。actual + HitMine = possible を実測で確認)。
	local am = 0
	local okr, rv = pcall(function() return pss:GetRadarActual() end)
	if okr and rv then am = rv:GetValue('RadarCategory_Mines') or 0 end
	-- SHOCK : ショック行方式が使えるならそちらを優先する。
	-- IMPORTANT: ここは**プレー中の pss:GetScore() が取れなかったときの再計算**にすぎず、
	-- トータルリザルトから呼ばれる。ショックの行数は「現在の曲」ぶんしか保持していないので、
	-- 前のステージの再計算には使えない。使えるのは今の曲のときだけ。
	if type(ShockScoreAvoidedFinal) == "function" and SHOCK_FIX_ENABLE == true then
		local rows = ShockScoreAvoidedFinal(pn)
		if type(rows) == "number" then am = rows end
	end
	if type(DDRScorePolicyMines) == "function" then am = DDRScorePolicyMines(pss) or am end
	return DDRScoreFromCounts(maxsteps, w1, w2, w3, w4, hd, am);
end;

-- [Gameplay EX Score Slot]
function ChangeEXScore(params)
	local player = params.Player;
	local ret = 0;
	local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats(player);
	local w1 = pss:GetTapNoteScores('TapNoteScore_W1');
	local w2 = pss:GetTapNoteScores('TapNoteScore_W2');
	local w3 = pss:GetTapNoteScores('TapNoteScore_W3');
	local hd = pss:GetHoldNoteScores('HoldNoteScore_Held');
	if params.HoldNoteScore == 'HoldNoteScore_Held' then
		hd = hd+1;
	elseif params.TapNoteScore == 'TapNoteScore_W1' then
		w1 = w1+1;
	elseif params.TapNoteScore == 'TapNoteScore_W2' then
		w2 = w2+1;
	elseif params.TapNoteScore == 'TapNoteScore_W3' then
		w3 = w3+1;
	end;
	ret = w1*3 + w2*2 + w3*1 + hd*3;
	return ret;
end;

-- [Grade Evaluator Slot]
function GetDDRA3GradeFromScore(score)
if not score then
        return "Failed"
    end

    if score >= 990000 then
        return "Tier01"      -- AAA
    elseif score >= 950000 then
        return "Tier03"      -- AA+
    elseif score >= 900000 then
        return "Tier04"      -- AA
    elseif score >= 890000 then
        return "Tier05"      -- AA-
    elseif score >= 850000 then
        return "Tier06"      -- A+
    elseif score >= 800000 then
        return "Tier07"      -- A
    elseif score >= 790000 then
        return "Tier08"      -- A-
    elseif score >= 750000 then
        return "Tier09"      -- B+
    elseif score >= 700000 then
        return "Tier10"      -- B
    elseif score >= 690000 then
        return "Tier11"      -- B-
    elseif score >= 650000 then
        return "Tier12"      -- C+
    elseif score >= 600000 then
        return "Tier13"      -- C
    elseif score >= 590000 then
        return "Tier14"      -- C-
    elseif score >= 550000 then
        return "Tier15"      -- D+
    elseif score >= 0 then
        return "Tier16"      -- D
    else
        return "Failed"
    end
end
