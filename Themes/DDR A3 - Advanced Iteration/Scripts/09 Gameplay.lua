--THIS IS MIDFLIGHT DIGITAL CONTENT!! THANK YOU MD TEAM!!

-- =============================================================
-- READY / HERE WE GO の間隔(SongMeasureSec)に掛ける上限の調整値。
-- 演出の連鎖は BGAnimations/ScreenGameplay decorations/message.lua にあり、
--   消え終わり = BeginReadyDelay() + 2.05 * SongMeasureSec()
-- (sleep 2 回 + GoOut の 0.1 が内側フレームの SetUpdateRate(2/sec) で
--  0.05*sec になるぶん)。この 2.05 を変えるならここも直すこと。
-- → docs/here-we-go.md
-- =============================================================
local MSG_CHAIN_FACTOR   = 2.05   -- 消え終わりまでに何 sec ぶん掛かるか
local MSG_LEAD_SECONDS   = 0.5    -- 最初のノーツの何秒前までに消し切るか
local MSG_MIN_MEASURE_SEC = 0.30  -- 縮めすぎの下限。0 にすると SetUpdateRate(2/0)=∞ で事故る

function GetSong()
	if GAMESTATE:IsCourseMode() then
		-- コース中でも、曲の切り替わり際などに trail がまだ取れないことがある。
		-- 素通しで trail:GetTrailEntries() を呼ぶとエラーになり、この関数を使う
		-- 全ての処理(BeginReadyDelay等)が巻き添えで止まるため、必ず退避する。
		local trail = GAMESTATE:GetCurrentTrail(GAMESTATE:GetMasterPlayerNumber())
		if trail then
			local tEntry = trail:GetTrailEntries()
			local i = GAMESTATE:GetLoadingCourseSongIndex()+1

			if tEntry and tEntry[i] then
				return tEntry[i]:GetSong()
			end
		end
		return GAMESTATE:GetCurrentSong()
	else
		return GAMESTATE:GetCurrentSong()
	end
end

function GetSongStartDelay()
	local delay = 0
	local song
	
	if GAMESTATE:GetCurrentCourse() then
		local cEntry = GAMESTATE:GetCurrentCourse():GetCourseEntry(GAMESTATE:GetLoadingCourseSongIndex())
		
		if cEntry then
			song = cEntry:GetSong()
		end
	else
		song = GAMESTATE:GetCurrentSong()
	end
	
	if song then
		local td = song:GetTimingData()
		local bpm = round(td:GetBPMAtBeat(0),3)
		local offset = round(-(td:GetElapsedTimeFromBeat(0)+PREFSMAN:GetPreference("GlobalOffsetSeconds")),3)
		local measureSec = 60/bpm*4
		
		if bpm >= 240 then
			measureSec = measureSec*2
		end
		
		if offset < 0 then
			delay = round(offset%measureSec,3)
		elseif offset > 0 then
			delay = offset
		end
	end
	
	return delay
end

function MinSecondsToStep()
	local delay = 0
	
	if GetSong() then
		local td = GetSong():GetTimingData()
		local firstBeat = round(GetSong():GetFirstBeat(),3)
		local bpm = round(td:GetBPMAtBeat(4),3)
		local measureSec = 60/bpm*4
		local offset = round(-(td:GetElapsedTimeFromBeat(0)+PREFSMAN:GetPreference("GlobalOffsetSeconds")),3)
		
		if offset ~= 0 and firstBeat < 12 then
			delay = round(measureSec*3,3)
		end
	end
	
	return delay
end

function BeginReadyDelay()
	-- 曲が取得できない場面(コース中の切り替わり際など)でも落ちないようにする。
	-- ここでエラーになると、この関数を待っているアナウンスや演出が動かなくなる。
	local song = GetSong()
	if not song then return 0 end
	local firstBeat = song:GetFirstBeat()
	local td = song:GetTimingData()
	local bpm = round(td:GetBPMAtBeat(4),3)
	local m = 1
	
	if bpm > 240 then
		m =  2
	elseif bpm < 60 then
		m =  0.5
	end
	
	local timeSigs = split('=', td:GetTimeSignatures()[1])
	local n = timeSigs[2]
	local d = timeSigs[3]
	local g_offset = round(PREFSMAN:GetPreference("GlobalOffsetSeconds"),3)
	
	local delay = (td:GetElapsedTimeFromBeat(firstBeat)+GetSongStartDelay())-(60/bpm*12*m*(n/d))+g_offset
	
	if delay < 0 then
		delay = 0
	end
	-- 適正レベル測定の曲は READY / HERE WE GO を早め、説明画像(overlay)が出る前にジャケットを下げる
	-- (2026-09-25 ユーザー指定。→ Scripts/07 LCYL.lua の LCYL_READY_DELAY)。ここで変えれば待っている全員がそろって動く
	if type(LCYL_READY_DELAY) == "number" and type(IsLCYLSong) == "function" and not GAMESTATE:IsCourseMode()
		and IsLCYLSong(song) and delay > LCYL_READY_DELAY then
		delay = LCYL_READY_DELAY
	end

	return round(delay,3)

end

function SongMeasureSec()
	local song = GetSong()
	if not song then return 0 end
	local firstBeat = round(song:GetFirstBeat(),3)
	local td = song:GetTimingData()
	local bpm = round(td:GetBPMAtBeat(4),3)
	local offset = round(-(td:GetElapsedTimeFromBeat(0)+PREFSMAN:GetPreference("GlobalOffsetSeconds")),3)
	local timeSigs = split('=', td:GetTimeSignatures()[1])
	local n = timeSigs[2]
	local d = timeSigs[3]
	local sec = 0
	local m = 1
	-- 圧縮枝の判定と、最後の上限の両方で使う。BeginReadyDelay() は SongMeasureSec() を
	-- 呼ばないので相互再帰しない。
	local readyDelay = BeginReadyDelay() or 0
	
	-- IMPORTANT: 圧縮枝(イントロを 3 or 4 等分して READY / HERE WE GO の間隔にする)は
	-- **BeginReadyDelay() が 0 にクランプされている曲**、つまり「最初のノーツまでが
	-- 3 小節に満たない曲」のための枝。BeginReadyDelay() は 3 小節ぶんを実時間で引くのに、
	-- この条件は firstBeat(拍数)だけを見ているため、**冒頭だけ極端に遅い BPM を持つ曲**では
	-- 「拍は 12 未満だが実時間は長い」となり、両者の単位が食い違ってイントロを二重に数える。
	-- 結果、READY / HERE WE GO が最初のノーツに食い込む(実測 -2.118 秒。
	-- Boom Boom Dollar (Red Monster Mix) = #BPMS:0.000=31.579,4.000=135.135)。
	-- BeginReadyDelay() == 0 を足すと、
	--   クランプ有り(圧縮枝) : 消え終わり = 2.05 * イントロ/3 = 0.68 * イントロ < イントロ
	--   クランプ無し(通常枝) : 消え終わり = 最初のノーツ - 0.95 小節
	-- となり、**どちらの枝でも必ず最初のノーツより前に消え切る**。
	-- IMPORTANT: BeginReadyDelay() は SongMeasureSec() を呼ばないので相互再帰しない。
	-- 影響先は message.lua(READY / HERE WE GO)と
	-- ScreenGameplay decorations/ScreenFilter/default.lua(暗転)の 2 つだけ。→ docs/here-we-go.md
	if offset == 0 and firstBeat < 12 and readyDelay == 0 then
		if bpm <= 100 then
			sec = td:GetElapsedTimeFromBeat(firstBeat)/4*(n/d)
		else
			sec = td:GetElapsedTimeFromBeat(firstBeat)/3*(n/d)
		end
	else
		if bpm >= 240 and firstBeat > 12 then
			m = 2
		elseif bpm < 60 then
			m = 0.5
		end
		sec = 60/bpm*4*m*(n/d)
	end
	
	-- IMPORTANT: 最後に「最初のノーツより前に必ず消え切る」上限を掛ける。
	-- 上の 2 つの枝だけでは足りない曲がある。理由は 2 つで、どちらも元からある不整合:
	--   (a) 倍率 m の条件が BeginReadyDelay()(bpm > 240)と
	--       こちら(bpm >= 240 かつ firstBeat > 12)で食い違う → 高 BPM 曲でずれる
	--   (b) GetSongStartDelay() が大きい曲(#OFFSET が 0 でない曲)は余白を食い潰す
	-- 実測モデルでは 202 曲中 15 曲が最初のノーツに食い込んでいた(→ docs/here-we-go.md)。
	-- 収まっている曲は fit > sec になるので**何も変わらない**。
	local firstSec = td:GetElapsedTimeFromBeat(firstBeat)
    -- Early-note charts have an engine lead-in from MinSecondsToStep.
    -- Use that actual preparation budget, not just the note's music timestamp.
    -- Keep transition/announcer delays and the playback start untouched.
    local preparation = MinSecondsToStep()
    if preparation > firstSec then
        local rate = 1
        pcall(function()
            local value = GAMESTATE:GetSongOptionsObject("ModsLevel_Current"):MusicRate()
            if type(value)=="number" and value>0 then rate=value end
        end)
        firstSec = math.max(firstSec, preparation / math.max(1, rate))
    end
	local fit = (firstSec - MSG_LEAD_SECONDS - readyDelay) / MSG_CHAIN_FACTOR
	if fit < sec then
		sec = math.max(MSG_MIN_MEASURE_SEC, fit)
	end
	
	return sec
end

function BeginOutDelay()
	local song = GetSong()
	local dif = 0
	
	if GAMESTATE:IsCourseMode() then
		-- trail や TrailEntry が取れない場面があるため、取れた場合だけ差し替える。
		local trail = GAMESTATE:GetCurrentTrail(GAMESTATE:GetMasterPlayerNumber())
		if trail then
			local numCourseSongs = #trail:GetTrailEntries()
			local j = (GAMESTATE:GetLoadingCourseSongIndex() == numCourseSongs-1) and 0 or 1
			local entry = trail:GetTrailEntry(GAMESTATE:GetLoadingCourseSongIndex()-j)
			if entry and entry:GetSong() then
				song = entry:GetSong()
			end
		end
	end
	
	if not song then return 0 end
	local td = song:GetTimingData()
	local bpm = round(td:GetBPMAtBeat(song:GetLastBeat()),3)
	local m = 1
	
	if bpm >= 60 and bpm < 120 then
		m = 0.75
	elseif bpm < 60 then
		m = 0.5
	else
		--- 240 bpm and above
		for i=1, 3 do
			if bpm >= 240*(3-(i-1)) then
				m = 2*(3-(i-1))
				break
			end
		end
	end
	
	local timeSigs = split('=', td:GetTimeSignatures()[1])
	local n = timeSigs[2]
	local d = timeSigs[3]
	dif = 60/bpm*8*m*n/d
	
	if STATSMAN:GetCurStageStats():AllFailed() then
		dif = 0
	elseif GAMESTATE:IsCourseMode() and (GAMESTATE:GetSongBeat() < song:GetLastBeat()-2) then
		--- yes, not zero
		dif = 0.001
	end
	
	return dif
end

function FindInTable(needle, haystack)
	for i = 1, #haystack do
		if needle == haystack[i] then
			return i
		end
	end
	return nil
end

function VideoRenderer()

	-- opengl is a valid VideoRenderer for all platforms right now
	-- so start by assuming it is the only choice.
	-- If there is a method available to Lua to get available renderers
	-- from the engine, I haven't found it yet.
	local choices = { "opengl" }
	local values  = { "opengl" }

	-- Windows also has d3d as a VideoRenderer on SM 5.1, and SM 5.3
	-- features a modern OpenGL based backend (glad) on all supported
	-- platforms. The convention(?) there is to list both available
	-- backends in Preferences.ini, but only use the first
	local architecture = HOOKS:GetArchName():lower()
	if _VERSION == "Lua 5.3" then
		table.insert(choices, "glad")
		values = { "opengl,glad", "glad,opengl" }
	elseif architecture:match("windows") then
		table.insert(choices, "d3d")
		values = { "opengl,d3d", "d3d,opengl" }
	end

	return {
		Name = _VERSION == "Lua 5.3" and "VideoRendererSM5.3" or "VideoRenderer",
		Choices = choices,
		LayoutType = "ShowAllInRow",
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = true,
		ExportOnChange = false,
		LoadSelections = function(self, list, pn)
			local pref = PREFSMAN:GetPreference("VideoRenderers")

			-- Multiple comma-delimited VideoRenderers may be listed, but
			-- we only want the first because that's the one actually in use.
			-- Split the string on commas, get the first match found, and
			-- immediately break from the loop.
			for renderer in pref:gmatch("(%w+),?") do
				pref = renderer
				break
			end

			if not pref then return end

			local i = FindInTable(pref, self.Choices) or 1
			list[i] = true
		end,
		SaveSelections = function(self, list, pn)
			for i=1, #list do
				if list[i] then
					PREFSMAN:SetPreference("VideoRenderers", values[i])
					break
				end
			end
		end,
	}
end