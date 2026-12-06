local pn = ...;
local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats(pn)
local Combo = pss:MaxCombo();
-- 2026-09-26: 落ちた後も矢印が流れた回は、落ちた時点の最大コンボ(FailHide が控える)。→ docs/fail-behavior.md
if type(FAIL_FREEZE) == "table" and FAIL_FREEZE[pn] and type(FAIL_FREEZE[pn].maxCombo) == "number" then
	Combo = FAIL_FREEZE[pn].maxCombo
end

local Marvelous = pss:GetTapNoteScores("TapNoteScore_W1");
local Perfect = pss:GetTapNoteScores("TapNoteScore_W2");
local Great = pss:GetTapNoteScores("TapNoteScore_W3");
local Good = pss:GetTapNoteScores("TapNoteScore_W4");
local w5 = pss:GetTapNoteScores("TapNoteScore_W5");
local Ok = pss:GetHoldNoteScores("HoldNoteScore_Held");
-- IMPORTANT: **NG(フリーズ失敗)も MISS に数える。**
-- 本家の詳細リザルトに N.G. の行は無く、O.K. が減って MISS が増える
-- (検証/検証-本家-NG9のみ.png = O.K. 42 / Miss 9 で、合計 51 本のフリーズと一致)。
-- MARVELOUS + PERFECT + GREAT + GOOD + O.K. + MISS が総ノーツ数にちょうど一致する
-- のが本家の不変条件。→ docs/score.md
local Miss = pss:GetTapNoteScores("TapNoteScore_Miss") + w5
	+ pss:GetHoldNoteScores("HoldNoteScore_LetGo")
	+ pss:GetHoldNoteScores("HoldNoteScore_MissedHold");

-- SHOCK : ショックアローを本家と同じ「行」単位で O.K. / Miss に足す。
--   避けた行 → O.K.   踏んだ行 → Miss
-- (本家の実測: 全回避で O.K. 39 = フリーズ 11 + ショック 28 / 全部踏で Miss 28)
-- IMPORTANT: エンジンの `GetTapNoteScores('TapNoteScore_AvoidMine')` は**常に 0**、
-- `HitMine` は **mine ノート単位**(4 パネルぶん数える)なので、どちらもそのままでは使えない。
-- 行数は Scripts/07 ShockArrow.lua が譜面から数えて保持している。→ docs/score.md
-- IMPORTANT: **コースは通算の関数を使う**(2026-09-09)。STATE は曲ごとに ShockReset() で
-- 消えるので、`ShockRowsAvoidedFinal` / `ShockRowsHit` は最終曲ぶんしか返さない。
-- 通算は Scripts/07 ShockArrow.lua の COURSE が持っている。→ docs/score.md
if SHOCK_FIX_ENABLE == true then
	local avoided, hit
	if GAMESTATE:IsCourseMode() then
		if type(ShockTotalAvoidedFinal) == "function" and type(ShockTotalHit) == "function" then
			avoided = ShockTotalAvoidedFinal(pn)
			hit     = ShockTotalHit(pn)
		end
	elseif type(ShockRowsAvoidedFinal) == "function" then
		avoided = ShockRowsAvoidedFinal(pn)
		hit     = ShockRowsHit(pn)
	end
	if type(avoided) == "number" then Ok = Ok + avoided end
	if type(hit)     == "number" then Miss = Miss + hit end
end

local Fast=getenv("numFast"..ToEnumShortString(pn));
local Slow=getenv("numSlow"..ToEnumShortString(pn));

local Large = Def.BitmapText{
    Font="_itc avant garde pro bk 20px",
    InitCommand=function(s) s:zoom(1.2) end,
};

local Judge = Def.BitmapText{
    Font="_helveticaneuelt pro 55 roman 17px",
    InitCommand=function(s) s:zoom(1.3):halign(1):DiffuseAndStroke(Color.Black,Color.White) end,
};

local base = "NORMAL"
if IsEXScore() then base = "EX" end

return Def.ActorFrame{
    LoadActor("BASE.PNG");
    LoadActor(base);
    Def.Sprite{
        Texture="FAST",
        InitCommand=function(s) s:visible(ShowFastSlow(pn)) end,
    };
    Large..{
        Name="MaxCombo",
        InitCommand=function(s) s:xy(90,-105):halign(1):settextf(Combo) end,
    };
    Judge..{
        Name="Marvelous",
        InitCommand=function(s) s:xy(93,-76):halign(1):settextf(Marvelous) end,
    };
    Judge..{
        Name="Perfect",
        InitCommand=function(s) s:xy(93,-45):halign(1):settextf(Perfect) end,
    };
    Judge..{
        Name="Great",
        InitCommand=function(s) s:xy(93,-15):halign(1):settextf(Great) end,
    };
    Judge..{
        Name="Good",
        InitCommand=function(s) s:xy(93,15):halign(1):settextf(Good) end,
    };
    Judge..{
        Name="Ok",
        InitCommand=function(s) s:xy(93,45):halign(1):settextf(Ok) end,
    };
    Judge..{
        Name="Miss",
        InitCommand=function(s) s:xy(93,75):halign(1):settextf(Miss) end,
    };
    
    -- ▼ 修正箇所：EX SCOREと通常スコアの表示切り替え ▼
   Large..{
        InitCommand=function(s)
            s:y(107):halign(1)
            -- EX SCORE は**本家の式で自前に出す**(2026-09-09)。
            -- IMPORTANT: **エンジンの DP をそのまま使ってはいけない。**
            --   旧実装 `GetPossibleDancePoints() * GetPercentDancePoints()` は
            --   エンジンの重み(`[ScoreKeeperNormal]`)で出た値で、実測 2 例とも
            --   `HitMine x (-2)` の減点が乗っていた(テーマは 0 を指定しているのに効かない):
            --     W1=3 W2=3 W3=1 Held=1 HitMine=2 -> 9+6+1+3-4 = 15(式では 19)
            --     W1=18 W2=3 HitMine=4            -> 54+6-8    = 52(式では 60)
            --   本家の EX にショックの減点は無く、**避けたショック行は O.K. として x3**。
            --   ここの Marvelous/Perfect/Great/Ok は上でショック行を足し込み済みなので、
            --   本家の式をそのまま当てれば正しくなる。→ docs/score.md
            local EXScore = Marvelous * 3 + Perfect * 2 + Great * 1 + Ok * 3

            if IsEXScore() then
                -- プレイ中がEXスコアモードなら、通常スコア（7桁）を内部値から直接表示
                local NormalScore = pss:GetScore()
                s:x(133):settextf("%d", NormalScore)   -- 先頭の 0 もカンマも付けない(2026-10-30 ユーザー指定)
            else
                -- プレイ中が通常スコアモードなら、EXスコア（4桁）を表示
                s:x(93):settextf("%4d", EXScore)
            end
        end,
    };
    
    Def.ActorFrame{
        Condition=ShowFastSlow(pn);
        Judge..{
            Name="Fast",
            InitCommand=function(s) s:xy(205,11):halign(1):settextf(Fast) end,
        };
        Judge..{
            Name="Slow",
            InitCommand=function(s) s:xy(205,70):halign(1):settextf(Slow) end,
        };
    };
};