-- =============================================================
-- コースの表示 Lv / 置き場所: Scripts\05 CourseMeter.lua
--
-- 本家 A3 では、コース(段位認定を含む)の Lv は
-- 「そのコース内で最も Lv の高い譜面の Lv」で表される。
-- 段位認定なら実質 4 曲目が最高 Lv になることが多い。
--
-- Trail:GetMeter() はコース全体から算出される別の値なので、表示には使わない。
--
-- 難易度ごとに Trail が分かれているため、渡された Trail の中だけで最大値を取る。
-- BASIC を選んでいるのに EXPERT の Lv が出ることはない。
--
-- 参照: bemaniwiki DanceDanceRevolution A3 / NONSTOP・段位認定
-- =============================================================

-- CourseContentsList supplies the actual per-player Steps, not just its raw Meter.
-- Keep secret/missing-entry behavior intact; never guess a chart by difficulty.
function CourseContentsDisplayMeter(params)
	if not params then return 0 end
	if params.Secret or not params.Steps or not params.Song
		or type(LevelConvertMeter) ~= "function" then return params.Meter end
	local ok, meter = pcall(LevelConvertMeter, params.Steps, params.Song)
	if ok and type(meter) == "number" then return meter end
	Trace("[CourseMeter] contents fallback: " .. tostring(meter))
	return params.Meter
end

-- Trail 内の譜面 Lv の最大値を返す。
-- 取得できない場合は従来どおり Trail:GetMeter() にフォールバックする。
function CourseTrailMaxMeter(trail)
	if not trail then return 0 end

	local best = 0
	local ok, err = pcall(function()
		-- GetTrailEntry は 0 始まり(info.lua の使い方に合わせる)
		for i = 1, #trail:GetTrailEntries() do
			local entry = trail:GetTrailEntry(i - 1)
			local steps = entry and entry:GetSteps()
			local m = (steps and ((type(LevelConvertMeter)=="function") and LevelConvertMeter(steps, entry:GetSong()) or steps:GetMeter())) or 0
			if m > best then best = m end
		end
	end)

	if not ok then
		-- 想定外の API 差異はログに残す(黙って旧表示に戻ると気付けないため)
		Trace("[CourseMeter] fallback: " .. tostring(err))
	end

	if best > 0 then return best end

	local m = 0
	pcall(function() m = trail:GetMeter() end)
	return m
end
