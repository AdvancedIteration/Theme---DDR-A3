-- The Manager disabled FastLoad for this launch. A running post-load screen is
-- the acknowledgement; interrupted startup leaves the revision unacknowledged.
local function read(path)
 local f=RageFileUtil:CreateRageFile();local value
 if f:Open(path,1)then value=f:Read();f:Close()end;f:destroy();return value
end
return Def.ActorFrame{InitCommand=function(s)
 local revision=read("Save/ManagerContentLoadRequest.txt")
 if not revision or not revision:match("^[0-9a-f]+$")or #revision~=64 then return end
 Trace("[ManagerCache] waiting for post-load screen")
 local started=GetTimeSinceStart()
 s:SetUpdateFunction(function()
  if GetTimeSinceStart()-started<1 then return end
  local top=SCREENMAN:GetTopScreen()
  if not top or top:IsTransitioning()or top:GetName():find("Loading")then return end
  s:SetUpdateFunction(nil)
  local ok=pcall(function()
   PREFSMAN:SetPreference("FastLoad",true)
   local has=pcall(function()PREFSMAN:GetPreference("FastLoadAdditionalSongs")end)
   if has then PREFSMAN:SetPreference("FastLoadAdditionalSongs",true)end
  end)
  if not ok then Trace("[ManagerCache] could not restore FastLoad; revision remains dirty");return end
  local f=RageFileUtil:CreateRageFile()
  if f:Open("Save/ManagerContentLoaded.txt",2)then f:Write(revision);f:Flush();f:Close();Trace("[ManagerCache] content loaded; FastLoad ON revision="..revision)end
  f:destroy()
 end)
end}
