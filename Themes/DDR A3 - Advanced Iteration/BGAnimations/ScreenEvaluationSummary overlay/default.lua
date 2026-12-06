-- Base from CyberiaStyle 7 by gl_yukt

-- ============================================================
-- ADJ_LAYOUT : レイアウト微調整用の数値。位置を変えたいときはここだけ触ればよい。
--              "ADJ_" で検索すると全ての調整箇所に辿り着ける。
-- ============================================================
-- 各ステージ行のY位置(マイナスで上へ)。曲バナー側とプレイヤースコア側の
-- 2系統に分かれているが、両方が同じ行に並んでいるため通常は同じ値にしておく。
local ADJ_ROW_Y_CENTER   = -40   -- ADJ_LAYOUT 中央(曲バナー・曲名)のY調整
local ADJ_ROW_Y_PLAYER   = -40   -- ADJ_LAYOUT 1P/2Pスコア欄のY調整
-- 1項目ごとの間隔。元の間隔(59px、7ステージ時のみ55px)にこの値を足す。
local ADJ_ROW_SPACING    = 10    -- ADJ_LAYOUT 行間を何px広げるか
-- 2P側のみの微調整
local ADJ_P2_GRADE_X     = -5    -- ADJ_LAYOUT 2Pグレード表示のX調整(マイナスで左へ)
local ADJ_P2_FULLCOMBO_X = 15    -- ADJ_LAYOUT 2PフルコンボリングのX調整(プラスで右へ)
-- 6 行以上(Extra / Encore まで遊んだ回)は 5 行ぶんの窓で見せてスクロールする(2026-10-05。本家どおり)
-- 5 行以下は従来どおり。SCROLL_ENABLE = false で 7 行を詰めて並べる従来の形に戻る
local SCROLL_ENABLE      = true
local VISIBLE_ROWS       = 5      -- 窓に入る行数
local SCROLL_ROW_PX      = 69     -- 1 行の間隔(5 行以下のときと同じ 59 + 10)
local SCROLL_TOP_Y       = -140   -- 窓の一番上の行の位置(画面中央から。5 行のときの 1 行目と同じ)
local SCROLL_FADE_ROWS   = 0.4    -- 窓の外へ何行ぶんかけて消えるか
local SCROLL_START       = 0.8    -- 入場演出が終わってから自動スクロールを始めるまで(秒)
local SCROLL_SEC_PER_ROW = 1.2    -- 自動スクロールの速さ(1 行あたりの秒数)
local SCROLL_STEP_SEC    = 0.2    -- 上下キー / PageUp・PageDown で 1 行動く秒数
local ENTRY_REVEAL_DELAY = 1 / 60 -- 子のOnによる初期状態設定後に行を公開
-- ============================================================

local st = GAMESTATE:GetCurrentStyle():GetStepsType();
local mStages = STATSMAN:GetStagesPlayed();
-- A result is named from its actual start, never from a future EXTRA grant.
function SessionReachedFinal()
    return type(DDRStageReachedFinal)=="function" and DDRStageReachedFinal() or false
end
local i = 0;

-- スクロール(6 行以上のときだけ)。行の位置は毎フレーム「基準 + scroll」で書く
local SCROLLING = SCROLL_ENABLE and mStages > VISIBLE_ROWS
local SCROLL_MAX = math.max(0, mStages - VISIBLE_ROWS)
local SCROLL_ROWS = {}            -- { actor, k(0 = 最古の行), adj }
local scrollPos, scrollTarget, scrollSpeed = 0, 0, 0
local function ScrollRegister(self, i, adj)
	if not SCROLLING then return false end
	SCROLL_ROWS[#SCROLL_ROWS + 1] = { self, mStages - i, adj }
	self:y(SCREEN_CENTER_Y + SCROLL_TOP_Y + (mStages - i) * SCROLL_ROW_PX + adj)
	return true
end

local DifficultyToFrame = {
	Difficulty_Beginner	= color("#1cd8ff"),
	Difficulty_Easy		= color("#ffaa19"),
	Difficulty_Medium	= color("#ff1e3c"),
	Difficulty_Hard		= color("#32eb19"),
	Difficulty_Challenge	= color("#eb1eff"),
	Difficulty_Edit 	= color("#afafaf"),
	Difficulty_None		= color("#000000"),
};

local t = Def.ActorFrame {};  

-- Center
for i = 1, mStages do
	local ssStats = STATSMAN:GetPlayedStageStats( i );
	t[#t+1] = Def.ActorFrame {
		-- On 前の描画で、子の初期サイズのジャケット等を見せない。
		InitCommand=cmd(Center;zoom,0.667;visible,false);
		OnCommand=function(s)
			s:stoptweening():visible(false):sleep(ENTRY_REVEAL_DELAY):queuecommand("RevealEntry")
			if i == mStages then Trace("[SummaryEntry] armed rows=" .. tostring(mStages)) end
		end;
		RevealEntryCommand=function(s)
			s:visible(true)
			if i == mStages then Trace("[SummaryEntry] revealed after child On") end
		end;
		BeginCommand=function(self)
			if ScrollRegister(self, i, ADJ_ROW_Y_CENTER + 40) then return end
			-- ADJ_LAYOUT 行間は ADJ_ROW_SPACING で調整する
			if mStages == 7 then
				self:addy(-150 + ((mStages - i) * (55 + ADJ_ROW_SPACING)));
			elseif mStages >= 8 then
				self:addy(((mStages - i) * (59 + ADJ_ROW_SPACING)));
			else
				self:addy(-100 + ((mStages - i) * (59 + ADJ_ROW_SPACING)));
			end;
			self:addy(ADJ_ROW_Y_CENTER);   -- ADJ_LAYOUT 中央行のY調整
		end;

		LoadActor( "BannerCenter" ) .. {
			InitCommand=cmd(y,10);
			OnCommand=function(self) 
				self:zoomy(0);
				self:sleep(0.25+(i-mStages)*-0.1);
				self:linear(0.2); 
				self:zoomy(1);
			end;
			OffCommand=cmd(diffusealpha,0);
		};
		
		-- banner line
		Def.Quad {
			InitCommand=function(self)
				self:xy(-173,9.5):diffuse(color("#000000")):setsize(50,50)
			end;
			OnCommand=function(self) 
				self:zoomy(0);
				self:sleep(0.25+(i-mStages)*-0.1);
				self:linear(0.2); 
				self:zoomy(1);
			end;
			OffCommand=cmd(linear,0.25;zoomy,0);						
		};
		
		-- banner
		Def.Banner {
			InitCommand=function(self) 
				local sssong = ssStats:GetPlayedSongs()[1];
				self:xy(-173,9.5):Load(GetJacketPath(sssong)):setsize(48,48) 
			end;
			OnCommand=function(self) 
				self:zoomy(0);
				self:sleep(0.25+(i-mStages)*-0.1);
				self:linear(0.2);
				self:zoomy(1);
			end;
			OffCommand=cmd(linear,0.25;zoomy,0);						
		};
		
		-- Title
		LoadFont("_arial black 28px")..{
			InitCommand=cmd(zoomx,0.7;maxwidth,463;diffuse,color("#ffffff"));
			BeginCommand=function(self)
				local sssong = ssStats:GetPlayedSongs()[1];
				local sssmaint = sssong:GetDisplayFullTitle();
				self:x(26);
				self:settext(GetSongName(sssong));
				self:y(0);
				self:addy(8);
			end;
			OnCommand=function(self) 
				self:zoomy(0);
				self:sleep(0.25+(i-mStages)*-0.1);
				self:linear(0.2); 
				self:zoomy(0.7);
			end;
			OffCommand=cmd(diffusealpha,0);	
		};
	};
end;

for pn in ivalues(PlayerNumber) do
	for i = 1, mStages do
		if GAMESTATE:IsPlayerEnabled(pn) == true then
			local sStats = STATSMAN:GetPlayedStageStats( i );
			local pStageStats = sStats:GetPlayerStageStats( pn );
			local function GetFullComboEffectColor(pStageStats)
  			  local r;
    
   			 if pStageStats:GetFailed() then return r; end;
   			 -- SHOCK : ショックアローを踏んでいたらフルコンボ扱いにしない(本家準拠)。→ docs/score.md
   			 if type(ShockHitInStageStats) == "function" and ShockHitInStageStats(pStageStats) then return r; end;
      			  if pStageStats:FullComboOfScore('TapNoteScore_W1') then r=color("#fefed0");
  			  elseif pStageStats:FullComboOfScore('TapNoteScore_W2') then r=color("#f8fd6d");
  			  elseif pStageStats:FullComboOfScore('TapNoteScore_W3') then r=color("#01e603");
  			  elseif pStageStats:FullComboOfScore('TapNoteScore_W4') then r=color("#10e0f1");
  			  end;
 		  	 return r;
			end;
			t[#t+1] = Def.ActorFrame {
				-- スクロールのalpha制御と独立して、Onまで行全体を隠す。
				InitCommand=cmd(player,pn;Center;zoom,0.667;visible,false);
				OnCommand=function(s)
					s:stoptweening():visible(false):sleep(ENTRY_REVEAL_DELAY):queuecommand("RevealEntry")
				end;
				RevealEntryCommand=function(s) s:visible(true) end;
				BeginCommand=function(self) 
					if ScrollRegister(self, i, ADJ_ROW_Y_PLAYER + 40) then return end
					-- ADJ_LAYOUT 行間は ADJ_ROW_SPACING で調整する
					if mStages == 7 then
						self:addy(-150 + ((mStages - i) * (55 + ADJ_ROW_SPACING)));
					else
						self:addy(-100 + ((mStages - i) * (59 + ADJ_ROW_SPACING)));
					end;
					self:addy(ADJ_ROW_Y_PLAYER);   -- ADJ_LAYOUT スコア欄のY調整
				end;
				OffCommand=function(self) 
					if pn == PLAYER_1 then
						self:linear(0.4); 
						self:addx(-SCREEN_WIDTH);
					else
						self:linear(0.4); 
						self:addx(SCREEN_WIDTH);
					end
				end;
				
				Def.Sprite{
					Texture=THEME:GetPathG("", "_shared/Style"),
					InitCommand=function(s) s:horizalign(right):x(pn==PLAYER_1 and -212 or 332):zoom(1):y(-31):pause():queuecommand("Set") end,
					OnCommand=function(s)
						s:zoomy(0);
						s:sleep(0.45+(i-mStages)*-0.1);
						s:linear(0.4); 
						s:zoomy(1);
					end,
					SetCommand=function(self)
						-- そのステージで実際にプレイした譜面の種別からアイコンを決める。
						-- GAMESTATE:GetCurrentStyle()は「結果画面時点のスタイル」を返すため、
						-- 選曲画面でSingle/Doubleを切り替えると全行が同じ表記になってしまう。
						local stepsType
						local ok = pcall(function()
							stepsType = pStageStats:GetPlayedSteps()[1]:GetStepsType()
						end)
						if not ok or not stepsType then
							local style = GAMESTATE:GetCurrentStyle()
							stepsType = style and style:GetStepsType() or "StepsType_Dance_Single"
						end
						if GAMESTATE:GetNumPlayersEnabled() == 2 then
							self:setstate(1);   -- VERSUS
						elseif stepsType == "StepsType_Dance_Double" then
							self:setstate(2);   -- DOUBLE
						else
							self:setstate(0);   -- SINGLE
						end;
					end;
				};

				-- Label
				LoadActor( "BannerCenter" ) .. {
					InitCommand=function(s) s:horizalign(right):setsize(250,45):fadeleft(0.3) end,
					OnCommand=function(self) 
						if pn == PLAYER_1 then
							self:x(-SCREEN_WIDTH);
							self:sleep(0.05+(i-mStages)*-0.1);
							self:linear(0.4); 
							self:x(-225);
							self:y(10);
							self:zoomy(1.37);
						else
							self:rotationy(180);
							self:x(SCREEN_WIDTH);
							self:sleep(0.05+(i-mStages)*-0.1);
							self:linear(0.4); 
							self:x(225);
							self:y(10);
							self:zoomy(1.37);
						end
					end;
				};
				
				-- difficulty
				LoadActor("label_color") .. {
					InitCommand=cmd(horizalign,right);
					BeginCommand=function(self)
						local p1ssstats = sStats:GetPlayerStageStats(pn);
						local diff1 = STATSMAN:GetPlayedStageStats(i):GetPlayerStageStats(pn):GetPlayedSteps();
						local p1ssstep = diff1[1]:GetDifficulty();
						local p1statediff = DifficultyToFrame[p1ssstep];
						if sStats then
							self:diffuse(p1statediff);
							self:visible(true);	
						else
							self:visible(false);
						end
						self:x(-146);
					end;
					OnCommand=function(self) 
						if pn == PLAYER_1 then
							self:x(-SCREEN_WIDTH);
							self:sleep(0.05+(i-mStages)*-0.1);
							self:linear(0.4); 
							self:x(-220);
							self:y(10);
							self:zoomy(1.37);
							self:zoomx(1.4);
						else
							self:rotationy(180);
							self:x(SCREEN_WIDTH);
							self:sleep(0.05+(i-mStages)*-0.1);
							self:linear(0.4); 
							self:x(220);
							self:y(10);
							self:zoomy(1.37);
							self:zoomx(1.4);
						end
					end;
				};

				-- fullcombo
				LoadActor(THEME:GetPathB("ScreenEvaluationSummary","overlay/FullCombo")) .. {
					InitCommand=cmd();
					BeginCommand=function(self)
						if pn == PLAYER_1 then
							self:x(-248);
						else
							self:x(300 + ADJ_P2_FULLCOMBO_X);   -- ADJ_LAYOUT 2PフルコンボリングX
						end
						self:y(18);
						local grade = pStageStats:GetGrade();
						-- SHOCK : ショックアローを踏んでいたらリングを出さない(本家準拠)。→ docs/score.md
						local shockHit = (type(ShockHitInStageStats) == "function") and ShockHitInStageStats(pStageStats) or false
						if grade ~= "Grade_Tier08" and not pStageStats:GetFailed() and not shockHit then
							if pStageStats:FullComboOfScore('TapNoteScore_W1') or pStageStats:FullComboOfScore('TapNoteScore_W2') or pStageStats:FullComboOfScore('TapNoteScore_W3') or pStageStats:FullComboOfScore('TapNoteScore_W4') then
								self:diffuse(GetFullComboEffectColor(pStageStats)); 
								self:visible(true);
							else
								self:visible(false);
							end
						else
							self:visible(false);
						end;
					end;
					OnCommand=function(self) 
						self:zoom(0);
						self:sleep(0.45+(i-mStages)*-0.1);
						self:linear(0.4); 
						self:zoom(0.4);
					end;
				};

				-- grade
				Def.Sprite {
					InitCommand=cmd(zoom,0.45;y,10);
					BeginCommand=function(self)
						local score = pStageStats:GetScore()
						local is_failed = pStageStats:GetFailed()
						local gradeStr = GetDDRA3TierString(score, is_failed)
						local tierStr = string.gsub(gradeStr, "Grade_", "")
						self:LoadBackground(THEME:GetPathG("Grade/Grade", tierStr))
						if pn == PLAYER_1 then
							self:addx(-290)
						else
							self:addx(270 + ADJ_P2_GRADE_X)   -- ADJ_LAYOUT 2PグレードX
						end
					end;
					OnCommand=function(self)
						self:zoomy(0);
						self:sleep(0.45+(i-mStages)*-0.1);
						self:linear(0.4); 
						self:zoomy(0.45);
					end;
				};
			
				-- stage
				LoadFont("_impact 32px")..{
					InitCommand=cmd(zoom,0.72;diffuse,color("#ffffff");strokecolor,color("#333333");maxwidth,160);
					BeginCommand=function(self)
						local stageText
                        local numberedNames = {"1st","2nd","3rd","4th","5th","6th"}
                        local playedRole=type(DDRStageHistoryRole)=="function" and DDRStageHistoryRole(i)
                        if playedRole and type(DDRStageText)=="function" then
                            stageText=DDRStageText(playedRole,mStages-i+1)
                        else
                            local n=mStages-i+1
                            stageText=(numberedNames[n] or (n.."th")).." STAGE"
                        end
						-- 適正レベル測定(LET'S CHECK YOUR LEVEL!)の行は、遊んだ順のステージ番号にする(2026-09-25 ユーザー指定。旧: 曲名の 2 行)。
						-- ゲストの救済ではこの行が最新(i == 1)に来るので上の規則だと FINAL STAGE になるが、
						-- 実際は途中で終わった回(例: 1st 失敗 → 2nd が測定)なので番号で出す。
						local lcylSong = nil
						pcall(function() lcylSong = sStats:GetPlayedSongs()[1] end)
						if lcylSong and type(IsLCYLMeasureSong) == "function" and IsLCYLMeasureSong(lcylSong) then
							local distFromOldest = mStages - i
							stageText = (numberedNames[distFromOldest+1] or ((distFromOldest+1).."th")) .. " STAGE"
						end

						if pn == PLAYER_1 then
							self:addx(-203-160);
							self:horizalign(left);
						else
							self:addx(203+24);
							self:horizalign(left);
						end
						self:addy(-12);
						self:settext(stageText);
					end;
					OnCommand=function(self) 
						if pn == PLAYER_1 then
							self:x(-SCREEN_WIDTH);
							self:sleep(0.05+(i-mStages)*-0.1);
							self:linear(0.4); 
							self:x(-310-160);
							self:y(0);
						else
							self:x(SCREEN_WIDTH);
							self:sleep(0.05+(i-mStages)*-0.1);
							self:linear(0.4); 
							self:x(310+24);
							self:y(0);
						end
					end;
				};
				
				-- Score
				Def.RollingNumbers {
					File=THEME:GetPathF("_itc avant garde pro","20px");
					InitCommand=cmd(Load,"RollingNumbersScore";zoom,1.2;diffusealpha,0;diffuse,color("#ffffff");strokecolor,color("#000000"));
					BeginCommand=function(self)
						local pss = sStats:GetPlayerStageStats(pn);
						-- そのステージで実際にプレイした譜面から直接ノーツ数を取る。
						-- 以前はファイル冒頭の st (結果画面時点のStepsType) を使って
						-- song:GetOneSteps() で譜面を引き直しており、選曲画面でSingle/Doubleを
						-- 切り替えると別譜面のノーツ数で割ってしまい桁違いのスコアになっていた。
						-- IMPORTANT: **プレー中に確定した pss:GetScore() をそのまま出す。**
						-- これは Other/_StatsEngine Modules.lua の AScoring が書いた
						-- 1,000,000 点換算の DDR スコアで、各ステージのリザルト画面
						-- (ScreenEvaluation decorations/frame/data)が出しているのと同じ値。
						-- ここで作り直すと式が二重管理になり、実際 2026-09-05 まで
						-- 四捨五入 + Mines を数えない総ノーツ数の別式になっていた。
						-- 取れなかったときだけ GetEvaScore で組み直す(式は AScoring と同一)。
						local score = pss:GetScore() or 0;
						if score <= 0 then
							local steps = pss:GetPlayedSteps()[1];
							local radar = steps:GetRadarValues(pn);
							score = GetEvaScore(GetTotalItems(radar), pss, pn);
						end
						self:targetnumber(score);
						if pn == PLAYER_1 then
							self:horizalign(right);
							self:x(-204-20);
						else
							self:horizalign(left);
							self:x(204+24);
						end
						self:y(8);
					end;
					OnCommand=function(self)
						if pn == PLAYER_1 then
							self:x(-SCREEN_WIDTH);
							self:sleep(0.05+(i-mStages)*-0.1);
							self:linear(0.4); 
							self:x(-310-20);
							self:y(23);
						else
							self:x(SCREEN_WIDTH);
							self:sleep(0.05+(i-mStages)*-0.1);
							self:linear(0.4); 
							self:x(310+24);
							self:y(23);
						end
					end;
				};
			};
		end;
	end;
end;

for _,pn in pairs(GAMESTATE:GetEnabledPlayers()) do
local isGuest = type(IsGuestPlayer) == "function" and IsGuestPlayer(pn)   -- GUEST : 名前の代わりに PLAYER 1 / 2
t[#t+1] = Def.ActorFrame{ 
		Def.Sprite{
			Texture=THEME:GetPathG("","_shared/"..Model().."player"),
			InitCommand=function(s) 
			s:xy(pn==PLAYER_1 and SCREEN_LEFT-60 or SCREEN_RIGHT+60,_screen.cy-181):zoom(0.667):rotationy(pn==PLAYER_1 and 0 or 180) end,
			OnCommand=function(s) s:linear(0.25):x(pn==PLAYER_1 and SCREEN_LEFT+52 or SCREEN_RIGHT-52) end,
			OffCommand=function(s) s:linear(0.25):addx(pn==PLAYER_1 and -300 or 300) end,
		};
		Def.BitmapText{
			Font="_dispatrox 32px",
			InitCommand=function(s) 
				s:xy(pn==PLAYER_1 and SCREEN_LEFT-8 or SCREEN_RIGHT+8,_screen.cy-180)
				s:horizalign(pn==PLAYER_1 and right or left)
					if PROFILEMAN:GetNumLocalProfiles() >= 1 and not isGuest then
						s:settext(string.upper(PROFILEMAN:GetPlayerName(pn)))
					else
						s:settext(pn==PLAYER_1 and "PLAYER 1" or "PLAYER 2")
					end
				s:draworder(50):maxwidth(150):diffuse(color("#feec0a")):zoomx(0.53):zoomy(0.52);
			end,
			OnCommand=function(s) s:linear(0.25):x(pn==PLAYER_1 and SCREEN_LEFT+100 or SCREEN_RIGHT-100) end,
			OffCommand=function(s) s:linear(0.25):addx(pn==PLAYER_1 and -300 or 300) end,
        };
	};

	-- BPL : BPL バッジ(2026-09-11 ユーザー要望)。各ステージのリザルト(ScreenEvaluation decorations)と
	-- 同じ画像・同じ大きさで、名前プレートの上(cy-217)に出す。あちらは x=SCREEN_LEFT+72 だが、
	-- この画面のプレートは 4px 外(+52)なので +76 に合わせ、プレートと同じ 0.25 秒のスライドで入れる。
	-- プロファイル ID の突き合わせは Scripts/06 TargetScore.lua の PlayerLocalProfileID(pn)。
	-- 無ければ従来の LoadDDRProfileData(pn) に落ち、どちらも無ければ何も出さない。
	local bplStr = ""
	local pData = nil
	if type(PlayerLocalProfileID) == "function" and type(LoadDDRProfileDataByProfileID) == "function" then
		local ok, id = pcall(PlayerLocalProfileID, pn)
		if ok and id then pData = LoadDDRProfileDataByProfileID(id) end
	elseif type(LoadDDRProfileData) == "function" then
		pData = LoadDDRProfileData(pn)
	end
	if pData and pData.BPL then bplStr = tostring(pData.BPL) end
	local bplPath = THEME:GetPathG("", "BPL/" .. bplStr .. ".png", true)
	if bplStr ~= "" and bplStr ~= "0" and bplPath and bplPath ~= "" and FILEMAN:DoesFileExist(bplPath) then
		t[#t+1] = LoadActor(bplPath) .. {
			InitCommand=function(s)
				s:xy(pn==PLAYER_1 and SCREEN_LEFT-40 or SCREEN_RIGHT+40, _screen.cy-217)
				 :zoom(0.43)
				 :draworder(60)
				local imgWidth = s:GetWidth()
				if imgWidth and imgWidth > 0 then
					local fadeRatio = 10 / imgWidth
					s:fadeleft(fadeRatio):faderight(fadeRatio)
				end
			end,
			OnCommand=function(s) s:linear(0.25):x(pn==PLAYER_1 and SCREEN_LEFT+76 or SCREEN_RIGHT-76) end,
			OffCommand=function(s) s:linear(0.25):addx(pn==PLAYER_1 and -300 or 300) end,
		}
	end

	-- IMPORTANT: **トータルリザルトには TOTAL LEAGUE SCORE の帯を出さない**
	--   (2026-09-13 ユーザー確定。本家は各ステージのリザルトだけ)。部品は `_LeagueScoreBand.lua`。
end;

-- スクロールの見張り(6 行以上のときだけ)
if SCROLLING then
	t[#t+1] = Def.ActorFrame{
		InitCommand=function(s)
			SCROLL_ROWS, scrollPos, scrollTarget, scrollSpeed = {}, 0, 0, 0
			s:SetUpdateFunction(function(f, dt)
				if scrollPos ~= scrollTarget and scrollSpeed > 0 then
					local d = scrollTarget - scrollPos
					local step = scrollSpeed * (dt or 0)
					if math.abs(d) <= step then scrollPos = scrollTarget else scrollPos = scrollPos + (d > 0 and step or -step) end
				end
				for _, r in ipairs(SCROLL_ROWS) do
					local pos = r[2] - scrollPos   -- 窓の中の位置(0 = 一番上)
					local a = 1
					if pos < 0 then a = 1 + pos / SCROLL_FADE_ROWS
					elseif pos > VISIBLE_ROWS - 1 then a = 1 - (pos - (VISIBLE_ROWS - 1)) / SCROLL_FADE_ROWS end
					if a < 0 then a = 0 elseif a > 1 then a = 1 end
					pcall(function()
						r[1]:y(SCREEN_CENTER_Y + SCROLL_TOP_Y + pos * SCROLL_ROW_PX + r[3])
						r[1]:diffusealpha(a)
					end)
				end
			end)
		end,
		OnCommand=function(s)
			-- 入場(行ごとに 0.1 秒ずつずれて開く)が終わってから最新の行までゆっくり下がる
			s:sleep(0.45 + mStages * 0.1 + SCROLL_START):queuecommand("AutoScroll")
			local top = SCREENMAN:GetTopScreen()
			if top and top.AddInputCallback then
				top:AddInputCallback(function(event)
					if event.type == "InputEventType_Release" then return false end
					local b = event.GameButton or ""
					local d = event.DeviceInput and event.DeviceInput.button or ""
					local dir = 0
					if b == "MenuUp" or d == "DeviceButton_pgup" or d == "DeviceButton_prior" then dir = -1
					elseif b == "MenuDown" or d == "DeviceButton_pgdn" or d == "DeviceButton_next" then dir = 1 end
					if dir == 0 then return false end
					s:stoptweening()   -- 手で動かしたら自動スクロールはやめる
					local base = (dir > 0) and math.floor(scrollPos + 1e-3) or math.ceil(scrollPos - 1e-3)
					scrollTarget = math.max(0, math.min(SCROLL_MAX, base + dir))
					scrollSpeed = 1 / SCROLL_STEP_SEC
					return false
				end)
			end
		end,
		AutoScrollCommand=function(s)
			scrollTarget = SCROLL_MAX
			scrollSpeed = 1 / SCROLL_SEC_PER_ROW
		end,
	}
end

return t
