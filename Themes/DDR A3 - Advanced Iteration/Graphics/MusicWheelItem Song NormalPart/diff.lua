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

-- This file is instantiated once per card/player. Resolve its chart once,
-- then let the eight visual children consume that same result.
local selection=nil
local function StepsType()
    if selection then return selection.st end
    local style=GAMESTATE:GetCurrentStyle()
    return style and style:GetStepsType()
end
local function Resolve(song,fixed,st,want)
    local steps,diff
    if fixed then steps,diff=fixed,fixed:GetDifficulty()
    else steps,diff=SongDiffSteps(song,st,want) end
    selection={song=song,fixed=fixed,st=st,want=want,steps=steps,diff=diff}
end
local function SetCardSelection(self,param)
    self.diffSelectionPending=nil
    self.ParamSong,self.FixedSteps=param.Song,param.Steps
    local style=GAMESTATE:GetCurrentStyle()
    Resolve(param.Song,param.Steps,style and style:GetStepsType(),not param.Steps and CurDiff(pn) or nil)
end
local function RefreshSelection(self,snapshot)
    local data=snapshot and snapshot.CardDifficulty and snapshot.CardDifficulty[pn]
    local st,want
    if data then st,want=snapshot.CardStepsType,data.Difficulty
    else
        local style=GAMESTATE:GetCurrentStyle()
        st=style and style:GetStepsType();want=CurDiff(pn)
    end
    if selection and selection.song==self.ParamSong and selection.fixed==self.FixedSteps
        and selection.st==st and selection.want==want then return end
    Resolve(self.ParamSong,self.FixedSteps,st,want)
    self:playcommand("SelectionRefresh")
end
local function SelectionChanged(self,changedPlayer)
    if self.FixedSteps or (changedPlayer and changedPlayer~=pn) then return end
    if DDR_SELECT_FOCUS_BATCH then self.diffSelectionPending=true;return end
    RefreshSelection(self)
end
local function CardSteps(self,st)
    if selection and selection.song==self.ParamSong and selection.fixed==self.FixedSteps and selection.st==st then
        return selection.steps,selection.diff
    end
    -- Keep the leaf handler valid if invoked directly without a root Set.
    if self.FixedSteps then return self.FixedSteps,self.FixedSteps:GetDifficulty() end
    return SongDiffSteps(self.ParamSong,st,CurDiff(pn))
end

local function setDiffBG1(self,param)
  local st = StepsType()
  if self.ParamSong then
    local diff, diffname = CardSteps(self, st)
    if true then
      if diff then
  			self:diffuse(color("1,1,1,1"))
  		else
  			self:diffuse(color("1,1,1,0"))
  		end;
  	else
  		self:diffuse(color("1,1,1,0"))
  	end;
  end;
end;

local function setDiffBG2(self,param)
  local st = StepsType()
  if self.ParamSong then
    local diff, diffname = CardSteps(self, st)
    if true then
      if diff then
  			self:diffuse(CustomDifficultyToColor(diffname));
  		else
  			self:diffuse(color("1,1,1,0"))
  		end;
  	else
  		self:diffuse(color("1,1,1,0"))
  	end;
  end;
end;

local function setDiff(self,param)
	local st = StepsType()
	if self.ParamSong then
		local diff, diffname = CardSteps(self, st)
		if true then
			if diff then
				if self:GetName() == diffname then
						
						self:settext( ((type(LevelConvertMeter)=="function") and LevelConvertMeter(diff, self.ParamSong) or diff:GetMeter()) )
						self:visible(true)
						self:zoom(2)
				else
					self:visible(false)
				end;
			else
				self:settext("")
			end;
		else
			self:settext("")
		end;
	end;
end;



return Def.ActorFrame{
    SetCommand=SetCardSelection,
    WheelDetailsReadyCommand=function(self)
        -- Rebind the current card after deferred folder loading, before it is
        -- exposed. This also updates the leaves when the preferred difficulty
        -- did not change, without waiting for a cursor/CurrentSteps message.
        if not self.ParamSong then
            Trace("[WheelAppearance] difficulty reveal has no song player="..tostring(pn))
            return
        end
        local params={Song=self.ParamSong,Steps=self.FixedSteps}
        SetCardSelection(self,params)
        self:playcommand("Set",params)
    end,
    LevelSortFocusChangedMessageCommand=function(self,snapshot)
        if not self.diffSelectionPending then return end
        self.diffSelectionPending=nil
        RefreshSelection(self,snapshot)
    end,
    CurrentSongChangedMessageCommand=function(self) SelectionChanged(self) end,
    CurrentStepsP1ChangedMessageCommand=function(self) SelectionChanged(self,PLAYER_1) end,
    CurrentStepsP2ChangedMessageCommand=function(self) SelectionChanged(self,PLAYER_2) end,
	Def.ActorFrame{
		InitCommand=cmd(zoom,0.37);
		LoadActor(THEME:GetPathG("","_shared/"..Model().."hex"))..{
			InitCommand=cmd(draworder,0);
			SetCommand=function(self,param)
				self.ParamSong = param.Song
				self.FixedSteps = param.Steps
				setDiffBG1(self)
			end;
			SelectionRefreshCommand=function(self) setDiffBG1(self) end;
		};
		LoadActor("line")..{
			InitCommand=cmd(draworder,1);
			SetCommand=function(self,param)
				self.ParamSong = param.Song
				self.FixedSteps = param.Steps
				setDiffBG2(self)
			end;
			SelectionRefreshCommand=function(self) setDiffBG2(self) end;
		};
	};
	Def.ActorFrame{
		InitCommand=cmd(x,-1;zoom,0.4;draworder,2);
		Def.BitmapText{
			InitCommand=cmd(diffuse,color("#FFFFFF");strokecolor,color("#000000"));
			Font="_impact 32px";
			Name = "Difficulty_Beginner";
			SetCommand=function(self,param)
				self.ParamSong = param.Song
				self.FixedSteps = param.Steps
				setDiff(self)
			end;
			SelectionRefreshCommand=function(self) setDiff(self) end;
		};
		Def.BitmapText{
			Font="_impact 32px";
			Name = "Difficulty_Easy";
			InitCommand=cmd(diffuse,color("#FFFFFF");strokecolor,color("#000000"));
			SetCommand=function(self,param)
				self.ParamSong = param.Song
				self.FixedSteps = param.Steps
				setDiff(self)
			end;
			SelectionRefreshCommand=function(self) setDiff(self) end;
		};
		Def.BitmapText{
			Font="_impact 32px";
			Name = "Difficulty_Medium";
			InitCommand=cmd(diffuse,color("#FFFFFF");strokecolor,color("#000000"));
			SetCommand=function(self,param)
				self.ParamSong = param.Song
				self.FixedSteps = param.Steps
				setDiff(self)
			end;
			SelectionRefreshCommand=function(self) setDiff(self) end;
		};
		Def.BitmapText{
			Font="_impact 32px";
			Name = "Difficulty_Hard";
			InitCommand=cmd(diffuse,color("#FFFFFF");strokecolor,color("#000000"));
			SetCommand=function(self,param)
				self.ParamSong = param.Song
				self.FixedSteps = param.Steps
				setDiff(self)
			end;
			SelectionRefreshCommand=function(self) setDiff(self) end;
		};
		Def.BitmapText{
			Font="_impact 32px";
			Name = "Difficulty_Challenge";
			InitCommand=cmd(diffuse,color("#FFFFFF");strokecolor,color("#000000"));
			SetCommand=function(self,param)
				self.ParamSong = param.Song
				self.FixedSteps = param.Steps
				setDiff(self)
			end;
			SelectionRefreshCommand=function(self) setDiff(self) end;
		};
		Def.BitmapText{
			Font="_impact 32px";
			Name = "Difficulty_Edit";
			InitCommand=cmd(diffuse,color("#FFFFFF");strokecolor,color("#000000"));
			SetCommand=function(self,param)
				self.ParamSong = param.Song
				self.FixedSteps = param.Steps
				setDiff(self)
			end;
			SelectionRefreshCommand=function(self) setDiff(self) end;
		};
		
	};
};
