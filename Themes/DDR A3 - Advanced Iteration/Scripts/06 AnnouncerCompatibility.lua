-- Reviewed Manager choices take priority; known installed aliases work without a mapping.
local mapping = {}
local path = THEME:GetCurrentThemeDirectory() .. "Manager/announcer-map.lua"
if not FILEMAN:DoesFileExist(path) then
    path = THEME:GetCurrentThemeDirectory() .. "Step Environment Manager/announcer-map.lua"
end
if FILEMAN:DoesFileExist(path) then
    local ok, result = pcall(function() return loadfile(path)() end)
    if ok and type(result) == "table" then mapping = result end
end
local aliases={
 ["DDR 1st Mix"]="1st",
 ["1st Mix"]="1st",
 ["DDR A"]="A",
 ["A"]="A",
 ["DDR X"]="A",
 ["X"]="A",
 ["DDR X (Version 2)"]="A",
 ["DDR X2"]="A",
 ["X2"]="A",
 ["DDR X3"]="A",
 ["X3"]="A",
 ["DDR X3 VS 2ndMIX"]="A",
 ["X3 VS 2ndMIX"]="A",
 ["DDR A20"]="A",
 ["A20"]="A",
 ["DDR A20 PLUS"]="A",
 ["A20 PLUS"]="A",
 ["DDR A3"]="A",
 ["A3"]="A",
 ["DDR 2013"]="A",
 ["2013"]="A",
 ["DDR 2014"]="A",
 ["2014"]="A",
 ["DDR Extreme"]="Extreme",
 ["Extreme"]="Extreme",
 ["Extreme2"]="Extreme",
 ["DDR Extreme2"]="Extreme",
 ["DDR Extreme 2"]="Extreme",
 ["DDR SuperNOVA2"]="Extreme",
 ["SuperNOVA2"]="Extreme",
 ["SN2"]="Extreme",
}
local function norm(s)return type(s)=='string' and s:lower():gsub('[%s_%-]','') or ''end
local groups={}
for name,family in pairs(aliases)do groups[norm(name)]=family end
local function names()
 local ok,list=pcall(function()return ANNOUNCER:GetAnnouncerNames()end)
 if not ok or type(list)~='table' then return {}end
 table.sort(list);return list
end
local function exists(name)
 local ok,value=pcall(function()return ANNOUNCER:DoesAnnouncerExist(name)end)
 return ok and value and true or false
end
function A3AnnouncerEnabled()
 local ok,pref=pcall(function()return PREFSMAN:GetPreference('Announcer')end)
 if ok and type(pref)=='string' then return pref~='' and norm(pref)~='empty'end
 local current=DDRGameplayAnnouncer and DDRGameplayAnnouncer.active and DDRGameplayAnnouncer.pack or ANNOUNCER:GetCurrentAnnouncer()
 return type(current)=='string' and current~=''
end
function A3AnnouncerFamily(name)
 local known=groups[norm(name)]
 if known then return known end
 for canonical,selected in pairs(mapping)do
  if norm(selected)==norm(name) and groups[norm(canonical)]then return groups[norm(canonical)]end
 end
 return groups[norm(name)]
end
local function exact(name,list)
 for _,value in ipairs(list)do if norm(value)==norm(name)then return value end end
 if exists(name)then return name end
end
function A3AnnouncerName(name)
 local selected=mapping[name]
 if type(selected)=='string' and not selected:find('[/\\]') and exists(selected)then return selected end
 local list=names();local found=exact(name,list)
 if found then return found end
 local family=A3AnnouncerFamily(name)
 if family then
  for _,candidate in ipairs(list)do if A3AnnouncerFamily(candidate)==family then return candidate end end
 end
 return name
end
function A3AnnouncerConfigured()
 local ok,pref=pcall(function()return PREFSMAN:GetPreference('Announcer')end)
 if ok and type(pref)=='string' and pref~='' then
  local chosen=A3AnnouncerName(pref);if exists(chosen)then return chosen end
 end
end
function A3AnnouncerForSkin(skin)
 if not A3AnnouncerEnabled()then return nil end
 local family=({['1st']='1st',Extreme='Extreme',SuperNOVA2='Extreme'})[skin] or 'A'
 local canonical=({A='DDR A',['1st']='DDR 1st Mix',Extreme='DDR Extreme'})[family]
 local manual=mapping[canonical]
 if type(manual)=='string' and exists(manual)then return manual end
 local desired=({['1st']='DDR 1st Mix',Extreme='DDR Extreme',SuperNOVA2='DDR SuperNOVA2',X2='DDR X2',['2014']='DDR 2014'})[skin] or 'DDR A'
 local chosen=A3AnnouncerName(desired)
 if exists(chosen)and A3AnnouncerFamily(chosen)==family then return chosen end
 if family~='A' then
  chosen=A3AnnouncerName('DDR A')
  if exists(chosen)and A3AnnouncerFamily(chosen)=='A' then return chosen end
 end
end
-- Preserve an unrelated normal announcer; only resolve its saved spelling/mapping.
pcall(function()
 if not A3AnnouncerEnabled()then return end
 local current=ANNOUNCER:GetCurrentAnnouncer()
 local selected=current and current~='' and A3AnnouncerName(current) or A3AnnouncerConfigured()
 if selected and exists(selected)then ANNOUNCER:SetCurrentAnnouncer(selected)end
end)
