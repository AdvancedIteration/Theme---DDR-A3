local pn = ...
-- Legacy renderers retain lightning/contact effects without the Stealth/glow fallback.
local NOTE_FADE_ENABLE = not (type(ProductVersion)=="function" and tostring(ProductVersion()):match("^0%.4"))
    and not (type(DDRCompatSMFamily)=="function" and DDRCompatSMFamily())
local FALL, OUT, BACK = 0.30, 0.04, 1.00
local STAGE = FALL/4
local height = _screen.h * 0.94
local style = GAMESTATE:GetCurrentStyle()
local count = style:ColumnsPerPlayer()
local reverse = IsReverse(pn)
local direction = reverse and -1 or 1
local baseY = _screen.cy + THEME:GetMetric("Player", reverse and "ReceptorArrowsYReverse" or "ReceptorArrowsYStandard")
local elapsed, saved
local alphaOnly=false
local function NativeAlphaAvailable()
    if type(ProductVersion)~="function" or not tostring(ProductVersion()):match("^0%.5") then return false end
    local ok,mode=pcall(function()return PREFSMAN:GetPreference("GimmickMode")end)
    return ok and mode==true
end
-- Visibility modifiers affect notes, unlike Actor alpha which also hides receptors.
local function Capture()
    if not NOTE_FADE_ENABLE then return end
    if saved then return end
    saved={}
    alphaOnly=NativeAlphaAvailable()
    local ps=GAMESTATE:GetPlayerState(pn)
    for _, level in ipairs({"ModsLevel_Song","ModsLevel_Current"}) do
        local po=ps:GetPlayerOptions(level)
        local record={po=po,values={}}
        if type(po.StealthPastReceptors)=="function" then record.past=po:StealthPastReceptors() end
        for _, method in ipairs({"Stealth","StealthHolds","StealthMines","StealthHoldHeads"}) do
            if type(po[method])=="function" then
                local value=po[method](po)
                if type(value)=="number" then record.values[method]=value end
            end
        end
        if type(po.StealthColor)=="function" then
            local ok,value=pcall(function()return po:StealthColor("ColorType_Alpha")end)
            if ok and type(value)=="number" then record.alpha=value end
        end
        if record.alpha==nil then alphaOnly=false end
        saved[#saved+1]=record
    end
end
local function Notes(amount)
    if not saved then return end
    DDRShockNoteOpacity=DDRShockNoteOpacity or {}
    DDRShockNoteOpacity[pn]=amount
    for _, record in ipairs(saved) do
        local po=record.po
        if record.past ~= nil then po:StealthPastReceptors(true) end
        for method, value in pairs(record.values) do
            if alphaOnly then
                -- Normal Stealth is binary visibility plus glow. Leave it alone.
                -- Negative hold exemptions can cancel an alpha-only fade.
                local normal=(amount<1 and value<0) and 0 or value
                po[method](po,normal,1000000)
            else
                po[method](po,value+(1-value)*(1-amount),1000000)
            end
        end
        if record.alpha then
            po:StealthColor("ColorType_Alpha",record.alpha+(1-record.alpha)*(1-amount),1000000)
        end
    end
end
local function Restore()
    Notes(1)
    for _, record in ipairs(saved or {}) do
        if record.past ~= nil then record.po:StealthPastReceptors(record.past) end
    end
    saved=nil
    if DDRShockNoteOpacity then DDRShockNoteOpacity[pn]=nil end
end
local function Show(self,t)
    local stage=math.min(3,math.floor(t/STAGE))
    local travel=(reverse and baseY or (_screen.h-baseY))+height*.06
    self:y(baseY+direction*travel*stage/3)
    self:diffusealpha(t<FALL and 1 or 0)
    for i=1,count do
        local lane=self:GetChild("Lane" .. i)
        lane:GetChild("Thin"):diffusealpha(stage==0 and 1 or 0)
        lane:GetChild("Glow"):diffusealpha(stage>0 and 1 or 0)
    end
    Notes(t<OUT and math.max(0,1-t/OUT) or math.min(1,(t-OUT)/BACK))
end
local frame=Def.ActorFrame{
    Name="ShockSpark" .. ToEnumShortString(pn),
    InitCommand=function(self)
        DDRShockFallEnabled=DDRShockFallEnabled or {};DDRShockFallEnabled[pn]=true
        self:xy(ShockFieldX(pn),baseY):diffusealpha(0)
        self:SetUpdateFunction(function(s,dt)
            if elapsed==nil then return end
            elapsed=elapsed+dt;Show(s,elapsed)
            if elapsed>=(NOTE_FADE_ENABLE and math.max(FALL,OUT+BACK) or FALL) then Restore();elapsed=nil end
        end)
    end,
    HitMineCommand=function(self)
        if elapsed and elapsed<0.02 then return end
        elapsed=0;Capture();self:stoptweening();Show(self,0)
    end,
    OffCommand=function(self)
        self:SetUpdateFunction(nil);self:diffusealpha(0);Restore();elapsed=nil
        if DDRShockFallEnabled then DDRShockFallEnabled[pn]=nil end
    end,
}
for i=1,count do
    local info=style:GetColumnInfo(pn,i)
    local x=type(info)=="table" and tonumber(info.XOffset) or (i-(count+1)/2)*64
    local group=Def.ActorFrame{Name="Lane" .. i,InitCommand=function(self)self:x(x)end}
    local stripe=(i-1)%4
    group[#group+1]=Def.Sprite{
        Name="Thin",
        Texture=THEME:GetPathG("", "_shared/shock-fall-light 2x1"),
        InitCommand=function(self)
            -- First frame of the two-frame thin sheet; one strip per lane.
            self:pause():vertalign(0):customtexturerect(stripe/8,0,(stripe+1)/8,1)
                :zoomto(64,direction*height):y(-direction*height*.06):diffusealpha(1)
        end,
    }
    group[#group+1]=Def.Sprite{
        Name="Glow",
        Texture=THEME:GetPathG("", "_shared/shock-fall-a"),
        InitCommand=function(self)
            -- Use the user's edited image as-is, without modifying its alpha.
            self:pause():vertalign(0):customtexturerect(stripe/4,0,(stripe+1)/4,1)
                :zoomto(64,direction*height):y(-direction*height*.06):diffusealpha(0)
        end,
    }
    frame[#frame+1]=group
end
return frame
