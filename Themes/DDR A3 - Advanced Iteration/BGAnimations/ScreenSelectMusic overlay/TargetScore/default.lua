-- 選曲 ⇔ 新レベルソートの切り替え(並び替え扱い)のときは入場アニメーションを出さない(2026-10-07。→ Scripts/07 LevelSortAll.lua)
local function QuickEntry() return type(SelectQuickEntry) == "function" and SelectQuickEntry() end
--ReadPaneControl
function ReadOrCreatePaneControlForPlayerSide(PlayerUID)
	local PaneControlFile = RageFileUtil:CreateRageFile()
	local MyValue2 = "";
	if PaneControlFile:Open("Save/PaneControl/"..PlayerUID.."_PlayerSide.txt",1) then 
		MyValue2 = PaneControlFile:Read();
	else
		PaneControlFile:Open("Save/PaneControl/"..PlayerUID.."_PlayerSide.txt",2);
		PaneControlFile:Write("ClosePanes");
		MyValue2="";
	end
	PaneControlFile:Close();
	return MyValue2;
end


function ReadOrCreatePaneControlForAnotherSide(PlayerUID)
	local PaneControlFile = RageFileUtil:CreateRageFile()
	local MyValue2 = "";
	if PaneControlFile:Open("Save/PaneControl/"..PlayerUID.."_AnotherSide.txt",1) then 
		MyValue2 = PaneControlFile:Read();
		
	else
		PaneControlFile:Open("Save/PaneControl/"..PlayerUID.."_AnotherSide.txt",2);
		PaneControlFile:Write("ClosePanesA");
		MyValue2="";
	end
	PaneControlFile:Close();
	return MyValue2;
end

--SavePaneControl
function SavePaneControl( PlayerUID, MyValue, Mode)
	if Mode == "PlayerSide" then
		local PaneControlFile3 = RageFileUtil:CreateRageFile();
		PaneControlFile3:Open("Save/PaneControl/"..PlayerUID.."_PlayerSide.txt",2);
		PaneControlFile3:Write(tostring(MyValue));
		PaneControlFile3:Close();
	elseif Mode == "AnotherSide" then
		local PaneControlFile4 = RageFileUtil:CreateRageFile();
		PaneControlFile4:Open("Save/PaneControl/"..PlayerUID.."_AnotherSide.txt",2);
		PaneControlFile4:Write(tostring(MyValue));
		PaneControlFile4:Close();
		
	end
end;
----------------------------------------------------------------------------

-- COURSE_MODE : コース/段位の画面は左側のレイアウトが選曲画面と違うため、
-- パネルを少し下げる。選曲画面(ScreenSelectMusic)は変更しない。
local screenName = Var "LoadingScreen"
local config = ...
local sharedSelection = type(config) == "table" and config.SharedSelection == true
local isCourseScreen = not sharedSelection and ((screenName == "ScreenSelectCourse" or screenName == "ScreenSelectDan")
	or (screenName == "ScreenSelectLevel" and SELECTION_COURSE_ACTIVE ~= nil))
local PANE_OFFSET_Y   = isCourseScreen and 7 or 0   -- Scores / Detail
local NOPANE_OFFSET_Y = isCourseScreen and 10 or 0  -- NoPane(操作説明)

-- COURSE_MODE : コース/段位の画面で、カーソルがカテゴリ項目に乗っている間は
-- パネルごと隠す。カテゴリはコースを持たないため、出したままだと
-- 直前に選んだコースの内容が残って見える(選曲画面では GetCurrentSong() が
-- nil になって自動的に消えるので、こちらだけ手当てが要る)。
-- 値は _CourseWheel.lua が CourseRowChanged で送ってくる。
local categoryFocused = false

-- COURSE_MODE : コース/段位の画面では入場のスライドを出さない。
-- あちらは画面遷移ではなく並び替えの延長として見せているため。
local function AppearIn(s, pn)
	if isCourseScreen or QuickEntry() then
		s:diffusealpha(1)
		return
	end
	s:addx(pn == PLAYER_1 and -500 or 500):sleep(0.5)
	s:decelerate(0.5):addx(pn == PLAYER_1 and 500 or -500)
	s:linear(0.5)
	s:diffusealpha(1)
end

-- 共通画面でコース表示中に変更されたパネル設定を、曲表示へ戻すときだけ再反映。
-- 非表示の曲パネルは入力を受けないため、復帰時は入場演出なしで保存値へ合わせる。
local function RestoreSongPane(s, p, pn, paneMode)
	if sharedSelection then return end -- 同一実体なので保存値の再適用／tweenの中断は不要。
	if isCourseScreen or not p or not p.Active then return end
	if not GAMESTATE:IsPlayerEnabled(pn) then return end
	local uid = PROFILEMAN:GetProfile(pn):GetGUID()
	local saved = ReadOrCreatePaneControlForPlayerSide(uid)
	s:stoptweening():diffusealpha(saved == paneMode and 1 or 0)
end

local function SharedPaneLayout(s,p,pn,mode,xOffset,yOffset,courseOffset)
	if not sharedSelection or s.selectionCourse==p.Course then return end
	s.selectionCourse=p.Course
	local x=pn==PLAYER_1 and SCREEN_LEFT+xOffset or SCREEN_RIGHT-xOffset
	local y=_screen.cy+yOffset+(p.Course and courseOffset or 0)
	local saved=ReadOrCreatePaneControlForPlayerSide(PROFILEMAN:GetProfile(pn):GetGUID())
	s:stoptweening()
	if not p.Animate or saved~=mode then s:xy(x,y):diffusealpha(saved==mode and 1 or 0);return end
	local shift=(pn==PLAYER_1 and -1 or 1)*SELECTION_LAYOUT.SideShift
	s:accelerate(SELECTION_LAYOUT.ScoreOut):x(x+shift):diffusealpha(0):sleep(SELECTION_LAYOUT.ScoreGap):y(y)
		:decelerate(SELECTION_LAYOUT.ScoreIn):x(x):diffusealpha(1)
end
local score = Def.ActorFrame{};
local detail = Def.ActorFrame{};
local NoPane = Def.ActorFrame{};

for _,pn in pairs(GAMESTATE:GetEnabledPlayers()) do
	local scoreDefinition = loadfile(THEME:GetPathB("ScreenSelectMusic","overlay/TargetScore/Scores/default.lua"))(pn)
	local scoreInit, scoreOn, scoreCode = scoreDefinition.InitCommand, scoreDefinition.OnCommand, scoreDefinition.CodeMessageCommand
	score[#score+1] = scoreDefinition..{
		InitCommand=function(s)
			if scoreInit then scoreInit(s) end
			s.selectionCourse = false
			s:xy(pn==PLAYER_1 and SCREEN_LEFT+114 or SCREEN_RIGHT-114,_screen.cy+53+PANE_OFFSET_Y):zoom(0.667)
		end,
		OnCommand=function(s)
			if scoreOn then scoreOn(s) end -- 入力登録／初期行構築を表示用Onで上書きしない。
			if GAMESTATE:IsPlayerEnabled(pn) then
				local PlayerUID = PROFILEMAN:GetProfile(pn):GetGUID();
				if ReadOrCreatePaneControlForPlayerSide(PlayerUID)=="OpenPanes3" then
					AppearIn(s, pn);
				elseif ReadOrCreatePaneControlForPlayerSide(PlayerUID)=="OpenPanes1" or ReadOrCreatePaneControlForPlayerSide(PlayerUID)=="ClosePanes" then
					s:diffusealpha(0);
				end;
			end;
		end,
		CodeMessageCommand=function(self,params)
			if SELECTION_LAYOUT_BUSY then return end
			if scoreCode then scoreCode(self, params) end
			local player = params.PlayerNumber
			if player == pn then
				if params.Name=="OpenPanes3"then
					self:linear(0.15);
					self:diffusealpha(1);
				elseif params.Name=="ClosePanes" or params.Name=="OpenPanes1" then
					self:linear(0.15);
					self:diffusealpha(0);
				end;
			end
			local style = GAMESTATE:GetCurrentStyle():GetStyleType()
			local PlayerUID = PROFILEMAN:GetProfile(player):GetGUID();
			if player==pn then
				if params.Name=="OpenPanes1" then
					SavePaneControl( PlayerUID, params.Name, "PlayerSide");
				elseif params.Name=="OpenPanes3"then
					SavePaneControl( PlayerUID, params.Name, "PlayerSide");
				elseif params.Name=="ClosePanes" 
				then
					SavePaneControl( PlayerUID, params.Name, "PlayerSide");
				end;
			end;
		end,
		-- コースモードでは GetCurrentSong() が nil になるため、曲の有無だけで
		-- 判定するとコース/段位の画面でパネルが出ない。
		-- パネルの中身(Scores / Detail)は内部で IsCourseMode() を見て
		-- コースと Trail から値を取る作りになっているので、表示条件だけ直せばよい。
		-- 2026-09-10: 曲 / コースにカーソルが無くても**パネルは常に出す**(ユーザー指定)。
		-- 中身は Scores が「記録なしの既定の一覧」(ハイスコア → RIVAL 1〜3 → 筐体内 1 位、名前だけ)を
		-- 出す。コース画面のカテゴリ行では GAMESTATE にコースが残るので、
		-- TARGET_CATEGORY_FOCUSED(グローバル)で「曲なし」として組み直させる。
		CurrentSongChangedMessageCommand=function(s) s:playcommand("TargetVisible"):playcommand("RequestRebuildRows") end,
		CurrentCourseChangedMessageCommand=function(s) s:playcommand("TargetVisible") end,
		CourseRowChangedMessageCommand=function(s, p)
			categoryFocused = (p ~= nil and p.Category) and true or false
			TARGET_CATEGORY_FOCUSED = categoryFocused
			s:playcommand("TargetVisible")
			s:playcommand("RequestRebuildRows")
		end,
		TargetVisibleCommand=function(s)
			s:visible(true)
		end,
		SelectionLayoutChangedMessageCommand=function(s, p)
			if not sharedSelection or s.selectionCourse == p.Course then return end
			s.selectionCourse = p.Course
			local x = pn == PLAYER_1 and SCREEN_LEFT+114 or SCREEN_RIGHT-114
			local y = _screen.cy+53+(p.Course and 7 or 0)
			local saved = ReadOrCreatePaneControlForPlayerSide(PROFILEMAN:GetProfile(pn):GetGUID())
			s:stoptweening()
			if not p.Animate or saved ~= "OpenPanes3" then
				s:xy(x,y):diffusealpha(saved == "OpenPanes3" and 1 or 0)
				return
			end
			local shift = (pn == PLAYER_1 and -1 or 1) * SELECTION_LAYOUT.SideShift
			-- 新しい高さへ動かすのは画面外に出た後。表示中に位置を飛ばさない。
			s:accelerate(SELECTION_LAYOUT.ScoreOut):x(x+shift):diffusealpha(0)
				:sleep(SELECTION_LAYOUT.ScoreGap):y(y)
				:decelerate(SELECTION_LAYOUT.ScoreIn):x(x):diffusealpha(1)
		end,
	};
	NoPane[#NoPane+1] = loadfile(THEME:GetPathB("ScreenSelectMusic","overlay/TargetScore/NoPane/default.lua"))(pn)..{
		InitCommand=function(s)
			s.selectionCourse=false
			s:xy(pn==PLAYER_1 and SCREEN_LEFT+73 or SCREEN_RIGHT-73,_screen.cy+167+NOPANE_OFFSET_Y):zoom(0.533) end,
		OnCommand=function(s)
			if GAMESTATE:IsPlayerEnabled(pn) then
				local PlayerUID = PROFILEMAN:GetProfile(pn):GetGUID();
				if ReadOrCreatePaneControlForPlayerSide(PlayerUID)=="ClosePanes" then
					AppearIn(s, pn);
				elseif ReadOrCreatePaneControlForPlayerSide(PlayerUID)=="OpenPanes1" or ReadOrCreatePaneControlForPlayerSide(PlayerUID)=="OpenPanes3" then
					s:diffusealpha(0);
				end;
			end;
		end,
		CodeMessageCommand=function(self,params)
			if SELECTION_LAYOUT_BUSY then return end
			local player = params.PlayerNumber
			if player == pn then
				if params.Name=="ClosePanes"then
					self:linear(0.15);
					self:diffusealpha(1);
				elseif params.Name=="OpenPanes3" or params.Name=="OpenPanes1" then
					self:linear(0.15);
					self:diffusealpha(0);
				end;
			end
			local style = GAMESTATE:GetCurrentStyle():GetStyleType()
			local PlayerUID = PROFILEMAN:GetProfile(player):GetGUID();
			if player==pn then
				if params.Name=="OpenPanes1" then
					SavePaneControl( PlayerUID, params.Name, "PlayerSide");
				elseif params.Name=="OpenPanes3"then
					SavePaneControl( PlayerUID, params.Name, "PlayerSide");
				elseif params.Name=="ClosePanes" then
					SavePaneControl( PlayerUID, params.Name, "PlayerSide");
				end;
			end;
		end,
	};
	detail[#detail+1] = loadfile(THEME:GetPathB("ScreenSelectMusic","overlay/TargetScore/detail/default.lua"))(pn)..{
		InitCommand=function(s)
			s.selectionCourse=false
			s:xy(pn==PLAYER_1 and SCREEN_LEFT+107 or SCREEN_RIGHT-107,_screen.cy+153+PANE_OFFSET_Y):zoom(0.667)
		end,
		OnCommand=function(s)
			if GAMESTATE:IsPlayerEnabled(pn) then
				local PlayerUID = PROFILEMAN:GetProfile(pn):GetGUID();
				if ReadOrCreatePaneControlForPlayerSide(PlayerUID)=="OpenPanes1" then
					AppearIn(s, pn);
				elseif ReadOrCreatePaneControlForPlayerSide(PlayerUID)=="OpenPanes3" or ReadOrCreatePaneControlForPlayerSide(PlayerUID)=="ClosePanes" then
					s:diffusealpha(0);
				elseif ReadOrCreatePaneControlForPlayerSide(PlayerUID)=="OpenPanes2" then
					if GAMESTATE:IsCourseMode() == false then
						s:diffusealpha(0);
					end
				end;
			end;
		end,
		CodeMessageCommand=function(self,params)
			if SELECTION_LAYOUT_BUSY then return end
			local player = params.PlayerNumber
			if player == pn then
				if params.Name=="OpenPanes1"then
					self:linear(0.15);
					self:diffusealpha(1);
				elseif params.Name=="ClosePanes" or params.Name=="OpenPanes3" or params.Name=="OpenPanes2" then
					self:linear(0.15);
					self:diffusealpha(0);
				elseif  params.Name=="OpenPanes2" then
					if GAMESTATE:IsCourseMode() == false then
						self:linear(0.15);
						self:diffusealpha(0);
					end
				end;
			end
			local style = GAMESTATE:GetCurrentStyle():GetStyleType()
			local PlayerUID = PROFILEMAN:GetProfile(player):GetGUID();
			if player==pn then
				if params.Name=="OpenPanes1" then
					SavePaneControl( PlayerUID, params.Name, "PlayerSide");
				elseif params.Name=="OpenPanes2"then
					SavePaneControl( PlayerUID, params.Name, "PlayerSide");
				elseif params.Name=="OpenPanes3"then
					SavePaneControl( PlayerUID, params.Name, "PlayerSide");
				elseif params.Name=="ClosePanes" 
				then
					SavePaneControl( PlayerUID, params.Name, "PlayerSide");
				end;
			end;
		end,
		-- コースモードでは GetCurrentSong() が nil になるため、曲の有無だけで
		-- 判定するとコース/段位の画面でパネルが出ない。
		-- パネルの中身(Scores / Detail)は内部で IsCourseMode() を見て
		-- コースと Trail から値を取る作りになっているので、表示条件だけ直せばよい。
		-- 2026-09-10: 曲 / コースにカーソルが無くても**パネルは常に出す**(フレームだけ。数値は出さない)。
		-- コース画面のカテゴリ行では TARGET_CATEGORY_FOCUSED で「記録なし」として描き直させる。
		CurrentSongChangedMessageCommand=function(s) s:playcommand("TargetVisible") end,
		CurrentCourseChangedMessageCommand=function(s) s:playcommand("TargetVisible") end,
		CourseRowChangedMessageCommand=function(s, p)
			categoryFocused = (p ~= nil and p.Category) and true or false
			TARGET_CATEGORY_FOCUSED = categoryFocused
			s:playcommand("TargetVisible")
			s:queuecommand("Set")
		end,
		TargetVisibleCommand=function(s)
			s:visible(true)
	end,
	};
	detail[#detail].SelectionLayoutChangedMessageCommand=function(s,p) SharedPaneLayout(s,p,pn,"OpenPanes1",107,153,7) end
	NoPane[#NoPane].SelectionLayoutChangedMessageCommand=function(s,p) SharedPaneLayout(s,p,pn,"ClosePanes",73,167,10) end
	score[#score].SelectionSongViewMessageCommand = function(s, p) RestoreSongPane(s, p, pn, "OpenPanes3") end
	detail[#detail].SelectionSongViewMessageCommand = function(s, p) RestoreSongPane(s, p, pn, "OpenPanes1") end
	NoPane[#NoPane].SelectionSongViewMessageCommand = function(s, p) RestoreSongPane(s, p, pn, "ClosePanes") end
end

return Def.ActorFrame{
	OffCommand=function(s) s:finishtweening() end,
	detail;
	score;
	NoPane;
}
