local t = Def.ActorFrame{
    OnCommand=function(self)
        local screen = SCREENMAN:GetTopScreen()
        if screen then
            if screen:GetChild("GradeP1") then screen:GetChild("GradeP1"):visible(false) end
            if screen:GetChild("GradeP2") then screen:GetChild("GradeP2"):visible(false) end
        end
    end
}

-- B-1 : EVENT MODE の閉店(→ docs/legacy-diff.md)。エンジンは失敗と思っていないので
--   `pss:GetFailed()` は false。`EveryoneFailed` も一緒に見る。
local eventFailed = (EveryoneFailed == true)

for _, pn in pairs(GAMESTATE:GetEnabledPlayers()) do
    local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats(pn)
    local Award = pss:GetStageAward()
    -- SHOCK : ショックアローを踏んでいたらフルコンボ扱いにしない(本家準拠)。→ docs/score.md
    -- IMPORTANT: **コースでは `ShockBlocksFullCombo` を使ってはいけない。**
    -- ShockArrow/default.lua の CurrentSongChangedMessageCommand が曲ごとに ShockReset() するので、
    -- スキャン結果は**最終曲ぶんしか残っていない**。1 曲目でショックを踏んでもフルコンボ扱いになる
    -- (2026-09-09 ユーザー報告。段位認定で 1 回踏んだのに演出とリングが出た)。
    -- コースは PlayerStageStats の HitMine(コース通算)で判定する。→ docs/score.md
    local shockHit
    if GAMESTATE:IsCourseMode() then
        shockHit = (type(ShockHitInStageStats) == "function") and ShockHitInStageStats(pss) or false
    else
        shockHit = (type(ShockBlocksFullCombo) == "function") and ShockBlocksFullCombo(pn) or false
    end
    t[#t+1] = Def.ActorFrame {
        InitCommand=function(s) 
            local posX = (pn == PLAYER_1) and (_screen.cx - 319) or (_screen.cx + 374)
            s:player(pn):x(posX):y(_screen.cy - 80):zoom(0) 
        end,
        OnCommand=function(s) s:linear(0.2):zoom(1):spin():effectmagnitude(0,0,170) end,
        OffCommand=function(s) s:linear(0.2):zoom(0) end,
        
        -- ① FCリング（輪っか）の描画ブロック
        Def.Sprite{
            OnCommand=function(s)
                -- ★追加：FAILED(途中閉店)の場合はFCアワードを無視して一切描画しない
                if pss:GetFailed() or eventFailed then return end
                if shockHit then return end
                
                if (Award == "StageAward_FullComboW1") then
                    s:Load(THEME:GetPathG("","Grade/MarvelousFullcombo_ring"))
                elseif ((Award == "StageAward_SingleDigitW2") or (Award == "StageAward_OneW2") or (Award == "StageAward_FullComboW2")) then
                    s:Load(THEME:GetPathG("","Grade/PerfectFullcombo_ring"))
                elseif ((Award == "StageAward_SingleDigitW3") or (Award == "StageAward_OneW3") or (Award == "StageAward_FullComboW3")) then
                    s:Load(THEME:GetPathG("","Grade/Fullcombo_ring"))
                elseif pss:FullComboOfScore('TapNoteScore_W4') then
                    s:Load(THEME:GetPathG("","Grade/GoodFullcombo_ring"))
                end
            end,
        },
        
        -- ② FCライン（背後の放射線）の描画ブロック
        Def.Sprite{
            OnCommand=function(s)
                -- ★追加：FAILED(途中閉店)の場合はFCアワードを無視して一切描画しない
                if pss:GetFailed() then return end
                if shockHit then return end
                
                if ((Award == "StageAward_SingleDigitW3") or (Award == "StageAward_OneW3") or (Award == "StageAward_FullComboW3")) then
                    s:Load(THEME:GetPathG("","Grade/Fullcombo_lines"))
                elseif ((Award == "StageAward_SingleDigitW2") or (Award == "StageAward_OneW2") or (Award == "StageAward_FullComboW2")) then
                    s:Load(THEME:GetPathG("","Grade/PerfectFullcombo_lines"))
                elseif (Award == "StageAward_FullComboW1") then
                    s:Load(THEME:GetPathG("","Grade/MarvelousFullcombo_lines"))
                elseif pss:FullComboOfScore('TapNoteScore_W4') then
                    s:Load(THEME:GetPathG("","Grade/GoodFullcombo_lines"))
                end
            end,
        }
    }

    t[#t+1] = Def.Sprite {
        InitCommand=function(s) 
            local posX = (pn == PLAYER_1) and (_screen.cx - 400) or (_screen.cx + 292)
            s:x(posX):y(_screen.cy - 93):zoom(0):draworder(100)
        end,
        OnCommand=function(s)
            s:linear(0.2):zoom(1.0)

            local score = pss:GetScore()
            local failed = pss:GetFailed() or eventFailed
            local tierStr = "Tier16"
            
            -- Scripts/99 Grade.lua のグローバル関数を参照
            local a3_grade = GetDDRA3TierString(score, failed)
            tierStr = string.gsub(a3_grade, "Grade_", "")
            
            local image_path = THEME:GetPathG("Grade/Grade", tierStr)
            if image_path then
                s:Load(image_path)
            end
        end,
        OffCommand=function(s) s:linear(0.2):zoomy(0) end,
    }
end

return t