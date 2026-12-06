-- Old song BGAnimations, built in memory. No converted files or machine prefs.
-- Only explicit current-song BG/FG references are eligible, regardless of pack.
-- Disable the entire adapter here if needed.
LegacyBGCompat = { enabled = true, cache = {}, warned = {} }
local C = LegacyBGCompat
C.revision = 6
C.calls = 0
C.configPath = "/Save/UserPrefs/DDR A3 - Advanced Iteration/LegacyBGCompat.ini"
C.sources = {}
local unpack = unpack or table.unpack
local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function C.Path(path)
    local out = {}
    for part in tostring(path or ""):gsub("\\", "/"):gmatch("[^/]+") do
        if part == ".." then table.remove(out) elseif part ~= "." then out[#out+1] = part end
    end
    return "/" .. table.concat(out, "/")
end
local function read(path)
    local f = RageFileUtil.CreateRageFile()
    local text
    if f:Open(path, 1) then text = f:Read(); f:Close() end
    f:destroy()
    return text
end
local function resolve(path)
    path = C.Path(path)
    if FILEMAN:DoesFileExist(path) then return path end
    -- Legacy INIs also use extensionless filenames, e.g. ../white.
    local found
    for _, ext in ipairs({".png", ".jpg", ".jpeg", ".bmp", ".gif", ".avi", ".mpg", ".mpeg", ".sprite"}) do
        if FILEMAN:DoesFileExist(path .. ext) then
            if found then return nil end
            found = path .. ext
        end
    end
    return found
end
local function relative(dir,path)
    return C.Path(path:sub(1,1)=="/" and path or dir .. "/" .. path)
end
local function ini(text)
    local sections, order, current = {}, {}, nil
    text = text:gsub("^\239\187\191", ""):gsub("//[^\r\n]*", "")
    for line in text:gmatch("[^\r\n]+") do
        line = trim(line)
        local name = line:match("^%[([^%]]+)%]$")
        if name then
            current = name:lower()
            if sections[current] then return nil, "duplicate INI section: " .. name end
            sections[current] = {}; order[#order+1] = current
        elseif line ~= "" and line:sub(1,1) ~= ";" and line:sub(1,1) ~= "#" then
            local key, value = line:match("^([^=]+)=(.*)$")
            if not key or not current then return nil, "invalid INI line: " .. line end
            sections[current][trim(key):lower()] = trim(value)
        end
    end
    return sections, order
end
local function settings()
    if C.settings then return C.settings end
    local text=read(C.configPath)
    local sections,err
    if text then sections,err=ini(text) end
    local out={enabled=true,excluded={}}
    if text and not sections then
        out.enabled=false;Trace("[LegacyBG] invalid settings; disabled: " .. tostring(err))
    elseif sections then
        for section,values in pairs(sections) do
            if section=="legacybgcompat" then
                for key,value in pairs(values) do
                    if key~="enabled" or (value~="0" and value~="1") then
                        out.enabled=false;Trace("[LegacyBG] invalid settings; disabled: " .. key)
                    elseif value=="0" then out.enabled=false end
                end
            elseif section=="excludedsongs" then
                for key,value in pairs(values) do
                    if value=="1" then
                        local id=key:match("^chart:%x%x%x%x%x%x%x%x$") and key or C.Path(key)
                        out.excluded[id:lower()]=true
                    elseif value~="0" then out.enabled=false;Trace("[LegacyBG] invalid exclusion; disabled: " .. key) end
                end
            else out.enabled=false;Trace("[LegacyBG] invalid settings section; disabled: " .. section) end
        end
    end
    C.settings=out
    Trace("[LegacyBG] settings enabled=" .. tostring(out.enabled) .. " " .. C.configPath)
    return out
end
local function songSource()
    local song=GAMESTATE:GetCurrentSong()
    if not song then return nil end
    local path=song:GetSongFilePath()
    if not path or path=="" then return nil end
    if C.sources[path]~=nil then return C.sources[path] or nil end
    local text=read(path)
    if not text then C.sources[path]=false;return nil end
    local dir=C.Path(song:GetSongDir())
    -- Adler-32 identifies unchanged charts after a folder move. This is an
    -- exclusion key, not a security hash; a collision only disables adaptation.
    local a,b=1,0
    for i=1,#text do a=(a+text:byte(i))%65521;b=(b+a)%65521 end
    local out={dir=dir,id="chart:" .. string.format("%08x",b*65536+a),references={}}
    text=text:gsub("//[^\r\n]*", "")
    for tag,body in text:gmatch("#([%a%d]+):([^;]*);") do
        if tag:upper():match("^[BF]GCHANGES%d*$") then
            for entry in body:gmatch("[^,]+") do
                local fields={}
                for value in (entry .. "="):gmatch("(.-)=") do fields[#fields+1]=trim(value) end
                if tonumber(fields[1]) then
                    for _,index in ipairs({2,8}) do
                        local name=fields[index]
                        if name and name~="" and not name:match("^%-.*%-$") then
                            local p=relative(dir,name)
                            out.references[p:lower()]=true
                            if not name:match("%.[^/]+$") and FILEMAN:DoesFileExist(p .. ".sprite") then
                                out.references[(p .. ".sprite"):lower()]=true
                            end
                        end
                    end
                end
            end
        end
    end
    C.sources[path]=out
    return out
end
function C.InScope(path)
    local source=songSource()
    if not source or not source.references[C.Path(path):lower()] then return false end
    if not source.logged then
        source.logged=true;Trace("[LegacyBG] song " .. source.dir .. " exclusion key=" .. source.id)
    end
    local config=settings()
    if not config.enabled then return false,"disabled by settings" end
    if config.excluded[source.dir:lower()] or config.excluded[source.id] then return false,"excluded " .. source.id end
    return true,source.id
end
local commandArity = {
    x=1,y=1,z=1,addx=1,addy=1,addz=1,zoom=1,zoomx=1,zoomy=1,zoomz=1,zoomtowidth=1,zoomtoheight=1,
    rotationx=1,rotationy=1,rotationz=1,diffusealpha=1,
    sleep=1,linear=1,accelerate=1,decelerate=1,additiveblend=1,diffuse=4,
    wag=0,vibrate=0,rainbow=0,spin=0,diffuseshift=0,diffuseblink=0,
    bouncebegin=1,bounceend=1,spring=1,stoptweening=0,finishtweening=0,hurrytweening=1,
    stretchto=4,scaletofit=4,scaletocover=4,scaletoclipped=2,
    cropleft=1,croptop=1,cropright=1,cropbottom=1,fadeleft=1,fadetop=1,faderight=1,fadebottom=1,
    diffuseleftedge=4,diffuserightedge=4,diffusetopedge=4,diffusebottomedge=4,diffusecolor=4,glow=4,
    glowblink=0,glowshift=0,pulse=0,bounce=0,bob=0,stopeffect=0,shadowlength=1,
    effectcolor1=4,effectcolor2=4,effectperiod=1,effectoffset=1,effectmagnitude=3,
    heading=1,pitch=1,roll=1,animate=1,setstate=1,hidden=1,hibernate=1,draworder=1,
    texturewrapping=1,zbuffer=1,ztest=1,zwrite=1,clearzbuffer=1,backfacecull=1,
    customtexturerect=4,texcoordvelocity=2,stretchtexcoords=2,loop=1,rate=1,position=1,play=0,pause=0,
    blend=1,horizalign=1,vertalign=1,effectclock=1,glowmode=1,playcommand=1,queuecommand=1,
}
local colors={diffuse=true,diffusecolor=true,diffuseleftedge=true,diffuserightedge=true,
    diffusetopedge=true,diffusebottomedge=true,glow=true,effectcolor1=true,effectcolor2=true}
local strings={blend={normal="BlendMode_Normal",add="BlendMode_Add"},
    horizalign={left=0,center=.5,right=1},vertalign={top=0,middle=.5,bottom=1},
    effectclock={timer="timer",music="music"},glowmode={whiten="whiten"}}
local function commandName(name)
    return ({on="On",gainfocus="GainFocus",losefocus="LoseFocus",init="Init"})[name:lower()] or name:lower()
end
local function commands(text)
    local out = {}
    for instruction in (text or ""):gmatch("[^;]+") do
        local args = {}
        for part in instruction:gmatch("[^,]+") do args[#args+1] = trim(part) end
        local op = (table.remove(args,1) or ""):lower()
        if not commandArity[op] or (#args ~= commandArity[op] and not (colors[op] and #args==3)) then
            return nil, "unsupported command: " .. instruction
        end
        for i, v in ipairs(args) do
            if strings[op] then
                args[i]=strings[op][v:lower()]
                if args[i]==nil then return nil,"unsupported " .. op .. " value: " .. v end
            elseif op=="playcommand" or op=="queuecommand" then
                if not v:match("^[%a_][%w_]*$") then return nil,"invalid command name: " .. v end
                args[i]=commandName(v)
            else
                args[i] = tonumber(v)
                if not args[i] or args[i]~=args[i] or math.abs(args[i])==math.huge then return nil, "non-numeric command: " .. instruction end
            end
        end
        if colors[op] and #args==3 then args[4]=1 end
        out[#out+1] = {op=op, args=args}
    end
    return out
end
local function run(sprite, list)
    for _, instruction in ipairs(list or {}) do
        local op, args = instruction.op, instruction.args
        if op == "additiveblend" then sprite:blend(args[1] ~= 0 and "BlendMode_Add" or "BlendMode_Normal")
        elseif colors[op] then sprite[op](sprite,args)
        elseif op=="horizalign" then sprite:halign(args[1])
        elseif op=="vertalign" then sprite:valign(args[1])
        elseif op=="glowmode" then -- Modern glow is the old whiten path; brighten is rejected above.
        elseif op=="animate" then if args[1]==0 then sprite:pause() else sprite:play() end
        elseif op=="hidden" then sprite:visible(args[1]==0)
        elseif op=="texturewrapping" or op=="zbuffer" or op=="ztest" or op=="zwrite" or op=="clearzbuffer" then sprite[op](sprite,args[1]~=0)
        elseif op=="backfacecull" then sprite:cullmode(args[1]~=0 and "CullMode_Back" or "CullMode_None")
        elseif op=="loop" then sprite:GetTexture():loop(args[1]~=0)
        elseif op=="rate" or op=="position" then sprite:GetTexture()[op](sprite:GetTexture(),args[1])
        elseif op=="wag" or op=="bounce" or op=="bob" then sprite[op](sprite):effectperiod(2):effectmagnitude(0,0,20)
        elseif op=="pulse" then sprite:pulse():effectperiod(2):effectmagnitude(.5,1,0)
        elseif op=="spin" then sprite:spin():effectmagnitude(0,0,180)
        elseif op=="vibrate" then sprite:vibrate():effectmagnitude(10,10,10)
        elseif op=="rainbow" then sprite:rainbow():effectperiod(2)
        elseif op=="diffuseblink" then sprite:diffuseblink():effectperiod(1):effectcolor1({.5,.5,.5,1}):effectcolor2({1,1,1,1})
        elseif op=="diffuseshift" then sprite:diffuseshift():effectperiod(1):effectcolor1({0,0,0,1}):effectcolor2({1,1,1,1})
        elseif op=="glowblink" or op=="glowshift" then sprite[op](sprite):effectperiod(1):effectcolor1({1,1,1,.2}):effectcolor2({1,1,1,.8})
        elseif op=="stoptweening" then sprite:stoptweening():linear(.0001)
        else sprite[op](sprite, unpack(args)) end
    end
end
C.Commands=commands
C.RunCommands=run
C.CommandArity=commandArity
local imageExt = {png=true,jpg=true,jpeg=true,bmp=true,gif=true}
local movieExt = {avi=true,mpg=true,mpeg=true,mp4=true,ogv=true,mov=true}
local function tileSize(path)
    -- RageFile ReadBytes truncates at NUL on this build; read single bytes instead.
    local f=RageFileUtil.CreateRageFile()
    if not f:Open(path,1) then f:destroy(); return nil end
    local bytes={}
    local function byte(pos)
        if bytes[pos] ~= nil then return bytes[pos] end
        f:Seek(pos); local s=f:ReadBytes(1)
        if f:Tell() <= pos then return nil end
        local v=string.byte(s or "") or 0; bytes[pos]=v; return v
    end
    local function tag(pos)
        local out={}; for i=0,3 do local b=byte(pos+i); if not b then return "" end; out[#out+1]=string.char(b) end
        return table.concat(out)
    end
    local function number(pos,be)
        local n=0
        for i=0,3 do local b=byte(pos+(be and i or 3-i)); if not b then return nil end; n=n*256+b end
        return n
    end
    local w,h
    if tag(1)=="PNG\r" then w,h=number(16,true),number(20,true)
    elseif tag(0):sub(1,3)=="GIF" then w,h=(byte(6) or 0)+(byte(7) or 0)*256,(byte(8) or 0)+(byte(9) or 0)*256
    elseif tag(0):sub(1,2)=="BM" then
        w,h=number(18,false),number(22,false)
        if h and h>=2147483648 then h=4294967296-h end
    elseif byte(0)==255 and byte(1)==216 then
        local pos=2
        for _=1,128 do
            if pos>65536 or byte(pos)~=255 then break end
            local marker=byte(pos+1)
            if marker==255 then pos=pos+1
            else
                local a,b=byte(pos+2),byte(pos+3)
                if not a or not b then break end
                local size=a*256+b
                if marker and marker>=192 and marker<=195 then
                    h=(byte(pos+5) or 0)*256+(byte(pos+6) or 0)
                    w=(byte(pos+7) or 0)*256+(byte(pos+8) or 0);break
                end
                if size<2 then break end
                pos=pos+2+size
            end
        end
    elseif tag(0)=="RIFF" and tag(8)=="AVI " then
        for pos=12,4096 do if byte(pos)==97 and tag(pos)=="avih" then w,h=number(pos+40,false),number(pos+44,false); break end end
    end
    f:Close(); f:destroy()
    if w and h and w>0 and h>0 then
        local columns,rows=path:match("(%d+)x(%d+)[^/]*%.[^%.]+$")
        if columns then
            columns,rows=tonumber(columns),tonumber(rows)
            if columns==0 or rows==0 then return nil end
            w,h=w/columns,h/rows
        end
        return w,h
    end
end
local function spriteInfo(path)
    local ext = path:match("%.([^%.]+)$")
    ext = (ext or ""):lower()
    if imageExt[ext] or movieExt[ext] then return {texture=path,movie=movieExt[ext] or false} end
    if ext ~= "sprite" then return nil, "unsupported layer file: " .. path end
    local text = read(path)
    if not text then return nil, "cannot read sprite: " .. path end
    local sections, err = ini(text)
    if not sections then return nil, err end
    local data = sections.sprite
    if not data or not data.texture then return nil, "missing Sprite/Texture: " .. path end
    local texture = resolve(relative(path:match("^(.*)/"),data.texture))
    if not texture then return nil, "missing sprite texture: " .. path end
    local frames, highest = {}, -1
    for key in pairs(data) do
        local index = key:match("^frame(%d+)$")
        if index then highest = math.max(highest, tonumber(index))
        elseif key ~= "texture" and not key:match("^delay%d+$") then return nil, "unsupported sprite key: " .. key end
    end
    for i=0,highest do
        local frame = tonumber(data[string.format("frame%04d", i)])
        local delay = tonumber(data[string.format("delay%04d", i)])
        if not frame or not delay or delay <= 0 then return nil, "unpaired Frame/Delay " .. i .. ": " .. path end
        frames[#frames+1] = {Frame=frame, Delay=delay}
    end
    if #frames == 0 then return nil, "empty sprite frames: " .. path end
    return {texture=texture,movie=false,frames=frames}
end
local effects = {
    "center", "stretchstill", "stretchscrollleft", "stretchscrollright",
    "stretchscrollup", "stretchscrolldown", "stretchwater", "stretchbubble", "stretchtwist", "stretchspin",
    "particlesspiralout","particlesspiralin","particlesfloatup","particlesfloatdown",
    "particlesfloatleft","particlesfloatright","particlesbounce","tilestill",
    "tilescrollleft", "tilescrollright", "tilescrollup", "tilescrolldown",
    "tileflipx","tileflipy","tilepulse",
}
local function filenameLayer(path)
    local name = path:match("[^/]+$"):lower()
    if name:find("usesongbg",1,true) then
        local song=GAMESTATE:GetCurrentSong()
        local background=song and song:GetBackgroundPath()
        if not background or background=="" then background=THEME:GetPathG("Common","fallback background") end
        return {texture=background,movie=false,effect="stretchstill",commands={}}
    end
    local info, err = spriteInfo(path)
    if not info then return nil, err end
    local effect = "center"
    for _, candidate in ipairs(effects) do
        if name:find(candidate,1,true) then effect = candidate end
    end
    info.effect, info.commands, info.tile = effect, {}, effect:sub(1,4) == "tile"
    info.particles=effect:sub(1,9)=="particles"
    info.add = name:find("add",1,true) ~= nil
    info.cycleColor = name:find("cyclecolor",1,true) ~= nil
    info.cycleAlpha = name:find("cyclealpha",1,true) ~= nil
    info.randomFrame = name:find("startonrandomframe",1,true) ~= nil
    info.dontAnimate = name:find("dontanimate",1,true) ~= nil
    info.vx = effect == "tilescrollleft" and -300 or effect == "tilescrollright" and 300 or 0
    info.vy = effect == "tilescrollup" and -300 or effect == "tilescrolldown" and 300 or 0
    info.tx = effect == "stretchscrollleft" and .5 or effect == "stretchscrollright" and -.5 or 0
    info.ty = effect == "stretchscrollup" and .5 or effect == "stretchscrolldown" and -.5 or 0
    return info
end
local layerKeys={file=1,type=1,command=1,stretch=1,texcoordvelocityx=1,texcoordvelocityy=1,
    stretchtexcoordvelocityx=1,stretchtexcoordvelocityy=1,tilevelocityx=1,tilevelocityy=1,
    tilesstartx=1,tilesstarty=1,tilesspacingx=1,tilesspacingy=1,zoommin=1,zoommax=1,
    velocityxmin=1,velocityxmax=1,velocityymin=1,velocityymax=1,velocityzmin=1,velocityzmax=1,
    overridespeed=1,numparticles=1,particlesbounce=1,startonrandomframe=1,commandrepeatseconds=1,
    import=1,condition=1,cond=1,drawcond=1,player=1,fov=1,lighting=1}
local function simpleCondition(value)
    if value==nil then return true end
    local v=value:lower():gsub("%s","")
    if v=="true" or v=="1" then return true end
    if v=="false" or v=="0" then return false end
    return nil,"unsupported legacy condition: " .. value
end
local function numericFields(data)
    local out={}
    for _,key in ipairs({"tilesstartx","tilesstarty","tilesspacingx","tilesspacingy","zoommin","zoommax",
        "velocityxmin","velocityxmax","velocityymin","velocityymax","velocityzmin","velocityzmax",
        "overridespeed","numparticles","commandrepeatseconds","player","fov"}) do
        if data[key] then
            local n=tonumber(data[key])
            if not n or n~=n or math.abs(n)==math.huge then return nil,"invalid number: " .. key end
            out[key]=n
        end
    end
    if out.zoommin and out.zoommax and out.zoommin>out.zoommax then return nil,"invalid zoom range" end
    for _,axis in ipairs({"x","y","z"}) do
        local a,b=out["velocity"..axis.."min"],out["velocity"..axis.."max"]
        if a and b and a>b then return nil,"invalid velocity range" end
    end
    if out.numparticles and (out.numparticles<0 or out.numparticles%1~=0 or out.numparticles>1024) then return nil,"NumParticles outside 0..1024" end
    if out.player and out.player~=1 and out.player~=2 then return nil,"invalid Player" end
    if out.commandrepeatseconds and out.commandrepeatseconds<=0 then return nil,"CommandRepeatSeconds must be positive" end
    return out
end
local function planFor(dir, ancestry)
    ancestry=ancestry or {}
    if ancestry[dir] then return nil,"circular Import: " .. dir end
    local stack={};local depth=0
    for k,v in pairs(ancestry) do stack[k]=v;depth=depth+1 end
    if depth>=16 then return nil,"Import nesting exceeds 16" end
    stack[dir]=true
    local files = FILEMAN:GetDirListing(dir .. "/", false, false) or {}
    local iniFile
    for _, name in ipairs(files) do
        local lower = name:lower()
        if lower == "default.lua" or lower == "default.xml" then return nil, "modern default actor" end
        if lower == "bganimation.ini" then iniFile = dir .. "/" .. name end
    end
    if not iniFile then for _,name in ipairs(files) do if name:lower()=="bganimations.ini" then iniFile=dir .. "/" .. name end end end
    local plan = {dir=dir,layers={}}
    if iniFile then
        local text = read(iniFile)
        if not text then return nil, "cannot read INI" end
        if text:sub(1,2)=="PK" then return nil,"INI file is actually a ZIP archive" end
        local sections, order = ini(text)
        if not sections then return nil, order end
        local global=sections.bganimation or {}
        for key in pairs(global) do
            if key~="lengthseconds" and key~="initcommand" and key~="condition" then return nil,"unsupported BGAnimation key: " .. key end
        end
        local allowed,err=simpleCondition(global.condition)
        if allowed==nil then return nil,err end
        if not allowed then return {dir=dir,kind="ini",layers={},disabled=true} end
        plan.initCommands,err=commands(global.initcommand)
        if not plan.initCommands then return nil,err end
        plan.kind = "ini"
        local layerNames = {}
        for _, name in ipairs(order) do
            if name:match("^layer%d+$") then layerNames[#layerNames+1] = name
            elseif name ~= "bganimation" then return nil, "unsupported section: " .. name end
        end
        if #layerNames>128 then return nil,"layer count exceeds 128" end
        table.sort(layerNames,function(a,b) return tonumber(a:match("%d+")) < tonumber(b:match("%d+")) end)
        for _, name in ipairs(layerNames) do
            local data = sections[name]
            for key in pairs(data) do
                if not layerKeys[key] and not key:match("command$") then
                    return nil, "unsupported INI key: " .. key
                end
            end
            local condition,err=simpleCondition(data.condition or data.cond)
            if condition==nil then return nil,err end
            local draw;draw,err=simpleCondition(data.drawcond)
            if draw==nil then return nil,err end
            if data.lighting and data.lighting~="0" then return nil,"legacy Lighting is not reproduced" end
            if data.import then
                if condition then
                    local imported,why=planFor(relative(dir,data.import),stack)
                    if not imported then return nil,why end
                    for _,layer in ipairs(imported.layers) do
                        if #plan.layers>=128 then return nil,"imported layer count exceeds 128" end
                        plan.layers[#plan.layers+1]=layer
                    end
                end
            elseif condition then
            if not data.file then return nil, "missing File: " .. name end
            local path = resolve(relative(dir,data.file))
            if not path then return nil, "missing file: " .. data.file end
            local layer, err = spriteInfo(path)
            if not layer then return nil, err end
            local kind = (data.type or "0"):lower()
            if kind ~= "0" and kind ~= "sprite" and kind ~= "1" and kind ~= "2" and kind ~= "particles" and kind ~= "3" and kind ~= "tiles" then
                return nil, "unsupported Type: " .. kind
            end
            layer.commands, err = commands(data.command)
            if not layer.commands then return nil, err end
            layer.events={}
            for key,value in pairs(data) do
                if key~="command" and key:match("command$") then
                    local event=commandName(key:sub(1,-8))
                    layer.events[event],err=commands(value)
                    if not layer.events[event] then return nil,err end
                end
            end
            if layer.events.On then layer.commands=layer.events.On end
            layer.settings,err=numericFields(data)
            if not layer.settings then return nil,err end
            layer.disabled=not condition or not draw
            layer.randomFrame=data.startonrandomframe=="1"
            layer.particles=kind=="2" or kind=="particles"
            layer.particlesBounce=data.particlesbounce=="1"
            layer.tile = kind == "3" or kind == "tiles"
            layer.effect = (kind == "1" or data.stretch=="1") and "stretchstill" or "center"
            layer.vx, layer.vy = tonumber(data.tilevelocityx or "0"), tonumber(data.tilevelocityy or "0")
            if not layer.vx or not layer.vy then return nil, "invalid tile velocity" end
            layer.tx=tonumber(data.stretchtexcoordvelocityx or data.texcoordvelocityx or "0")
            layer.ty=tonumber(data.stretchtexcoordvelocityy or data.texcoordvelocityy or "0")
            if not layer.tx or not layer.ty then return nil,"invalid texture velocity" end
            if #plan.layers>=128 then return nil,"layer count exceeds 128" end
            plan.layers[#plan.layers+1] = layer
            end
        end
        plan.length = tonumber(global.lengthseconds or "0") or 0
    else
        plan.kind = "filename"
        -- A plain image collection alone does not establish a legacy animation.
        local legacyName=false
        for _,name in ipairs(files) do
            local lower=name:lower()
            for _,effect in ipairs(effects) do if lower:find(effect,1,true) then legacyName=true end end
            if lower:find("usesongbg",1,true) then legacyName=true end
            if lower:match("^%d+[%s_%-]") then
                for _,modifier in ipairs({"add","still","cyclecolor","cyclealpha","startonrandomframe","dontanimate"}) do
                    if lower:match("%f[%a]" .. modifier .. "%f[%A]") then legacyName=true end
                end
            end
        end
        if not legacyName then return nil,"no explicit legacy filename effect" end
        table.sort(files)
        for _, name in ipairs(files) do
            local ext = (name:match("%.([^%.]+)$") or ""):lower()
            if name:sub(1,1) ~= "_" and (imageExt[ext] or movieExt[ext] or ext=="sprite") then
                local layer, err = filenameLayer(dir .. "/" .. name)
                if not layer then return nil, err end
                if #plan.layers>=128 then return nil,"layer count exceeds 128" end
                plan.layers[#plan.layers+1] = layer
            end
        end
    end
    if #plan.layers == 0 and plan.kind~="ini" then return nil, "no supported layers" end
    local actorCount=0
    for _, layer in ipairs(plan.layers) do
        local count=1
        if layer.tile or layer.particles then
            layer.width,layer.height=tileSize(layer.texture)
            if not layer.width then return nil,"unknown tile dimensions: " .. layer.texture end
            local sx,sy=(layer.settings or {}).tilesspacingx or layer.width,(layer.settings or {}).tilesspacingy or layer.height
            if sx==-1 then sx=layer.width end;if sy==-1 then sy=layer.height end
            if sx<=0 or sy<=0 then return nil,"tile spacing must be positive" end
            layer.spacingX,layer.spacingY=sx,sy
            if layer.tile then
                count=(2+math.floor(640/sx))*(2+math.floor(480/sy))
                if count>1024 then return nil,"tile count exceeds compatibility limit: " .. count end
            elseif plan.kind=="filename" then count=math.min(374,math.floor(640*480/(layer.width*layer.height)))
            else count=(layer.settings or {}).numparticles or 10 end
        end
        actorCount=actorCount+count
        if actorCount>4096 then return nil,"total sprite count exceeds 4096" end
    end
    return plan
end
function C.Plan(path)
    path = C.Path(path)
    if C.cache[path] then return C.cache[path].plan, C.cache[path].reason end
    local plan, reason
    if path:lower():match("%.sprite$") then
        local layer; layer, reason = spriteInfo(path)
        if layer then layer.effect="stretchstill"; layer.commands={}; plan={dir=path,kind="sprite",layers={layer}} end
    else plan, reason = planFor(path) end
    C.cache[path] = {plan=plan,reason=reason}
    return plan, reason
end

local function focusFlags(path)
    local song = GAMESTATE:GetCurrentSong()
    local rate, loop, rewind = 1, true, false
    if not song then return rate, loop, rewind end
    local beat = GAMESTATE:GetSongPosition():GetSongBeat() + .001
    local text = read(song:GetSongFilePath())
    if not text then return rate, loop, rewind end
    text = text:gsub("//[^\r\n]*", "")
    local latest = -math.huge
    for tag, body in text:gmatch("#([%a%d]+):([^;]*);") do
        if tag:upper():match("^[BF]GCHANGES%d?$") then
            for entry in body:gmatch("[^,]+") do
                local fields = {}; for field in (entry .. "="):gmatch("(.-)=") do fields[#fields+1] = trim(field) end
                local b = tonumber(fields[1])
                if b and b <= beat and b >= latest and C.Path(song:GetSongDir() .. (fields[2] or "")) == path then
                    latest = b; rate = tonumber(fields[3]) or 1
                    rewind = fields[5] == "1"; loop = fields[6] ~= "0"
                end
            end
        end
    end
    return rate, loop, rewind
end

function C.Build(plan, centered)
    if plan.kind=="sprite" then
        -- StretchNormal expects an actual Sprite with dimensions/GetTexture, not a frame.
        local l=plan.layers[1]
        return Def.Sprite{Texture=l.texture,Frames=l.frames}
    end
    local ctx = {rate=1,loop=true,rewind=false}
    local function layout(s)
        -- 0.4 Centered moves the outer actor to the screen center; the current
        -- 0.5 BG loader leaves it at (0,0). Cancel its actual translation only.
        local parent = centered and s:GetParent() or nil
        s:xy(parent and -parent:GetX() or 0, parent and -parent:GetY() or 0)
        s:zoomx(SCREEN_WIDTH/640):zoomy(SCREEN_HEIGHT/480)
    end
    local canvas = Def.ActorFrame{
        Name="LegacyCanvas",
        InitCommand=function(s) layout(s) end,
        OnCommand=function(s) layout(s) end,
    }
    local host=canvas
    if plan.initCommands and #plan.initCommands>0 then
        host=Def.ActorFrame{InitCommand=function(s) run(s,plan.initCommands) end}
        canvas[#canvas+1]=host
    end
    for index, layer in ipairs(plan.layers) do
        local l = layer
        local settings=l.settings or {}
        local player=settings.player
        if not l.disabled and (not player or GAMESTATE:IsPlayerEnabled(player==1 and PLAYER_1 or PLAYER_2)) then
        local function setup(s,baseZoom)
            s:xy(320,240):zoom(baseZoom or 1)
            if l.effect == "stretchspin" then
                s:scaletocover(-200,-200,840,680):spin():effectmagnitude(0,0,60)
            elseif l.effect and l.effect:sub(1,7) == "stretch" then s:zoomto(640,480) end
            if l.add then s:blend("BlendMode_Add") end
            if l.cycleColor then s:rainbow():effectperiod(5) end
            if l.cycleAlpha then s:diffuseshift():effectperiod(2):effectcolor1({1,1,1,1}):effectcolor2({1,1,1,0}) end
            if l.randomFrame and s:GetNumStates() > 0 then s:setstate(math.random(0,s:GetNumStates()-1)) end
            if l.dontAnimate then s:pause() else s:play() end
            if l.tx and (l.tx ~= 0 or l.ty ~= 0) then s:customtexturerect(0,0,1,1):texcoordvelocity(l.tx,l.ty) end
            if l.effect=="tileflipx" then s:spin():effectmagnitude(2,0,0)
            elseif l.effect=="tileflipy" then s:spin():effectmagnitude(0,2,0)
            elseif l.effect=="tilepulse" then s:pulse():effectperiod(1):effectmagnitude(.3,1,0) end
            if l.movie then
                local t=s:GetTexture();t:loop(ctx.loop)
                if ctx.rewind then t:position(0) end
                t:rate(ctx.rate)
            end
            run(s,l.commands)
        end
        local function sprite(name,baseZoom)
            local def=Def.Sprite{
                Name=name, Texture=l.texture, Frames=l.frames,
                InitCommand=function(s)
                    if l.movie then s:GetTexture():rate(0) end
                    if l.tile or l.tx then s:texturewrapping(true) end
                    run(s,(l.events or {}).Init)
                end,
                OnCommand=function(s) setup(s,baseZoom) end,
                LoseFocusCommand=function(s) if l.movie then s:GetTexture():rate(0) end end,
            }
            for event,list in pairs(l.events or {}) do
                if event~="On" and event~="Init" then
                    local previous=def[event.."Command"]
                    local eventCommands=list
                    def[event.."Command"]=function(s) if previous then previous(s) end;run(s,eventCommands) end
                end
            end
            return def
        end
        local elapsed=0
        local function repeatCommands(frame,dt)
            local period=settings.commandrepeatseconds
            if not period then return end
            elapsed=elapsed+(dt or 0)
            local loops=0
            while elapsed>=period and loops<16 do
                elapsed=elapsed-period;loops=loops+1
                for _,child in pairs(frame:GetChildren()) do run(child,l.commands) end
            end
            if loops==16 then elapsed=elapsed%period end
        end
        if l.tile then
            local w,h=l.spacingX or l.width,l.spacingY or l.height
            local columns,rows=2+math.floor(640/w),2+math.floor(480/h)
            if plan.kind=="filename" then columns,rows=math.min(22,columns),math.min(17,rows) end
            local startX=settings.tilesstartx or (plan.kind=="filename" and w/2 or 0)
            local startY=settings.tilesstarty or (plan.kind=="filename" and h/2 or 0)
            local function place(s,x,y)
                local t=GetTimeSinceStart()
                s:xy((startX+w*x+t*l.vx+w/2)%(columns*w)-w/2,
                     (startY+h*y+t*l.vy+h/2)%(rows*h)-h/2)
            end
            local tiles=Def.ActorFrame{Name="LegacyLayer" .. index, OnCommand=function() elapsed=0 end,InitCommand=function(frame)
                if settings.fov then frame:fov(settings.fov) end
                frame:SetUpdateFunction(function(f,dt)
                    repeatCommands(f,dt)
                    for y=0,rows-1 do for x=0,columns-1 do place(f:GetChild("Tile_" .. x .. "_" .. y),x,y) end end
                end)
            end}
            for y=0,rows-1 do for x=0,columns-1 do
                local column,row=x,y
                local zmin,zmax=settings.zoommin or 1,settings.zoommax or 1
                local zoom=zmin+math.random()*(zmax-zmin)
                local def=sprite("Tile_" .. x .. "_" .. y,zoom)
                def.OnCommand=function(s) setup(s,zoom); place(s,column,row) end
                tiles[#tiles+1]=def
            end end
            host[#host+1]=tiles
        elseif l.particles then
            local count=settings.numparticles or 10
            local filename=l.effect:sub(1,9)=="particles"
            if filename then count=math.min(374,math.floor(640*480/(l.width*l.height))) end
            local states={}
            local function random(a,b) return a+math.random()*(b-a) end
            local bounce=l.particlesBounce or l.effect=="particlesbounce"
            local frame=Def.ActorFrame{Name="LegacyLayer" .. index,OnCommand=function() elapsed=0 end,
                InitCommand=function(s)
                    if settings.fov then s:fov(settings.fov) end
                    s:SetUpdateFunction(function(f,dt)
                        repeatCommands(f,dt)
                        for i,state in ipairs(states) do
                            local child=f:GetChild("Particle_" .. i)
                            local x,y,z=child:GetX()+state.vx*dt,child:GetY()+state.vy*dt,child:GetZ()+state.vz*dt
                            local halfW,halfH=math.abs(child:GetZoomedWidth())/2,math.abs(child:GetZoomedHeight())/2
                            if bounce then
                                if x<halfW then x=halfW;state.vx=math.abs(state.vx) elseif x>640-halfW then x=640-halfW;state.vx=-math.abs(state.vx) end
                                if y<halfH then y=halfH;state.vy=math.abs(state.vy) elseif y>480-halfH then y=480-halfH;state.vy=-math.abs(state.vy) end
                            else
                                if state.vx<0 and x < -halfW then x=640+halfW elseif state.vx>0 and x>640+halfW then x=-halfW end
                                if state.vy<0 and y < -halfH then y=480+halfH elseif state.vy>0 and y>480+halfH then y=-halfH end
                            end
                            child:xyz(x,y,z)
                        end
                    end)
                end}
            for i=1,count do
                local zoom=random(settings.zoommin or 1,settings.zoommax or 1)
                local state={x=random(0,640),y=random(0,480),z=0,
                    vx=random(settings.velocityxmin or 10,settings.velocityxmax or 10),
                    vy=random(settings.velocityymin or 0,settings.velocityymax or 0),
                    vz=random(settings.velocityzmin or 0,settings.velocityzmax or 0)}
                if filename then
                    zoom=.7+.6*(i-1)/count;state.vx,state.vy=0,0
                    if l.effect=="particlesfloatleft" then state.vx=-300*zoom
                    elseif l.effect=="particlesfloatright" then state.vx=300*zoom
                    elseif l.effect=="particlesfloatup" or l.effect=="particlesspiralout" then state.vy=-300*zoom
                    elseif l.effect=="particlesfloatdown" or l.effect=="particlesspiralin" then state.vy=300*zoom
                    else zoom=1;state.vx,state.vy=math.random(),math.random() end
                end
                local speed=settings.overridespeed or (l.effect=="particlesbounce" and 1 or 0)
                if speed~=0 then
                    local length=math.sqrt(state.vx^2+state.vy^2+state.vz^2)
                    if length>0 then state.vx,state.vy,state.vz=state.vx/length*speed,state.vy/length*speed,state.vz/length*speed end
                end
                local def=sprite("Particle_" .. i,zoom)
                def.OnCommand=function(s) setup(s,zoom);s:xyz(state.x,state.y,state.z) end
                states[#states+1]=state;frame[#frame+1]=def
            end
            host[#host+1]=frame
        else
            local def=sprite("LegacyLayer" .. index)
            if settings.commandrepeatseconds or settings.fov then
                def.Name="Content"
                host[#host+1]=Def.ActorFrame{Name="LegacyLayer" .. index,
                    OnCommand=function() elapsed=0 end,InitCommand=function(s)
                        if settings.fov then s:fov(settings.fov) end
                        s:SetUpdateFunction(repeatCommands)
                    end,def}
            else host[#host+1]=def end
        end
        end
    end
    if plan.length and plan.length>0 then
        host[#host+1]=Def.Actor{OnCommand=function(s) s:sleep(plan.length) end}
    end
    return Def.ActorFrame{
        Name="LegacyBGCompat",
        -- Legacy rewind/non-loop flags select StretchRewind/StretchNoLoop.
        -- Those effects fit this frame by GetWidth/GetHeight, just as a Sprite.
        -- Its children already use screen coordinates, so expose screen dimensions
        -- to keep the effect's extra scaling at 1 instead of magnifying the digits.
        InitCommand=function(s)
            s:SetSize(SCREEN_WIDTH,SCREEN_HEIGHT)
        end,
        OnCommand=function(s)
            ctx.rate,ctx.loop,ctx.rewind=focusFlags(plan.dir)
        end,
        canvas,
    }
end

-- Resolve first: the engine can pass a relative song path and may not expose
-- BackgroundEffects thread variables to this call. Explicit song references and
-- legacy-format checks, rather than File1/File2, delimit this adapter.
local originalLoadActorFunc = LoadActorFunc
function LoadActorFunc(path, level)
    level = level or 1
    C.calls=C.calls+1
    if C.enabled then
        local resolved=ResolveRelativePath(path,level+1)
        local requested=C.Path(resolved)
        local kind=ActorUtil.GetFileType(resolved)
        if kind=="FileType_Directory" or requested:lower():match("%.sprite$") then
            local eligible,scopeReason=C.InScope(requested)
            if not eligible and scopeReason and not C.warned[scopeReason] then
                C.warned[scopeReason]=true;Trace("[LegacyBG] skipped: " .. scopeReason)
            end
            if eligible then
                local plan,reason=C.Plan(resolved)
                if plan then
                    if not C.warned[requested] then Trace("[LegacyBG] " .. plan.kind .. " " .. requested); C.warned[requested]=true end
                    -- Direct .sprite normally uses StretchNormal; directories use Centered.
                    return function() return C.Build(plan,kind=="FileType_Directory") end
                elseif not C.warned[requested] then
                    Trace("[LegacyBG] unsupported " .. requested .. ": " .. tostring(reason)); C.warned[requested]=true
                end
            end
        end
    end
    -- Keep this stack frame: ResolveRelativePath uses debug stack levels.
    local factory=originalLoadActorFunc(path,level+1)
    -- Keep the matching extra frame when the factory creates its ActorDef (_Level).
    return function(...)
        local actor=factory(...)
        return actor
    end
end
C.loader = LoadActorFunc
Trace("[LegacyBG] adapter ready (explicit legacy references, revision 6 / parent-origin correction)")
