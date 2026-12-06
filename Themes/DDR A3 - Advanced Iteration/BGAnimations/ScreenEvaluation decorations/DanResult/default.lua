-- X arrival follows the large grade; light alpha/zoom keep their original clock.
local GRADE_REVEAL_SETTLE_SECONDS = 2
local LIGHT02_MOVE_SECONDS = GRADE_REVEAL_SETTLE_SECONDS
local LIGHT02_RED_END_OFFSET_RATIO = 0.03
local LIGHT02_WAIT_SECONDS = 0.75
local LIGHT02_ENTER_SECONDS = 0.5
local LIGHT02_FADE_SECONDS = 2
local LIGHT02_ZOOM_Y = 0.5
local LIGHT02_ZOOM_X_START = 0.3
local LIGHT02_ZOOM_X_ARRIVE = 0.5
local LIGHT02_ZOOM_X_END = 0.7

-- 合格 / 不合格の文字の大きさ。実機より大きくバナーに掛かっていたため縮小した。
local GRADE_TEXT_ZOOM = 0.62

t = Def.ActorFrame {}

local cornerPositions = {
    {SCREEN_LEFT, SCREEN_TOP},
    {SCREEN_RIGHT, SCREEN_TOP},
    {SCREEN_LEFT, SCREEN_BOTTOM},
    {SCREEN_RIGHT, SCREEN_BOTTOM}
}

local shiftVals = {
    {420, 250},
    {-420, 250},
    {420,-250},
    {-420,-250}
}

local globalSleep = 2

-- 合格段位の記録(Scripts\03 DanRecord.lua)
-- この default.lua は IsDanCourse() のときだけ読み込まれるので、
-- ここで呼べば段位プレイの結果だけを拾える。
-- 不合格・既に上位段位を持っている場合は内部で弾かれるため、無条件に呼んでよい。
t[#t+1] = Def.Actor{
    InitCommand=function(self)
        if type(RecordDanClearAllPlayers) == "function" then
            RecordDanClearAllPlayers()
        end
    end,
}

-- Sound effect
t[#t+1] = Def.Actor{
    InitCommand=function(self)
        self:sleep(globalSleep)
        self:queuecommand("PlaySound")
    end,
    PlaySoundCommand=function(self)
        if STATSMAN:GetCurStageStats():AllFailed() then
            SOUND:PlayOnce(THEME:GetPathS("", "DanResult failed"))
        else
            SOUND:PlayOnce(THEME:GetPathS("", "DanResult cleared"))
        end
    end,
}

-- Pass/Fail up top of screen
t[#t+1] = Def.Sprite{
    Texture=THEME:GetPathB("","ScreenEvaluation decorations/DanResult/scre_grade_light01"),
    InitCommand=function(self)
        self:diffusealpha(0)
        self:sleep(globalSleep)
        self:diffusealpha(1)
        if STATSMAN:GetCurStageStats():AllFailed() then
            self:zoomto(900,200)
        else
            self:zoomto(500,200)
        end
        self:xy(SCREEN_CENTER_X, SCREEN_TOP+65)
        self:diffusealpha(0)
        self:sleep(3)
        self:diffusealpha(0.5)
        self:effectcolor1(color("#000000"))
        self:effectcolor2(color("#ffffff"))
        self:blend("BlendMode_Add")
        self:diffuseshift()
        self:effectperiod(3)
    end,
    OffCommand=function(self)
        self:linear(0.2)
        self:diffusealpha(0)
    end,
}

t[#t+1] = Def.Sprite{
    InitCommand=function(self)
        self:diffusealpha(0)
        self:sleep(globalSleep)
        self:diffusealpha(1)
        if STATSMAN:GetCurStageStats():AllFailed() then
            self:Load(THEME:GetPathB("","ScreenEvaluation decorations/DanResult/scre_grade_failed_m"))
        else
            self:Load(THEME:GetPathB("","ScreenEvaluation decorations/DanResult/scre_grade_cleared_m"))
        end
        self:xy(SCREEN_CENTER_X, SCREEN_TOP+65)
        self:zoom(GRADE_TEXT_ZOOM)
        self:diffusealpha(0)
        self:sleep(3)
        self:diffusealpha(1)
        self:zoomy(0)
        self:linear(0.1)
        self:zoomy(GRADE_TEXT_ZOOM)
    end,
    OffCommand=function(self)
        self:linear(0.2)
        self:diffusealpha(0)
    end,
}

-- Full screen reveal
t[#t+1] = Def.Quad{
    InitCommand=function(self)
        self:diffusealpha(0)
        self:sleep(globalSleep)
        self:diffusealpha(0.66)
        self:FullScreen()
        self:diffuse(color("#000000"))
        self:diffusealpha(0.66)
        self:sleep(3)
        self:linear(0.5)
        self:diffusealpha(0)
    end
}

for i=1,4,1 do 
    t[#t+1] = Def.Sprite{
        Texture=THEME:GetPathB("","ScreenEvaluation decorations/DanResult/scre_grade_light01"),
        InitCommand=function(self)
            self:diffusealpha(0)
            self:sleep(globalSleep)
            self:diffusealpha(1)
            self:xy(unpack(cornerPositions[i]));
            self:zoom(0.5);
            self:linear(0.75)
            self:addx(shiftVals[i][1])
            self:addy(shiftVals[i][2])
            self:sleep(0.01)
            self:diffusealpha(0)
        end,
    }
end

-- Same original layer slot: white behind red/lines; both remain behind the grade.
local function DanRevealPiece(filename, startX, endX, actorName)
    return Def.ActorFrame{
        Name=actorName,
        InitCommand=function(self)
            self:xy(startX, SCREEN_CENTER_Y)
            self:sleep(globalSleep)
            self:sleep(LIGHT02_WAIT_SECONDS)
            self:linear(LIGHT02_MOVE_SECONDS)
            self:x(endX)
        end,
        Def.Sprite{
            Name="Light",
            Texture=THEME:GetPathB("","ScreenEvaluation decorations/DanResult/" .. filename),
            InitCommand=function(self)
                self:diffusealpha(0)
                self:sleep(globalSleep)
                self:diffusealpha(1)
                self:xy(0, 0)
                self:zoom(LIGHT02_ZOOM_Y)
                self:zoomx(LIGHT02_ZOOM_X_START)
                self:diffusealpha(0)
                self:sleep(LIGHT02_WAIT_SECONDS)
                self:linear(LIGHT02_ENTER_SECONDS)
                self:diffusealpha(1)
                self:zoomx(LIGHT02_ZOOM_X_ARRIVE)
                self:linear(LIGHT02_FADE_SECONDS)
                self:zoomx(LIGHT02_ZOOM_X_END)
                self:diffusealpha(0)
            end,
        },
    }
end
t[#t+1] = DanRevealPiece("reveal_white.png", SCREEN_LEFT, SCREEN_CENTER_X, "DanRevealWhite")
t[#t+1] = DanRevealPiece("reveal_red_lines.png", SCREEN_RIGHT,
    SCREEN_CENTER_X + (SCREEN_RIGHT - SCREEN_LEFT) * LIGHT02_RED_END_OFFSET_RATIO, "DanRevealRedLines")

t[#t+1] = Def.Sprite{
    InitCommand=function(self)
        self:diffusealpha(0)
        self:sleep(globalSleep)
        self:diffusealpha(1)
        if STATSMAN:GetCurStageStats():AllFailed() then
            self:Load(THEME:GetPathB("","ScreenEvaluation decorations/DanResult/scre_grade_failed_base"))
        else
            self:Load(THEME:GetPathB("","ScreenEvaluation decorations/DanResult/scre_grade_cleared_base"))
        end
        self:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y)
        self:zoom(0.5)
        self:diffusealpha(0)
        self:sleep(0.75)
        self:diffusealpha(1)
        self:linear(GRADE_REVEAL_SETTLE_SECONDS)
        self:zoom(0.55)
        self:linear(0.2)
        self:zoom(1)
        self:diffusealpha(0)
    end
}

t[#t+1] = Def.Sprite{
    InitCommand=function(self)
        self:diffusealpha(0)
        self:sleep(globalSleep)
        self:diffusealpha(1)
        if STATSMAN:GetCurStageStats():AllFailed() then
            self:Load(THEME:GetPathB("","ScreenEvaluation decorations/DanResult/scre_grade_failed_base"))
        else
            self:Load(THEME:GetPathB("","ScreenEvaluation decorations/DanResult/scre_grade_cleared_base"))
        end
        self:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y)
        self:zoom(0.5)
        self:diffusealpha(0)
        self:sleep(0.75)
        self:diffusealpha(1)
        self:linear(0.5)
        self:zoom(0.66)
        self:diffusealpha(0)
    end
}

return t;