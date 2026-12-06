-- 曲カードのショックアローバッジ(2026-09-12。Legacy 由来)。
-- そのカードの曲を「いま選んでいる難易度」で見て、ショックアロー(RadarCategory_Mines)が
-- 1 つでもあれば出す。判定は grade.lua / flare_badge.lua と同じ SameDiffSteps。
-- 画像は難易度選択パネル(TwoPartDiff)と同じ ScreenSelectMusic overlay/ShockArrows/ のもの。
-- IMPORTANT: Legacy はフォーカス中の曲(GetCurrentSteps)しか見ておらず、他のカードには
--            前回の表示が残っていた。ここでは param.Song から譜面を引く。
local pn = ...

local function SameDiffSteps(song, pn)
	if song then
		local cur = GAMESTATE:GetCurrentSteps(pn)
		if not cur then return nil end
		local diff = cur:GetDifficulty()
		local st = GAMESTATE:GetCurrentStyle():GetStepsType()
		return song:GetOneSteps(st, diff)
	end
end

-- One final update after same-frame song/steps notifications. Fixed-chart
-- cards change through SetCommand; the other player's steps cannot affect them.
-- Records/radar only change for a new chart or an explicit Set refresh.
local function BadgeInputsChanged(self)
    local style=GAMESTATE:GetCurrentStyle()
    local st=style and style:GetStepsType()
    local want=not self.cur_steps and (function() local cur=GAMESTATE:GetCurrentSteps(pn);return cur and cur:GetDifficulty() end)() or nil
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

return Def.ActorFrame{
	InitCommand=function(self) self:visible(false) end,
	SetCommand=function(self, param)
        self.badgeInputsKnown=nil
		if param and param.Song ~= nil then self.cur_song = param.Song end
		if param then self.cur_steps = param.Steps end   -- 新レベルソートのカード固有の譜面(2026-10-07)
		RequestDiff(self,nil,true)
	end,
	DiffChangeCommand=function(self)
        self.diffUpdateQueued=nil
        if not BadgeInputsChanged(self) then return end
		local mines = 0
		local radarOK=pcall(function()
			if GAMESTATE:IsCourseMode() then return end
			local steps = self.cur_steps or SameDiffSteps(self.cur_song, pn)
			if steps then
				mines = steps:GetRadarValues(pn):GetValue("RadarCategory_Mines") or 0
			end
		end)
		self:visible(mines > 0)
        self.badgeInputsKnown=radarOK
	end,
	CurrentStepsP1ChangedMessageCommand=function(s) RequestDiff(s,PLAYER_1) end,
	CurrentStepsP2ChangedMessageCommand=function(s) RequestDiff(s,PLAYER_2) end,
	CurrentSongChangedMessageCommand=function(s) RequestDiff(s) end,
	LoadActor(THEME:GetPathB("ScreenSelectMusic", "overlay/ShockArrows/shock")),
	LoadActor(THEME:GetPathB("ScreenSelectMusic", "overlay/ShockArrows/effect"))..{
		InitCommand=function(s)
			s:diffuseshift():effectcolor1(color("1,1,1,1")):effectcolor2(color("1,1,1,0.8")):effectperiod(0.2)
		end,
	},
}
