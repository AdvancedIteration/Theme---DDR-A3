-- 操作説明パネル(NoPane)
-- DDR A3 legacy から移植。フットパネル図(pad.png)からテンキー図(numpad.png)へ、
-- 説明画像も言語別({lang}_TargetOpen / _RecordOpen / _PlayStyle)に変更。
-- 表示とアニメーションのみで、入力処理や状態は持たない。
--
-- 旧アセット(pad.png / TargetOpen.png / RecordOpen.png / Close.png)は未使用のまま残置。

local pn = ...

-- 調整値(2026-09-30。本家どおりテンキーの下端を説明フレームの上端に接し、文字をフレームの中央へ)
local PANE_Y     = -20    -- 説明フレーム(pane)の中心
local PANE_TOP   = -48    -- 説明フレームの絵の上端(pane.png の不透明部 y 8..65 から)
local PAD_GAP    = 0      -- テンキーの下端とフレームの上端の隙間(旧 10)
local PAD_Y      = PANE_TOP - PAD_GAP
local PAD_SHIFT  = PAD_Y - (-58)   -- テンキーと光る枠を一緒に動かす量
local TEXT_Y     = PANE_Y + 0.5    -- フレームの絵の縦の中心
local TEXT_X     = -0.5            -- フレームの絵の横の中心(フレーム原点から)
local TEXT_ZOOM  = 0.9
-- 説明画像ごとの文字の中心のずれ(画像中心からの px。不透明部の実測)
local INK = {
    jp_TargetOpen = {0,0},  jp_RecordOpen = {0,0},   jp_PlayStyle = {-1.5,-1.5},
    en_TargetOpen = {0,0},  en_RecordOpen = {0.5,0}, en_PlayStyle = {-0.5,-1.5},
    kor_TargetOpen = {0,0}, kor_RecordOpen = {3,0},  kor_PlayStyle = {-2,-1},
}
local function TextXY(key)
    local d = INK[Language()..key] or {0,0}
    return TEXT_X - d[1] * TEXT_ZOOM, -d[2] * TEXT_ZOOM
end

-- 共通テーマの4x2アトラスをSpriteとして読み、左矢印のフレームだけ使う。
-- フォントへのimportではこのテーマ側の別アトラスと混同するため、画像を明示する。
local HINT_FONT = ShortcutHintFont()
local ARROW_TEXTURE = DDRCompatAssetPath("/Appearance/Themes/_fallback/Fonts/_game chars 16px 4x2.png")
-- paneの不透明幅は181。左右の内側に余白を残す(親zoom前の座標)。
local INNER_WIDTH = 164
local function FitText(s, text, zoom, width)
    s:settext(text):zoom(zoom)
    local measured = s:GetWidth()
    if measured > 0 then s:zoomx(math.min(zoom, width / measured)) end
end
local function BindingRow(binding)
    local parsed = ShortcutParse(binding)
    if not parsed or parsed.kind ~= "GB" then
        return Def.BitmapText{
            Font=HINT_FONT,
            InitCommand=function(s)
                FitText(s, ShortcutHintLabel(binding,pn), 0.95, INNER_WIDTH)
                if parsed then s:diffuse(color("1,1,0,1")):strokecolor(color("0,0,0,1")) end
            end,
        }
    end
    local parts, width = {}, 0
    for i, button in ipairs(parsed.buttons) do
        if i > 1 then parts[#parts+1]={text="+", width=14}; width=width+14 end
        local rotation = SHORTCUT_HINT_ARROWS[button]
        local w = rotation and 24 or math.max(24, #button*10)
        parts[#parts+1]={text=button, rotation=rotation, width=w}; width=width+w
    end
    local row=Def.ActorFrame{ InitCommand=function(s) s:zoom(math.min(1, INNER_WIDTH/width)) end }
    local x=-width/2
    for _, part in ipairs(parts) do
        local cx=x+part.width/2
        if part.rotation then
            local rotation=part.rotation
            row[#row+1]=Def.Sprite{
                Texture=ARROW_TEXTURE,
                InitCommand=function(s)
                    s:animate(false):setstate(2):setsize(24,24):x(cx):rotationz(rotation)
                end,
            }
        else
            local text, w=part.text,part.width
            row[#row+1]=Def.BitmapText{
                Font=HINT_FONT,
                InitCommand=function(s)
                    s:x(cx); FitText(s, text, 0.95, w)
                    if text~="+" then s:diffuse(color("1,1,0,1")):strokecolor(color("0,0,0,1")) end
                end,
            }
        end
        x=x+part.width
    end
    return row
end

if ShortcutHintMode() == "Binding" then
    local elapsed, index, styleAvailable = 0, 1, ShortcutStyleHintAvailable()
    local t=Def.ActorFrame{
        InitCommand=function(s)
            s:zoom(0.8)
            s:SetUpdateFunction(function(actor, dt)
                local available=ShortcutStyleHintAvailable()
                if available ~= styleAvailable then elapsed=0; index=1; styleAvailable=available; actor:playcommand("ShowHint",{Index=index}) end
                elapsed=elapsed+dt
                if elapsed>=3 then
                    elapsed=elapsed%3; index=index%(styleAvailable and 3 or 2)+1
                    actor:playcommand("ShowHint",{Index=index})
                end
            end)
        end,
        OnCommand=function(s) elapsed=0; index=1; s:playcommand("ShowHint",{Index=1}) end,
        OffCommand=function(s) s:SetUpdateFunction(nil) end,
        Def.Sprite{Texture=Model().."pane", InitCommand=function(s) s:xy(pn==PLAYER_1 and -20 or 20,PANE_Y) end},
    }
    for i, action in ipairs({"PaneScores", "OptionsPopup", "StyleToggle"}) do
        local n, key=i, action
        t[#t+1]=Def.ActorFrame{
            InitCommand=function(s) s:xy(pn==PLAYER_1 and -20 or 20,TEXT_Y):diffusealpha(0) end,
            ShowHintCommand=function(s,p) s:stoptweening():linear(0.15):diffusealpha(p.Index==n and 1 or 0) end,
            BindingRow(ShortcutGet(key,pn))..{OnCommand=function(s) s:y(-11) end},
            Def.BitmapText{
                Font=HINT_FONT,
                InitCommand=function(s) s:y(11); FitText(s, ShortcutHintText(key), 0.9, INNER_WIDTH) end,
            },
        }
    end
    return t
end

local restDelay=ShortcutStyleHintAvailable() and 6 or 3
local legacy = Def.ActorFrame{
    InitCommand=function(s) s:zoom(0.8) end,
    Def.Sprite{
        Texture=Model().."pane",
        InitCommand=function(s)
            s:xy(pn==PLAYER_1 and -20 or 20,PANE_Y):zoom(1)
        end,
    };
    Def.Sprite{
        Texture="numpad.png",
        InitCommand=function(s)
            s:xy(pn==PLAYER_1 and -70 or 70,PAD_Y):valign(1):diffusealpha(0.75):zoom(0.95)
        end,
    };
    Def.ActorFrame{
         InitCommand=function(s) s:x(pn==PLAYER_1 and -20 or 20):y(TEXT_Y) end,
		Def.Sprite{
            Texture=Language().."TargetOpen",
            InitCommand=function(s) s:zoom(1.2):queuecommand("Show") end,
            ShowCommand=function(s) s:zoom(1.2):linear(0.2):zoom(TEXT_ZOOM):xy(TextXY("TargetOpen")):diffusealpha(0.75):queuecommand("Anim") end,
            AnimCommand=function(s) s:sleep(2.45):queuecommand("Stop") end,
            StopCommand=function(s) s:linear(0.2):diffusealpha(0):sleep(restDelay):queuecommand("Show") end,
        };
        Def.Sprite{
            Texture=Language().."RecordOpen",
            InitCommand=function(s) s:diffusealpha(0):sleep(3):queuecommand("Show") end,
            ShowCommand=function(s) s:zoom(1.2):linear(0.2):zoom(TEXT_ZOOM):xy(TextXY("RecordOpen")):diffusealpha(0.75):queuecommand("Anim") end,
            AnimCommand=function(s) s:sleep(2.45):queuecommand("Stop") end,
            StopCommand=function(s) s:linear(0.2):diffusealpha(0):sleep(restDelay):queuecommand("Show") end,
        };
        Def.Sprite{
            Texture=Language().."PlayStyle",
            InitCommand=function(s) s:diffusealpha(0):sleep(restDelay):queuecommand("Show") end,
            ShowCommand=function(s) s:zoom(1.2):linear(0.2):zoom(TEXT_ZOOM):xy(TextXY("PlayStyle")):diffusealpha(0.75):queuecommand("Anim") end,
            AnimCommand=function(s) s:sleep(2.45):queuecommand("Stop") end,
            StopCommand=function(s) s:linear(0.2):diffusealpha(0):sleep(restDelay):queuecommand("Show") end,
        };
    };
    Def.ActorFrame{
        InitCommand=function(s) s:xy(pn==PLAYER_1 and -70 or 70,-95 + PAD_SHIFT) end,
        Def.ActorFrame{
            Name="Detail",
            InitCommand=function(s)
                s:queuecommand("Show")
            end,
            ShowCommand=function(s) s:linear(0.2):diffusealpha(1):queuecommand("Anim") end,
            AnimCommand=function(s) s:diffuseramp():effectcolor1(Color.White):effectcolor2(Alpha(Color.White,0.25)):effectperiod(0.35):sleep(2.45):queuecommand("Stop") end,
            StopCommand=function(s) s:stopeffect():linear(0.2):diffusealpha(0):sleep(restDelay):queuecommand("Show") end,
            Def.Sprite{
                Texture=Model().."glow",
                InitCommand=function(s) s:x(-20):y(-2) end,
            };
        };
        Def.ActorFrame{
            Name="Scores",
            InitCommand=function(s)
                s:diffusealpha(0):sleep(3)
                s:queuecommand("Show")
            end,
            ShowCommand=function(s) s:linear(0.2):diffusealpha(1):queuecommand("Anim") end,
            AnimCommand=function(s) s:diffuseramp():effectcolor1(Color.White):effectcolor2(Alpha(Color.White,0.25)):effectperiod(0.35):sleep(2.45):queuecommand("Stop") end,
            StopCommand=function(s) s:stopeffect():linear(0.2):diffusealpha(0):sleep(restDelay):queuecommand("Show") end,
            Def.Sprite{
                Texture=Model().."glow",
                InitCommand=function(s) s:x(20):y(-45) end,
            };
        };
        Def.ActorFrame{
            Name="PlayStyle",
            InitCommand=function(s)
                s:diffusealpha(0):sleep(restDelay)
                s:queuecommand("Show")
            end,
            ShowCommand=function(s) s:linear(0.2):diffusealpha(1):queuecommand("Anim") end,
            AnimCommand=function(s) s:diffuseramp():effectcolor1(Color.White):effectcolor2(Alpha(Color.White,0.25)):effectperiod(0.35):sleep(2.45):queuecommand("Stop") end,
            StopCommand=function(s) s:stopeffect():linear(0.2):diffusealpha(0):sleep(restDelay):queuecommand("Show") end,
            Def.Sprite{
                Texture=Model().."glow",
                InitCommand=function(s) s:x(20):y(-2) end,
            };
        };
    };
};
if not ShortcutStyleHintAvailable() then
    table.remove(legacy[3],3) -- 説明画像のPlayStyle
    table.remove(legacy[4],3) -- 対応するテンキーの光る枠
end
return legacy
