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

-- OutFox 0.5 Legacy OpenGL can retain the 2D texture coordinates on unit 1
-- during Model draws. Inspect only the renderer change in the supported build.
-- The independent sound-position patch does not touch this range.
local UV_COUNT=32768
local UV_OFFSET=11436876
local UV_ORIGINAL='0f1f4000ff151a6ef80085c075f685f60f8846040000488b7b'..
    '08488b4b10482bcf48b8676666666666666648f7e948c1fa03'..
    '488bc248c1e83f4803d03bf20f8f18040000488d34b6837cb7'..
    '04000f840a030000837cb70c000f84ff020000440fb67cb711'
local UV_PATCHED='ff151e6ef80085c075f6488b7b0885f60f8846040000488d34'..
    'b6488d04b7483b43100f833404000083780400740483780c00'..
    '0f8425030000440fb678114c8b35803d97034d85f6741bb9c1'..
    '84000041ffd6b978800000ff15006ef800b9c084000041ffd6'
local uvState,uvReserved

local function legacyGL()
    if type(ProductFamily)~='function' or ProductFamily()~='OutFox'
        or type(ProductVersion)~='function' or ProductVersion()~='0.5-git-71b3e5ec00'
        or type(VersionDate)~='function' or tostring(VersionDate())~='20250907' then return false end
    local ok,name=pcall(function() return DISPLAY:GetRenderer() end)
    if ok and type(name)=='string' then
        name=name:lower()
        if name:find('glad',1,true) or name:find('vulkan',1,true) or name:find('direct3d',1,true)
            or name:find('d3d',1,true) or name=='null' then return false end
        if name=='opengl' or name=='legacy opengl' then return true end
    end
    -- A renderer list names the preferred backend first.
    return tostring(pref('VideoRenderers')):lower():match('^%s*([^,%s]+)')=='opengl'
end

local function readModelPatch()
    local file=RageFileUtil.CreateRageFile()
    local ok,result=pcall(function()
        if not file:Open('/Program/OutFox.exe',1) then return 'unknown' end
        local bytes={}
        -- ReadBytes can stop at a NUL. An empty byte is valid only if Tell advanced.
        for i=1,#UV_PATCHED/2 do
            local offset=UV_OFFSET+i-1
            file:Seek(offset)
            local byte=file:ReadBytes(1)
            if type(byte)~='string' or file:Tell()~=offset+1 then return 'unknown' end
            bytes[i]=string.format('%02x',byte:byte() or 0)
        end
        local data=table.concat(bytes)
        if data==UV_PATCHED then return 'patched' end
        if data==UV_ORIGINAL then return 'unpatched' end
        return 'unknown'
    end)
    file:destroy()
    return ok and result or 'unknown'
end

local function containsModel(node)
    if type(node)~='table' then return false end
    if node.Class=='Model' then return true end
    for _,child in ipairs(node) do
        if containsModel(child) then return true end
    end
    return false
end

-- Called only after camera assembly and recovery, before native construction.
-- Multiple scenes can be prepared before the first one is actually drawn.
function M.PrepareModelDraw(scene)
    if uvReserved or uvState=='patched' or uvState=='other' then return end
    if not legacyGL() then uvState='other';return end
    if not containsModel(scene) then return end
    if not uvState then
        local ok,value=pcall(readModelPatch)
        uvState=ok and value or 'unknown'
        Trace('[ModelUV] renderer='..uvState..' mode='..(uvState=='patched' and 'A' or 'B'))
        if uvState=='patched' then return end
    end
    -- A zero-area quad leaves no pixels. Alpha zero or visible(false) before
    -- the draw would skip the engine's shared sprite array allocation.
    table.insert(scene,1,Def.ActorFrame{
        Name='ModelUVGuard',
        Def.ActorMultiVertex{
            Name='Reserve',
            InitCommand=function(self)
                if uvReserved then return end
                local v={{0,0,0},{1,1,1,1},{0,0}}
                local vertices={}
                for i=1,UV_COUNT do vertices[i]=v end
                self:SetVertices(vertices):SetDrawState{Mode='DrawMode_Quads',First=1,Num=UV_COUNT}
                self:zwrite(false):ztest(false)
            end
        },
        OnCommand=function(self)
            if uvReserved then self:visible(false);return end
            local mesh=self:GetChild('Reserve')
            self:SetDrawFunction(function()
                if not uvReserved then
                    mesh:Draw()
                    uvReserved=true
                    Trace('[ModelUV] reserved='..UV_COUNT)
                end
                self:visible(false)
            end)
        end
    })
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
        if line:find('[ModelRecovery] ',1,true) then
            stage,characters,motion=line:match('%[ModelRecovery%] stage=(.-) characters=(.-) motion=(.*)$')
        end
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
local function sceneModels(def)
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
    return models,paths
end

-- Crash recovery reads this record after a native renderer fault.
function M.RecordScene(def,stage)
    if not tostring(ProductVersion()):match('^0%.5') or
       not tostring(pref('VideoRenderers')):lower():find('opengl',1,true) then return end
    if M.Name(stage) and def then
        local models=sceneModels(def)
        local names,motion={},nil
        for _,model in ipairs(models) do
            if not M.Name(model.name) or not M.Name(model.motion) or (motion and motion~=model.motion) then
                Trace('[ModelRecovery] clear');return
            end
            names[#names+1]=model.name
            motion=model.motion
        end
        if motion then
            Trace('[ModelRecovery] stage='..stage..' characters='..table.concat(names,',')..' motion='..motion)
            return
        end
    end
    Trace('[ModelRecovery] clear')
end

-- LoaderStar chooses each star's material randomly. A previous recovery may
-- list only part of the palette. Accept it only if every recorded file still
-- matches, the palette is complete on disk and no other files were added.
local function sameStarAssets(old,new,stars)
    if not (stars and old and new) then return false end
    local keep,palette,known={},0,0
    for entry in new:gmatch('[^;]+') do
        local colour=entry:sub(1,#stars)==stars and entry:sub(#stars+1):match('^[1-4]%.txt=')
        if colour then
            palette=palette+1
            if (';'..old..';'):find(';'..entry..';',1,true) then
                known=known+1
                keep[#keep+1]=entry
            end
        else keep[#keep+1]=entry end
    end
    return palette==4 and known>0 and known<4 and table.concat(keep,';')==old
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
    local models,paths=sceneModels(def)
    local stars
    if stage=='(X) DANCING RAYS' or stage=='(X2) CLUB' then
        local dir='/DanceStages/'..stage..'/Stars/'
        if paths[dir..'Star.txt'] then
            stars=dir
            for i=1,4 do paths[dir..i..'.txt']=true end
        end
    end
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
                if not r.assets or sameStarAssets(r.assets,assets,stars) then
                    r.assets=assets
                    if assets and not records then WritePrefToFile(RECOVERY_PREF,M.WriteRecovery(M.recoveryRecords))end
                end
                -- An updated mesh, motion or stage loader can be tested normally.
                if not r.assets or r.assets==assets then return r end
            end
        end
    end
end
