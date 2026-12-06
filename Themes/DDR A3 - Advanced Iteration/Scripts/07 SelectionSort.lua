-- DDR SELECTIONの自前ホイール。指定曲、記載順、演出の対応表を既存一覧と共用する。
SELECTION_SORT_ENABLE = true
SELECTION_SORT_LAST = nil

function SelectionSortBuild()
	local data = { folders={}, levels={}, labels={}, count=0 }
	local style = GAMESTATE:GetCurrentStyle()
	if not style then return data end
	data.st = style:GetStepsType()
	local pn = GAMESTATE:GetMasterPlayerNumber()
	local songs = {}
	for _, song in ipairs(DDRSelectableSongs()) do
		local key = DDRSelectionSongKey(song:GetSongDir())
		if key then songs[key] = song end
	end
	local missing = 0
	for _, section in ipairs(DDRSelectionSections()) do
		local list, seen = {}, {}
		for _, key in ipairs(section.keys) do
			local song = songs[key]
			if not song then
				missing = missing+1
				Trace("[SelectionSort] 未収録 " .. key)
			elseif not seen[key] then
				seen[key] = true
				local steps = GenreSortSteps(song, pn, data.st)
				if steps then
					list[#list+1] = { song=song, steps=steps, diff=steps:GetDifficulty(), key=key, ord=0 }
				end
			end
		end
		if #list > 0 then
			local id = #data.levels+1
			for _, entry in ipairs(list) do entry.meter = id end
			data.folders[id], data.levels[id], data.labels[id] = list, id, section.name
			data.count = data.count+#list
		end
	end
	Trace(string.format("[SelectionSort] %s 曲=%d フォルダ=%d 未収録=%d", data.st, data.count, #data.levels, missing))
	return data
end

function SelectionSortGo()
	if not SELECTION_SORT_ENABLE then return false end
	SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort"))
	CUSTOM_SONG_CATEGORY = "CatSelection"
	SetPendingCategory("CatSelection")
	SelectQuickMark("selection")
	SELECT_MUSIC_QUICK_OUT = true
	local top = SCREENMAN:GetTopScreen()
	top:SetNextScreenName("ScreenSelectLevel")
	top:StartTransitioningScreen("SM_GoToNextScreen")
	return true
end
