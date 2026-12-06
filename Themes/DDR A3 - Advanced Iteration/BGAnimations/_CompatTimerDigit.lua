-- Screen-owned mirrors for native timer digits without LoadFromFont.
local source=assert(DDR_TIMER_DIGIT_PENDING,"missing timer digit")
local timer=assert(DDR_TIMER_OWNER_PENDING,"missing timer owner")
local function Text(name,font) return Def.BitmapText{Name=name,Font=font,InitCommand=function(s) s:visible(false) end} end
return Def.ActorFrame{
 Name="CompatTimer"..source:GetName(),
 InitCommand=function(s)
  s:draworder(191)
  s:SetUpdateFunction(function(frame)
   if MenuTimerActor()~=timer or MenuTimerHasVisualDigits(timer) then frame:visible(false);return end
   source:visible(false)
   local zx,zy=timer:GetZoomX(),timer:GetZoomY()
   frame:xy(timer:GetX()+source:GetX()*zx,timer:GetY()+source:GetY()*zy)
    :zoomx(source:GetZoomX()*zx):zoomy(source:GetZoomY()*zy)
    :diffusealpha(source:GetDiffuseAlpha()*timer:GetDiffuseAlpha()):visible(timer:GetVisible())
   local text=source:GetText();local active=MenuTimerNumberFont()=="BlueTimerNumbers" and "White" or "Gold"
   local warning=timer:GetSeconds()<=10
   for _,name in ipairs({"Gold","White"}) do
    local child=frame:GetChild(name)
    child:visible(name==active)
    if child.lastText~=text then child:settext(text);child.lastText=text end
    if child.warning~=warning then
     child.warning=warning;child:stopeffect():diffuse(Color.White)
     if warning then child:diffuseshift():effectperiod(1):effectcolor1(Color.White):effectcolor2(Color.Red) end
    end
   end
  end)
 end,
 OffCommand=function(s) s:SetUpdateFunction(nil) end,
 Text("Gold","GoldTimerNumbers"),Text("White","BlueTimerNumbers"),
}
