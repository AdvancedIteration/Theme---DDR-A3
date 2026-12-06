local pn = ...

-- このカードのコースの、選択中の難易度の Trail と難易度(2026-10-04)。
-- 難易度はコース画面が覚えている COURSE_PREF_DIFF(カテゴリの上で変えた分を含む)を優先し、
-- 無ければ CurrentTrail の難易度。そのコースに無い難易度なら、下で最も高いもの(無ければ上)。
-- クリアランプ(grade.lua の CardTrail)と同じ決め方。
local TRAIL_ORDER = { "Difficulty_Beginner", "Difficulty_Easy", "Difficulty_Medium", "Difficulty_Hard", "Difficulty_Challenge" }
local function CardTrail(course)
	if type(CourseCardTrail) == "function" then return CourseCardTrail(course, pn) end
	if not course then return nil, nil end
	local want = COURSE_PREF_DIFF and COURSE_PREF_DIFF[pn]
	if want == nil then
		local cur = GAMESTATE:GetCurrentTrail(pn)
		if cur then want = tostring(cur:GetDifficulty()) end
	end
	if want == nil then return nil, nil end
	local st = GAMESTATE:GetCurrentStyle():GetStepsType()
	local byDiff = {}
	for _, tr in ipairs((type(CourseAllTrails) == "function" and CourseAllTrails(course) or {}) or {}) do
		if tr:GetStepsType() == st then byDiff[tostring(tr:GetDifficulty())] = tr end
	end
	if byDiff[want] then return byDiff[want], want end
	local idx
	for i, d in ipairs(TRAIL_ORDER) do if d == want then idx = i break end end
	if idx then
		for i = idx - 1, 1, -1 do if byDiff[TRAIL_ORDER[i]] then return byDiff[TRAIL_ORDER[i]], TRAIL_ORDER[i] end end
		for i = idx + 1, #TRAIL_ORDER do if byDiff[TRAIL_ORDER[i]] then return byDiff[TRAIL_ORDER[i]], TRAIL_ORDER[i] end end
	end
	return nil, nil
end

local display=nil
local function Wanted()
    local want=COURSE_PREF_DIFF and COURSE_PREF_DIFF[pn]
    if want==nil then
        local trail=GAMESTATE:GetCurrentTrail(pn)
        if trail then
            want=type(CourseTrailDisplayDifficulty)=="function" and CourseTrailDisplayDifficulty(trail) or tostring(trail:GetDifficulty())
        end
    end
    if want==nil then want=GAMESTATE:GetPreferredDifficulty(pn) end
    return want
end
local function ResolveCard(self,force)
    local style=GAMESTATE:GetCurrentStyle()
    local st=style and style:GetStepsType()
    local want=Wanted()
    if not force and display and display.course==self.ParamCourse and display.st==st and display.want==want then return false end
    local trail,diff=CardTrail(self.ParamCourse)
    display={course=self.ParamCourse,st=st,want=want,exists=trail~=nil,diff=diff,meter=trail and CourseTrailMaxMeter(trail)}
    return true
end
local function Displayed(course)
    if display and display.course==course then return display.exists,display.diff,display.meter end
    local trail,diff=CardTrail(course)
    return trail~=nil,diff,trail and CourseTrailMaxMeter(trail)
end
local function SelectionChanged(self,changedPlayer)
    if changedPlayer and changedPlayer~=pn then return end
    if ResolveCard(self,false) then self:playcommand("SelectionRefresh") end
end

local function setDiffBG1(self,param)
	if self.ParamCourse then
		local trail = Displayed(self.ParamCourse)
		self:diffuse(color(trail and "1,1,1,1" or "1,1,1,0"))
	end;
end;

local function setDiffBG2(self,param)
	if self.ParamCourse then
		local trail, diff, meter = Displayed(self.ParamCourse)
		if trail then
			-- DAN_MODE : 段位は譜面が EXPERT でもコース難易度は CHALLENGE 扱い。
			-- バッジの色は選ばれている譜面難易度によらず紫で固定する。
			if IsDanCourseObject(self.ParamCourse) then
				self:diffuse(CustomDifficultyToColor("Difficulty_Challenge"));
			else
				self:diffuse(CustomDifficultyToColor(diff));
			end;
		else
			self:diffuse(color("1,1,1,0"))
		end;
	end;
end;

local function setDiff(self,param)
	if self.ParamCourse then
		local trail, diff, meter = Displayed(self.ParamCourse)
		if trail then
			if self:GetName() == diff then
				self:settext( meter )
				self:visible(true)
				self:zoom(2)
			else
				self:visible(false)
			end;
		else
			self:settext("")
		end;
	end;
end;



return Def.ActorFrame{
    SetCommand=function(self,param) self.ParamCourse=param.Course;ResolveCard(self,true) end,
    CurrentTrailP1ChangedMessageCommand=function(self) SelectionChanged(self,PLAYER_1) end,
    CurrentTrailP2ChangedMessageCommand=function(self) SelectionChanged(self,PLAYER_2) end,
    CurrentCourseChangedMessageCommand=function(self) SelectionChanged(self) end,
    CourseCategoryDiffChangedMessageCommand=function(self,p) if p then SelectionChanged(self,p.Player) end end,
	Def.ActorFrame{
		InitCommand=cmd(zoom,0.37);
		LoadActor(THEME:GetPathG("","_shared/"..Model().."hex"))..{
			InitCommand=cmd(draworder,0);
			SetCommand=function(self,param)
				self.ParamCourse = param.Course
				setDiffBG1(self)
			end;
			SelectionRefreshCommand=function(self) setDiffBG1(self) end;
		};
		LoadActor(THEME:GetPathG("MusicWheelItem Song","NormalPart/line"))..{
			InitCommand=cmd(draworder,1);
			SetCommand=function(self,param)
				self.ParamCourse = param.Course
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
				self.ParamCourse = param.Course
				setDiff(self)
			end;
			SelectionRefreshCommand=function(self) setDiff(self) end;
		};
		Def.BitmapText{
			Font="_impact 32px";
			Name = "Difficulty_Easy";
			InitCommand=cmd(diffuse,color("#FFFFFF");strokecolor,color("#000000"));
			SetCommand=function(self,param)
				self.ParamCourse = param.Course
				setDiff(self)
			end;
			SelectionRefreshCommand=function(self) setDiff(self) end;
		};
		Def.BitmapText{
			Font="_impact 32px";
			Name = "Difficulty_Medium";
			InitCommand=cmd(diffuse,color("#FFFFFF");strokecolor,color("#000000"));
			SetCommand=function(self,param)
				self.ParamCourse = param.Course
				setDiff(self)
			end;
			SelectionRefreshCommand=function(self) setDiff(self) end;
		};
		Def.BitmapText{
			Font="_impact 32px";
			Name = "Difficulty_Hard";
			InitCommand=cmd(diffuse,color("#FFFFFF");strokecolor,color("#000000"));
			SetCommand=function(self,param)
				self.ParamCourse = param.Course
				setDiff(self)
			end;
			SelectionRefreshCommand=function(self) setDiff(self) end;
		};
		Def.BitmapText{
			Font="_impact 32px";
			Name = "Difficulty_Challenge";
			InitCommand=cmd(diffuse,color("#FFFFFF");strokecolor,color("#000000"));
			SetCommand=function(self,param)
				self.ParamCourse = param.Course
				setDiff(self)
			end;
			SelectionRefreshCommand=function(self) setDiff(self) end;
		};
		Def.BitmapText{
			Font="_impact 32px";
			Name = "Difficulty_Edit";
			InitCommand=cmd(diffuse,color("#FFFFFF");strokecolor,color("#000000"));
			SetCommand=function(self,param)
				self.ParamCourse = param.Course
				setDiff(self)
			end;
			SelectionRefreshCommand=function(self) setDiff(self) end;
		};
		
	};
};
