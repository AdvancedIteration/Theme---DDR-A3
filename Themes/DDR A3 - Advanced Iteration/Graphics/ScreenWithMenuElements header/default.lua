local t = Def.ActorFrame{};
local screenName = Var "LoadingScreen"

local disp_stage

if PREFSMAN:GetPreference("EventMode") then
	disp_stage = "EVENT";
	--Final
elseif GAMESTATE:GetCurrentStageIndex() == PREFSMAN:GetPreference("SongsPerPlay") then
	disp_stage = "FINAL";
	--Extra1
elseif GAMESTATE:GetCurrentStageIndex() == PREFSMAN:GetPreference("SongsPerPlay")+1 then
	disp_stage = "EXTRA";
	--Extra2
elseif GAMESTATE:GetCurrentStageIndex() == PREFSMAN:GetPreference("SongsPerPlay")+2 then
	disp_stage = "ENCORE";
else
	if GAMESTATE:GetCurrentStageIndex() == 1 then
		disp_stage = "FIRST";
	elseif GAMESTATE:GetCurrentStageIndex() == 2 then
		disp_stage = "SECOND";
	elseif GAMESTATE:GetCurrentStageIndex() == 3 then
		disp_stage = "THIRD";
	elseif GAMESTATE:GetCurrentStageIndex() == 4 then
		disp_stage = "FOURTH";
	end;
end;

-- DIY版Extra/Encore Extraステージ中は、上記のステージ番号による自動判定を
-- 強制的に上書きする(AddStageToPlayer()はステージ番号と一緒にSongsPerPlay自体も
-- 引き上げてしまうため、番号だけの判定ではいつまでも「FINAL」のままになるため)
if ManualExtraStageLevel == 1 then
	disp_stage = "EXTRA";
elseif ManualExtraStageLevel == 2 then
	disp_stage = "ENCORE";
end;

-- COURSE_MODE : コース中は上記の判定に関わらず常に COURSE 見出しにする。
-- ステージ番号による判定はコースでは意味を持たないため最優先で上書きする
-- (A3another も IsCourseMode() を他の分岐より先に見ている)。
if GAMESTATE:IsCourseMode() then
	-- DAN_MODE : 段位は COURSE ではなく専用の見出し(gold_dan / blue_DAN)。
	if type(IsDanCourse) == "function" and IsDanCourse() then
		disp_stage = "dan";
	else
		disp_stage = "COURSE";
	end;
end;

-- Evaluation always describes the completed play, before any next EXTRA grant.
local function PlayedHeaderStage(fallback)
    if fallback=="dan" then return fallback end
    if type(DDRStageResultRole)~="function" then return fallback end
    local names={Stage_1st="FIRST",Stage_2nd="SECOND",Stage_3rd="THIRD",Stage_4th="FOURTH",
        Stage_Final="FINAL",Stage_Extra1="EXTRA",Stage_Extra2="ENCORE",Stage_Event="EVENT"}
    return names[DDRStageResultRole()] or fallback
end
if screenName=="ScreenEvaluationNormal" then
    disp_stage=PlayedHeaderStage(disp_stage)
end

local headerTextImage
if screenName == "ScreenSelectProfile" then
	headerTextImage = "LOGIN.png"
elseif screenName == "ScreenSelectStyle" then
	headerTextImage = "STYLE.png"
elseif screenName == "ScreenEvaluationNormal" then
	headerTextImage = disp_stage
elseif screenName == "ScreenEvaluationSummary" then
	headerTextImage = "TOTAL"
elseif screenName == "ScreenDataSaveSummary" then
	headerTextImage = "LOGOUT.png"
elseif screenName == "ScreenEditMenu" then
	headerTextImage = "EDIT.png"	
end

if headerTextImage then
	t[#t+1] = LoadActor(Model().."base")..{
		InitCommand=function(self)
			self:y(-9)
			self:zoom(0.667)
		end;
	};
    local localizedDan = screenName == "ScreenEvaluationNormal" and disp_stage == "dan"
    if localizedDan then
        local lang = type(ThemeLangIni)=="function" and ThemeLangIni() or "ja"
        if lang~="en" and lang~="ko" then lang="ja" end
        headerTextImage=(lang=="ja" and (Model()=="blue_" and "DAN" or "dan") or "dan_"..lang)..".png"
    end
	t[#t+1] = LoadActor(Model()..headerTextImage)..{
		InitCommand=function(self)
			if screenName=="ScreenEvaluationNormal" and not localizedDan then
				disp_stage=PlayedHeaderStage(disp_stage)
				self:Load(THEME:GetPathG("", "ScreenWithMenuElements header/"..Model()..disp_stage..".png"))
			end
			self:y(-11)
			if disp_stage == "ENCORE" then
				self:setsize(270,27)
			else
				self:setsize(340,27)
			end
		end;
	};
end;

return t;
