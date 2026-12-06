local pn, controller, isOppositeSide = ...;

-- 適正レベル測定(LET'S CHECK YOUR LEVEL!)の回は先頭に「測定結果」のタブを足して 4 タブにする(→ Scripts/07 LCYL.lua)。
-- IMPORTANT: タブの画像は 1 段ずつ別のファイル(tabs/<言語>_<名前>.png。Tools_resulttabs.py で生成)。
--   以前の <言語>_tabs 1x3.png(3 段のシート)は高画質で読むと隣の段の色がにじむので使わない(2026-09-25)。
local LCYL = (type(LCYL_RESULT) == "table" and LCYL_RESULT[pn] ~= nil and not GAMESTATE:IsCourseMode()
	and type(IsLCYLMeasureSong) == "function" and IsLCYLMeasureSong(GAMESTATE:GetCurrentSong()))
local OFF = LCYL and 1 or 0          -- 既存の 3 枚(kcal / data / rival)の番号のずれ
local tabCount = 3 + OFF
local TAB_NAMES = LCYL and { [0] = "lcyl4_lcyl", "lcyl4_kcal", "lcyl4_data", "lcyl4_rival" } or { [0] = "kcal", "data", "rival" }
local TAB_W = LCYL and 264 or 240    -- 画像の幅(左端をそろえる)

local paneState = 1 + OFF
-- 測定の回: プレイしている側の枠は「測定結果」、1 人プレイのときのプレイしていない側の枠は判定内訳(Details)から見せる
-- (2026-09-25 ユーザー指定。当初の「ログイン / ゲストで分ける」は伝え違いで撤回)
if LCYL and not isOppositeSide then
	paneState = 0
elseif LCYL then
	paneState = 1 + OFF               -- = Details(kcal の次)
elseif isOppositeSide then
	local data = LoadDDRProfileData(pn)
	local remembered = data and data.Detail
	if type(remembered) == "number" and remembered >= 0 and remembered < tabCount then
		paneState = remembered
	end
end

local function TabPath()
	return THEME:GetPathB("ScreenEvaluation", "decorations/frame/tabs/" .. Language() .. TAB_NAMES[paneState] .. ".png")
end

local FRAME_WIDTH, FRAME_HEIGHT = 458, 240;

local zoomTowards = (controller == PLAYER_1) and -700 or 700;

local function RememberPaneState()
	if isOppositeSide and not LCYL then
		local data = LoadDDRProfileData(pn)
		data.Detail = paneState
		SaveDDRProfileData(pn, data)
	end
end


return Def.ActorFrame{
	OffCommand=function(s) s:sleep(0.2):linear(0.2):addx(zoomTowards) end,
	--Input handler
	CodeMessageCommand=function(s,p)
		if p.PlayerNumber==controller then
			if p.Name=="Left" then
				if paneState > 0 then
					SOUND:PlayOnce(THEME:GetPathS("ScreenOptions","change" ));
					paneState = paneState - 1;
					RememberPaneState();
				end;
			elseif p.Name=="Right" then
				if paneState < (tabCount-1) then
					--soundeffect:play();
					SOUND:PlayOnce(THEME:GetPathS("ScreenOptions","change" ));
					paneState = paneState + 1;
					RememberPaneState();
				end;
			else
				SCREENMAN:SystemMessage("Unknown button: "..p.Name);
			end;
		end;
	end;
	--Background
	Def.Sprite{
		Name="DefaultFrame";
		Texture="base",
		InitCommand=function(s) s:setsize(FRAME_WIDTH,FRAME_HEIGHT):diffusealpha(0.7) end,
	};

	--Tabs(1 段ずつ別の画像。左端は従来の 240 幅のシートと同じ位置にそろえる)
	Def.Sprite{
		InitCommand=function(s)
			s:Load(TabPath()):zoom(1.1):y(-144):x(-97 - 120 * 1.1 + TAB_W / 2 * 1.1)
		end,
		CodeMessageCommand=function(s,p)
			if p.PlayerNumber==controller then
				s:Load(TabPath())
			end;
		end;
	};
	LoadActor("lcyl",pn)..{
		Condition=LCYL,
		InitCommand=function(s) s:diffusealpha(paneState == 0 and 1 or 0) end,
		CodeMessageCommand=function(s,p)
			if p.PlayerNumber==controller then s:diffusealpha(paneState == 0 and 1 or 0) end
		end,
	};
	LoadActor("kcal",pn)..{
		InitCommand=function(s) 
			if paneState == 0 + OFF then
				s:diffusealpha(1);
			else
				s:diffusealpha(0);
			end
		end,
		CodeMessageCommand=function(s,p)
			if p.PlayerNumber==controller then
				if paneState == 0 + OFF then
					s:diffusealpha(1);
				else
					s:diffusealpha(0);
				end;
			end;
		end;
	};
	LoadActor("data",pn)..{
		InitCommand=function(s) 
			if paneState == 1 + OFF then
				s:diffusealpha(1);
			else
				s:diffusealpha(0);
			end
		end,
		CodeMessageCommand=function(s,p)
			if p.PlayerNumber==controller then
				if paneState == 1 + OFF then
					s:diffusealpha(1);
				else
					s:diffusealpha(0);
				end;
			end;
		end;
		
	};
	--3rd pane, rankings
	LoadActor("rival",pn)..{
		InitCommand=function(s) 
			if paneState == 2 + OFF then
				s:diffusealpha(1);
			else
				s:diffusealpha(0);
			end
		end,
		CodeMessageCommand=function(s,p)
			if p.PlayerNumber==controller then
				if paneState == 2 + OFF then
					s:diffusealpha(1);
				else
					s:diffusealpha(0);
				end;
			end;
		end;
	};
  };
