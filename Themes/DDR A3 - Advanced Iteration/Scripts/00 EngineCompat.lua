-- Capabilities shared by stock SM5.1 and ITGmania; OutFox keeps its own renderer.
function DDRCompatSMFamily()
 local version=type(ProductVersion)=="function" and tostring(ProductVersion()) or ""
 if version:match("^0%.[45]") then return false end
 local family=type(ProductFamily)=="function" and tostring(ProductFamily()) or ""
 return family=="StepMania" or family=="ITGmania"
end
function DDRCompatAssetPath(path)
 if FILEMAN:DoesFileExist(path) then return path end
 local candidate=path:gsub("^/Appearance/Themes/","/Themes/"):gsub("^/Appearance/NoteSkins/","/NoteSkins/")
 return FILEMAN:DoesFileExist(candidate) and candidate or path
end
-- At the standard Sudden midpoint (180px), fade over 64px: far edge=212px.
-- This native metric is shared by CONSTANT; its width scales with the midpoint.
function DDRCompatFarFadePercent() return DDRCompatSMFamily() and (64/212) or 0 end
-- Personal score panels must not substitute machine scores for a native guest.
function DDRCompatPersonalScoreProfile(pn)
 if PROFILEMAN:IsPersistentProfile(pn) then return PROFILEMAN:GetProfile(pn) end
 if DDRCompatSMFamily() then return nil end
 return PROFILEMAN:GetMachineProfile()
end
function DDRCompatDrawFadeAvailable(ps)
 local po=ps and ps:GetPlayerOptions("ModsLevel_Current")
 return DDRCompatSMFamily() and po and type(po.DrawSize)=="function" and DDRCompatFarFadePercent()>0
end
function DDRCompatRestoreDrawFade(state,ps)
 if not state.drawFadeSaved or not ps then return end
 for level,saved in pairs(state.drawFadeSaved) do
  local po=ps:GetPlayerOptions(level)
  if state.drawFadeLast and math.abs((po:DrawSize() or 0)-state.drawFadeLast)<.0001 then po:DrawSize(saved.draw,1000) end
  if po:Sudden()==0 then po:Sudden(saved.sudden,1000) end
 end
 state.drawFadeSaved=nil
end
function DDRCompatApplyDrawFade(state,ps,center)
 local fade=DDRCompatFarFadePercent()
 local base=THEME:GetMetric("Player","DrawDistanceBeforeTargetsPixels")
 assert(type(base)=="number" and base>0,"invalid native draw distance")
 local current=ps:GetPlayerOptions("ModsLevel_Current")
 local scale=(1+.5*math.abs(current:Tilt() or 0))*(1+math.abs(current:Mini() or 0))
 -- Put the midpoint of the native, continuous far-edge alpha ramp at the requested line.
 local distance=math.max(1,center/(1-fade/2))
 local draw=distance/(base*scale)-1
 state.drawFadeSaved=state.drawFadeSaved or {}
 for _,level in ipairs({"ModsLevel_Song","ModsLevel_Current"}) do
  local po=ps:GetPlayerOptions(level)
  if not state.drawFadeSaved[level] then state.drawFadeSaved[level]={draw=po:DrawSize() or 0,sudden=po:Sudden() or 0} end
  po:Sudden(0,1000);po:DrawSize(draw,1000)
 end
 state.drawFadeLast=draw
 if not state.drawFadeLogged then
  state.drawFadeLogged=true
  Trace("[EngineCompat] transparent-far-fade pn="..tostring(state.pn).." center="..center.." distance="..distance.." DrawSize="..draw)
 end
 return true
end
