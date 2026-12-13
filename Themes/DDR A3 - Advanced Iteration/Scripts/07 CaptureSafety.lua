-- Protect only the affected engine; do not cache across material installation.
function DDRCaptureIs05()
 if type(ProductVersion)~='function' then return false end
 local version=tostring(ProductVersion())
 return version:match('^0%.5%.0')~=nil or version:match('^0%.5%-git')~=nil
end
function DDRCaptureReady()
 if not DDRCaptureIs05() then return true end
 local dir='/DanceStages/(X) CAPTURE ME/'
 local f=RageFileUtil:CreateRageFile();local ok=f:Open(dir..'LoaderA.lua',1);local text=''
 if ok==true or ok==1 then text=f:ReadBytes(512)or '';f:Close() end
 f:destroy()
 local files
 if text:find('SEM_CAPTURE_OVERWRITE_V4',1,true) then files={'Movie1.mp4','Movie2.mp4','Movie3.mp4'}
 elseif text:find('SEM_CAPTURE_PHASE_V3',1,true) then files={'SEM-Phase00.mp4','SEM-Phase13.mp4','SEM-Phase28.mp4'}
 else return false end
 for _,name in ipairs(files)do if not FILEMAN:DoesFileExist(dir..name)then return false end end
 return true
end
function DDRCaptureBlocked(stage)
 return stage=='(X) CAPTURE ME' and DDRCaptureIs05() and not DDRCaptureReady()
end
