-- Another の commify() は現Themeに存在しないため、同等の桁区切り処理を
-- このファイル内に用意する(1234567 -> 1,234,567)。
local function CourseCommify(n)
	local s = tostring(math.floor(tonumber(n) or 0))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	out = out:gsub("^,", "")
	return out
end

local pn = ...

-- ---- 行の配置(本家 DDR A3 の固定位置。2026-10-30)-----------------
-- IMPORTANT: ScreenSelectMusic overlay/Difficulty/default.lua と同じ値にすること。
-- コースには EDIT が無いので、行間は常に ROW_PITCH(本家の 5 行)。
-- SP/DPともBEGINNERのないコースは1行詰める。空欄表示は従来のSP/DP構成を使う。
local ROW_Y0       = -80   -- 1 行目の y
local ROW_PITCH    = 38    -- 行間(本家)
local CURSOR_TWEEN = 0.12  -- カーソルの移動秒数(ターゲットスコア欄と同じ)
local DiffList = Def.ActorFrame{};

-- ---- グレード小画像(コース/段位の難易度パネル)------------------
-- IMPORTANT: **選曲画面と同じ値にすること。**
--   BGAnimations/ScreenSelectMusic overlay/Difficulty/default.lua の
--   GRADE_ZOOM / GRADE_X / GRADE_Y と 1 対 1 で対応する。
-- 以前ここは zoom 1.1 / x 8(Legacy 由来)で、選曲画面の 1.57 倍の大きさだった。
-- そのため AAA + フルコンボリングのときにグレードがリングへ 4.35px 食い込んでいた
-- (2026-09-06 ユーザー指摘)。同じ値に揃えて 4.65px の間隔になり、
-- 選曲画面(5.00px)とほぼ同じ見え方になる。
-- FC リングの位置と大きさ(x24 / y2 / zoom 0.66)は元から選曲画面の
-- FC バッジ(x24 / zoom 0.25)とほぼ一致しているので触らない。
local GRADE_ZOOM_X = 0.94
local GRADE_ZOOM_Y = 0.90
local GRADE_X    = 4.5
local GRADE_Y    = 0.25
local renderTrails=nil
local function GetTrailForDiff(course, st, diff)
    if renderTrails then return renderTrails[diff] end
    if type(CourseDisplayTrails) == "function" then
        return CourseDisplayTrails(course, st)[diff]
    end
    -- DAN_MODE : 段位はコース難易度が CHALLENGE 固定で、
    -- 本家 A3 と同じくパネルには CHALLENGE 行だけを出す。
    -- 実際に遊ぶ譜面は EXPERT などなので、行の中身は難易度から引き直さず
    -- 「いま選ばれている Trail」から取る。
    if IsDanCourse() then
        if diff ~= "Difficulty_Challenge" then return nil end
        return GAMESTATE:GetCurrentTrail(pn)
    end

    for t in ivalues((type(CourseAllTrails) == "function" and CourseAllTrails(course) or {})) do
        if t:GetDifficulty() == diff and t:GetStepsType() == st then
            return t
        end
    end
    return nil
end

-- CATEGORY : カテゴリにカーソルがある間は「コースなし」として扱い、
-- 選曲画面と同じく各難易度を数値空欄で出す(2026-09-18 ユーザー指定)。
-- GAMESTATE には直前のコースが残るので、ここで nil に倒さないと前のコースの
-- レベル・スコア・グレードがそのまま残る(ターゲットスコア枠と同じ事情)。
local CategoryFocused = false
local function CurCourse()
  if CategoryFocused then return nil end
  return GAMESTATE:GetCurrentCourse()
end
-- DOUBLE には BEGINNER が無いので、空欄表示のときも行ごと出さない
local function IsDoubleStyle()
  local ok, st = pcall(function() return GAMESTATE:GetCurrentStyle():GetStepsType() end)
  return ok and type(st) == "string" and st:lower():find("double") ~= nil
end
local function BlankDiffVisible(diff)
  if COURSE_OPEN_DAN then return diff == "Difficulty_Challenge" end
  if diff == "Difficulty_Beginner" and IsDoubleStyle() then return false end
  return true
end
-- BEGINNERの有無で揃える(SP/DP共通)。
local function RowShift()
  local course = CurCourse()
  if not course then return IsDoubleStyle() and 1 or 0 end
  if course then
    local ok, st = pcall(function() return GAMESTATE:GetCurrentStyle():GetStepsType() end)
    if ok and st and GetTrailForDiff(course, st, "Difficulty_Beginner") then return 0 end
  end
  return 1
end
local function RowY(diff)
  return ROW_Y0 + (Difficulty:Reverse()[diff] - RowShift()) * ROW_PITCH
end
-- カーソルの移動(出したばかりのときは置くだけ)
local function MoveCursor(s, y, wasVisible)
  if not wasVisible then s:y(y) return end
  s:stoptweening():linear(CURSOR_TWEEN):y(y)
end

local function DrawDiffListItem(diff)
	local DifficultyListItem = Def.ActorFrame{ 
		InitCommand=function(s) s:xy(pn==PLAYER_1 and -3 or 3,ROW_Y0 + Difficulty:Reverse()[diff] * ROW_PITCH) end,
		SetCommand=function(self)
    local st = GAMESTATE:GetCurrentStyle():GetStepsType()
    local course = CurCourse()
    self:y(RowY(diff))

    if CategoryFocused then
        -- カテゴリの上では全難易度を数値空欄で出す(DOUBLE の BEGINNER は除く)
        self:visible(BlankDiffVisible(diff))
    else
        -- 段位の出し分けも含め GetTrailForDiff に判定を一本化する
        self:visible(course ~= nil and GetTrailForDiff(course, st, diff) ~= nil)
    end
end;
		Def.BitmapText{
			Font="_dispatrox 32px",
			InitCommand=function(self)
				self:halign(pn=='pnNumber_P2' and 1 or 0):draworder(99):diffuse(Color.White):zoomx(0.5):zoomy(0.6):maxwidth(150)
				self:x(-119)
				self:settext(THEME:GetString("CustomDifficulty",ToEnumShortString(diff)))
			end;
		};
		Def.ActorFrame{
			InitCommand=function(s) s:x(pn==pn_2 and 26 or -26) end,
			Def.Quad{
				InitCommand=function(s) s:setsize(26,25):diffuse(CustomDifficultyToColor(diff)) end,
			};
		};
		Def.BitmapText{
			Font="_impact 32px",
			Name="Meter";
			InitCommand=function(s) s:draworder(99):strokecolor(Color.Black):zoom(0.75):x(-26) end,
			SetCommand=function(self)
				self:settext("")
				local st = GAMESTATE:GetCurrentStyle():GetStepsType()
				local course = CurCourse()
				if course then
					local trail = GetTrailForDiff(course, st, diff)
					if trail then self:settext(CourseTrailMaxMeter(trail)) end
				end
			end;
		};
		Def.BitmapText{
      Font="_geo 957 Bold",
      Name="Score";
      InitCommand=function(s) s:draworder(5):diffuse(Color.White):xy(80,-1):zoom(1.1):halign(1):maxwidth(80) end,
      SetCommand=function(self) 
		self:settext("")
		local st = GAMESTATE:GetCurrentStyle():GetStepsType()
		local course = CurCourse()

		if course then
			local trail = GetTrailForDiff(course, st, diff)
			if trail then
				local profile
				if PROFILEMAN:IsPersistentProfile(pn) then
					profile = PROFILEMAN:GetProfile(pn)
				else
					profile = PROFILEMAN:GetMachineProfile()
				end

			local scorelist = profile:GetHighScoreList(course, trail)
			local scores = scorelist:GetHighScores()
				if scores[1] then
					local topscore = scores[1]:GetScore()
					if topscore > 0 then
						self:settext(CourseCommify(topscore))
					end
				end
			end
		end
	end;
    };
	Def.ActorFrame{
		InitCommand=function(s) s:x(90) end,
		-- フルコンボリング。
		-- IMPORTANT: y は **0**(選曲画面の FC バッジと同じ)。
		-- 以前は Legacy 由来の y=2 で、画面上の縦中心が +1.65 になり、
		-- スコア文字(-1.00)やグレード(-0.46)より **約 2px 下に落ちていた**
		-- (2026-09-06 ユーザー指摘)。y=0 で中心 -0.34 になり一列に並ぶ。
		-- x=24 / zoom=0.66 は選曲画面の FC バッジ(x=24 / zoom=0.25)と
		-- 見かけの大きさ・位置がほぼ一致するので触らない。
		Def.Sprite{
    InitCommand=function(s) s:xy(28,0) end,
    SetCommand=function(self)
        local st = GAMESTATE:GetCurrentStyle():GetStepsType()
        local course = CurCourse()
        -- 現Themeには MachineOrProfile() が無いため同等処理を展開
        local profile = PROFILEMAN:IsPersistentProfile(pn) and PROFILEMAN:GetProfile(pn) or PROFILEMAN:GetMachineProfile()

        if course then
            local trail = GetTrailForDiff(course, st, diff)

            if trail then
                local scorelist = profile:GetHighScoreList(course, trail)
                local scores = scorelist:GetHighScores()

                if scores[1] then
                    local topscore = scores[1]

                    -- IMPORTANT: NG(HoldNoteScore_LetGo / MissedHold)もミス扱い。
                    -- 本家は N.G. でコンボが切れ、フルコンボ判定からも外れる(→ docs/score.md)。
                    local misses = topscore:GetTapNoteScore("TapNoteScore_Miss")
                        + topscore:GetTapNoteScore("TapNoteScore_CheckpointMiss")
                        + topscore:GetTapNoteScore("TapNoteScore_HitMine")
                        + topscore:GetTapNoteScore("TapNoteScore_W5")
                        + topscore:GetHoldNoteScore("HoldNoteScore_LetGo")
                        + topscore:GetHoldNoteScore("HoldNoteScore_MissedHold")
                        + ((type(AssistFCPenalty) == "function") and AssistFCPenalty(topscore, trail) or 0)

                    local goods = topscore:GetTapNoteScore("TapNoteScore_W4")
                    local greats = topscore:GetTapNoteScore("TapNoteScore_W3")
                    local perfects = topscore:GetTapNoteScore("TapNoteScore_W2")
                    local marvelous = topscore:GetTapNoteScore("TapNoteScore_W1")

                    if misses == 0 and topscore:GetScore() > 0 and (marvelous+perfects) > 0 then
                        if (greats+perfects) == 0 then
                            self:Load(THEME:GetPathG("","ScreenSelectMusic/MarvelousFullCombo_ring"))
                        elseif greats == 0 then
                            self:Load(THEME:GetPathG("","ScreenSelectMusic/PerfectFullCombo_ring"))
                        elseif (misses+goods) == 0 then
                            self:Load(THEME:GetPathG("","ScreenSelectMusic/GreatFullCombo_ring"))
                        elseif misses == 0 then
                            self:Load(THEME:GetPathG("","ScreenSelectMusic/GoodFullCombo_ring"))
                        end

                        self:visible(true):zoom(0.66):spin():effectmagnitude(0,0,170)
                    else
                        self:visible(false)
                    end
                else
                    self:visible(false)
                end
            else
                self:visible(false)
            end
        else
            self:visible(false)
        end
    end;
};
      -- IMPORTANT: 選曲画面と同じ Def.Sprite + Load にする。
      -- 以前は Def.Quad + LoadBackground(Legacy 由来)だったが、LoadBackground は
      -- 背景用のテクスチャ設定(フィルタ等)が当たるため、同じ画像でも見え方が
      -- 選曲画面と揃わない可能性がある。
      Def.Sprite{
    Name="Grade",
    InitCommand=function(s) s:draworder(5):visible(false):zoomx(GRADE_ZOOM_X):zoomy(GRADE_ZOOM_Y):x(GRADE_X):y(GRADE_Y) end,
    SetCommand=function(self)
        local st = GAMESTATE:GetCurrentStyle():GetStepsType()
        local course = CurCourse()

        if course then
            local trail = GetTrailForDiff(course, st, diff)

            if trail then
                local profile
                if PROFILEMAN:IsPersistentProfile(pn) then
                    profile = PROFILEMAN:GetProfile(pn)
                else
                    profile = PROFILEMAN:GetMachineProfile()
                end

                local scorelist = profile:GetHighScoreList(course, trail)
                local scores = scorelist:GetHighScores()

                if scores[1] then
                    local top = scores[1]
                    local grade = top:GetGrade()

                    if top:GetScore() > 1 then
                        -- IMPORTANT: **段は DDR スコアから決める。**
                        -- HighScore:GetGrade() はエンジンの「パーセント DP」
                        -- (= EX SCORE / (3 x 総ノーツ数)。[ScoreKeeperNormal] の
                        -- PercentScoreWeight から出る)を [Grade] GradePercentTier* に
                        -- 当てたもので、**DDR A3 のスコア基準とは尺度が違う**。
                        -- 例: M105 P15 G3 OK51 / 全 174 → DDR スコア 992,920 は AAA だが、
                        -- パーセント DP は 501/522 = 0.9598 で AA+ になる。
                        -- 選曲画面・リザルト・トータルリザルトはすべてスコア基準なので、
                        -- ここだけ食い違っていた(2026-09-06 修正)。→ docs/score.md
                        -- GetPathG("ScreenSelectMusic/Grade","Failed") は
                        -- "ScreenSelectMusic/Grade Failed" と同じファイルに解決する。
                        local tierStr = ToEnumShortString(
                            GetDDRA3TierString(top:GetScore(), grade == 'Grade_Failed'))
                        self:Load(THEME:GetPathG("ScreenSelectMusic/Grade", tierStr))

                        self:visible(true)
                    else
                        self:visible(false)
                    end
                else
                    self:visible(false)
                end
            else
                self:visible(false)
            end
        else
            self:visible(false)
        end
    end;
};
    };
	};
	return DifficultyListItem
end

local difficulties = {"Difficulty_Beginner", "Difficulty_Easy", "Difficulty_Medium", "Difficulty_Hard", "Difficulty_Challenge"}


DiffList.SetCommand=function()
    renderTrails=nil
    local course=CurCourse()
    local style=GAMESTATE:GetCurrentStyle()
    if type(CourseDisplayTrails)=="function" and course and style then
        renderTrails=CourseDisplayTrails(course,style:GetStepsType())
    end
end

for diff in ivalues(difficulties) do
	DiffList[#DiffList+1] = DrawDiffListItem(diff)
end
-- Last child runs after every row: never carry native Trail pointers to a later pass.
DiffList[#DiffList+1]=Def.Actor{SetCommand=function() renderTrails=nil end}



return Def.ActorFrame{
	["CurrentTrail" .. ToEnumShortString(pn) .. "ChangedMessageCommand"]=function(s) s:finishtweening():queuecommand("Set") end,
	-- COURSE_MODE : 入場アニメーションは出さない。
	-- コース/段位の画面は画面遷移ではなく並び替えの延長として見せているため、
	-- ターゲットスコアのパネルと同じく即座に出す
	-- (元は 0.4 秒待ってから 3 段階でフェードインしていた)。
	Def.Sprite{
		Texture=THEME:GetPathB("ScreenSelectMusic","overlay/Difficulty/"..Model().."frame"),
		InitCommand=function(s) s:xy(pn==PLAYER_1 and 36 or -36,-17):rotationy(pn==PLAYER_1 and 0 or 180) end,
		OnCommand=function(s) s:diffusealpha(1) end,
	};
	Def.Sprite{
		Texture=THEME:GetPathB("ScreenSelectMusic","overlay/Difficulty/"..Model()..Language().."text"),
		InitCommand=function(s) s:xy(20,-112) end,
		OnCommand=function(s) s:diffusealpha(1) end,
	};
	-- 難易度の一覧。カテゴリにカーソルがある間は各難易度を数値空欄で出す
	-- (枠と「DIFFICULTY 〜で変更」の見出しは選曲画面と同じく出したまま)。
    DiffList..{
		OnCommand=function(s) s:diffusealpha(1) end,
		-- CATEGORY : 隠さず「空欄の一覧」にする(選曲画面と同じ表示。2026-09-18)。
		-- IMPORTANT: CategoryFocused はファイル外側の local なので InitCommand で戻す。
		InitCommand=function(s) CategoryFocused = false s:x(pn==PLAYER_1 and 0 or -14) end,
		CourseRowChangedMessageCommand=function(s, p)
			CategoryFocused = (p ~= nil and p.Category) and true or false
			s:visible(true)
			s:playcommand("Set")
		end,
    };
	Def.Sprite{
    Texture=THEME:GetPathB("ScreenSelectMusic","overlay/Difficulty/"..Model().."line"),
    InitCommand=function(s) s:x(pn==PLAYER_1 and 0 or -9)
		s:setsize(246,25):diffusealpha(0)
		s:diffuseshift():effectcolor1(color("1,1,1,0.7")):effectcolor2(color("1,1,1,0.2")):effectperiod(0.8):visible(false)
	end,
	OnCommand=function(s) s:diffusealpha(0.7) end,
	-- カーソル帯は消すだけにする。復帰は下の CurrentTrail*Changed に任せる
	-- (そのコースに Trail が無ければ出してはいけないため、ここでは出さない)。
	CourseRowChangedMessageCommand=function(s, p) if p and p.Category then s:playcommand("CategoryCursor") end end,
	CourseCategoryDiffChangedMessageCommand=function(s, p)
		if p and p.Player == pn and CategoryFocused then s:playcommand("CategoryCursor") end
	end,
	-- カテゴリの上では、覚えている難易度(_CourseWheel.lua の COURSE_PREF_DIFF)にカーソルを出す(2026-10-04)
	CategoryCursorCommand=function(s)
		local diff = COURSE_PREF_DIFF and COURSE_PREF_DIFF[pn]
		if diff == nil then
			pcall(function() local tr = GAMESTATE:GetCurrentTrail(pn)
				if tr then diff = CourseTrailDisplayDifficulty(tr) end end)
		end
		if diff == nil then diff = "Difficulty_Medium" end
		if diff == "Difficulty_Beginner" and IsDoubleStyle() then diff = "Difficulty_Easy" end
		if COURSE_OPEN_DAN or IsDanCourse() then s:visible(false) return end
		local wasVisible = s:GetVisible()
		s:visible(true)
		MoveCursor(s, RowY(diff), wasVisible)
	end,
	["CurrentTrail" .. ToEnumShortString(pn) .. "ChangedMessageCommand"]=function(s)
		local song=GAMESTATE:GetCurrentCourse()
		if song then
			local wasVisible = s:GetVisible()
			s:visible(true)
			local steps = GAMESTATE:GetCurrentTrail(pn)
			if steps then
				local diff = steps:GetDifficulty();
				if type(CourseTrailDisplayDifficulty) == "function" then diff = CourseTrailDisplayDifficulty(steps) end
				-- DAN_MODE : 段位は CHALLENGE 行しか出さないので、
				-- 実際に遊ぶ譜面難易度(Medium 等)ではなくその行にカーソルを合わせる。
				if IsDanCourse() then diff = "Difficulty_Challenge" end
				local st=GAMESTATE:GetCurrentStyle():GetStepsType();
				MoveCursor(s, RowY(diff), wasVisible)
			else
				s:visible(false)
			end;
		end;
    end,
	};
}
