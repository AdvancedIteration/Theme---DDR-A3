-- One geometry for every folder with a banner, whether collapsed or expanded.
local banner=assert(loadfile(THEME:GetPathG('', 'MusicWheelItem/BannerDef.lua')))()
local M={}
function M.Want(p) return p and not p.CourseFolder and banner.WantFor(p.Text) or false end
function M.LampX(side) return side < 0 and -243.425 or 242.425 end
function M.CursorY(p) return M.Want(p) and banner.BANNER_CURSOR_Y or 0 end
function M.CursorX(p,side) return side * (M.Want(p) and banner.BANNER_W / 2 or 287) end
function M.TextY(p)
 if not p or (p.Text~="FIRST STEP" and p.Text~="NEXT STEP") then return 0 end
 local korean=(type(Language)=="function" and Language()=="kor_") or tostring(THEME:GetCurLanguage()):sub(1,2)=="ko"
 return korean and 6 or 2
end
function M.TextZoom(p) return M.Want(p) and 18 / 20 or 1 end
function M.Apply(s,p,kind)
 if not p or p.Index==nil then return end
 local event=M.Want(p)
 local name=event and (kind=='halo' and 'event_halo' or Model()..'event_'..kind) or (kind=='halo' and 'flash_bar' or Model()..kind)
 if event and kind=='normal' then name=Model()..'event' end
 local path=THEME:GetPathG('', 'MusicWheelItem/'..name..'.png')
 -- Both folder definitions already start with the ordinary texture.
 -- Reloading the identical path leaks a reference on SM5 and ITGmania.
 if s.eventBarPath~=path then
  if event or s.eventBarPath then s:Load(path) end
  s.eventBarPath=path
 end
 if event or kind~='flash' then s:zoom(0.91) else s:zoomx(0.915):zoomy(0.76) end
 return event
end
return M
