-- Resolve installed motion files before constructing a native Model. Both the
-- original flat repository and Super Phase's gender subfolders are supported.
DDRCharacterMotions = {}
local M = DDRCharacterMotions
local ROOT = "/Characters/DanceRepo/"
function M.Name(value)
    if type(value)~="string" or value=="" or value:find("[/\\:]") or value==".." then return nil end
    return value
end
function M.Index()
    local result={F={},M={},R={}}
    for gender,files in pairs(result) do
        -- Prefer the new layout when both versions are installed.
        for _,dir in ipairs({ROOT..gender.."/",ROOT}) do
            for _,file in ipairs(FILEMAN:GetDirListing(dir,false,false) or {}) do
                local motion=file:match("^"..gender.." (.+)%.txt$")
                if M.Name(motion) and not files[motion] and FILEMAN:DoesFileExist(dir..file) then files[motion]=dir..file end
            end
        end
    end
    return result
end
local function keys(files)
    local list={};for name in pairs(files or {}) do list[#list+1]=name end
    table.sort(list);return list
end
function M.Select(genders,preferred,index)
    index=index or M.Index()
    local common={}
    for _,motion in ipairs(keys(index[genders[1]])) do
        local valid=true
        for _,gender in ipairs(genders) do if not (index[gender] or {})[motion] then valid=false;break end end
        if valid then common[#common+1]=motion end
    end
    local chosen
    for _,motion in ipairs(common) do if motion==preferred then chosen=motion;break end end
    if not chosen and #common>0 then chosen=common[math.random(#common)] end
    local result={}
    for i,gender in ipairs(genders) do
        local files=index[gender] or {};local motion=chosen
        if not motion then
            if files[preferred] then motion=preferred
            else local list=keys(files);if #list>0 then motion=list[math.random(#list)] end end
        end
        if motion then result[i]={name=motion,path=files[motion]} end
    end
    return result
end
function M.Shadow(gender,motion,small)
    local mesh=ROOT.."Shadow/"..(small and "Model_Small.txt" or "Model.txt")
    local materials=ROOT.."Shadow/Model.txt"
    local bones=ROOT.."Shadow/Dance/"..gender.." "..motion..".txt"
    if FILEMAN:DoesFileExist(mesh) and FILEMAN:DoesFileExist(materials) and FILEMAN:DoesFileExist(bones) and M.Materials(materials) then
        return {mesh=mesh,materials=materials,bones=bones}
    end
end

-- A present model.txt can still refer to a missing texture in a partial pack.
-- Only selected characters are inspected, not the whole character catalogue.
function M.Materials(path)
    if not FILEMAN:DoesFileExist(path) then return false end
    local f=RageFileUtil:CreateRageFile()
    local ok,text=pcall(function()
        if not f:Open(path,1) then return nil end
        return f:Read()
    end)
    f:Close();f:destroy()
    if not ok or type(text)~="string" then return false end
    local base=path:match("^(.*[/])") or ""
    local textures={png=true,jpg=true,jpeg=true,bmp=true,tga=true,gif=true,dds=true,ini=true,sprite=true,avi=true,mp4=true,mpg=true,mpeg=true}
    for file in text:gmatch('"([^"\r\n]+)"') do
        local extension=file:match("%.([%w]+)$")
        if extension and textures[extension:lower()] then
            file=file:gsub("\\","/"):gsub("^%./","")
            local target=file:sub(1,1)=="/" and file or base..file
            if not FILEMAN:DoesFileExist(target) then return false end
        end
    end
    return true
end

function M.Card(name)
    if not M.Name(name) or name=="Random" or name=="None" then return nil end
    local path="/Characters/"..name.."/Card.png"
    if FILEMAN:DoesFileExist(path) then return path end
end

-- A native OpenGL access violation cannot be caught by Lua. Learn only from
-- actual model-draw crash reports and retain their scene in the normal Save
-- preferences before the engine rotates its logs. Do not blacklist a pack.
local RECOVERY_PREF='ModelCrashRecovery'
local function fields(line)
    local out={};for value in (line..'\t'):gmatch('(.-)\t')do out[#out+1]=value end
    return out
end
local function safeField(value)return type(value)=='string'and not value:find('[\r\n\t]')end
function M.ReadRecovery(text)
    local result={}
    for line in tostring(text or ''):gmatch('[^\r\n]+')do
        local f=fields(line)
        if (#f==7 or #f==8)and f[1]=='1'and f[2]:match('^%w+$')and M.Name(f[4])and M.Name(f[5])then
            local names={};local valid=true
            for name in f[6]:gmatch('[^,]+')do
                if not M.Name(name)then valid=false end;names[#names+1]=name
            end
            if valid and #names>0 and #names<=5 then
                table.sort(names)
                result[#result+1]={build=f[2],driver=f[3],stage=f[4],motion=f[5],characters=names,stamp=f[7],assets=f[8]~=''and f[8]or nil}
            end
        end
    end
    return result
end
function M.WriteRecovery(records)
    local lines={}
    for i=math.max(1,#records-15),#records do
        local r=records[i]
        local f={'1',r.build,r.driver,r.stage,r.motion,table.concat(r.characters,','),r.stamp,r.assets or ''}
        local valid=true;for _,v in ipairs(f)do if not safeField(v)then valid=false end end
        if valid then lines[#lines+1]=table.concat(f,'\t')end
    end
    return table.concat(lines,'\n')
end
local function readLog(path)
    local f=RageFileUtil:CreateRageFile()
    local ok,text=pcall(function()
        if not f:Open(path,1)then return nil end
        -- Diagnostic text only. Do not load arbitrarily large user files.
        local limit=8*1024*1024
        if FILEMAN:GetFileSizeBytes(path)>limit then return nil end
        -- OutFox can report an unknown (-1) size for a fresh file. Bound the
        -- actual read as well; diagnostic logs contain plain text, not NULs.
        local value=f:ReadBytes(limit+1)
        return #value<=limit and value or nil
    end)
    f:Close();f:destroy()
    return ok and text or nil
end
local function pref(name)
    local ok,value=pcall(function()return PREFSMAN:GetPreference(name)end)
    return ok and value or nil
end
local function stampOf(path)return path:match('(%d%d%d%d%-%d%d%-%d%d%-%-%d%d%.%d%d%.%d%d)')end
local function stampTime(stamp)
    local y,m,d,h,n,s=tostring(stamp):match('(%d+)%-(%d+)%-(%d+)%-%-(%d+)%.(%d+)%.(%d+)')
    if not y then return nil end
    y,m,d,h,n,s=tonumber(y),tonumber(m),tonumber(d),tonumber(h),tonumber(n),tonumber(s)
    if m<1 or m>12 or d<1 or d>31 or h>23 or n>59 or s>59 then return nil end
    -- The engines intentionally omit os. Gregorian day numbers need no clock
    -- or timezone and handle logs straddling midnight/year boundaries.
    if m<=2 then y=y-1 end
    local era=math.floor(y/400);local yr=y-era*400
    local day=math.floor((153*(m+(m>2 and -3 or 9))+2)/5)+d-1
    local days=era*146097+yr*365+math.floor(yr/4)-math.floor(yr/100)+day
    return ((days*24+h)*60+n)*60+s
end
function M.CrashScene(crash,main,theme,driver,version,stamp)
    if type(crash)~='string'or not crash:find('FATAL',1,true)or
       not crash:find('Model::DrawMesh',1,true)or not crash:find('RageCompiledGeometryHWOGL',1,true)then return nil end
    local build=crash:match('%(build%s+(%w+)%)')
    local renderer=type(main)=='string'and main:match('OpenGL Renderer:%s*([^\r\n]+)')
    if not build or not tostring(version):find(build,1,true)or not renderer or
       not tostring(driver):find(renderer,1,true)then return nil end
    local stage,characters,motion;local loaded={}
    for line in tostring(theme or ''):gmatch('[^\r\n]+')do
        if line:find('/LoaderA.lua',1,true)then loaded={}end
        local name,actual=line:match('%[CharacterMotion%] loaded character=(.-) motion=(.-) bones=')
        if name then loaded[name]=actual end
        if line:find('[GameplayPerf] context',1,true)then
            local a,b,c=line:match(' stage=(.-) characters=(.-) motion=(.-) announcer=')
            if a then
                stage,characters,motion=a,b,c
                -- The selector's requested motion can differ from the resolved
                -- installed files. Use the actual model-load diagnostics.
                local same,valid=nil,true
                for character in b:gmatch('[^,]+')do
                    local value=loaded[character]
                    if not value or (same and same~=value)then valid=false end
                    same=same or value
                end
                if valid and same then motion=same end
            end
        end
    end
    if not M.Name(stage)or not M.Name(motion)then return nil end
    local names={}
    for name in tostring(characters or ''):gmatch('[^,]+')do
        if not M.Name(name)or name=='None'then return nil end;names[#names+1]=name
    end
    if #names==0 or #names>5 then return nil end
    table.sort(names)
    return {build=build,driver=driver,stage=stage,motion=motion,characters=names,stamp=stamp or ''}
end
function M.RecoveryRecords()
    if M.recoveryRecords then return M.recoveryRecords end
    local records=M.ReadRecovery(ReadPrefFromFile(RECOVERY_PREF))
    M.recoveryRecords=records
    if not tostring(pref('VideoRenderers')):lower():find('opengl',1,true)then return records end
    local version=tostring(ProductVersion());local driver=tostring(pref('LastSeenVideoDriver')or'')
    local logs=FILEMAN:GetDirListing('/Logs/',false,false)or{}
    table.sort(logs,function(a,b)return a>b end)
    local seen={};for _,r in ipairs(records)do seen[r.stamp]=true end
    local checked,changed=0,false
    for _,file in ipairs(logs)do
        if file:find('.Crash.',1,true)then
            checked=checked+1;if checked>16 then break end
            local stamp=stampOf(file)
            if stamp and not seen[stamp]then
                local crash=readLog('/Logs/'..file)
                if crash and crash:find('Model::DrawMesh',1,true)then
                    local main,theme
                    local at=stampTime(stamp)
                    for _,other in ipairs(logs)do
                        local ot=stampTime(stampOf(other))
                        if at and ot and math.abs(at-ot)<=3 then
                            if other:find('.MainLog.',1,true)then main=readLog('/Logs/'..other)end
                            if other:find('.ThemeLua.',1,true)then theme=readLog('/Logs/'..other)end
                        end
                    end
                    local r=M.CrashScene(crash,main,theme,driver,version,stamp)
                    if r then records[#records+1]=r;seen[stamp]=true;changed=true end
                end
            end
        end
    end
    if changed then WritePrefToFile(RECOVERY_PREF,M.WriteRecovery(records))end
    return records
end
function M.AssetHash(path)
    -- File-manager hashes are metadata in some engines. Compare content so an
    -- archive that preserves timestamps still invalidates an old recovery.
    local ok,raw=pcall(function()return CRYPTMAN:MD5File(path)end)
    if ok and type(raw)=='string'then
        if #raw==16 then
            return 'md5:'..raw:gsub('.',function(c)return string.format('%02x',c:byte())end)
        elseif #raw==32 and raw:match('^%x+$')then return 'md5:'..raw:lower()end
    end
    return 'stat:'..tostring(FILEMAN:GetHashForFile(path))
end
function M.UnsafeScene(def,stage,records,version,driver,renderer)
    version=version or tostring(ProductVersion())
    driver=driver or tostring(pref('LastSeenVideoDriver')or'')
    renderer=renderer or tostring(pref('VideoRenderers')or'')
    if not renderer:lower():find('opengl',1,true)then return nil end
    local eligible={}
    for _,r in ipairs(records or M.RecoveryRecords())do
        if r.stage==stage and r.driver==driver and version:find(r.build,1,true)then eligible[#eligible+1]=r end
    end
    if #eligible==0 then return nil end
    local models,paths={},{ }
    local function visit(node)
        if type(node)~='table'then return end
        if node.Class=='Model'then
            local name=tostring(node.Meshes):gsub('\\','/'):match('^/Characters/(.-)/model%.txt$')
            local motion=tostring(node.Bones):gsub('\\','/'):match('/[FMR] ([^/]+)%.txt$')
            if name and motion then models[#models+1]={name=name,motion=motion}end
            for _,field in ipairs({'Meshes','Materials','Bones'})do
                local path=node[field]
                if type(path)=='string'then
                    path=path:gsub('\\','/')
                    if path:sub(1,1)~='/'then path=(node._Dir or '')..path end
                    paths[path]=true
                end
            end
        end
        for _,child in ipairs(node)do visit(child)end
    end
    visit(def)
    local function fingerprint()
        for _,file in ipairs({'LoaderA.lua','LoaderB.lua','Cameras.lua'})do paths['/DanceStages/'..stage..'/'..file]=true end
        local hashes={}
        for path in pairs(paths)do
            local ok,hash=pcall(function()
                if not FILEMAN:DoesFileExist(path)and FILEMAN:DoesFileExist(path..'.txt')then path=path..'.txt'end
                if FILEMAN:DoesFileExist(path)then return M.AssetHash(path)end
            end)
            if ok and hash then hashes[#hashes+1]=path..'='..tostring(hash)end
        end
        if #hashes==0 then return nil end
        table.sort(hashes);return table.concat(hashes,';')
    end
    for _,r in ipairs(eligible)do
        if #r.characters==#models then
            local names={};local valid=true
            for _,model in ipairs(models)do names[#names+1]=model.name;if model.motion~=r.motion then valid=false end end
            table.sort(names)
            if valid and table.concat(names,'\t')==table.concat(r.characters,'\t')then
                local assets=fingerprint()
                if not r.assets then
                    r.assets=assets
                    if assets and not records then WritePrefToFile(RECOVERY_PREF,M.WriteRecovery(M.recoveryRecords))end
                end
                -- An updated mesh, motion or stage loader can be tested normally.
                if not r.assets or r.assets==assets then return r end
            end
        end
    end
end
