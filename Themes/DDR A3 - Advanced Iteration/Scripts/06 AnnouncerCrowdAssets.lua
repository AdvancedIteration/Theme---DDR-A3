-- Reviewed crowd recordings, independent of external pack filenames.
DDRAnnouncerCrowdAssets={}
local C=DDRAnnouncerCrowdAssets
function C.Enabled()return A3AnnouncerEnabled()end
function C.Family(pack)return A3AnnouncerFamily(pack)end
function C.File(name)
 local path=THEME:GetCurrentThemeDirectory()..'Sounds/AnnouncerCrowd/'..name
 if FILEMAN:DoesFileExist(path)then return path end
end
function C.Crowd(pack,cleared)
 if not C.Enabled() then return nil end
 local family=C.Family(pack)
 local names=cleared and family=='1st' and {'1st-1.wav','1st-2.wav'} or
  cleared and family=='Extreme' and {'Extreme-loud.mp3','Extreme-claps.mp3'} or {}
 local available={}
 for _,name in ipairs(names)do local file=C.File(name);if file then available[#available+1]=file end end
 if #available>0 then return available[math.random(#available)]end
end
