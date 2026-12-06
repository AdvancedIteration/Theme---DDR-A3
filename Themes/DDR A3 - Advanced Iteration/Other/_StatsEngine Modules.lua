local yield = coroutine.yield

-- Fail policy can change after module creation and during a song (FLOATING
-- FLARE). A tier's empty bar is not a terminal failure. Never combine a cached
-- FailSetting with the lifetime minimum of a previous bar/course entry.
local function ScoreStopped(pn, pss)
	if pss:GetFailed() then return true end
	if FAIL_FREEZE and FAIL_FREEZE[pn] then return true end
	local fail = GAMESTATE:GetPlayerState(pn):GetCurrentPlayerOptions():FailSetting()
	if type(FloatingWantFail) == "function" then fail = FloatingWantFail(pn) or fail end
	if type(FixedFlareWantFail) == "function" then fail = FixedFlareWantFail(pn) or fail end
	if fail == "FailType_Off" then return false end
	local ok, life = pcall(function() return pss:GetCurrentLife() end)
	return ok and type(life) == "number" and life <= 0
end

return {
	-- [LifeTracker Module]
	{
		Name = "LifeTracker";
		Requires = {};
		IgnoreMines = false;
		IgnoreCheckpoints = false;
		CourseBehavior = 'PerCourse';
		Code = function()
			local varTable = {Worst=math.huge, Best=-math.huge}
			local params = yield(varTable)
			while not params.Finalize do
				local life = params.PSS:GetCurrentLife()
				varTable.Worst = math.min(life, varTable.Worst)
				varTable.Best = math.max(life, varTable.Best)
				params = yield(varTable)
			end
		end;
	},

	-- [AScoring Module Logic Slot]
	{
		Name = "AScoring";
		Requires = {'LifeTracker'};
		IgnoreMines = false;
		IgnoreCheckpoints = true;
		CourseBehavior = 'PerCourse';
		Code = function(pn, song, steps, course, trail)
			-- SHOCK : mine ノート数を別に控えておく。本家はショックアローを
			-- **1 行 1 ノーツ**として数えるので、後で行数との差を分母から引く。
			-- → Scripts/07 ShockArrow.lua / docs/score.md
			if type(DDRScorePolicyBegin) == "function" then DDRScorePolicyBegin(pn) end
			local mineNotes = 0
			local function rvMaxRawScore(rv)
				Trace(string.format("[ScoreAudit] radar pn=%s taps=%.0f holds=%.0f rolls=%.0f mines=%.0f",
					tostring(pn), rv:GetValue('RadarCategory_TapsAndHolds'), rv:GetValue('RadarCategory_Holds'),
					rv:GetValue('RadarCategory_Rolls'), rv:GetValue('RadarCategory_Mines')))
				mineNotes = mineNotes + rv:GetValue('RadarCategory_Mines')
				return 5 * (rv:GetValue('RadarCategory_TapsAndHolds')
				+ rv:GetValue('RadarCategory_Holds')
				+ rv:GetValue('RadarCategory_Rolls')
				+ rv:GetValue('RadarCategory_Mines'))
			end
			-- ショック行方式が使えるか。曲の途中で切り替わらないよう、最初の判定で 1 回だけ決める。
			local shockMode = nil
			local function ShockActive()
				if shockMode ~= nil then return shockMode end
				if SHOCK_FIX_ENABLE ~= true then return false end
				if type(ShockScanned) ~= "function" then return false end
				return ShockScanned(pn)
			end

			local maxRawScore = 0
			if trail then
				local rv = trail:GetRadarValues()
				if rv:GetValue('RadarCategory_TapsAndHolds') ~= -1 then
					maxRawScore = rvMaxRawScore(rv)
				else
					-- values() はこのテーマに存在しない関数。ここはコース専用の分岐のため
					-- 通常プレイでは通らず、コースを実装するまで露見していなかった。
					-- 同等の ivalues() に置き換える。
					for entry in ivalues(trail:GetTrailEntries()) do
						maxRawScore = rvMaxRawScore(entry:GetSteps():GetRadarValues(pn)) + maxRawScore
					end
				end
			else
				maxRawScore = rvMaxRawScore(steps:GetRadarValues(pn))
			end

			maxRawScore = math.max(maxRawScore, 1)

			local varTable = {Score=0, MaxScore=0}
			local cur_maxRawScore = 0
			local audit = { avoid = 0, hit = 0, traced = 0 }
			local auditMax, auditRaw = maxRawScore, 0
			local radarSourceReady = false
			local rawScore = 0
			local minusScore = 0

			while true do
				local params, data = yield(varTable)
				if params.Finalize then
					if type(DDRScorePolicyFinish) == "function" then DDRScorePolicyFinish(pn) end
					if type(ShockMineCompatAudit) == "function" then ShockMineCompatAudit(pn) end
					Trace(string.format("[ScoreAudit] final pn=%s shockMode=%s mines=%d effMax=%.0f effRaw=%.0f minus=%d avoidEvents=%d hitEvents=%d score=%d strayAvoided=%d",
						tostring(pn), tostring(shockMode), mineNotes, auditMax, auditRaw, minusScore, audit.avoid, audit.hit, varTable.Score, type(ShockStrayAvoided) == "function" and ShockStrayAvoided(pn) or -1))
					return varTable
				end

				-- Player setup/SetNoteDataFromLua can refresh a Steps radar after the
				-- coroutine was initialized. Read it once more after the chart scan,
				-- before scoring, instead of keeping the pre-load counts forever.
				-- Course maxRawScore is a trail total and must not become one song's.
				if not trail and not radarSourceReady then
					local scanReady = SHOCK_FIX_ENABLE ~= true or type(ShockScanned) ~= "function" or ShockScanned(pn)
					if scanReady then
						local ok, freshMax, freshMines = pcall(function()
							local readySteps = steps
							if type(GAMESTATE.GetCurrentSteps) == "function" then readySteps = GAMESTATE:GetCurrentSteps(pn) or readySteps end
							if MUSIC_SWAP_RESTORE and MUSIC_SWAP_RESTORE.pn == pn and MUSIC_SWAP_RESTORE.steps then readySteps = MUSIC_SWAP_RESTORE.steps end
							local rv = readySteps:GetRadarValues(pn)
							local taps = rv:GetValue('RadarCategory_TapsAndHolds')
							local holds = rv:GetValue('RadarCategory_Holds')
							local rolls = rv:GetValue('RadarCategory_Rolls')
							local mines = rv:GetValue('RadarCategory_Mines')
							if taps < 0 or holds < 0 or rolls < 0 or mines < 0 then return nil end
							return 5 * (taps + holds + rolls + mines), mines
						end)
						if ok and type(freshMax) == "number" and type(freshMines) == "number" then
							local previousMax = maxRawScore
							maxRawScore, mineNotes = math.max(freshMax, 1), freshMines
							radarSourceReady = true
							Trace(string.format("[ScoreAudit] ready-radar pn=%s initialMax=%.0f currentMax=%.0f mines=%.0f",
								tostring(pn), previousMax, maxRawScore, mineNotes))
						end
					end
				end

				if params.TNS or params.HNS then
					if shockMode == nil then shockMode = ShockActive() end
					cur_maxRawScore = cur_maxRawScore + 5
				end

				local effectCorrection = type(DDRScorePolicyCorrection) == "function" and DDRScorePolicyCorrection(pn) or 0
				varTable.MaxScore = math.floor(cur_maxRawScore * 100000 / math.max(maxRawScore - 5 * effectCorrection, 1)) * 10
				local tns = params.TNS
				if type(DDRScorePolicyJudgment) == "function" then DDRScorePolicyJudgment(pn, tns, params.HNS) end
				if tns == "AvoidMine" or tns == "HitMine" then
					local field = tns == "AvoidMine" and "avoid" or "hit"
					audit[field] = audit[field] + 1
					if audit.traced < 12 then
						audit.traced = audit.traced + 1
						local fields = {}
						for k, v in pairs(params.Original or {}) do
							if type(v) ~= "table" and type(v) ~= "userdata" then
								fields[#fields+1] = tostring(k) .. "=" .. tostring(v)
							end
						end
						table.sort(fields)
						Trace("[ScoreAudit] mine pn=" .. tostring(pn) .. " " .. table.concat(fields, " "))
					end
				end

				if ScoreStopped(pn, params.PSS) then
					-- None
				elseif params.HNS then
					if params.HNS == 'Held' then
						rawScore = rawScore + 5
					end
				elseif tns then
					if ShockActive() and type(ShockRecordMineJudgment) == "function" then
						ShockRecordMineJudgment(pn, params.Original)
					end
					if tns == 'W1' then
						rawScore = rawScore + 5
					elseif tns == "AvoidMine" then
						-- SHOCK : 行方式のときはここで足さない。1 行につき 1 回だけ、
						-- 下の A3Score 計算で ShockRowsAvoided(pn) からまとめて足す
						-- (エンジンは mine を 1 個ずつ判定するので、ここで足すと 4 倍になる)。
						if not ShockActive() then rawScore = rawScore + 5 end
					elseif tns ~= 'Miss' and tns ~= "HitMine" and tns ~= 'W5' then
						if tns == 'W2' then
							rawScore = rawScore + 5
							minusScore = minusScore + 10
						elseif tns == 'W3' then
							rawScore = rawScore + 3
							minusScore = minusScore + 10
						elseif tns == 'W4' then
							rawScore = rawScore + 1
							minusScore = minusScore + 10
						end
					end
				end
				
				-- IMPORTANT: 本家 DDR A3 は **10 点単位で切り捨て**。四捨五入ではない。
				-- 以前は floor(x + 0.5) = 四捨五入で、総当たり 20 万通りのうち
				-- **49.2% が本家と ±10 点ずれていた**(2026-09-05 検証)。
				-- 判別できる実測は 検証/検証-本家-NG9のみ.png(切り捨て 948,030 /
				-- 四捨五入 948,040 で、本家の表示は 948,030)。→ docs/score.md
				-- SHOCK : ショックアローを「行」で数え直す。
				--   分母 = mine ノート数ぶん多いので (ノート数 - 行数) x 5 を引く
				--   分子 = 避けた**行**数 x 5 を足す(上の AvoidMine では足していない)
				local effMax, effRaw = maxRawScore, rawScore
				if shockMode == true then
					-- IMPORTANT: **コースでは曲ごとの値を使ってはいけない。**
					-- maxRawScore / mineNotes は全曲ぶんの合計なのに、ShockCountForTotal と
					-- ShockRowsAvoided は**現在の曲ぶんしか返さない**(曲ごとに ShockReset される)。
					-- 混ぜると分母を引きすぎ・分子を足りなくして**コースのスコアがずれる**
					-- (2026-09-09 発見)。通算を返す Shock*Total* を使う。→ docs/score.md
					if GAMESTATE:IsCourseMode()
						and type(ShockTotalMines) == "function"
						and type(ShockTotalCounted) == "function" then
						local mn, ct = ShockTotalMines(pn), ShockTotalCounted(pn)
						if type(mn) == "number" and type(ct) == "number" and mn > ct then
							effMax = maxRawScore - 5 * (mn - ct)
						end
						if type(ShockTotalScoreAvoided) == "function" then
							local avoided = ShockTotalScoreAvoided(pn)
							if type(avoided) == "number" then effRaw = rawScore + 5 * avoided end
						end
					else
						local counted = ShockCountForTotal(pn, mineNotes)
						if type(counted) == "number" and mineNotes > counted then
							effMax = maxRawScore - 5 * (mineNotes - counted)
						end
						local avoided = ShockAvoidedForScore(pn)
						if type(avoided) == "number" then effRaw = rawScore + 5 * avoided end
					end
				end
				effMax = effMax - 5 * effectCorrection
				effMax = math.max(effMax, 1)
				if type(DDRScorePolicyStoreItems) == "function" then DDRScorePolicyStoreItems(params.PSS, effMax / 5, shockMode == true and (effRaw - rawScore) / 5 or nil) end
				auditMax, auditRaw = effMax, effRaw
				-- Multiply integer weights before division: 29/50*100000 can round below 58000.
				local A3Score = math.floor(effRaw * 100000 / effMax) * 10 - minusScore
				varTable.Score = math.max(0, A3Score)
			end
		end
	},
	
	-- [DDRComboState Module]
	{
		Name = "DDRComboState";
		IgnoreMines = true;
		IgnoreCheckpoints = true;
		CourseBehavior = 'PerCourse';
		Code = function()
			local varTable = {Current='TapNoteScore_Miss'}
			local r = Enum.Reverse(TapNoteScore)
			local minimum = r[THEME:GetMetric("Gameplay", "MinScoreToMaintainCombo")]
			local curValue = r.TapNoteScore_Miss
			while true do
				local params = yield(varTable)
				if params.Finalize then return varTable end
				if not params.HNS then
					local tns = params.Original.TapNoteScore
					local value = r[tns]
					if (curValue < minimum and value >= minimum) or value < curValue then
						varTable.Current = tns
						curValue = value
					end
				end
			end
		end
	},
	
	-- [XXComboState Module]
	{
		Name = "XXComboState";
		IgnoreMines = false;
		IgnoreCheckpoints = true;
		Requires = {"DDRComboState"};
		CourseBehavior = "PerCourse";
		Code = function()
			local r = Enum.Reverse(TapNoteScore)
			local minimum = r[THEME:GetMetric("Gameplay", "MinScoreToMaintainCombo")]
			local varTable = {Label="LabelNormal", Number="NumberNormal"}
			while true do
				local params, data = yield(varTable)
				if params.Finalize then return varTable end

				local ddrCombo = data.DDRComboState
				local curBase
				if ddrCombo then
					curBase = ddrCombo.Current
				else
					curBase = 'TapNoteScore_W1'
				end
				
				if curBase == 'TapNoteScore_W1' or curBase == 'TapNoteScore_W2' or curBase == 'TapNoteScore_W3' then
					varTable.Label = "Label" .. string.sub(curBase, -2)
					varTable.Number = "Number" .. string.sub(curBase, -2)
				else
					varTable.Label = "LabelNormal"
					varTable.Number = "NumberNormal"
				end
			end
		end
	},
	
	-- [FastSlowRecord Module]
	{
		Name = "FastSlowRecord";
		Requires = {};
		IgnoreMines = true;
		IgnoreCheckpoints = true;
		CourseBehavior = 'PerCourse';
		Code = function(pn)
			local varTable = {Fast=0, Slow=0, Just=0}
			local tnsToIgnore = {Miss=true, W5=true}
			local showW1 = PREFSMAN:GetPreference("AllowW1") == "AllowW1_Everywhere"
			while true do
				local params = yield(varTable)
				if params.Finalize then return varTable end

				local tns = params.TNS
				if not (params.HNS or tnsToIgnore[tns]) then
					local offset = params.Offset
					if ((not showW1) and tns == 'W2') or tns == 'W1' then
						varTable.Just = varTable.Just + 1
					elseif offset > 0 then
						varTable.Slow = varTable.Slow + 1
					elseif offset < 0 then
						varTable.Fast = varTable.Fast + 1
					else
						varTable.Just = varTable.Just + 1
					end
				end
			end
		end
	},
	
	-- [EXScore Module]
	{
		Name = "EXScore";
		Requires = {'LifeTracker'};
		IgnoreMines = false;
		IgnoreCheckpoints = true;
		CourseBehavior = 'PerCourse';
		Code = function(pn)
			local varTable = {Score=0,MaxScore=0}
			local values = {W1=3, W2=2, W3=1, AvoidMine=3}
			
			while true do
				local params, data = yield(varTable)
				if params.Finalize then return varTable end
				varTable.MaxScore = varTable.MaxScore + 3
				
				if ScoreStopped(pn, params.PSS) then
					--do nothing
				elseif not params.HNS then
					local points = values[params.TNS] or 0
					varTable.Score = varTable.Score + points
				elseif params.HNS == 'Held' then
					varTable.Score = varTable.Score + 3
				end
			end
		end
	}
}
