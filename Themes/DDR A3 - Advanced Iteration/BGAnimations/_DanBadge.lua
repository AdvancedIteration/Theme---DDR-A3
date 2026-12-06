-- Login/logout Dan slot. Existing entrance/exit commands belong to the outer frame.
-- Only Dan11 animates; all other ranks retain the original texture and layout.
local PERIOD_SECONDS = 0.80
local TEXT_WIDTH_MAX = 1.018
local WHITE_MIX_MAX = 0.13
local BACKGROUND_ALPHA_MIN = 0.76
local SOFT_ALPHA_MAX = 0.75
local TEXTURE_ZOOM = 0.25 -- Assets use four raster pixels per theme-coordinate pixel.
local PIVOT = { Japanese = {-1, -0.5}, English = {0, 0.5}, Korean = {1, 0.5} }

local attrs = ... or {}
local originalInit = attrs.InitCommand
local active, elapsed, currentKey = false, 0, nil
local visual, background, backgroundWhite, letters, textWhite, softText, softWhite

local function Piece(name)
    return Def.Sprite {
        Name = name,
        InitCommand = function(s) s:zoom(TEXTURE_ZOOM) end,
    }
end

local function Bind(s)
    visual = s:GetChild("Kaiden")
    background = visual:GetChild("Background")
    backgroundWhite = background:GetChild("BackgroundWhite")
    letters = visual:GetChild("Letters")
    textWhite = letters:GetChild("TextWhite")
    softText = letters:GetChild("SoftText")
    softWhite = letters:GetChild("SoftWhite")
end

local function ApplyPulse(p)
    background:diffusealpha(BACKGROUND_ALPHA_MIN + (1 - BACKGROUND_ALPHA_MIN) * p)
    backgroundWhite:diffusealpha(WHITE_MIX_MAX * p)
    letters:zoomx(1 + (TEXT_WIDTH_MAX - 1) * p):zoomy(1)
    -- Text itself always remains opaque. White/soft overlays never dim the base.
    textWhite:diffusealpha(WHITE_MIX_MAX * p)
    softText:diffusealpha(SOFT_ALPHA_MAX * p)
    softWhite:diffusealpha(WHITE_MIX_MAX * SOFT_ALPHA_MAX * p)
end

attrs.InitCommand = function(s)
    if originalInit then originalInit(s) end
    s:SetUpdateFunction(function(root, dt)
        if not active then return end
        elapsed = (elapsed + dt) % PERIOD_SECONDS
        ApplyPulse((1 - math.cos(2 * math.pi * elapsed / PERIOD_SECONDS)) * 0.5)
    end)
end

attrs.SetDanCommand = function(s, p)
    p = p or {}
    local lang = PIVOT[p.Language] and p.Language or "Japanese"
    local key = tostring(p.Path or "") .. "|" .. tostring(p.DanFile or "") .. "|" .. lang
    if key == currentKey then return end -- Never reload textures/restart pulses on refresh.
    currentKey = key
    Bind(s)
    active = p.DanFile == "Dan11"
    local static = s:GetChild("StaticDan")
    static:visible(not active)
    visual:visible(active)
    if not active then
        if p.Path and p.Path ~= "" then static:Load(p.Path):zoom(1) end
        return
    end
    local function Path(file)
        -- Explicit extensions prevent prefix-based texture collisions.
        return THEME:GetPathG("", "ScreenSelectProfile/KaidenEffects/" .. file .. ".png")
    end
    local pivot = PIVOT[lang]
    visual:xy(pivot[1], pivot[2])
    background:GetChild("BackgroundNormal"):Load(Path("background")):zoom(TEXTURE_ZOOM)
    backgroundWhite:Load(Path("background_white")):zoom(TEXTURE_ZOOM)
    letters:GetChild("TextNormal"):Load(Path(lang .. "_text")):zoom(TEXTURE_ZOOM):diffusealpha(1)
    textWhite:Load(Path(lang .. "_white")):zoom(TEXTURE_ZOOM)
    softText:Load(Path(lang .. "_soft")):zoom(TEXTURE_ZOOM)
    softWhite:Load(Path(lang .. "_soft_white")):zoom(TEXTURE_ZOOM)
    elapsed = 0
    ApplyPulse(0)
end

attrs[#attrs + 1] = Def.Sprite { Name = "StaticDan" }
attrs[#attrs + 1] = Def.ActorFrame {
    Name = "Kaiden",
    InitCommand = function(s) s:visible(false) end,
    Def.ActorFrame {
        Name = "Background",
        Piece("BackgroundNormal"), Piece("BackgroundWhite"),
    },
    Def.ActorFrame {
        Name = "Letters",
        Piece("TextNormal"), Piece("TextWhite"), Piece("SoftText"), Piece("SoftWhite"),
    },
}
return Def.ActorFrame(attrs)
