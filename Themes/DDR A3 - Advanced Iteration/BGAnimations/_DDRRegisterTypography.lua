-- Registration typography. Coordinates use the approved source-art dimensions.
local opts = ... or {}
local lang = opts.lang or "ja"
local screen = opts.screen or "name"
local zoom = 1 / 2.25
local blue = type(Model) == "function" and Model() == "blue_"
local goldMove, goldConfirm, blueConfirm = "F", "G", "E"
local blueDirections = {"C", "D", "A", "B"} -- left, right, up, down
local font = lang == "ko" and "Korean/_ddrkorean mixed 20px" or "Japanese/_dfghsgothic-w9 20px"
local inkHeight = lang == "ko" and 19 or 16

local headings = {
    ja = {["name"]={"DANCER NAMEを登録します。","名前を入力してください。"},["rename"]={"DANCER NAMEを変更します。","名前を入力してください。"},["area"]={"所属エリアを登録します。","エリアを選択してください。"}},
    en = {["name"]={"Register a DANCER NAME.","Enter the name you want to use."},["rename"]={"Change your DANCER NAME.","Enter the name you want to use."},["area"]={"Select your AREA."}},
    ko = {["name"]={"DANCER NAME을 등록합니다.","이름을 입력해 주세요."},["rename"]={"DANCER NAME을 변경합니다.","이름을 입력해 주세요."},["area"]={"소속 지역을 등록합니다.","지역을 선택해 주세요."}},
}
local footers = {
    ja = {["name"]={"ボタンで選択。","ボタンで決定してください。"},["area"]={"ボタンで選択。","ボタンで決定してください。"},["consent"]={"ボタンで選択。","ボタンで決定してください。"}},
    en = {["name"]={"Select with the direction buttons.","Confirm with the Start button."},["area"]={"Select with the buttons.","Confirm with the button."},["consent"]={"Select with the buttons.","Confirm with the button."}},
    ko = {["name"]={"버튼으로 선택.","버튼으로 결정해 주세요."},["area"]={"버튼으로 선택.","버튼으로 결정해 주세요."},["consent"]={"버튼으로 선택.","버튼으로 결정해 주세요."}},
}
local metrics = {
    ["name_ja"] = {["heading"]={{48,44,410,26},{46,80,340,26}},["footer"]={{176,44,183,27},{176,81,357,28}}},
    ["rename_ja"] = {["heading"]={{48,44,410,25},{46,80,340,26}},["footer"]={{176,44,183,27},{176,81,357,28}}},
    ["area_ja"] = {["heading"]={{46,44,340,26},{47,80,369,26}},["footer"]={{176,44,183,27},{176,81,357,28}}},
    ["consent_ja"] = {["footer"]={{177,43,182,27},{177,80,356,27}}},
    ["name_en"] = {["heading"]={{48,44,384,27},{48,80,474,26}},["footer"]={{106,43,449,22},{105,81,408,22}}},
    ["rename_en"] = {["heading"]={{47,44,421,26},{48,80,474,26}},["footer"]={{106,43,449,22},{105,81,408,22}}},
    ["area_en"] = {["heading"]={{47,44,259,26}},["footer"]={{106,43,449,22},{105,81,408,22}}},
    ["consent_en"] = {["footer"]={{149,47,379,24},{159,84,359,22}}},
    ["name_ko"] = {["heading"]={{47,44,472,22},{48,80,304,22}},["footer"]={{178,44,193,23},{178,81,324,24}}},
    ["rename_ko"] = {["heading"]={{47,44,472,22},{48,80,304,22}},["footer"]={{178,44,193,23},{178,81,324,24}}},
    ["area_ko"] = {["heading"]={{47,44,335,22},{47,80,305,22}},["footer"]={{178,44,193,23},{178,81,324,24}}},
    ["consent_ko"] = {["footer"]={{178,44,193,23},{178,81,324,24}}},
}
local legend = {ja={"で移動","で決定"},en={"Move","Confirm"},ko={"로 이동","로 결정"}}

local function Label(value, x, y, width, height, topColor, bottomColor)
    return Def.BitmapText {
        Font = font,
        Text = value,
        InitCommand = function(s)
            local z = zoom * height / inkHeight
            local naturalWidth = s:GetWidth()
            if naturalWidth > 0 then z = math.min(z, width * zoom / naturalWidth) end
            s:halign(0):valign(.5):xy(x*zoom,y*zoom):zoom(z)
                :shadowlength(0):strokecolor(color("0,0,0,0"))
            if topColor then s:diffusetopedge(color(topColor)):diffusebottomedge(color(bottomColor)) end
        end,
    }
end

local function Heading(value, x, y, width, height)
    local latin = "DANCER NAME"
    if lang ~= "ja" or value:sub(1, #latin) ~= latin then
        return Label(value, x, y, width, height, "#FFFFFF", "#FF54D0")
    end
    local parts = {}
    for i = 1, #latin do parts[i] = latin:sub(i,i) end
    parts[#parts+1] = value:sub(#latin+1)
    local gap = 1.5
    local frame = Def.ActorFrame {
        InitCommand = function(self) self:xy(x*zoom,y*zoom) end,
        OnCommand = function(self)
            local widths, total = {}, gap*(#parts-1)
            for i, part in ipairs(parts) do
                local glyph = self:GetChild("HeadingPart"..i)
                widths[i] = part == " " and 6 or glyph:GetWidth()
                total = total + widths[i]
            end
            local scale = math.min(zoom*height/inkHeight, width*zoom/total)
            local left = 0
            for i in ipairs(parts) do
                self:GetChild("HeadingPart"..i):x(left*scale):zoom(scale)
                left = left + widths[i] + gap
            end
        end,
    }
    for i, part in ipairs(parts) do
        local item = Label(part, 0, 0, width, height, "#FFFFFF", "#FF54D0")
        item.Name = "HeadingPart"..i
        frame[#frame+1] = item
    end
    return frame
end

local function Button(value, x, y, z)
    return Def.BitmapText {
        Font = "DDRRegister buttons", Text = value,
        InitCommand = function(s)
            s:xy(x*zoom,(y+3)*zoom):zoom(zoom*z):shadowlength(0)
        end,
    }
end

local t = Def.ActorFrame {}
local boxes = metrics[screen.."_"..lang]
if opts.kind == "board" then
    local base = screen == "area" and "reg_shared_area_base" or "reg_shared_name_base"
    t[#t+1] = Def.Sprite {
        Texture = THEME:GetPathG("", "DDRRegister/"..base..".png"),
        InitCommand = function(s) s:zoom(zoom) end,
    }
    if screen ~= "area" then
        t[#t+1] = Def.Sprite {
            Texture = THEME:GetPathG("", "DDRRegister/reg_name_keys_"..lang..".png"),
            InitCommand = function(s) s:xy((436-290)*zoom,(392-307.5)*zoom):zoom(zoom) end,
        }
    end
    for i, line in ipairs(headings[lang][screen]) do
        local box = boxes.heading[i]
        t[#t+1] = Heading(line, box[1]-290, box[2]+box[4]/2-307.5, 531-box[1]-5, box[4])
    end
    local y = (screen == "area" and 480 or 438)-307.5
    if blue then
        for i, icon in ipairs(blueDirections) do
            t[#t+1] = Button(icon, 57+(i-1)*22-290, y, .75)
        end
    else
        t[#t+1] = Button(goldMove, 89-290, y, .9)
    end
    t[#t+1] = Label(legend[lang][1], (blue and 140 or 117)-290, y, 131, 21)
    local right = screen == "area" and 560 or 531
    local textX = right-118
    t[#t+1] = Button(blue and blueConfirm or goldConfirm, textX-22-290, y, .9)
    t[#t+1] = Label(legend[lang][2], textX-290, y, right-5-textX, 21)
else
    local directions = blue and (screen == "consent" and {blueDirections[1],blueDirections[2]} or blueDirections) or {goldMove}
    local first, pitch = 121, 29
    local last = first + (#directions-1)*pitch
    local left = math.max(170,last+21,boxes.footer[1][1])
    local right = (screen == "name" and 580) or (screen == "area" and 609) or 629
    -- Match the panel's existing footer backplate and keep the underlying prompt covered.
    t[#t+1] = Def.Sprite {
        Texture = THEME:GetPathG("", "DDRRegister/reg_shared_footer_back.png"),
        InitCommand = function(s) s:zoomto(560*zoom,110*zoom) end,
    }
    for i, line in ipairs(footers[lang][screen]) do
        local box = boxes.footer[i]
        local y = box[2]+box[4]/2-78
        local height = box[4] * (lang == "ja" and .86 or 1)
        t[#t+1] = Label(line, left-339, y, right-5-left, height, "#FFF524", "#FF9900")
        if i == 1 then
            for j, icon in ipairs(directions) do
                t[#t+1] = Button(icon, first+(j-1)*pitch-339, y, 1)
            end
        else
            t[#t+1] = Button(blue and blueConfirm or goldConfirm, (first+last)/2-339, y, 1)
        end
    end
end
return t
