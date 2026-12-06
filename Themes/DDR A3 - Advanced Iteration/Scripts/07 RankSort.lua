-- 個人プロファイルの保存ハイスコアで1譜面1カード。マシン記録は使わない。
RANK_SORT_ENABLE = true
RANK_SORT_LAST = {}
local LABELS = { "AAA","AA+","AA","AA-","A+","A","A-","B+","B","B-","C+","C","C-","D+","D","E","NO PLAY" }
local TIERS = { Tier01=1,Tier02=1,Tier03=2,Tier04=3,Tier05=4,Tier06=5,Tier07=6,Tier08=7,
	Tier09=8,Tier10=9,Tier11=10,Tier12=11,Tier13=12,Tier14=13,Tier15=14,Tier16=15 }
local DIFFS = { Difficulty_Beginner=1,Difficulty_Easy=2,Difficulty_Medium=3,Difficulty_Hard=4,Difficulty_Challenge=5 }
function RankSortPlayer(name)
	if name == "CatRankP1" then return PLAYER_1 end
	if name == "CatRankP2" then return PLAYER_2 end
	return nil
end
function RankSortCategory(pn)
	return pn == PLAYER_2 and "CatRankP2" or "CatRankP1"
end
function RankSortResolveCategory(name)
	local pn=RankSortPlayer(name)
	if name ~= "CatRank" and not pn then return nil end
	if pn and GAMESTATE:IsPlayerEnabled(pn) then return name end
	local master=GAMESTATE:GetMasterPlayerNumber()
	return RankSortCategory(master)
end
function RankSortGrade(song,steps,pn)
	if not PROFILEMAN:IsPersistentProfile(pn) then return 17 end
	local prof=PROFILEMAN:GetProfile(pn)
	if not prof then return 17 end
	local list=prof:GetHighScoreListIfExists(song,steps)
	local scores=list and list:GetHighScores()
	local hs=scores and scores[1]
	if not hs then return 17 end
	if hs:GetGrade() == "Grade_Failed" then return 16 end
	local tier=GetDDRA3GradeFromScore(tonumber(hs:GetScore()) or 0)
	return TIERS[tier] or 15
end
function RankSortBuild(pn)
	local st=GAMESTATE:GetCurrentStyle():GetStepsType()
	local groups,ranks={},{}
	for _,song in ipairs(DDRSelectableSongs()) do
		local key=string.lower(song:GetTranslitFullTitle() or song:GetDisplayFullTitle())
		if type(TitleSortClassify) == "function" then
			local _,k=TitleSortClassify(song:GetDisplayMainTitle(),song:GetTranslitMainTitle())
			key=k
		end
		for _,steps in ipairs(song:GetStepsByStepsType(st) or {}) do
			local diff=steps:GetDifficulty()
			local ord=DIFFS[diff]
			if ord then
				local rank=RankSortGrade(song,steps,pn)
				if not groups[rank] then groups[rank]={}; ranks[#ranks+1]=rank end
				groups[rank][#groups[rank]+1]={song=song,steps=steps,diff=diff,ord=ord,key=key}
			end
		end
	end
	table.sort(ranks)
	local data={folders={},levels={},labels={},st=st,count=0,pn=pn}
	for i,rank in ipairs(ranks) do
		local entries=groups[rank]
		table.sort(entries,function(a,b)
			if a.key ~= b.key then return a.key < b.key end
			if a.song:GetSongDir() ~= b.song:GetSongDir() then return a.song:GetSongDir() < b.song:GetSongDir() end
			if a.ord ~= b.ord then return a.ord < b.ord end
			return a.steps:GetDescription() < b.steps:GetDescription()
		end)
		for _,e in ipairs(entries) do e.meter=i end
		data.folders[i],data.levels[i],data.labels[i]=entries,i,LABELS[rank]
		data.count=data.count+#entries
	end
	Trace(string.format("[RankSort] %s %s 譜面=%d フォルダ=%d guest=%s",tostring(pn),st,data.count,#ranks,tostring(not PROFILEMAN:IsPersistentProfile(pn))))
	return data
end
function RankSortGo(name)
	if not RANK_SORT_ENABLE then return false end
	name=RankSortResolveCategory(name)
	if not name then return false end
	SOUND:PlayOnce(THEME:GetPathS("MusicWheel","sort"))
	CUSTOM_SONG_CATEGORY=name
	SetPendingCategory(name)
	SelectQuickMark(name)
	SELECT_MUSIC_QUICK_OUT=true
	local top=SCREENMAN:GetTopScreen()
	top:SetNextScreenName("ScreenSelectLevel")
	top:StartTransitioningScreen("SM_GoToNextScreen")
	return true
end
