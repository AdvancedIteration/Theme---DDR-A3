-- 所属エリアの文字幅の上限。**エリア名が長いと隣の項目や枠にはみ出す**ため
-- (2026-09-06 実機で "District of Columbia" がプロファイル名に重なった)。
--
-- IMPORTANT: **実効上限は maxwidth x zoom**(2026-09-09 に実機ログで確定)。
--   `[AreaDbg] text=Massachusetts zoomedW=150.0` = 250 x 0.6 ちょうど。
--   docs/fonts.md にある「max_dimension_use_zoom を付けると maxwidth x zoom^2 になる」は
--   **この画面には当てはまらない**(ログイン画面での観測)。ここは素直に maxwidth x zoom で計算してよい。
--
-- IMPORTANT: **収まるべき先は枠画像の外形ではなく、下段の黒い帯**(2026-09-09 に画像を実測)。
--   `gold_best.png` / `gold_target.png`(いずれも 396x82)の下段の黒帯は **画像 px 16〜377**。
--   枠は P1 が中心 x=204 なので左端 6 → **黒帯は画面座標 22〜383**。
--   エリア文字は x=320 中央なので、右へ使えるのは 383-320 = **63**(= 幅 126)。
--   250 のときは幅 150(245〜395)で **右へ 12 はみ出していた**(ユーザー報告と一致)。
--   余白 3 を見て **画面上 120**(半幅 60 = 260〜380)に収める。
--   P2 側は黒帯 894〜1255 / 文字中心 1190 で右へ 65 使えるので、P1 の値で両方とも収まる。
-- 位置(x=320)は変えない。短いエリア名の見た目を従来どおりに保つため、上限だけを詰める。
local AREA_TEXT_MAXWIDTH_EN = 200   -- zoom 0.6  のとき 画面上 120
local AREA_TEXT_MAXWIDTH_JP = 193   -- zoomx 0.62 のとき 画面上 約 120
local DEDUPE_MACHINE = false        -- 選曲画面 TargetScore/Scores/default.lua の同名定数と揃える

-- 幅と倍率は**文字列の中身**で決める(テーマの言語ではない)。日本語表示でも米国の州は英語名で
-- 出るため、言語で分けると英語の州名に _JP 側の狭い幅が当たっていた(2026-09-06 実機)。
-- 全角は縦 0.50 で 1px 下げる(従来の値のまま)。

local function ApplyAreaTextLayout(s, text, baseY)
    -- この画面は枠が無く、従来の見た目(max_dimension_use_zoom 付き)を維持する。
    -- ログイン/ログアウトと違い外していないので、上限の実効値は maxwidth x zoom^2 のまま。
    if s.max_dimension_use_zoom then s:max_dimension_use_zoom(true) end
    if type(AreaTextIsWide) == "function" and AreaTextIsWide(text) then
        s:maxwidth(AREA_TEXT_MAXWIDTH_JP):zoomx(0.62):zoomy(0.50):y(baseY + 1)
    else
        s:maxwidth(AREA_TEXT_MAXWIDTH_EN):zoom(0.6):y(baseY)
    end
end

local t = Def.ActorFrame{};
-- DDR SELECTION の導入ムービー(2026-09-20)。SONG INFORMATION はこの画面の全アクターが
-- SleepOffset 起点なので、ここ 1 行で動画のぶんだけ後ろへずれる
local INTRO = 0
if type(DDRSelectionIntroDelay) == "function" then
	local ok, d = pcall(DDRSelectionIntroDelay)
	if ok and type(d) == "number" then INTRO = d end
end
local SleepOffset = INTRO + 0.3;
-- DDR SELECTION の導入ムービーの回は、自己ベスト / ターゲットスコアを**版のドアが閉じ切った直後**に出す
-- (2026-09-22 ユーザー指定)。値は Doors/<skin>.lua の DOOR_WAIT(0.6)+ 閉じる時間。あちらを動かしたらここも直す。
-- 最初の要素は SleepOffset + 0.2 で動き出すので、その 0.2 を引いておく。
local SCORE_DOOR_CLOSED = {
	["1st"]      = 0.6 + 0.157,
	X2           = 0.6 + 0.25,
	["2014"]     = 0.6 + 0.25,
	SuperNOVA2   = 0.6 + 0.7 + 0.198,   -- 2026-09-22: ドアを 0.7 秒遅らせた(DDRSELECTION_DOOR_DELAY_ADD)
	Extreme      = 0.6 + 0.15 + 0.1 + 0.5,   -- 2026-09-24: ステージ名と同時(Doors/Extreme.lua の DOOR_WAIT + BLACK_IN + 0.1 + STAGE_DELAY)
}
if INTRO > 0 and type(DDRSelectionSkin) == "function" then
	local okS, skin = pcall(DDRSelectionSkin)
	local closed = okS and skin and SCORE_DOOR_CLOSED[skin]
	-- 時刻を Scripts の DDRSELECTION_STAGEIN_TIMING で持つ版(2026-09-22: X2)は、ジャケットと同じ時刻に出す
	local okT, T = false, nil
	if type(DDRSelectionStageInTiming) == "function" then okT, T = pcall(DDRSelectionStageInTiming) end
	-- score を持つ版(2026-09-23: 2014)はその時刻(ドアが閉じ切った直後)
	if okT and type(T) == "table" and (T.score or T.jacket) then closed = T.score or T.jacket end
	if closed then SleepOffset = INTRO + closed - 0.2 end
end
local cx = 640
local ox = 450

local function GetPlayerRegionText(pn)
    if not GAMESTATE:IsHumanPlayer(pn) then return "" end
    local pData = LoadDDRProfileData(pn)
    -- エリアはキー文字列。tonumber すると nil になるので生のまま渡す
    local areaID = (pData and pData.Area) or ""
    -- IMPORTANT: 狭い場所なので**略称**を使う(→ ScreenSelectProfile overlay.lua と同じ理由)
    if type(GetAreaShortName) == "function" then
        return GetAreaShortName(areaID) or ""
    end
    return ""
end

-- TARGET_SCORE : いま選ばれているターゲット行の**項目**を返す(→ docs/rival-target.md 段階 4)。
-- 選曲画面の枠は行をスコア順に並べ替えるので、TargetIndex_(表示上の行番号)から記録は引けない。
-- 識別子 TargetKey_<Pn>(self / machine:N / rival:<ID>)を CollectTargetEntries の結果に当てる。
--
-- IMPORTANT: **選曲画面(TargetScore/Scores/default.lua)と同じ条件で組み直すこと。**
--   あちらの DEDUPE_MACHINE と同じ値を渡す。食い違うと machine:N が別の記録を指す。
-- Scripts/06 TargetScore.lua が古い(再起動前)ときは nil を返し、呼び出し側は表示を消す。
local function CurrentTargetEntry(pn)
    if type(CollectTargetEntries) ~= "function" or type(TargetEntryByKey) ~= "function" then return nil end
    local key = getenv("TargetKey_" .. ToEnumShortString(pn))
    if type(key) ~= "string" or key == "" or key == "off" then return nil end
    local so, st
    if GAMESTATE:IsCourseMode() then
        so, st = GAMESTATE:GetCurrentCourse(), GAMESTATE:GetCurrentTrail(pn)
    else
        so, st = GAMESTATE:GetCurrentSong(), GAMESTATE:GetCurrentSteps(pn)
    end
    if not (so and st) then return nil end
    local ok, entries = pcall(CollectTargetEntries, pn, so, st, { dedupe = DEDUPE_MACHINE })
    if not ok or type(entries) ~= "table" then return nil end
    return TargetEntryByKey(entries, key)
end

-- TARGET_SCORE : ターゲットの所属エリア(略称)。
-- IMPORTANT: 旧版は表示名でローカルプロファイルを探して **GetBirthYear() をエリア番号として読んでいた**。
--   BirthYear はエンジンの Editable.ini の項目で、テーマの Area とは**別物**
--   (実データ 2026-09-06: LEFTSIDE は BirthYear 49 / Area "US-MA"、RIGHTSIDE は 48 / "JP-30")。
--   同じ画面の自分の行(GetPlayerRegionText)や ScreenSelectProfile / ScreenDataSaveSummary は
--   すべて pData.Area を読むので、**Area に揃えた**(2026-09-06、段階 4)。
local function GetTargetRegionText(pn)
    local pnStr = ToEnumShortString(pn)
    local targetIdx = getenv("TargetIndex_" .. pnStr) or 0
    if targetIdx <= 0 then return "" end
    if type(GetAreaShortName) ~= "function" then return "" end

    local function AreaOfProfileID(id)
        if type(id) ~= "string" or id == "" then return "" end
        local ok, data = pcall(LoadDDRProfileDataByProfileID, id)
        if not ok or type(data) ~= "table" then return "" end
        return GetAreaShortName(data.Area or "") or ""
    end

    local entry = CurrentTargetEntry(pn)
    -- 自分の行 … 自分の行と同じ出どころ(pn のプロファイル)
    if entry and entry.kind == "self" then return GetPlayerRegionText(pn) end
    -- RIVAL の行 … ローカルプロファイルなら ID から直接引ける。
    -- **SA の個人(2026-09-18 追加)なら id が無いので、national/area と同じくエリアキーを直接持つ**
    -- (Scripts/06 TargetScore.lua の CollectTargetEntries が SkillAttackAreaNameToKey で変換済み)。
    if entry and entry.kind == "rival" then
        if type(entry.id) == "string" and entry.id ~= "" then return AreaOfProfileID(entry.id) end
        if type(entry.area) == "string" and entry.area ~= "" then return GetAreaShortName(entry.area) or "" end
        return ""
    end
    -- SKILL ATTACK の 全国 / エリア の行 … 項目がエリアキーを持つ(持ち主のエリアが分からなければ空)
    -- IMPORTANT: 記録の無い「エリア1位」の行は CollectTargetEntries が { area = 設定中のエリア } を持たせるので、
    --   名前が無いのにエリアだけ出ていた(2026-10-08 修正)。名前とエリアはセット = 名前が無ければ出さない。
    if entry and (entry.kind == "national" or entry.kind == "area") then
        if type(entry.name) ~= "string" or entry.name == "" then return "" end
        if type(entry.area) == "string" and entry.area ~= "" then return GetAreaShortName(entry.area) or "" end
        return ""
    end

    -- 筐体内の行 … 記録に持ち主の ID が無いので、表示名でローカルプロファイルを探す
    -- (誰の記録か分からない = 名前が空なら出さない。従来と同じ)
    local targetName = (entry and entry.name) or getenv("TargetName_" .. pnStr) or ""
    if targetName == "" then return "" end
    local numProfiles = PROFILEMAN:GetNumLocalProfiles() or 0
    for i = 0, numProfiles - 1 do
        local pObj = PROFILEMAN:GetLocalProfileFromIndex(i)
        if pObj and string.upper(pObj:GetDisplayName() or "") == string.upper(targetName) then
            return AreaOfProfileID(PROFILEMAN:GetLocalProfileIDFromIndex(i))
        end
    end
    return ""
end

function StageTopRecord(pn) 
    local SongOrCourse, StepsOrTrail;
    local myScoreSet = {
        ["HasScore"] = 0;
        ["SongOrCourse"] =0;
        ["topscore"] = 0;
        ["topW1"]=0;
        ["topW2"]=0;
        ["topW3"]=0;
        ["topW4"]=0;
        ["topW5"]=0;
        ["topMiss"]=0;
        ["topOK"]=0;
        ["topEXScore"]=0;
        ["topMAXCombo"]=0;
        ["topDate"]=0;
    };
        
    if GAMESTATE:IsCourseMode() then
        SongOrCourse = GAMESTATE:GetCurrentCourse();
        StepsOrTrail = GAMESTATE:GetCurrentTrail(pn);
    else
        SongOrCourse = GAMESTATE:GetCurrentSong();
        StepsOrTrail = GAMESTATE:GetCurrentSteps(pn);
    end;

    local profile, scorelist;
    
    if SongOrCourse and StepsOrTrail then
        local st = StepsOrTrail:GetStepsType();
        local diff = StepsOrTrail:GetDifficulty();
        local courseType = GAMESTATE:IsCourseMode() and SongOrCourse:GetCourseType() or nil;

        if PROFILEMAN:IsPersistentProfile(pn) then
            profile = PROFILEMAN:GetProfile(pn);
        else
            profile = PROFILEMAN:GetMachineProfile();
        end;

        scorelist = profile:GetHighScoreList(SongOrCourse,StepsOrTrail);
        assert(scorelist);
        local scores = scorelist:GetHighScores();
        assert(scores);
        if scores and #scores > 1 then table.sort(scores, function(a, b) return a:GetScore() > b:GetScore() end) end
        if scores[1] then
            myScoreSet["SongOrCourse"]=1;
            myScoreSet["HasScore"] = 1;
            myScoreSet["topscore"] = scores[1]:GetScore();
            myScoreSet["topW1"]  = scores[1]:GetTapNoteScore("TapNoteScore_W1");
            myScoreSet["topW2"]  = scores[1]:GetTapNoteScore("TapNoteScore_W2");
            myScoreSet["topW3"]  = scores[1]:GetTapNoteScore("TapNoteScore_W3");
            myScoreSet["topW4"]  = scores[1]:GetTapNoteScore("TapNoteScore_W4");
            myScoreSet["topW5"]  = scores[1]:GetTapNoteScore("TapNoteScore_W5");
            myScoreSet["topMiss"]  = scores[1]:GetTapNoteScore("TapNoteScore_W5")+scores[1]:GetTapNoteScore("TapNoteScore_Miss");
            myScoreSet["topOK"]  = scores[1]:GetHoldNoteScore("HoldNoteScore_Held");
            if (StepsOrTrail:GetRadarValues( pn ):GetValue( "RadarCategory_TapsAndHolds" ) >=0) then
                if scores[1]:GetGrade() ~= "Grade_Failed" then
                    myScoreSet["topEXScore"] = scores[1]:GetTapNoteScore("TapNoteScore_W1")*3+scores[1]:GetTapNoteScore("TapNoteScore_W2")*2+scores[1]:GetTapNoteScore("TapNoteScore_W3")+scores[1]:GetHoldNoteScore("HoldNoteScore_Held")*3;
                else
                    myScoreSet["topEXScore"] = (StepsOrTrail:GetRadarValues( pn ):GetValue( "RadarCategory_TapsAndHolds" )*3+StepsOrTrail:GetRadarValues( pn ):GetValue( "RadarCategory_Holds" )*3)*scores[1]:GetPercentDP();
                end
            else
                if scores[1]:GetGrade() ~= "Grade_Failed" then
                    myScoreSet["topEXScore"]  = scores[1]:GetTapNoteScore("TapNoteScore_W1")*3+scores[1]:GetTapNoteScore("TapNoteScore_W2")*2+scores[1]:GetTapNoteScore("TapNoteScore_W3")+scores[1]:GetHoldNoteScore("HoldNoteScore_Held")*3;
                else
                    myScoreSet["topEXScore"]  = 0;
                end
            end
            myScoreSet["topMAXCombo"]  = scores[1]:GetMaxCombo();
            myScoreSet["topDate"]  = scores[1]:GetDate() ;
        else
            myScoreSet["SongOrCourse"]=1;
            myScoreSet["HasScore"] = 0;
        end;
    else
        myScoreSet["HasScore"] = 0;
        myScoreSet["SongOrCourse"]=0;
    end
    return myScoreSet;
end;

for _,pn in pairs(GAMESTATE:GetEnabledPlayers()) do
    t[#t+1]=Def.ActorFrame{
        LoadActor(Model().."diff")..{
            InitCommand=function(self)
                self:x(pn == PLAYER_1 and cx-434-ox or cx+434+ox);
                self:y(SCREEN_BOTTOM+37)
                self:zoomx(pn == PLAYER_1 and 1 or -1)
            end;
            OnCommand=function(self)
                self:sleep(SleepOffset+0.2):linear(0.05)
                self:x(pn == PLAYER_1 and cx-434 or cx+434);
            end;
        };
        Def.Sprite{
            Texture ="diff 1x6",
            InitCommand=function(s) s:y(SCREEN_BOTTOM+36)
                s:x(pn == PLAYER_1 and cx-546-ox or cx+546+ox)
                s:draworder(110):pause():queuecommand("Set") end,
            SetCommand=function(self)
                -- コースモードでは GetCurrentSteps(pn) が nil になり、そのまま呼ぶと
                -- エラーで難易度アイコンが初期値(Beginner)のまま止まっていた。
                -- 通常コースの表示名は選択画面と同じく収録譜面の最高難易度。
                -- Trail内部のEasy/Medium/Hardはスコア参照用なので書き換えない。
                local target
                if GAMESTATE:IsCourseMode() then target = GAMESTATE:GetCurrentTrail(pn)
                else target = GAMESTATE:GetCurrentSteps(pn) end
                if not target then return end
                local diff = target:GetDifficulty();
                if GAMESTATE:IsCourseMode() and type(CourseTrailDisplayDifficulty) == "function" then
                    diff = CourseTrailDisplayDifficulty(target) or diff
                end
                -- DAN_MODE : 段位のコース難易度は CHALLENGE 固定。
                -- 実際に遊ぶ Trail は .crs 記載どおりの Medium なので、そのままだと
                -- DIFFICULT のアイコンが出てしまう。表示だけ読み替える。
                if type(IsDanCourse) == "function" and IsDanCourse() then
                	diff = "Difficulty_Challenge"
                end
                local sDifficulty = ToEnumShortString(diff);    
                if sDifficulty == 'Beginner' then
                    self:setstate(0);
                elseif sDifficulty == 'Easy' then
                    self:setstate(1);
                elseif sDifficulty == 'Medium' then
                    self:setstate(2);
                elseif sDifficulty == 'Hard' then
                    self:setstate(3);
                elseif sDifficulty == 'Challenge' then
                    self:setstate(4);
                elseif sDifficulty == 'Edit' then
                    self:setstate(5);
                end;
            end;
            OnCommand=function(s)
                s:sleep(SleepOffset+0.2):linear(0.05)
                s:x(pn == PLAYER_1 and cx-546 or cx+546) end,
        };
        LoadActor(Model().."best")..{
            InitCommand=function(self)
                self:x(pn == PLAYER_1 and cx-436-ox or cx+436+ox);
                self:y(SCREEN_BOTTOM+86)
            end;
            OnCommand=function(self)
                self:sleep(SleepOffset+0.2):linear(0.05)
                self:x(pn == PLAYER_1 and cx-436 or cx+436);
            end;
        };
        
        LoadActor(THEME:GetPathG("StageIn","Spin FullCombo"))..{
            InitCommand=function(s) s:zoom(0.27):shadowlength(1)
                s:x(pn == PLAYER_1 and cx-265-ox or cx+609+ox)
                s:y(SCREEN_BOTTOM+78):horizalign(center):draworder(2) end,
            OnCommand=function(self)
                local SongOrCourse, StepsOrTrail;
                if GAMESTATE:IsCourseMode() then
                    SongOrCourse = GAMESTATE:GetCurrentCourse();
                    StepsOrTrail = GAMESTATE:GetCurrentTrail(pn);
                else
                    SongOrCourse = GAMESTATE:GetCurrentSong();
                    StepsOrTrail = GAMESTATE:GetCurrentSteps(pn);
                end;
                local profile, scorelist;
                local text = "";
                if SongOrCourse and StepsOrTrail then
                    local st = StepsOrTrail:GetStepsType();
                    local diff = StepsOrTrail:GetDifficulty();
                    local courseType = GAMESTATE:IsCourseMode() and SongOrCourse:GetCourseType() or nil;

                    if PROFILEMAN:IsPersistentProfile(pn) then
                        profile = PROFILEMAN:GetProfile(pn);
                    else
                        profile = PROFILEMAN:GetMachineProfile();
                    end;

                    scorelist = profile:GetHighScoreList(SongOrCourse,StepsOrTrail);
                    assert(scorelist);
                    local scores = scorelist:GetHighScores();
                    assert(scores);
                    local temp=#scores;
                    if scores and #scores > 1 then table.sort(scores, function(a, b) return a:GetScore() > b:GetScore() end) end
                    local topscore=0;
                    if scores[1] then
                        topscore = scores[1]:GetScore();
                    end;
                    assert(topscore);
                    local topgrade;
                    if scores[1] then
                        for i=1,temp do 
                            if scores[i] then
                                topscore = scores[i];
                                assert(topscore);
                                local misses = topscore:GetTapNoteScore("TapNoteScore_Miss")+topscore:GetTapNoteScore("TapNoteScore_CheckpointMiss")+topscore:GetTapNoteScore("TapNoteScore_HitMine")+topscore:GetHoldNoteScore("HoldNoteScore_LetGo")+((type(AssistFCPenalty) == "function") and AssistFCPenalty(topscore, StepsOrTrail) or 0)
                                local boos = topscore:GetTapNoteScore("TapNoteScore_W5")
                                local goods = topscore:GetTapNoteScore("TapNoteScore_W4")
                                local greats = topscore:GetTapNoteScore("TapNoteScore_W3")
                                local perfects = topscore:GetTapNoteScore("TapNoteScore_W2")
                                local marvelous = topscore:GetTapNoteScore("TapNoteScore_W1")
                                local hasUsedLittle = false   -- 2026-10-01: アシストは AssistFCPenalty(misses)が判断
                                if (misses+boos) == 0 and scores[1]:GetScore() > 0 and (marvelous+perfects)>0 and (not hasUsedLittle) and topscore:GetGrade()~="Grade_Failed"  then
                                    if (goods+greats+perfects) == 0 then
                                        self:diffuse(GameColor.Judgment["JudgmentLine_W1"]);
                                        self:glowblink();
                                        self:effectperiod(0.20);
                                        break;
                                    elseif goods+greats == 0 then
                                        self:diffuse(GameColor.Judgment["JudgmentLine_W2"]);
                                        break;
                                    elseif (misses+boos+goods) == 0 then
                                        self:diffuse(BoostColor(GameColor.Judgment["JudgmentLine_W3"],0.75));
                                        self:stopeffect();
                                        if i==1 then
                                            self:diffuse(BoostColor(GameColor.Judgment["JudgmentLine_W3"],1));
                                        end;
                                        break;
                                    elseif (misses+boos) == 0 then
                                        self:diffuse(BoostColor(GameColor.Judgment["JudgmentLine_W4"],0.75));
                                        self:stopeffect();
                                        if i==1 then
                                            self:diffuse(BoostColor(GameColor.Judgment["JudgmentLine_W4"],1));
                                        end;
                                        break;
                                    end;
                                    self:diffusealpha(0.8);
                                else
                                    self:diffusealpha(0);
                                end;
                            else
                                self:diffusealpha(0);
                                break;
                            end;
                        end;
                    else
                        self:diffusealpha(0);
                    end;
                else
                    self:diffusealpha(0);
                end;
                self:sleep(SleepOffset+0.2):linear(0.05)
                self:x(pn == PLAYER_1 and cx-265 or cx+609)
            end;
        };
        Def.Quad{
            InitCommand=function(s)
                s.customZoom = 0.24
                s.base1PX    = cx - 285
                s.base2PX    = cx + 589
                s.baseY      = SCREEN_BOTTOM + 76
                
                s.targetX = (pn == PLAYER_1) and s.base1PX or s.base2PX
                s:zoom(s.customZoom):shadowlength(1):horizalign(center):draworder(2)
                s:x(pn == PLAYER_1 and s.targetX - ox or s.targetX + ox):y(s.baseY)
            end,

            OnCommand=function(self)
                local SongOrCourse, StepsOrTrail;
                if GAMESTATE:IsCourseMode() then
                    SongOrCourse = GAMESTATE:GetCurrentCourse();
                    StepsOrTrail = GAMESTATE:GetCurrentTrail(pn);
                else
                    SongOrCourse = GAMESTATE:GetCurrentSong();
                    StepsOrTrail = GAMESTATE:GetCurrentSteps(pn);
                end;
                
                if SongOrCourse and StepsOrTrail then
                    local profile, scorelist;
                    if PROFILEMAN:IsPersistentProfile(pn) then
                        profile = PROFILEMAN:GetProfile(pn);
                    else
                        profile = PROFILEMAN:GetMachineProfile();
                    end;

                    scorelist = profile:GetHighScoreList(SongOrCourse,StepsOrTrail);
                    if scorelist then
                        local scores = scorelist:GetHighScores();
                        if scores and #scores > 1 then table.sort(scores, function(a, b) return a:GetScore() > b:GetScore() end) end
                        if scores and scores[1] then
                            local topscore = scores[1]:GetScore();
                            
                            if topscore > 0 then
                                local tierStr = "Tier16"
                                if scores[1]:GetGrade() == "Grade_Failed" then
                                    tierStr = "Failed"
                                else
                                    if topscore >= 990000 then tierStr = "Tier01"
                                    elseif topscore >= 950000 then tierStr = "Tier03"
                                    elseif topscore >= 900000 then tierStr = "Tier04"
                                    elseif topscore >= 890000 then tierStr = "Tier05"
                                    elseif topscore >= 850000 then tierStr = "Tier06"
                                    elseif topscore >= 800000 then tierStr = "Tier07"
                                    elseif topscore >= 790000 then tierStr = "Tier08"
                                    elseif topscore >= 750000 then tierStr = "Tier09"
                                    elseif topscore >= 700000 then tierStr = "Tier10"
                                    elseif topscore >= 690000 then tierStr = "Tier11"
                                    elseif topscore >= 650000 then tierStr = "Tier12"
                                    elseif topscore >= 600000 then tierStr = "Tier13"
                                    elseif topscore >= 590000 then tierStr = "Tier14"
                                    elseif topscore >= 550000 then tierStr = "Tier15"
                                    else tierStr = "Tier16"
                                    end
                                end

                                local image_path = THEME:GetPathG("Grade/Grade", tierStr)
                                if image_path then
                                    self:LoadBackground(image_path);
                                    self:diffusealpha(1);
                                else
                                    self:diffusealpha(0);
                                end
                            else
                                self:diffusealpha(0);
                            end
                        else
                            self:diffusealpha(0);
                        end
                    else
                        self:diffusealpha(0);
                    end
                else
                    self:diffusealpha(0);
                end;
                
                self:sleep(SleepOffset+0.2):linear(0.05)
                self:x(self.targetX);
            end;
        };
        
        scstring="";
        
        Def.RollingNumbers {
            File = THEME:GetPathF("_helveticaneuelt pro 65 md","24px");
            InitCommand=function(s) s:shadowlength(0):zoomy(0.92):zoomx(1.85):maxwidth(240)
                s:x(pn == PLAYER_1 and cx-475-ox or cx+395+ox)
                s:y(SCREEN_BOTTOM+78) end,
            OnCommand=function(self)
                if GAMESTATE:IsCourseMode() then
                    self:Load("RollingNumbersCourseData");
                else
                    self:Load("RollingNumbersStageInScore");
                end
                self:diffuse(color("1,1,0.38,1"));
                self:strokecolor(color("0.0,0.0,0.0,1"));
                myScoreSet = StageTopRecord(pn);
                if (myScoreSet["SongOrCourse"]==1) then
                    if (myScoreSet["HasScore"]==1) then
                        local topscore = myScoreSet["topscore"];
                        self:diffusealpha(1);
                        self:targetnumber(topscore);
                        scstring = topscore;
                    else
                        self:diffusealpha(1);
                        self:targetnumber(0);
                        scstring = 0;
                    end
                else
                    self:diffusealpha(0);
                end
                self:sleep(SleepOffset+0.2):linear(0.05)
                self:x(pn == PLAYER_1 and cx-475 or cx+395);
            end;
        };
        
        LoadFont("_helveticaneuelt pro 65 md 24px") .. {
            Text=PROFILEMAN:GetProfile(pn):GetDisplayName();
            InitCommand=function(s) s:maxwidth(180):zoomy(0.8):zoomx(1.4)
                s:x(pn == PLAYER_1 and cx-527-ox or cx+342+ox)
                s:y(SCREEN_BOTTOM+110):strokecolor(Color("Outline")):maxwidth(120) end,
            OnCommand=function(self)
                self:sleep(SleepOffset+0.2):linear(0.05)
                self:x(pn == PLAYER_1 and cx-527 or cx+342);
            end;
        };

        Def.BitmapText {
            Font = "_hgpgothice-italic 32px",
            InitCommand = function(s)
                local baseY = SCREEN_BOTTOM + 106
                s:x(pn == PLAYER_1 and cx-320-ox or cx+550+ox)
                s:diffuse(color("#FFFFFF")):strokecolor(color("#000000"))
                local txt = GetPlayerRegionText(pn)
                s:settext(txt)
                ApplyAreaTextLayout(s, txt, baseY)
            end,
            OnCommand = function(s)
                s:sleep(SleepOffset+0.2):linear(0.05)
                s:x(pn == PLAYER_1 and cx-320 or cx+550)
            end,
        };
    };
end;

-- -------------------------------------------------------------------------
-- TARGET SCORE FRAME
-- -------------------------------------------------------------------------
for _, pn in pairs(GAMESTATE:GetEnabledPlayers()) do
    local pnStr = ToEnumShortString(pn)

    t[#t+1] = Def.ActorFrame {
        LoadActor(Model().."target")..{
            InitCommand=function(self)
                self:x(pn == PLAYER_1 and cx-436-ox or cx+436+ox);
                self:y(SCREEN_BOTTOM+167)
            end;
            OnCommand=function(self)
                local targetIdx = getenv("TargetIndex_" .. pnStr) or 0
                if targetIdx > 0 then
                    self:visible(true)
                    self:sleep(SleepOffset+0.3):linear(0.05)
                    self:x(pn == PLAYER_1 and cx-436 or cx+436);
                else
                    self:visible(false)
                end
            end;
        };

        LoadActor(THEME:GetPathG("StageIn","Spin FullCombo"))..{
            InitCommand=function(s) s:zoom(0.27):shadowlength(1)
                s:x(pn == PLAYER_1 and cx-265-ox or cx+609+ox)
                s:y(SCREEN_BOTTOM+159):horizalign(center):draworder(2) end,
            OnCommand=function(self)
                local targetIdx = getenv("TargetIndex_" .. pnStr) or 0
                if targetIdx > 0 then
                    -- TARGET_SCORE : 記録は**識別子**で引く(→ docs/rival-target.md 段階 4)。
                    -- 旧版は TargetIndex_ を「1 = 自分 / 2〜4 = 筐体内の順位」と解釈して
                    -- マシンの一覧を引き直していたが、いまの並べ替え後の行番号では別人の記録に当たる。
                    local entry = CurrentTargetEntry(pn)
                    local tScoreObj = entry and entry.hs or nil
                    if tScoreObj then
                        local misses = tScoreObj:GetTapNoteScore("TapNoteScore_Miss")+tScoreObj:GetTapNoteScore("TapNoteScore_CheckpointMiss")+tScoreObj:GetTapNoteScore("TapNoteScore_HitMine")+tScoreObj:GetHoldNoteScore("HoldNoteScore_LetGo")+((type(AssistFCPenalty) == "function") and AssistFCPenalty(tScoreObj, (GAMESTATE:IsCourseMode() and GAMESTATE:GetCurrentTrail(pn) or GAMESTATE:GetCurrentSteps(pn))) or 0)
                        local boos = tScoreObj:GetTapNoteScore("TapNoteScore_W5")
                        local goods = tScoreObj:GetTapNoteScore("TapNoteScore_W4")
                        local greats = tScoreObj:GetTapNoteScore("TapNoteScore_W3")
                        local perfects = tScoreObj:GetTapNoteScore("TapNoteScore_W2")
                        local marvelous = tScoreObj:GetTapNoteScore("TapNoteScore_W1")
                        local hasUsedLittle = false   -- 2026-10-01: アシストは AssistFCPenalty(misses)が判断
                        if (misses+boos) == 0 and tScoreObj:GetScore() > 0 and (marvelous+perfects)>0 and (not hasUsedLittle) and tScoreObj:GetGrade()~="Grade_Failed" then
                            if (goods+greats+perfects) == 0 then
                                self:diffuse(GameColor.Judgment["JudgmentLine_W1"]):glowblink():effectperiod(0.20)
                            elseif goods+greats == 0 then
                                self:diffuse(GameColor.Judgment["JudgmentLine_W2"])
                            elseif (misses+boos+goods) == 0 then
                                self:diffuse(BoostColor(GameColor.Judgment["JudgmentLine_W3"],1))
                            elseif (misses+boos) == 0 then
                                self:diffuse(BoostColor(GameColor.Judgment["JudgmentLine_W4"],1))
                            end
                            self:diffusealpha(1)
                        else
                            self:diffusealpha(0)
                        end
                    elseif entry and entry.fc then
                        -- SKILL ATTACK の 全国 / エリア(記録オブジェクトが無い)。SA のランプ mfc / pfc / fc で色を決める。
                        -- SA の "fc" は GREAT 以下を含むフルコンボなので、GOOD フルコンボの色に倒す
                        if entry.fc == "mfc" then
                            self:diffuse(GameColor.Judgment["JudgmentLine_W1"]):glowblink():effectperiod(0.20)
                        elseif entry.fc == "pfc" then
                            self:diffuse(GameColor.Judgment["JudgmentLine_W2"])
                        else
                            self:diffuse(BoostColor(GameColor.Judgment["JudgmentLine_W4"],1))
                        end
                        self:diffusealpha(1)
                    else
                        self:diffusealpha(0)
                    end
                    self:sleep(SleepOffset+0.3):linear(0.05)
                    self:x(pn == PLAYER_1 and cx-265 or cx+609)
                else
                    self:diffusealpha(0)
                end
            end
        };

        Def.Quad{
            InitCommand=function(s)
                s.customZoom = 0.24
                s.base1PX    = cx - 285
                s.base2PX    = cx + 589
                s.baseY      = SCREEN_BOTTOM + 157
                
                s.targetX = (pn == PLAYER_1) and s.base1PX or s.base2PX
                s:zoom(s.customZoom):shadowlength(1):horizalign(center):draworder(2)
                s:x(pn == PLAYER_1 and s.targetX - ox or s.targetX + ox):y(s.baseY)
            end,
            OnCommand=function(self)
                local targetIdx = getenv("TargetIndex_" .. pnStr) or 0
                local targetScore = getenv("TargetScore_" .. pnStr) or 0
                if targetIdx > 0 and targetScore > 0 then
                    local tierStr = "Tier16"
                    local grade = getenv("TargetGrade_" .. pnStr) or ""
                    if grade == "Grade_Failed" then
                        tierStr = "Failed"
                    else
                        if targetScore >= 990000 then tierStr = "Tier01"
                        elseif targetScore >= 950000 then tierStr = "Tier03"
                        elseif targetScore >= 900000 then tierStr = "Tier04"
                        elseif targetScore >= 890000 then tierStr = "Tier05"
                        elseif targetScore >= 850000 then tierStr = "Tier06"
                        elseif targetScore >= 800000 then tierStr = "Tier07"
                        elseif targetScore >= 790000 then tierStr = "Tier08"
                        elseif targetScore >= 750000 then tierStr = "Tier09"
                        elseif targetScore >= 700000 then tierStr = "Tier10"
                        elseif targetScore >= 690000 then tierStr = "Tier11"
                        elseif targetScore >= 650000 then tierStr = "Tier12"
                        elseif targetScore >= 600000 then tierStr = "Tier13"
                        elseif targetScore >= 590000 then tierStr = "Tier14"
                        elseif targetScore >= 550000 then tierStr = "Tier15"
                        else tierStr = "Tier16"
                        end
                    end

                    local image_path = THEME:GetPathG("Grade/Grade", tierStr)
                    if image_path then
                        self:LoadBackground(image_path)
                        self:diffusealpha(1)
                        self:sleep(SleepOffset+0.3):linear(0.05)
                        self:x(self.targetX)
                    else
                        self:diffusealpha(0)
                    end
                else
                    self:diffusealpha(0)
                end
            end;
        };

        Def.RollingNumbers {
            File = THEME:GetPathF("_helveticaneuelt pro 65 md","24px");
            InitCommand=function(s) 
                s:shadowlength(0):zoomy(0.90):zoomx(1.85):maxwidth(240)
                s:x(pn == PLAYER_1 and cx-475-ox or cx+395+ox)
                s:y(SCREEN_BOTTOM+158)
            end,
            OnCommand=function(self)
                local targetIdx = getenv("TargetIndex_" .. pnStr) or 0
                if targetIdx > 0 then
                    if GAMESTATE:IsCourseMode() then
                        self:Load("RollingNumbersCourseData");
                    else
                        self:Load("RollingNumbersStageInScore");
                    end
                    self:diffuse(color("1,1,0.38,1"));
                    self:strokecolor(color("0.0,0.0,0.0,1"));
                    local targetScore = getenv("TargetScore_" .. pnStr) or 0
                    self:targetnumber(targetScore);
                    self:diffusealpha(1);
                    self:sleep(SleepOffset+0.3):linear(0.05)
                    self:x(pn == PLAYER_1 and cx-475 or cx+395);
                else
                    self:diffusealpha(0)
                end
            end;
        };

        LoadFont("_helveticaneuelt pro 65 md 24px") .. {
            InitCommand=function(s) 
                s:maxwidth(180):zoomy(0.8):zoomx(1.4)
                s:x(pn == PLAYER_1 and cx-527-ox or cx+342+ox)
                s:y(SCREEN_BOTTOM+192):strokecolor(Color("Outline")):maxwidth(120)
            end,
            OnCommand=function(self)
                local targetIdx = getenv("TargetIndex_" .. pnStr) or 0
                if targetIdx > 0 then
                    local name = getenv("TargetName_" .. pnStr) or ""
                    self:settext(string.upper(name))
                    self:visible(true)
                    self:sleep(SleepOffset+0.3):linear(0.05)
                    self:x(pn == PLAYER_1 and cx-527 or cx+342);
                else
                    self:visible(false)
                end
            end;
        };

        Def.BitmapText {
            Font = "_hgpgothice-italic 32px",
            InitCommand = function(s)
                s:x(pn == PLAYER_1 and cx-320-ox or cx+550+ox):y(SCREEN_BOTTOM+188)
                s:diffuse(color("#FFFFFF")):strokecolor(color("#000000"))
            end,
            OnCommand = function(s)
                local targetIdx = getenv("TargetIndex_" .. pnStr) or 0
                if targetIdx > 0 then
                    local txt = GetTargetRegionText(pn)
                    s:settext(txt)
                    ApplyAreaTextLayout(s, txt, SCREEN_BOTTOM + 188)
                    s:visible(true)
                    s:sleep(SleepOffset+0.3):linear(0.05)
                    s:x(pn == PLAYER_1 and cx-320 or cx+550)
                else
                    s:visible(false)
                end
            end,
        };
    }
end

return t;
