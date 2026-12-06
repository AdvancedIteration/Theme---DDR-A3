-- 承認済みH基準の名前入力表示。入力・保存・段階変更は_DDRRegister.luaが担当する。
local opts = ... or {}
local ZOOM = 1 / 2.25
local PANEL_REFERENCE_Y = 560.25
local BOARD_Y, FOOTER_Y = 548.5, 965
local KEY_PERIOD, NAME_PERIOD = 0.4, 0.92
local MAX_NAME = 8
-- Borders measured from the shared board itself, in its 580px coordinate system.
local NAME_BORDERS = {171.757,216.208,260.646,305.296,349.914,394.375,439.020,483.885,529.296}
local NAME_TEXT_Y, NAME_CURSOR_Y = 384, 383.5
local NAME_SCALE_Y = 1.30 * ZOOM
local NAME_SCALE_X = NAME_SCALE_Y * 23 / 14
local NAME_ATLAS = "/" .. THEME:GetCurrentThemeDirectory():gsub("^/+", "") .. "Fonts/ProfileText 24px  [main] 15x15 (doubleres).png"
-- Source rectangles include one antialiasing pixel around the measured ink.
-- Each glyph is centered by its ink, bypassing the font's advance and bearings.
local NAME_GLYPHS = {
    ["!"]={91,16,10,36,4,34},
    ["$"]={273,11,29,46,13.5,34},
    ["&"]={399,16,34,37,16,34.5},
    ["-"]={855,34,17,8,7.5,38},
    ["."]={923,42,10,10,4,47},
    ["0"]={82,84,27,36,12.5,34},
    ["1"]={148,84,18,36,8,34},
    ["2"]={210,84,28,36,13,34},
    ["3"]={274,84,27,36,12.5,34},
    ["4"]={337,84,28,36,13,34},
    ["5"]={402,84,27,36,12.5,34},
    ["6"]={466,84,27,36,12.5,34},
    ["7"]={531,84,26,36,12,34},
    ["8"]={593,84,29,36,13.5,34},
    ["9"]={658,84,27,36,12.5,34},
    ["?"]={83,152,25,36,11.5,34},
    ["A"]={205,152,37,36,17.5,34},
    ["B"]={273,152,31,36,14.5,34},
    ["C"]={335,152,34,36,16,34},
    ["D"]={400,152,33,36,15.5,34},
    ["E"]={466,152,28,36,13,34},
    ["F"]={532,152,26,36,12,34},
    ["G"]={591,152,34,37,16,34.5},
    ["H"]={656,152,31,36,14.5,34},
    ["I"]={731,152,10,36,4,34},
    ["J"]={786,152,25,36,11.5,34},
    ["K"]={848,152,34,36,16,34},
    ["L"]={916,152,27,36,12.5,34},
    ["M"]={12,220,39,36,18.5,34},
    ["N"]={80,220,31,36,14.5,34},
    ["O"]={142,220,36,36,17,34},
    ["P"]={210,220,29,36,13.5,34},
    ["Q"]={270,220,36,40,17,36},
    ["R"]={336,220,32,36,15,34},
    ["S"]={400,220,31,36,14.5,34},
    ["T"]={465,220,31,36,14.5,34},
    ["U"]={528,220,32,36,15,34},
    ["V"]={591,220,34,36,16,34},
    ["W"]={648,220,48,36,23,34},
    ["X"]={718,220,36,36,17,34},
    ["Y"]={782,220,36,36,17,34},
    ["Z"]={848,220,31,36,14.5,34},
}
local TIMER_X, TIMER_Y = 116, (SCREEN_TOP or 0) + 30 - (SCREEN_CENTER_Y + 9)
local lang = opts.lang or "ja"
local STAGE = opts.area and "area" or "name"
local screen = opts.area and "area" or (opts.rename and "rename" or "name")
local lastName

local function X(px) return (px - 480) * ZOOM end
local function Y(px) return (px - PANEL_REFERENCE_Y) * ZOOM end
local function Round(v)
    local n = math.floor(v)
    if v - n == .5 then return n % 2 == 0 and n or n + 1 end
    return math.floor(v + .5)
end
local function Image(name)
    return THEME:GetPathG("", "DDRRegister/" .. name .. ".png", true) or ""
end
local function LoadImage(actor, path)
    if path == "" then actor:visible(false) return false end
    actor:Load(path):visible(true)
    return true
end
local function NameStrength(seconds)
    local phase = seconds % NAME_PERIOD
    if phase < .36 then return 1 end
    if phase < .46 then return (.46 - phase) / .10 end
    if phase < .82 then return 0 end
    return (phase - .82) / .10
end
local function Slot(index)
    local a, b = NAME_BORDERS[index]+190, NAME_BORDERS[index+1]+190
    return (a+b)/2, b-a
end
local function Sprite(name, file, init)
    local path = Image(file)
    return Def.Sprite {
        Name = name, Texture = path ~= "" and path or nil,
        InitCommand = function(self)
            self:zoom(ZOOM)
            if init then init(self) end
        end,
    }
end

local t = Def.ActorFrame {
    Name = "NameEntryView",
    InitCommand = function(self)
        lastName = nil
        self:visible(false)
    end,
    RegPanelCommand = function(self, a) self:visible(a.p ~= nil and a.p.step == STAGE) end,
    RegTickCommand = function(self, a)
        local p = a.p
        if not p or p.step ~= STAGE then self:visible(false) return end
        self:visible(true)
        local name = p.name or ""
        if lastName ~= name then
            lastName = name
            for i = 1, MAX_NAME do
                local actor = self:GetChild("NameGlyph" .. i)
                local ch = name:sub(i, i)
                local glyph = NAME_GLYPHS[ch]
                if glyph then
                    local x, width = Slot(i)
                    local texture = actor:GetTexture()
                    local u = texture:GetImageWidth() / (960 * texture:GetTextureWidth())
                    local v = texture:GetImageHeight() / (1020 * texture:GetTextureHeight())
                    local scaleX = ch == "I" and 2.30*ZOOM or NAME_SCALE_X
                    scaleX = math.min(scaleX, (width-3)*ZOOM/glyph[5])
                    if ch == "M" then scaleX = math.max(0, scaleX-2.25*ZOOM/glyph[5]) end
                    actor:customtexturerect(glyph[1]*u, glyph[2]*v,
                        (glyph[1]+glyph[3])*u, (glyph[2]+glyph[4])*v)
                        :xy(X(x), Y(NAME_TEXT_Y)+(glyph[6]-34)*NAME_SCALE_Y/2)
                        :zoomto(glyph[3]*scaleX/2, glyph[4]*NAME_SCALE_Y/2):visible(true)
                else actor:visible(false) end
            end
        end
        local cursor = self:GetChild("NameCursor")
        if not opts.area and #name < MAX_NAME and p.autoNameHold == nil then
            local x, width = Slot(#name + 1)
            local w = width - 5
            cursor:xy(X(x), Y(NAME_CURSOR_Y))
                :zoomto((w+10)*ZOOM,55*ZOOM)
                :visible(true):diffusealpha(NameStrength(p.t or 0))
        else cursor:visible(false) end
        if not opts.area then
            local r, c = p.row or 1, p.col or 1
            if r == 5 and c == 10 then c = 9 end
            local wide = r == 5 and c == 9
            local w = wide and 100 or 45
            local x = 235 + (c - 1) * 49 + 23 + (wide and 24.5 or 0)
            local y = 437 + (r - 1) * 49
            local pulse = .5 + .5 * math.cos((p.t or 0) * 2 * math.pi / KEY_PERIOD)
            self:GetChild("KeyHighlight"):xy(X(x), Y(y)):zoomto(w * ZOOM, 45 * ZOOM)
                :visible(true):diffusealpha(.5 + .5 * pulse)
        end
        local timer = self:GetChild("NameTimer")
        local showTimer = not opts.timerOn or opts.timerOn()
        timer:visible(showTimer)
        MenuTimerSetVisualTime(timer, showTimer and (opts.seconds or 99) - (p.t or 0) or nil)
    end,
    LoadActor(THEME:GetPathB("", "_DDRRegisterTypography"), {kind="board", screen=screen, lang=lang}) .. {
        Name="NameBoard", InitCommand=function(self) self:y(Y(BOARD_Y)) end,
    },
    Def.Sprite {
        Name = "NameCursor", Texture = Image("reg_name_cursor40"),
        InitCommand = function(self) self:zoom(ZOOM):blend("BlendMode_Add"):visible(false) end,
    },
}
for i = 1, MAX_NAME do
    t[#t + 1] = Def.Sprite {
        Name = "NameGlyph" .. i, Texture = NAME_ATLAS,
        InitCommand = function(self)
            self:pause():halign(.5):valign(.5):shadowlength(0):visible(false)
        end,
    }
end
if not opts.rename then
    t[#t+1] = LoadActor(THEME:GetPathB("", "_DDRRegisterTypography"), {screen=screen, lang=lang}) .. {
        Name="NameFooter", InitCommand=function(self) self:y(Y(FOOTER_Y)) end,
    }
end
if not opts.area then
    t[#t + 1] = Sprite("KeyHighlight", "reg_shared_key_cursor", function(self)
        self:blend("BlendMode_Add"):visible(false)
    end)
    -- The shared cursor is drawn over the keyboard face.
end
local timer = Def.ActorFrame {
    Name = "NameTimer",
    InitCommand = function(self) self:xy(TIMER_X, TIMER_Y) end,
    MenuTimerVisual(),
}
t[#t + 1] = timer
return t
