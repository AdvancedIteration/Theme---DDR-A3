-- DDR A3仕様の100万点準拠グレード判定関数 (グローバル)
function GetDDRA3TierString(score, is_failed)
    -- Eランク (Failed)
    if is_failed then return "Grade_Failed" end
    if not score or score < 0 then return "Grade_Tier16" end
    
    -- DDR A3 スコア閾値と画像ファイル(Tier)の正しいマッピング
    if score >= 990000 then return "Grade_Tier01"      -- AAA (Tier02は同一のためスキップ)
    elseif score >= 950000 then return "Grade_Tier03"  -- AA+
    elseif score >= 900000 then return "Grade_Tier04"  -- AA
    elseif score >= 890000 then return "Grade_Tier05"  -- AA-
    elseif score >= 850000 then return "Grade_Tier06"  -- A+
    elseif score >= 800000 then return "Grade_Tier07"  -- A
    elseif score >= 790000 then return "Grade_Tier08"  -- A-
    elseif score >= 750000 then return "Grade_Tier09"  -- B+
    elseif score >= 700000 then return "Grade_Tier10"  -- B
    elseif score >= 690000 then return "Grade_Tier11"  -- B-
    elseif score >= 650000 then return "Grade_Tier12"  -- C+
    elseif score >= 600000 then return "Grade_Tier13"  -- C
    elseif score >= 590000 then return "Grade_Tier14"  -- C-
    elseif score >= 550000 then return "Grade_Tier15"  -- D+
    else return "Grade_Tier16"                         -- D
    end
end

-- PSS(PlayerStageStats)を渡すだけでA3グレードを返す便利関数
function GetDDRA3GradeFromPSS(pss)
    if not pss then return "Grade_Tier16" end
    if pss:GetFailed() then return "Grade_Failed" end
    
    -- すでに05 Score.luaで確定している内部スコアを取得
    local score = pss:GetScore()
    return GetDDRA3TierString(score, false)
end