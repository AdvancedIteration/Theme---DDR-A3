-- 選曲 ⇔ 新レベルソートの切り替え(並び替え扱い)のときは入場アニメーションを出さない(2026-10-07。→ Scripts/07 LevelSortAll.lua)
local function QuickEntry() return type(SelectQuickEntry) == "function" and SelectQuickEntry() end
local pn = ...

-- ---- 行の配置(本家 DDR A3 の固定位置。2026-10-30)-----------------
-- 値はこのファイル内の座標(親が zoom 0.667 なので 1080p で 1.5 倍)。
-- 本家のスクリーンショットから実測: 1 行目 -80、行間 38(EDIT なしの 5 行)。
-- DP は BEGINNER が無いので全体を 1 行上げる(BASIC が 1 行目)。
-- 並ぶ行が 6 行になるとき(SP で EDIT がある曲)だけ行間を詰める。
-- IMPORTANT: ScreenSelectCourse overlay/diff.lua と同じ値にすること。
local ROW_Y0         = -80   -- 1 行目の y
local ROW_PITCH      = 38    -- 通常の行間(本家)
local ROW_PITCH_EDIT = 31    -- 6 行並ぶときの行間(従来の詰めた配置)
local CURSOR_TWEEN   = 0.12  -- カーソルの移動秒数(ターゲットスコア欄と同じ)

-- 曲にカーソルが無いときも難易度パネルを出すか(本家準拠。2026-09-18 ユーザー指定)
local SHOW_DIFF_WITHOUT_SONG = true
-- DOUBLE には BEGINNER の譜面が無いので、曲が無いときの一覧からも外す
-- (2026-09-18 ユーザー指定)。曲がある間は譜面の有無で自動的に消える。
local function IsDoubleStyle()
  local ok, st = pcall(function() return GAMESTATE:GetCurrentStyle():GetStepsType() end)
  return ok and type(st) == "string" and st:lower():find("double") ~= nil
end
-- 曲が無いときに出す難易度か
local function BlankDiffVisible(diff)
  if not SHOW_DIFF_WITHOUT_SONG then return false end
  if diff == "Difficulty_Edit" then return false end
  if diff == "Difficulty_Beginner" and IsDoubleStyle() then return false end
  return true
end
-- 今の行間と、上へずらす行数(DP で BEGINNER 譜面が無いとき 1)
local function RowLayout()
  local double = IsDoubleStyle()
  local song = GAMESTATE:GetCurrentSong()
  local hasBeg, hasEdit = false, false
  if song then
    local ok, st = pcall(function() return GAMESTATE:GetCurrentStyle():GetStepsType() end)
    if ok and st then
      hasBeg = song:HasStepsTypeAndDifficulty(st, "Difficulty_Beginner")
      hasEdit = song:HasStepsTypeAndDifficulty(st, "Difficulty_Edit")
    end
  end
  local shift = (double and not hasBeg) and 1 or 0
  local rows = 5 - shift + (hasEdit and 1 or 0)
  return (rows > 5) and ROW_PITCH_EDIT or ROW_PITCH, shift
end
local function RowY(diff)
  if type(PickupActive)=="function" and PickupActive() then
    local song=GAMESTATE:GetCurrentSong()
    if song then
      for i,steps in ipairs(PickupSteps(song,pn)) do
        if steps:GetDifficulty()==diff then return ROW_Y0+(i-1)*ROW_PITCH end
      end
    end
  end
  local pitch, shift = RowLayout()
  return ROW_Y0 + (Difficulty:Reverse()[diff] - shift) * pitch
end
-- カーソルの移動。出したばかり / 入場の演出中は移動させず置く
-- (入場の diffusealpha の待ち行列を stoptweening で消さないため)。
local cursorEntering = false
local function MoveCursor(s, y, wasVisible)
  if cursorEntering or not wasVisible then s:y(y) return end
  s:stoptweening():linear(CURSOR_TWEEN):y(y)
end
local DiffList = Def.ActorFrame{Name="DifficultyRows"..ToEnumShortString(pn)};

-- ---- グレード小画像(選曲画面の難易度パネル)------------------
-- Reference ink bounds relative to 38-unit row pitch: grade ~20.6x13.5, ring ~13.5x14.3.
local GRADE_ZOOM_X = 0.94
local GRADE_ZOOM_Y = 0.90
local GRADE_X = 4.5
local GRADE_Y = 0.25
local FC_RING_ZOOM = 0.30
local FC_RING_X = 28
local FC_RING_Y = 0


local function GetDDRA3TierString(score, is_failed)
	if is_failed then
		return "Failed"
	end
	if not score then
		return "Tier16"
	end

	if score >= 990000 then
		return "Tier01"
	elseif score >= 950000 then
		return "Tier03"
	elseif score >= 900000 then
		return "Tier04"
	elseif score >= 890000 then
		return "Tier05"
	elseif score >= 850000 then
		return "Tier06"
	elseif score >= 800000 then
		return "Tier07"
	elseif score >= 790000 then
		return "Tier08"
	elseif score >= 750000 then
		return "Tier09"
	elseif score >= 700000 then
		return "Tier10"
	elseif score >= 690000 then
		return "Tier11"
	elseif score >= 650000 then
		return "Tier12"
	elseif score >= 600000 then
		return "Tier13"
	elseif score >= 590000 then
		return "Tier14"
	elseif score >= 550000 then
		return "Tier15"
	else
		return "Tier16"
	end
end

local function DrawDiffListItem(diff)
  local DifficultyListItem = Def.ActorFrame{
    Name="DifficultyRow"..ToEnumShortString(diff),
    InitCommand=function(s)
      s:xy(pn==PLAYER_1 and -3 or 3,ROW_Y0 + Difficulty:Reverse()[diff] * ROW_PITCH)
    end,
    SetCommand=function(self)
      local st=GAMESTATE:GetCurrentStyle():GetStepsType()
      local song=GAMESTATE:GetCurrentSong()
      self:y(RowY(diff))
      if song and type(PickupActive)=="function" and PickupActive() then
        local steps=song:GetOneSteps(st,diff)
        if not steps or not PickupAllows(song,steps,pn) then self:visible(false);return end
      end
      if song then
        if song:HasStepsTypeAndDifficulty( st, diff ) then
          local steps = song:GetOneSteps( st, diff )
          self:visible(true)
        else
            self:visible(false)
        end
      else
        -- 曲にカーソルが無いとき(フォルダ / カテゴリ)も本家と同じく
        -- 各難易度を数値空欄で出す(2026-09-18 ユーザー指定)。EDIT は出さない。
        -- 数値・スコア・グレード・FC は子の SetCommand が曲なしで空にするので触らない。
        -- EDIT は出さない。DOUBLE では BEGINNER も出さない(譜面が無いため)。
        self:visible(BlankDiffVisible(diff))
      end;
    end;
    Def.BitmapText{
      Font="_dispatrox 32px",
      Name="DiffLabel";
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
      Def.BitmapText{
        Font="_impact 32px",
        Name="Meter";
        InitCommand=function(s) s:draworder(99):strokecolor(Color.Black):zoom(0.75) end,
        SetCommand=function(self)
          self:settext("")
          local st=GAMESTATE:GetCurrentStyle():GetStepsType()
          local song=GAMESTATE:GetCurrentSong()
          if song then
            if song:HasStepsTypeAndDifficulty( st, diff ) then
              local steps = song:GetOneSteps( st, diff )
              self:settext( ((type(LevelConvertMeter)=="function") and LevelConvertMeter(steps, song) or steps:GetMeter()) )
            end
          end;
        end;
      };
    };
    Def.BitmapText{
      Font="_geo 957 Bold",
      Name="Score";
      InitCommand=function(s) s:draworder(5):diffuse(Color.White):xy(80,-1):zoom(1.1):halign(1):maxwidth(80) end,
      SetCommand=function(self)
        self:settext("")

        local st=GAMESTATE:GetCurrentStyle():GetStepsType()
        local song=GAMESTATE:GetCurrentSong()
        if song then
          if song:HasStepsTypeAndDifficulty(st,diff) then
            local steps = song:GetOneSteps(st,diff)

            local profile
            if PROFILEMAN:IsPersistentProfile(pn) then
              profile = PROFILEMAN:GetProfile(pn)
            else
              profile = DDRCompatPersonalScoreProfile(pn)
            end;
            if profile then
              local scorelist = profile:GetHighScoreList(song,steps)
              if scorelist then
                local scores = scorelist:GetHighScores()
                if scores and #scores > 0 then
                  if #scores > 1 then table.sort(scores, function(a, b) return a:GetScore() > b:GetScore() end) end
                  local topscore = scores[1]:GetScore()
                  self:diffusealpha(1)
                  if topscore ~= 0 then
                    self:settext(commify(topscore))
                  end;
                end;
              end;
            end;
          end;
        end;
      end;
    };
    Def.ActorFrame{
      InitCommand=function(s) s:x(90) end,
      LoadActor(THEME:GetPathG("Player","Badge FullCombo"))..{
        InitCommand=function(s) s:shadowlength(1):zoom(0):draworder(5):xy(FC_RING_X,FC_RING_Y):diffusealpha(0.8) end,
        SetCommand=function(self)
          local st=GAMESTATE:GetCurrentStyle():GetStepsType();
          local song=GAMESTATE:GetCurrentSong();
          if song then
            if song:HasStepsTypeAndDifficulty(st,diff) then
              local steps = song:GetOneSteps( st, diff );
              local profile
              if PROFILEMAN:IsPersistentProfile(pn) then
                profile = PROFILEMAN:GetProfile(pn);
              else
                profile = DDRCompatPersonalScoreProfile(pn);
              end;
              if profile then
                local scorelist = profile:GetHighScoreList(song,steps);
                if scorelist then
                  local scores = scorelist:GetHighScores();
                  if scores and #scores > 0 then
                    if #scores > 1 then table.sort(scores, function(a, b) return a:GetScore() > b:GetScore() end) end
                    local topscore = scores[1];
                    -- IMPORTANT: NG(LetGo / MissedHold)もミス扱い(→ docs/score.md)。
                    -- SHOCK : 踏んだショックアローもミス扱いにする(本家準拠)。→ docs/score.md
                    local misses = topscore:GetTapNoteScore("TapNoteScore_Miss")+topscore:GetTapNoteScore("TapNoteScore_CheckpointMiss")+topscore:GetTapNoteScore("TapNoteScore_HitMine")
                        +topscore:GetHoldNoteScore("HoldNoteScore_LetGo")+topscore:GetHoldNoteScore("HoldNoteScore_MissedHold")
                        +((type(AssistFCPenalty) == "function") and AssistFCPenalty(topscore, steps) or 0)
                    local boos = topscore:GetTapNoteScore("TapNoteScore_W5")
                    local goods = topscore:GetTapNoteScore("TapNoteScore_W4")
                    local greats = topscore:GetTapNoteScore("TapNoteScore_W3")
                    local perfects = topscore:GetTapNoteScore("TapNoteScore_W2")
                    local marvelous = topscore:GetTapNoteScore("TapNoteScore_W1")
     
                    if (misses+boos) == 0 and scores[1]:GetScore() > 0 and (marvelous+perfects)>0 and topscore:GetGrade() ~= "Grade_Failed" then
                      if (greats+perfects) == 0 then
                        self:diffuse(GameColor.Judgment["JudgmentLine_W1"]);
                        self:glowblink();
                        self:effectperiod(0.20);
                      elseif greats == 0 then
                        self:diffuse(GameColor.Judgment["JudgmentLine_W2"]);
                        self:glowshift();
                      elseif (misses+boos+goods) == 0 then
                        self:diffuse(GameColor.Judgment["JudgmentLine_W3"]);
                        self:stopeffect();
                      elseif (misses+boos) == 0 then
                        self:diffuse(GameColor.Judgment["JudgmentLine_W4"]);
                        self:stopeffect();
                      end;
                      self:visible(true)
                      self:zoom(FC_RING_ZOOM);
                    else
                      self:visible(false)
                    end;
                  else
                    self:visible(false)
                  end;
                else
                  self:visible(false)
                end;
              else
                self:visible(false)
              end;
            else
              self:visible(false)
            end;
          else
            self:visible(false)
          end;
        end
      };
      Def.Sprite{
        Name="Grade";
        InitCommand=function(s) s:draworder(5):visible(false):zoomx(GRADE_ZOOM_X):zoomy(GRADE_ZOOM_Y):x(GRADE_X):y(GRADE_Y) end,
        SetCommand=function(self)
          local st=GAMESTATE:GetCurrentStyle():GetStepsType();
          local song=GAMESTATE:GetCurrentSong();
          if song then
            if song:HasStepsTypeAndDifficulty(st,diff) then
              local steps = song:GetOneSteps(st, diff)
              local profile
              if PROFILEMAN:IsPersistentProfile(pn) then
                profile = PROFILEMAN:GetProfile(pn)
              else
                profile = DDRCompatPersonalScoreProfile(pn)
              end
              if profile then
                local scorelist = profile:GetHighScoreList(song,steps)
                if scorelist then
                  local scores = scorelist:GetHighScores()
                  if scores and #scores > 0 then
                    if #scores > 1 then table.sort(scores, function(a, b) return a:GetScore() > b:GetScore() end) end
                    local topscore = scores[1]:GetScore()
				local tierStr = "Tier14"
				-- FLARE の個人ゲージでクリアしても、エンジン側の保存 Grade が
				-- Failed のまま残る場合がある。成功記録がある譜面は選曲画面でも
				-- スコアからランクを算出する。失敗プレイには成功記録が作られない。
				local flareClear = (type(GetFlareClearRecord) == "function")
					and GetFlareClearRecord(pn, song:GetSongDir(), tostring(steps:GetDifficulty()))
				if scores[1]:GetGrade() == "Grade_Failed" and not flareClear then
                      tierStr = "Failed"
                    else
                      tierStr = GetDDRA3TierString(topscore, false)
                    end

                    if topscore > 1 then
                      self:Load(THEME:GetPathG("ScreenSelectMusic/Grade", tierStr));
                      self:visible(true)
                    else
                      self:visible(false)
                    end;
                  else
                    self:visible(false)
                  end;
                else
                  self:visible(false)
                end;
              else
                self:visible(false)
              end;
            else
              self:visible(false)
            end;
          else
            self:visible(false)
          end;
        end;
      };
    };
  };
  return DifficultyListItem
end

-- フォルダの上で難易度を変えたら CurrentSteps を空にする(false で従来)
local CLEAR_STEPS_ON_FOLDER_DIFF = true

local difficulties = {"Difficulty_Beginner", "Difficulty_Easy", "Difficulty_Medium", "Difficulty_Hard", "Difficulty_Challenge", "Difficulty_Edit"}

for diff in ivalues(difficulties) do
  DiffList[#DiffList+1] = DrawDiffListItem(diff)
end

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
  -- 曲が無い間は CurrentSteps が変わらないので Changed メッセージが来ない。
  -- PreferredDifficulty を見張って、変わったときだけ描き直す。
  -- IMPORTANT: SetUpdateFunction は ActorFrame のメソッド(→ CLAUDE.md)。
  InitCommand=function(s)
    local last
    s:SetUpdateFunction(function()
      if not SHOW_DIFF_WITHOUT_SONG then return end
      if GAMESTATE:GetCurrentSong() then last = nil return end
      local ok, d = pcall(function() return GAMESTATE:GetPreferredDifficulty(pn) end)
      if ok and d ~= last then
        local cs = "nil"
        pcall(function() local st = GAMESTATE:GetCurrentSteps(pn) if st then cs = tostring(st:GetDifficulty()) end end)
        -- フォルダの上で難易度を変えても、直前の曲の譜面が CurrentSteps に残り、
        -- 曲に乗るとエンジンがそちらの難易度を選び直す(2026-10-04 ログで確定)。
        -- 食い違ったら CurrentSteps を空にして、曲に乗ったとき PreferredDifficulty で選ばせる。
        if CLEAR_STEPS_ON_FOLDER_DIFF and d ~= nil and cs ~= "nil" and cs ~= tostring(d) then
          pcall(function() GAMESTATE:SetCurrentSteps(pn, nil) end)
        end
        last = d s:playcommand("Set")
        -- ワイドバーのクリアランプもこの難易度で引き直す(SectionCollapsed NormalPart.lua)
        MESSAGEMAN:Broadcast("WideLampRefresh")
      end
    end)
  end,
  CurrentSongChangedMessageCommand=function(s) RequestFinalChart(s,true) end,
  ["CurrentSteps" .. ToEnumShortString(pn) .. "ChangedMessageCommand"]=function(s) RequestFinalChart(s,true) end,
  LevelSortFocusChangedMessageCommand=function(s)
    if s.chartRefreshPending then
      s.chartRefreshPending=nil
      s:queuecommand("Set")
    end
  end,
  Def.Sprite{
    Texture=Model().."frame",
    InitCommand=function(s) s:xy(pn==PLAYER_1 and 36 or -36,-17):rotationy(pn==PLAYER_1 and 0 or 180) end,
    OnCommand=function(s) if QuickEntry() then s:diffusealpha(1) return end s:diffusealpha(0):sleep(0.4):linear(0.05):diffusealpha(0.75):linear(0.1):diffusealpha(0.25):linear(0.1):diffusealpha(1) end,
  },
  Def.Sprite{
    Texture=Model() .. Language() .. "text",
    InitCommand=function(s) s:xy(20,-112) end,
    OnCommand=function(s) if QuickEntry() then s:diffusealpha(1) return end s:diffusealpha(0):sleep(0.4):linear(0.05):diffusealpha(0.75):linear(0.1):diffusealpha(0.25):linear(0.1):diffusealpha(1) end,
  },
  DiffList..{
    InitCommand=function(s) s:x(pn==PLAYER_1 and 0 or -14) end,
    OnCommand=function(s) if QuickEntry() then s:diffusealpha(1) return end s:diffusealpha(0):sleep(0.4):linear(0.05):diffusealpha(0.75):linear(0.1):diffusealpha(0.25):linear(0.1):diffusealpha(1) end,
  },
  LoadActor(Model().."line")..{
    InitCommand=function(s) s:x(pn==PLAYER_1 and 0 or -9)
      s:setsize(246,25):diffusealpha(0)
      s:diffuseshift():effectcolor1(color("1,1,1,0.7")):effectcolor2(color("1,1,1,0.2")):effectperiod(0.8):visible(false) 
    end,
    OnCommand=function(s)
      if QuickEntry() then cursorEntering = false s:diffusealpha(0.7) return end
      cursorEntering = true
      s:diffusealpha(0):sleep(0.8):diffusealpha(0.7):queuecommand("EntryDone")
    end,
    EntryDoneCommand=function(s) cursorEntering = false end,
    SetCommand=function(s)
      local wasVisible = s:GetVisible()
      local song=GAMESTATE:GetCurrentSong()
      if song and type(PickupActive)=="function" and PickupActive() then
        local selected=GAMESTATE:GetCurrentSteps(pn)
        if not selected or not PickupAllows(song,selected,pn) then s:visible(false);return end
      end
      if song then
        s:visible(true)
        local steps = GAMESTATE:GetCurrentSteps(pn)
        if steps then
          local diff = steps:GetDifficulty();
          MoveCursor(s, RowY(diff), wasVisible)
        end;
      elseif SHOW_DIFF_WITHOUT_SONG then
        -- 曲が無いときは GetCurrentSteps が nil なので、選択中の難易度は
        -- GAMESTATE の PreferredDifficulty を見る(ここを変えると戻ったときの難易度も変わる)。
        local okd, diff = pcall(function() return GAMESTATE:GetPreferredDifficulty(pn) end)
        -- DOUBLE で BEGINNER を選んだままだと、出していない行を指してしまうので
        -- 見た目だけ EASY に丸める(GAMESTATE は書き換えない)。
        if okd and diff == "Difficulty_Beginner" and IsDoubleStyle() then diff = "Difficulty_Easy" end
        if okd and diff and Difficulty:Reverse()[diff] then
          s:visible(true)
          MoveCursor(s, RowY(diff), wasVisible)
        else
          s:visible(false)
        end
      else
        s:visible(false)
      end;
    end,
  },
}
