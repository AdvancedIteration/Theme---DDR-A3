-- 承認済み所属エリア表示。選択・入力・保存・時間切れは_DDRRegister.luaが担当。
local opts = ... or {}
local ZOOM, REFERENCE_Y = 1 / 2.25, 560.25
local CENTRE_X, CENTRE_Y = 480.5, 556.5
local LABEL_OFFSET_X, LABEL_OFFSET_Y = -6, -4
local ROW_DX, ROW_DY, ROW_SECONDS = 48, 36, 0.12
local HALF_ROWS, LABEL_WIDTH, LABEL_SCALE = 3, 176, .75
local PULSE_SECONDS = 0.4
local lastArea, lastCount, lastLang
local function X(v) return (v - 480) * ZOOM end
local function Y(v) return (v - REFERENCE_Y) * ZOOM end
local function Image(name)
    return THEME:GetPathG("", "DDRRegister/" .. name .. ".png", true) or ""
end
local t = Def.ActorFrame {
    Name = "AreaView",
    InitCommand = function(self) lastArea, lastCount, lastLang = nil, nil, nil self:visible(false) end,
    RegPanelCommand = function(self, a)
        local p = a.p
        local shown = p ~= nil and p.step == "area" and p.areas ~= nil and #p.areas > 0
        self:visible(shown)
        if not shown then lastArea, lastCount, lastLang = nil, nil, nil return end
        local n = #p.areas
        local lang = p.areaLang or opts.lang or "ja"
        if p.area == lastArea and n == lastCount and lang == lastLang then return end
        local delta = 0
        if lastArea and lastCount == n and lang == lastLang then
            local distance = (p.area - lastArea) % n
            if distance == 1 then delta = 1 elseif distance == n - 1 then delta = -1 end
        end
        lastArea, lastCount, lastLang = p.area, n, lang
        for offset = -HALF_ROWS, HALF_ROWS do
            local row = self:GetChild("AreaRow" .. tostring(offset + HALF_ROWS + 1))
            local entry = p.areas[(p.area - 1 + offset) % n + 1].entry
            local name = entry[lang == "ja" and "jp" or (lang == "ko" and "kor" or "en")] or entry.en or ""
            row:finishtweening():settext(name):visible(true):zoom(ZOOM * LABEL_SCALE):diffusealpha(1)
            local naturalWidth = row:GetWidth()
            if naturalWidth > 0 then row:zoomx(math.min(ZOOM * LABEL_SCALE, LABEL_WIDTH * ZOOM / naturalWidth)) end
            local x, y = X(CENTRE_X + LABEL_OFFSET_X + offset * ROW_DX),
                Y(CENTRE_Y + LABEL_OFFSET_Y + offset * ROW_DY)
            if delta ~= 0 then
                local before = offset + delta
                if math.abs(before) <= HALF_ROWS then
                    row:xy(X(CENTRE_X + LABEL_OFFSET_X + before * ROW_DX), Y(CENTRE_Y + LABEL_OFFSET_Y + before * ROW_DY))
                else row:xy(x, y):diffusealpha(0) end
                row:linear(ROW_SECONDS):xy(x, y):diffusealpha(1)
            else row:xy(x, y) end
        end
    end,
    LoadActor(THEME:GetPathB("", "_DDRRegisterNameView.lua"), {
        lang = opts.lang, area = true, timerOn = opts.timerOn, seconds = opts.seconds or 30,
    }) .. {Name = "AreaBase"},
    Def.Sprite {
        Name = "AreaArrows", Texture = Image("reg_area_arrows"),
        InitCommand = function(self) self:xy(X(CENTRE_X), Y(CENTRE_Y)):zoom(ZOOM) end,
    },
}
for offset = -HALF_ROWS, HALF_ROWS do
    t[#t + 1] = Def.BitmapText {
        Font = "_hgpgothice-italic 32px",
        Name = "AreaRow" .. tostring(offset + HALF_ROWS + 1),
        InitCommand = function(self) self:halign(.5):valign(.5):zoom(ZOOM):visible(false) end,
    }
end
t[#t + 1] = Def.Sprite {
    Name = "AreaHighlight", Texture = Image("reg_area_highlight"),
    InitCommand = function(self) self:xy(X(CENTRE_X), Y(CENTRE_Y)):zoom(ZOOM):blend("BlendMode_Add") end,
    RegTickCommand = function(self, a)
        local seconds = a.p and a.p.t or 0
        local strength = 0.75 + 0.25 * math.cos(seconds / PULSE_SECONDS * 2 * math.pi)
        self:diffusealpha(strength)
    end,
}
return t
