-- Draw retained Sprite actors directly: no texture hand-off and no Load on a hit.
-- Do not use Lua Sprite:SetTexture (native heap corruption reproduced on 0.5).
local MAX_ENTRIES = 64
local MAX_BYTES = 64 * 1024 * 1024 -- estimated RGBA + mipmaps, engine overhead excluded
local owner, screenOwner
local entries, bindings = {}, {}
local count, usedBytes, clock = 0, 0, 0
local function Drop(path)
    local e=entries[path]
    if not e or e.pins>0 then return end
    e.holder:Load(nil)
    entries[path]=nil; count=count-1; usedBytes=usedBytes-e.bytes
end
local function Oldest(protected)
    local key,used,speculative
    for path,e in pairs(entries) do
        if e.pins==0 and not (protected and protected[path]) then
            -- Speculative images lose priority once the next view no longer needs them.
            if key==nil or (e.prefetched and not speculative)
                or (e.prefetched==speculative and e.used<used) then
                key,used,speculative=path,e.used,e.prefetched
            end
        end
    end
    return key
end
local function Release(sprite)
    local b=bindings[sprite]
    if not b then return end
    -- Remove the drawing callback before the holder can be unloaded or reused.
    b.frame:SetDrawFunction(nil)
    bindings[sprite]=nil; b.entry.pins=b.entry.pins-1
    sprite._releaseJacket=nil; sprite.loadedJacketPath=nil
end
local function Direct(sprite,path)
    sprite:Load(path)
    sprite._jacketDirect=true
    return false
end
local function StaticPath(path)
    if type(path)~="string" then return false end
    local ext=string.lower(path):match("%.([%w]+)$")
    return ext=="png" or ext=="jpg" or ext=="jpeg" or ext=="bmp"
end
local function ActiveScreen()
    local top=SCREENMAN:GetTopScreen()
    if not owner or not top or top:GetName()~="ScreenSelectLevel"
        or (screenOwner and screenOwner~=top) then return false end
    screenOwner=top
    return true
end
local function EnsureEntry(path,prefetch,protected)
    local e=entries[path]
    if e then return e,true end
    if count>=MAX_ENTRIES then local old=Oldest(protected);if old then Drop(old) end end
    local busy={}
    for _,v in pairs(entries) do busy[v.slot]=true end
    local slot=1;while busy[slot] do slot=slot+1 end
    local holder=slot<=MAX_ENTRIES and owner:GetChild("Keep"..slot) or nil
    if not holder then return nil,false,nil,"no-slot" end
    local ok,bytes=pcall(function()
        holder:Load(path)
        local texture=holder:GetTexture()
        if not texture or holder:GetNumStates()~=1 then return 0 end
        return math.ceil(texture:GetTextureWidth()*texture:GetTextureHeight()*4*4/3)
    end)
    if ok and bytes>0 and bytes<=MAX_BYTES then
        while usedBytes+bytes>MAX_BYTES do
            local old=Oldest(protected);if not old then break end
            Drop(old)
        end
    end
    if not ok or bytes<=0 or bytes>MAX_BYTES or usedBytes+bytes>MAX_BYTES then
        if not ok then
            holder:Load(nil)
            Trace("[SelectJacketCache] pool-load-failed "..tostring(bytes))
            return nil,false,nil,"decode-error"
        end
        -- Keep the native texture reference until the fallback Sprite has loaded
        -- the same path. Unloading first forces another decode/upload on eviction.
        local reason=bytes<=0 and "non-single-state" or (bytes>MAX_BYTES and "oversize" or "pinned-budget")
        return nil,false,holder,reason
    end
    holder:xy(-2.5,-1.5):setsize(103,103):visible(true)
    e={holder=holder,slot=slot,bytes=bytes,used=clock,pins=0,prefetched=prefetch==true}
    entries[path]=e;count=count+1;usedBytes=usedBytes+bytes
    return e,false
end
local function Prefetch(path,protected)
    if not ActiveScreen() or not StaticPath(path) then return "skip" end
    if entries[path] then return "retained" end
    clock=clock+1
    local e,_,pending,reason=EnsureEntry(path,true,protected)
    if pending then pending:Load(nil) end
    if not e then return "skip" end
    return "loaded"
end
local function Load(sprite,path)
    if sprite._releaseJacket then sprite._releaseJacket(sprite) end
    local frame=sprite:GetParent()
    local ancestors,a,wheel={},frame,nil
    while a do
        ancestors[#ancestors+1]=a
        if a:GetName()=="LevelWheel" then wheel=a;break end
        a=a:GetParent()
    end
    if not ActiveScreen() or not wheel or type(frame.SetDrawFunction)~="function" or not StaticPath(path) then
        local result=Direct(sprite,path)
        return result
    end
    clock=clock+1
    local e,hit,pending,reason=EnsureEntry(path,false)
    if not e then
        local ok,result=pcall(Direct,sprite,path)
        if pending then pending:Load(nil) end
        if not ok then error(result,0) end
        return result
    end
    e.prefetched=false
    e.used=clock;e.pins=e.pins+1
    bindings[sprite]={frame=frame,entry=e}
    sprite._releaseJacket=Release
    -- This frame replaces only the jacket; badges, difficulty and focus stay local.
    frame:SetDrawFunction(function()
        local alpha=1
        for i=1,#ancestors do alpha=alpha*ancestors[i]:GetDiffuseAlpha() end
        e.holder:diffusealpha(alpha):Draw()
    end)
    if sprite._jacketDirect then sprite:Load(nil);sprite._jacketDirect=nil end
    return hit
end
local definition=Def.ActorFrame{
    Name="SelectJacketCache",
    InitCommand=function(self)
        owner=self;self:visible(false)
        DDRSelectJacketLoad=Load
        DDRSelectJacketPrefetch=Prefetch
    end,
    OffCommand=function(self)
        if DDRSelectJacketLoad==Load then DDRSelectJacketLoad=nil end
        if DDRSelectJacketPrefetch==Prefetch then DDRSelectJacketPrefetch=nil end
        -- Off starts the wheel exit fade; keep its images alive through that fade.
        -- Both the holders and drawing frames belong to this screen. Native actor
        -- destruction releases them together; no callback/global escapes the screen.
        -- Release() is for rebinding/hiding a slot, not for the start of Off.
        owner=nil
    end,
}
for i=1,MAX_ENTRIES do
    definition[#definition+1]=Def.Sprite{
        Name="Keep"..i,
        InitCommand=function(self)
            if type(self.SetDecodeMovie)=="function" then self:SetDecodeMovie(false) end
        end,
    }
end
return definition
