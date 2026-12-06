-- ジャンルの自前ホイール。描画・入力は ScreenSelectLevel と共用。
GENRE_SORT_ENABLE = true
GENRE_SORT_LAST = nil
CUSTOM_SONG_CATEGORY = "CatLevel"

function GenreSortSteps(song, pn, st)
	st = st or GAMESTATE:GetCurrentStyle():GetStepsType()
	local order = { Difficulty_Beginner=1, Difficulty_Easy=2, Difficulty_Medium=3, Difficulty_Hard=4, Difficulty_Challenge=5 }
	local want = order[GAMESTATE:GetPreferredDifficulty(pn)] or 3
	local byRank = {}
	for _, steps in ipairs(song:GetStepsByStepsType(st) or {}) do
		local rank = order[steps:GetDifficulty()]
		if rank and not byRank[rank] then byRank[rank] = steps end
	end
	for i = want, 1, -1 do if byRank[i] then return byRank[i] end end
	for i = want+1, 5 do if byRank[i] then return byRank[i] end end
	return nil
end

function GenreSortBuild()
	local st = GAMESTATE:GetCurrentStyle():GetStepsType()
	local pn = GAMESTATE:GetMasterPlayerNumber()
	local groups, names = {}, {}
	for _, song in ipairs(DDRSelectableSongs()) do
		local steps = GenreSortSteps(song, pn, st)
		if steps then
			local genre = song:GetGenre() or ""
			if genre == "" then genre = THEME:GetString("Sort", "NotAvailable") end
			if not groups[genre] then groups[genre] = {}; names[#names+1] = genre end
			groups[genre][#groups[genre]+1] = { song=song, steps=steps, diff=steps:GetDifficulty(),
				key=string.lower(song:GetTranslitFullTitle() or song:GetDisplayFullTitle()), ord=0 }
		end
	end
	table.sort(names)
	local data = { folders={}, levels={}, labels={}, st=st, count=0 }
	for i, name in ipairs(names) do
		local list = groups[name]
		table.sort(list, function(a,b)
			if a.key ~= b.key then return a.key < b.key end
			return a.song:GetSongDir() < b.song:GetSongDir()
		end)
		for _, entry in ipairs(list) do entry.meter = i end
		data.folders[i], data.levels[i], data.labels[i] = list, i, name
		data.count = data.count + #list
	end
	Trace(string.format("[GenreSort] %s 曲=%d フォルダ=%d", st, data.count, #names))
	return data
end

function GenreSortGo()
	if not GENRE_SORT_ENABLE then return false end
	SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort"))
	CUSTOM_SONG_CATEGORY = "CatGenre"
	SetPendingCategory("CatGenre")
	SelectQuickMark("genre")
	SELECT_MUSIC_QUICK_OUT = true
	local top = SCREENMAN:GetTopScreen()
	top:SetNextScreenName("ScreenSelectLevel")
	top:StartTransitioningScreen("SM_GoToNextScreen")
	return true
end
