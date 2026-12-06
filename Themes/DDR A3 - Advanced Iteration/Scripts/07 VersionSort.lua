-- バージョンの自前ホイール。数字 - DDR ～を優先し、番号の降順にする。
VERSION_SORT_ENABLE = true
VERSION_SORT_LAST = nil

-- Keep main-series numbers stable; compare subnumbers as integers, never floats.
function DDRGroupParts(group)
    local major,sub,label=tostring(group):match("^%s*(%d+)%.(%d+)%s*%-%s*(DDR%s+%S.*)$")
    if not major then major,label=tostring(group):match("^%s*(%d+)%s*%-%s*(DDR%s+%S.*)$")end
    if major then return tonumber(major),tonumber(sub)or 0,label end
end
function DDRGroupLabel(group)
    local _,_,label=DDRGroupParts(group);return label or group
end
function VersionSortNumber(group)
    local major=DDRGroupParts(group);return major
end
function VersionSortLess(a,b)
    local ma,sa=DDRGroupParts(a);local mb,sb=DDRGroupParts(b)
    if ma and not mb then return true end
    if mb and not ma then return false end
    if ma and mb then
        if ma~=mb then return ma>mb end
        if sa~=sb then return sa>sb end
    end
    return a<b
end

function VersionSortBuild()
	local st = GAMESTATE:GetCurrentStyle():GetStepsType()
	local pn = GAMESTATE:GetMasterPlayerNumber()
	local groups, names = {}, {}
	for _, song in ipairs(DDRSelectableSongs()) do
		local steps = GenreSortSteps(song, pn, st)
		if steps then
			local group = song:GetGroupName()
			if not groups[group] then groups[group] = {}; names[#names+1] = group end
			groups[group][#groups[group]+1] = { song=song, steps=steps, diff=steps:GetDifficulty(),
				key=string.lower(song:GetTranslitFullTitle() or song:GetDisplayFullTitle()), ord=0 }
		end
	end
	table.sort(names, VersionSortLess)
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
	Trace(string.format("[VersionSort] %s 曲=%d フォルダ=%d", st, data.count, #names))
	return data
end

function VersionSortGo()
	if not VERSION_SORT_ENABLE then return false end
	SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort"))
	CUSTOM_SONG_CATEGORY = "CatVersion"
	SetPendingCategory("CatVersion")
	SelectQuickMark("version")
	SELECT_MUSIC_QUICK_OUT = true
	local top = SCREENMAN:GetTopScreen()
	top:SetNextScreenName("ScreenSelectLevel")
	top:StartTransitioningScreen("SM_GoToNextScreen")
	return true
end
