local pn = ...
-- 選択中の難易度。フォルダの上では CurrentSteps を空にするので PreferredDifficulty に落とす(2026-10-04)
local function CurDiff(pn)
	local st = GAMESTATE:GetCurrentSteps(pn)
	if st then return st:GetDifficulty() end
	local ok, d = pcall(function() return GAMESTATE:GetPreferredDifficulty(pn) end)
	if ok then return d end
	return nil
end

-- その曲に選択中の難易度が無いときは、それより下で最も高い難易度(無ければ上)を使う(2026-10-04)
local FALLBACK_ORDER = { "Difficulty_Beginner", "Difficulty_Easy", "Difficulty_Medium", "Difficulty_Hard", "Difficulty_Challenge" }
local function SongDiffSteps(song, st, want)
	if not (song and st and want) then return nil, nil end
	local s = song:GetOneSteps(st, want)
	if s then return s, want end
	local idx
	for i, d in ipairs(FALLBACK_ORDER) do if d == want then idx = i break end end
	if not idx then return nil, nil end
	for i = idx - 1, 1, -1 do
		s = song:GetOneSteps(st, FALLBACK_ORDER[i])
		if s then return s, FALLBACK_ORDER[i] end
	end
	for i = idx + 1, #FALLBACK_ORDER do
		s = song:GetOneSteps(st, FALLBACK_ORDER[i])
		if s then return s, FALLBACK_ORDER[i] end
	end
	return nil, nil
end
local function SameDiffSteps(song,pn)
	if song then
		local diff = CurDiff(pn)
		if diff == nil then return nil end
		local st = GAMESTATE:GetCurrentStyle():GetStepsType()
		return (SongDiffSteps(song, st, diff))
	end
end

-- One final update after same-frame song/steps notifications. Fixed-chart
-- cards change through SetCommand; the other player's steps cannot affect them.
-- Records/radar only change for a new chart or an explicit Set refresh.
local function BadgeInputsChanged(self)
    local style=GAMESTATE:GetCurrentStyle()
    local st=style and style:GetStepsType()
    local want=not self.cur_steps and CurDiff(pn) or nil
    if self.badgeInputsKnown and self.badgeSong==self.cur_song and self.badgeFixed==self.cur_steps
        and self.badgeStyle==st and self.badgeWanted==want then return false end
    self.badgeInputsKnown=nil
    self.badgeSong,self.badgeFixed,self.badgeStyle,self.badgeWanted=self.cur_song,self.cur_steps,st,want
    return true
end

local function RequestDiff(self,changedPlayer,explicit)
    if not explicit and (self.cur_steps or (changedPlayer and changedPlayer~=pn)) then return end
    if self.diffUpdateQueued then return end
    self.diffUpdateQueued=true
    self:queuecommand("DiffChange")
end

return Def.Sprite{
	InitCommand=function(self)
		self:visible(false);
	end;
	SetCommand=function(self,param)
        self.badgeInputsKnown=nil
		self.cur_song = param.Song;
		self.cur_steps = param.Steps;   -- 新レベルソートのカード固有の譜面(2026-10-07)
		RequestDiff(self,nil,true);
	end;
	DiffChangeCommand=function(self)
        self.diffUpdateQueued=nil
        if not BadgeInputsChanged(self) then return end
		local steps = self.cur_steps or SameDiffSteps(self.cur_song, pn);
		self:visible(false)
		if steps and self.cur_song then
			local songDir = self.cur_song:GetSongDir()
			local difficulty = tostring(steps:GetDifficulty())
			local level = (type(GetFlareClearRecord) == "function") and GetFlareClearRecord(pn, songDir, difficulty) or nil
			if level then
				local path=THEME:GetPathG("", "Flare/badge_flare" .. tostring(level))
                if self.loadedFlarePath~=path then self:Load(path);self.loadedFlarePath=path end
				self:visible(true)
			end
		end;
        self.badgeInputsKnown=true
	end;
	CurrentStepsP1ChangedMessageCommand=function(s) RequestDiff(s,PLAYER_1) end,
	CurrentStepsP2ChangedMessageCommand=function(s) RequestDiff(s,PLAYER_2) end,
	CurrentSongChangedMessageCommand=function(s) RequestDiff(s) end,
};