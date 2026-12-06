local pn = ...
local myScoreSet;
local offsetx = -404

local function GetDDRA3TierString(score, is_failed)
	if is_failed then return "Failed" end
	if not score or score <= 1 then return "Tier14" end
	if score >= 1000000 then return "Tier01"
	elseif score >= 990000 then return "Tier02"
	elseif score >= 950000 then return "Tier03"
	elseif score >= 900000 then return "Tier04"
	elseif score >= 890000 then return "Tier05"
	elseif score >= 850000 then return "Tier06"
	elseif score >= 800000 then return "Tier07"
	elseif score >= 790000 then return "Tier08"
	elseif score >= 750000 then return "Tier09"
	elseif score >= 700000 then return "Tier10"
	elseif score >= 690000 then return "Tier11"
	elseif score >= 650000 then return "Tier12"
	elseif score >= 600000 then return "Tier13"
	elseif score >= 590000 then return "Tier14"
	elseif score >= 550000 then return "Tier15"
	else return "Tier15"
	end
end

function TopRecord(pn)
	local SongOrCourse, StepsOrTrail;
	local myScoreSet = {
		["HasScore"] = 0,
		["SongOrCourse"] = 0,
		["topscore"] = 0,
		["topW1"] = 0,
		["topW2"] = 0,
		["topW3"] = 0,
		["topW4"] = 0,
		["topW5"] = 0,
		["topMiss"] = 0,
		["topOK"] = 0,
		["topEXScore"] = 0,
		["topMAXCombo"] = 0,
		["topDate"] = 0
	};
		
	-- コース画面のカテゴリ行(GAMESTATE には前のコースが残る)は「記録なし」扱い(2026-09-10)
	if TARGET_CATEGORY_FOCUSED then
		SongOrCourse = nil;
		StepsOrTrail = nil;
	elseif GAMESTATE:IsCourseMode() then
		SongOrCourse = GAMESTATE:GetCurrentCourse();
		StepsOrTrail = GAMESTATE:GetCurrentTrail(pn);
	else
		SongOrCourse = GAMESTATE:GetCurrentSong();
		StepsOrTrail = GAMESTATE:GetCurrentSteps(pn);
	end;

	local profile, scorelist;
	
	if SongOrCourse and StepsOrTrail then
		if PROFILEMAN:IsPersistentProfile(pn) then
			profile = PROFILEMAN:GetProfile(pn);
		else
			profile = PROFILEMAN:GetMachineProfile();
		end;

		if profile then
			scorelist = profile:GetHighScoreList(SongOrCourse, StepsOrTrail);
			if scorelist then
				local scores = scorelist:GetHighScores();
				if scores and #scores > 0 then
					if #scores > 1 then
						table.sort(scores, function(a, b) return a:GetScore() > b:GetScore() end)
					end
					if scores[1] and scores[1]:GetScore() > 0 then
						myScoreSet["SongOrCourse"] = 1;
						myScoreSet["HasScore"] = 1;
						myScoreSet["topscore"] = scores[1]:GetScore();
						myScoreSet["topW1"] = scores[1]:GetTapNoteScore("TapNoteScore_W1");
						myScoreSet["topW2"] = scores[1]:GetTapNoteScore("TapNoteScore_W2");
						myScoreSet["topW3"] = scores[1]:GetTapNoteScore("TapNoteScore_W3");
						myScoreSet["topW4"] = scores[1]:GetTapNoteScore("TapNoteScore_W4");
						myScoreSet["topW5"] = scores[1]:GetTapNoteScore("TapNoteScore_W5");
						myScoreSet["topMiss"] = scores[1]:GetTapNoteScore("TapNoteScore_W5") + scores[1]:GetTapNoteScore("TapNoteScore_Miss");
						myScoreSet["topOK"] = scores[1]:GetHoldNoteScore("HoldNoteScore_Held");
						myScoreSet["topEXScore"] = scores[1]:GetTapNoteScore("TapNoteScore_W1") * 3 + scores[1]:GetTapNoteScore("TapNoteScore_W2") * 2 + scores[1]:GetTapNoteScore("TapNoteScore_W3") + scores[1]:GetHoldNoteScore("HoldNoteScore_Held") * 3;
						myScoreSet["topMAXCombo"] = scores[1]:GetMaxCombo();
						myScoreSet["topDate"] = scores[1]:GetDate();
					else
						myScoreSet["SongOrCourse"] = 1;
						myScoreSet["HasScore"] = 0;
					end
				else
					myScoreSet["SongOrCourse"] = 1;
					myScoreSet["HasScore"] = 0;
				end
			else
				myScoreSet["SongOrCourse"] = 1;
				myScoreSet["HasScore"] = 0;
			end
		end
	else
		myScoreSet["HasScore"] = 0;
		myScoreSet["SongOrCourse"] = 0;
	end
	return myScoreSet;
end;

-- A controlled wheel move changes song and steps synchronously. Render the
-- final chart once; ordinary native selection and course notifications retain
-- their original timing outside that batch.
local function RequestFinalChart(self, finish)
    if DDR_SELECT_FOCUS_BATCH then
        self.chartRefreshPending=true
        return
    end
    self.chartRefreshPending=nil
    if finish then self:finishtweening() end
    self:queuecommand("Set")
end

return Def.ActorFrame{
	CurrentSongChangedMessageCommand=function(s) RequestFinalChart(s,false) end,
	["CurrentSteps" .. ToEnumShortString(pn) .. "ChangedMessageCommand"]=function(s) RequestFinalChart(s,true) end,
    LevelSortFocusChangedMessageCommand=function(s)
        if s.chartRefreshPending then
            s.chartRefreshPending=nil
            s:queuecommand("Set")
        end
    end,
	Def.Sprite{
		Texture="grade",
		InitCommand=function(s) s:zoom(0.5) end,
		SetCommand=function(s)
			myScoreSet = TopRecord(pn);
			if (myScoreSet["SongOrCourse"]==1) then
				if (myScoreSet["HasScore"]==1) then
					s:diffusealpha(1);
				else
					s:diffusealpha(0);
				end
			else
				s:diffusealpha(0);
			end
		end,
	},
	Def.Sprite{
		Texture=Model().."frame",
		InitCommand=function(s) s:zoom(0.32):x(3):y(-64) end,
		-- 2026-09-10: 記録の有無に関わらずフレームは常に出す(数値だけ隠す。ユーザー指定)
		SetCommand=function(s)
			s:diffusealpha(1);
		end,
	},
	LoadActor(THEME:GetPathG("Player","Spin FullCombo"))..{
		Name="FCRing",
		InitCommand=function(s) s:zoom(0.8):xy(104,-46) end,
		SetCommand=function(self)
			local SongOrCourse, StepsOrTrail;
			if GAMESTATE:IsCourseMode() then
				SongOrCourse = GAMESTATE:GetCurrentCourse();
				StepsOrTrail = GAMESTATE:GetCurrentTrail(pn);
			else
				SongOrCourse = GAMESTATE:GetCurrentSong();
				StepsOrTrail = GAMESTATE:GetCurrentSteps(pn);
			end;
	
			local profile, scorelist;
			if SongOrCourse and StepsOrTrail then
				if PROFILEMAN:IsPersistentProfile(pn) then
					profile = PROFILEMAN:GetProfile(pn);
				else
					profile = PROFILEMAN:GetMachineProfile();
				end;
	
				if profile then
					scorelist = profile:GetHighScoreList(SongOrCourse,StepsOrTrail);
					if scorelist then
						local scores = scorelist:GetHighScores();
						if scores and #scores > 0 then
							if #scores > 1 then table.sort(scores, function(a, b) return a:GetScore() > b:GetScore() end) end
							local temp = #scores;
							local topscore = 0;
							if scores[1] then
								topscore = scores[1]:GetScore();
							end;
							
							local fcFound = false;
							for i=1,temp do 
								if scores[i] then
									local tScore = scores[i];
									local misses = tScore:GetTapNoteScore("TapNoteScore_Miss") + tScore:GetTapNoteScore("TapNoteScore_CheckpointMiss")
													+ tScore:GetTapNoteScore("TapNoteScore_HitMine") + tScore:GetHoldNoteScore("HoldNoteScore_LetGo")
													+ ((type(AssistFCPenalty) == "function") and AssistFCPenalty(tScore, StepsOrTrail) or 0);
									local boos = tScore:GetTapNoteScore("TapNoteScore_W5");
									local goods = tScore:GetTapNoteScore("TapNoteScore_W4");
									local greats = tScore:GetTapNoteScore("TapNoteScore_W3");
									local perfects = tScore:GetTapNoteScore("TapNoteScore_W2");
									local marvelous = tScore:GetTapNoteScore("TapNoteScore_W1");
									local hasUsedLittle = false;   -- 2026-10-01: アシストは AssistFCPenalty(misses)が判断。矢印が消えていなければ FC
									
									if (misses + boos) == 0 and tScore:GetScore() > 0 and (marvelous + perfects) > 0 and (not hasUsedLittle) and tScore:GetGrade() ~= "Grade_Failed" then
										if (goods + greats + perfects) == 0 then
											self:diffuse(GameColor.Judgment["JudgmentLine_W1"]);
											self:glowblink();
											self:effectperiod(0.20);
											self:zoom(0.4);
											self:diffusealpha(1);
											fcFound = true;
											break;
										elseif goods + greats == 0 then
											self:diffuse(GameColor.Judgment["JudgmentLine_W2"]);
											self:stopeffect();
											self:zoom(0.4);
											self:diffusealpha(1);
											fcFound = true;
											break;
										elseif (misses + boos + goods) == 0 then
											self:diffuse(GameColor.Judgment["JudgmentLine_W3"]);
											self:stopeffect();
											self:zoom(0.4);
											if i == 1 then
												self:diffuse(GameColor.Judgment["JudgmentLine_W3"]);
											end;
											self:diffusealpha(1);
											fcFound = true;
											break;
										elseif (misses + boos) == 0 then
											self:diffuse(GameColor.Judgment["JudgmentLine_W4"]);
											self:stopeffect();
											self:zoom(0.4);
											if i == 1 then
												self:diffuse(GameColor.Judgment["JudgmentLine_W4"]);
											end;
											self:diffusealpha(0.75);
											fcFound = true;
											break;
										end;
									end;
								end;
							end;
							if not fcFound then
								self:stopeffect();
								self:diffusealpha(0);
							end;
						else
							self:stopeffect();
							self:diffusealpha(0);
						end;
					else
						self:stopeffect();
						self:diffusealpha(0);
					end;
				else
					self:stopeffect();
					self:diffusealpha(0);
				end;
			else
				self:stopeffect();
				self:diffusealpha(0);
			end;
		end;
	},
	Def.Sprite{
		Name="Grades",
		InitCommand=function(s) s:zoom(0.35):xy(66,-58) end,
		SetCommand=function(self)
			local SongOrCourse, StepsOrTrail;
			if GAMESTATE:IsCourseMode() then
				SongOrCourse = GAMESTATE:GetCurrentCourse();
				StepsOrTrail = GAMESTATE:GetCurrentTrail(pn);
			else
				SongOrCourse = GAMESTATE:GetCurrentSong();
				StepsOrTrail = GAMESTATE:GetCurrentSteps(pn);
			end;
	
			local profile, scorelist;
			if SongOrCourse and StepsOrTrail then
				if PROFILEMAN:IsPersistentProfile(pn) then
					profile = PROFILEMAN:GetProfile(pn);
				else
					profile = PROFILEMAN:GetMachineProfile();
				end;
	
				if profile then
					scorelist = profile:GetHighScoreList(SongOrCourse,StepsOrTrail);
					if scorelist then
						local scores = scorelist:GetHighScores();
						if scores and #scores > 0 then
							if #scores > 1 then table.sort(scores, function(a, b) return a:GetScore() > b:GetScore() end) end
							local temp = #scores;
							if scores[1] and scores[1]:GetScore() > 1 then
								for i=1,temp do 
									local current_score = scores[i]:GetScore();
									if scores[1]:GetScore() == 1000000 and scores[1]:GetGrade() == "Grade_Tier17" then
										self:Load(THEME:GetPathG("Grade/Grade","Tier01"));
										self:diffusealpha(1);
										break;
									else
										local is_failed = (scores[i]:GetGrade() == "Grade_Failed")
										local calculated_tier = GetDDRA3TierString(current_score, is_failed)

										if not is_failed or i == temp then
											self:Load(THEME:GetPathG("Grade/Grade", calculated_tier));
											self:diffusealpha(1);
											break;
										end;
									end;
								end
							else
								self:diffusealpha(0)
							end
						else
							self:diffusealpha(0)
						end
					else
						self:diffusealpha(0)
					end
				else
					self:diffusealpha(0)
				end
			else
				self:diffusealpha(0)
			end
		end;
	},
	Def.BitmapText{
		Name="Date",
		Font="_helvetica-condensed-light 24px",
		InitCommand=function(s) s:zoom(0.48):xy(35,-78):halign(1):strokecolor(Color.Outline) end,
		SetCommand=function(self)
			self:diffuse(color("1,1,1,1"));
			self:strokecolor(color("0.1,0.1,0.3,1"));
			myScoreSet = TopRecord(pn);
			local temp = myScoreSet["topDate"];
			if (myScoreSet["SongOrCourse"]==1) then
				if (myScoreSet["HasScore"]==1) then
					self:settext(temp);
					self:diffusealpha(1);
				else
					self:diffusealpha(0);
				end
			else
				self:diffusealpha(0);
			end
		end;
	},
	Def.RollingNumbers{
		Name="Score",
		File = THEME:GetPathF("_itc avant garde pro","20px"),
		InitCommand=function(s) s:zoom(1.12):maxwidth(240):xy(33,-60):halign(1) end,
		SetCommand=function(self)
			if GAMESTATE:IsCourseMode() then
				self:Load("RollingNumbersCourseData");
			else
				self:Load("RollingNumbersSongData");
			end
			self:strokecolor(color("0.1,0.1,0.3,1"));
			myScoreSet = TopRecord(pn);
			
			if (myScoreSet["SongOrCourse"]==1) then
				if (myScoreSet["HasScore"]==1) then
					local topscore = myScoreSet["topscore"];
					self:diffusealpha(1);
					self:targetnumber(topscore);
				else
					self:diffusealpha(0);
					self:targetnumber(0);
				end
			else
				self:diffusealpha(0);
			end
		end;
	},
	Def.BitmapText{
		Font="_itc avant garde pro md 16px",
		InitCommand=function(s) s:xy(-25,-42):zoom(0.8):halign(1) end,
		SetCommand=function(self)
			self:diffuse(color("1,1,0,1"));
			self:strokecolor(color("0.1,0.1,0.3,1"));
			myScoreSet = TopRecord(pn);
			self:settext("EX SCORE:");
			if (myScoreSet["SongOrCourse"]==1) then
				if (myScoreSet["HasScore"]==1) then
					self:diffusealpha(1);
				else
					self:diffusealpha(0);
				end
			else
				self:diffusealpha(0);
			end
		end;
	},
	Def.RollingNumbers{
		File = THEME:GetPathF("_itc avant garde pro bk","20px");
		InitCommand=function(s) s:xy(33,-42):zoom(0.92):halign(1):maxwidth(130) end,
		SetCommand=function(self)
			if GAMESTATE:IsCourseMode() then
				self:Load("RollingNumbersEXScoreSong");
			else
				self:Load("RollingNumbersEXScoreSong");
			end
			self:diffuse(color("1,1,0,1"));
			self:strokecolor(color("0.1,0.1,0.3,1"));
			myScoreSet = TopRecord(pn);
			
			if (myScoreSet["SongOrCourse"]==1) then
				if (myScoreSet["HasScore"]==1) then
					local topscore = myScoreSet["topEXScore"];
					self:diffusealpha(1);
					self:targetnumber(topscore);
				else
					self:diffusealpha(0);
					self:targetnumber(0);
				end
			else
				self:diffusealpha(0);
			end
		end;
	},
	Def.RollingNumbers{
		Name="W1",
		File = THEME:GetPathF("_itc avant garde pro","20px");
		InitCommand=function(s) s:xy(94,-14):halign(1):zoom(0.92) end,
		SetCommand=function(self)
			if GAMESTATE:IsCourseMode() then
				self:Load("RollingNumbersJudgment");
			else
				self:Load("RollingNumbersJudgment");
			end
			self:diffuse(color("1,1,1,1"));
			self:strokecolor(color("0.1,0.1,0.3,1"));
			myScoreSet = TopRecord(pn);
			
			if (myScoreSet["SongOrCourse"]==1) then
				if (myScoreSet["HasScore"]==1) then
					local topscore = myScoreSet["topW1"];
					self:diffusealpha(1);
					self:targetnumber(topscore);
				else
					self:diffusealpha(0);
					self:targetnumber(0);
				end
			else
				self:diffusealpha(0);
			end
		end;
	},
	Def.RollingNumbers{
		Name="W2",
		File = THEME:GetPathF("_itc avant garde pro","20px");
		InitCommand=function(s) s:xy(94,7):halign(1):zoom(0.92) end,
		SetCommand=function(self)
			if GAMESTATE:IsCourseMode() then
				self:Load("RollingNumbersJudgment");
			else
				self:Load("RollingNumbersJudgment");
			end
			self:diffuse(color("1,1,1,1"));
			self:strokecolor(color("0.1,0.1,0.3,1"));
			myScoreSet = TopRecord(pn);
			
			if (myScoreSet["SongOrCourse"]==1) then
				if (myScoreSet["HasScore"]==1) then
					local topscore = myScoreSet["topW2"];
					self:diffusealpha(1);
					self:targetnumber(topscore);
				else
					self:diffusealpha(0);
					self:targetnumber(0);
				end
			else
				self:diffusealpha(0);
			end
		end;
	},
	Def.RollingNumbers{
		Name="W3",
		File = THEME:GetPathF("_itc avant garde pro","20px");
		InitCommand=function(s) s:xy(94,27):halign(1):zoom(0.92) end,
		SetCommand=function(self)
			if GAMESTATE:IsCourseMode() then
				self:Load("RollingNumbersJudgment");
			else
				self:Load("RollingNumbersJudgment");
			end
			self:diffuse(color("1,1,1,1"));
			self:strokecolor(color("0.1,0.1,0.3,1"));
			myScoreSet = TopRecord(pn);
			
			if (myScoreSet["SongOrCourse"]==1) then
				if (myScoreSet["HasScore"]==1) then
					local topscore = myScoreSet["topW3"];
					self:diffusealpha(1);
					self:targetnumber(topscore);
				else
					self:diffusealpha(0);
					self:targetnumber(0);
				end
			else
				self:diffusealpha(0);
			end
		end;
	},
	Def.RollingNumbers{
		Name="W4",
		File = THEME:GetPathF("_itc avant garde pro","20px");
		InitCommand=function(s) s:xy(94,47):halign(1):zoom(0.92) end,
		SetCommand=function(self)
			if GAMESTATE:IsCourseMode() then
				self:Load("RollingNumbersJudgment");
			else
				self:Load("RollingNumbersJudgment");
			end
			self:diffuse(color("1,1,1,1"));
			self:strokecolor(color("0.1,0.1,0.3,1"));
			myScoreSet = TopRecord(pn);
			
			if (myScoreSet["SongOrCourse"]==1) then
				if (myScoreSet["HasScore"]==1) then
					local topscore = myScoreSet["topW4"];
					self:diffusealpha(1);
					self:targetnumber(topscore);
				else
					self:diffusealpha(0);
					self:targetnumber(0);
				end
			else
				self:diffusealpha(0);
			end
		end;
	},
	Def.RollingNumbers{
		Name="OK",
		File = THEME:GetPathF("_itc avant garde pro","20px");
		InitCommand=function(s) s:xy(94,67):halign(1):zoom(0.92) end,
		SetCommand=function(self)
			if GAMESTATE:IsCourseMode() then
				self:Load("RollingNumbersJudgment");
			else
				self:Load("RollingNumbersJudgment");
			end
			self:diffuse(color("1,1,1,1"));
			self:strokecolor(color("0.1,0.1,0.3,1"));
			myScoreSet = TopRecord(pn);
			
			if (myScoreSet["SongOrCourse"]==1) then
				if (myScoreSet["HasScore"]==1) then
					local topscore = myScoreSet["topOK"];
					self:diffusealpha(1);
					self:targetnumber(topscore);
				else
					self:diffusealpha(0);
					self:targetnumber(0);
				end
			else
				self:diffusealpha(0);
			end
		end;
	},
	Def.RollingNumbers{
		Name="Miss",
		File = THEME:GetPathF("_itc avant garde pro","20px");
		InitCommand=function(s) s:xy(94,88):halign(1):zoom(0.92) end,
		SetCommand=function(self)
			if GAMESTATE:IsCourseMode() then
				self:Load("RollingNumbersJudgment");
			else
				self:Load("RollingNumbersJudgment");
			end
			self:diffuse(color("1,1,1,1"));
			self:strokecolor(color("0.1,0.1,0.3,1"));
			myScoreSet = TopRecord(pn);
			
			if (myScoreSet["SongOrCourse"]==1) then
				if (myScoreSet["HasScore"]==1) then
					local topscore = myScoreSet["topMiss"];
					self:diffusealpha(1);
					self:targetnumber(topscore);
				else
					self:diffusealpha(0);
					self:targetnumber(0);
				end
			else
				self:diffusealpha(0);
			end
		end;
	}
}