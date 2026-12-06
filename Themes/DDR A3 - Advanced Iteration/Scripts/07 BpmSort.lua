-- BPM の自前ホイール。最大表示 BPM を10刻みで分類し、画面はジャンルと共用。
BPM_SORT_ENABLE = true
BPM_SORT_LAST = nil
BPM_SORT_GROUP = 10

function BpmSortLower(song)
	local bpms
	pcall(function() bpms = song:GetDisplayBpms() end)
	local mx = bpms and tonumber(bpms[2]) or 0
	if not mx or mx ~= mx or mx == math.huge or mx < 0 then mx = 0 end
	return math.floor(mx / BPM_SORT_GROUP) * BPM_SORT_GROUP, mx
end

function BpmSortBuild()
	local st = GAMESTATE:GetCurrentStyle():GetStepsType()
	local pn = GAMESTATE:GetMasterPlayerNumber()
	local groups, bounds = {}, {}
	for _, song in ipairs(DDRSelectableSongs()) do
		local steps = GenreSortSteps(song, pn, st)
		if steps then
			local lower, bpm = BpmSortLower(song)
			if not groups[lower] then groups[lower] = {}; bounds[#bounds+1] = lower end
			groups[lower][#groups[lower]+1] = { song=song, steps=steps, diff=steps:GetDifficulty(),
				bpm=bpm, key=string.lower(song:GetTranslitFullTitle() or song:GetDisplayFullTitle()), ord=0 }
		end
	end
	table.sort(bounds)
	local data = { folders={}, levels={}, labels={}, st=st, count=0 }
	for i, lower in ipairs(bounds) do
		local list = groups[lower]
		table.sort(list, function(a,b)
			if a.bpm ~= b.bpm then return a.bpm < b.bpm end
			if a.key ~= b.key then return a.key < b.key end
			return a.song:GetSongDir() < b.song:GetSongDir()
		end)
		for _, entry in ipairs(list) do entry.meter = i end
		data.folders[i], data.levels[i] = list, i
		data.labels[i] = string.format("%03d-%03d", lower, lower+BPM_SORT_GROUP-1)
		data.count = data.count + #list
	end
	Trace(string.format("[BpmSort] %s 曲=%d フォルダ=%d 幅=%d", st, data.count, #bounds, BPM_SORT_GROUP))
	return data
end

function BpmSortGo()
	if not BPM_SORT_ENABLE then return false end
	SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort"))
	CUSTOM_SONG_CATEGORY = "CatBpm"
	SetPendingCategory("CatBpm")
	SelectQuickMark("bpm")
	SELECT_MUSIC_QUICK_OUT = true
	local top = SCREENMAN:GetTopScreen()
	top:SetNextScreenName("ScreenSelectLevel")
	top:StartTransitioningScreen("SM_GoToNextScreen")
	return true
end
