-- 408x252 approved notice frame. Shared by P1/P2; all coordinates are frame pixels.
local pn,opts=... opts=opts or {}
local G=THEME:GetCurrentThemeDirectory()..'Graphics/ContentNotice/'
local function lang() local l=type(ThemeLangIni)=='function' and ThemeLangIni() or 'ja' return l=='ko' and 'ko' or l=='en' and 'en' or 'ja' end
local function model() return type(GetCurrentModel)=='function' and GetCurrentModel()=='Gold' and 'gold' or 'white' end
-- _notosansjp is a Japanese fallback atlas, not an ASCII/JP mixed font.
-- This primary font has explicit Latin mappings and imports the JP/LCYL atlases.
local function font() return lang()=='ko' and '_lcyl korean mixed 20px' or '_dfghsgothic-w9 20px' end
local function rgba(s) return color(s) end
local function fit(actor,path,w,h)
    if not path or path=='' or not FILEMAN:DoesFileExist(path) then path=THEME:GetPathG('Common','fallback banner') end
    actor:Load(path)
    local aw,ah=actor:GetWidth(),actor:GetHeight()
    if aw>0 and ah>0 then actor:zoom(math.min(w/aw,h/ah)) end
    actor:visible(true)
end
local function text(self,name,value,x,y,size,width,col,align)
    local a=self:GetChild(name) if not a then return end
    local base=lang()=='ko' and 24 or 20
    a:settext(tostring(value or '')):xy(x,y):halign(align or 0):valign(0):zoom(size/base)
        :diffuse(col):maxwidth(width/(size/base)):visible(value~=nil and value~='')
end
local strings={
 ja={more='ほかにも続々！ ',songs='全%d曲追加！',folder='全%d曲収録',courses='全%dコース収録',play='%sでプレー！',playLabel='プレーフォルダ',other='ほか%d件！'},
 en={more='AND MORE! ',songs='%d NEW TRACKS!',folder='%d TRACKS INCLUDED',courses='%d COURSES INCLUDED',play='Play in %s!',playLabel='PLAY FOLDER',other='AND %d MORE!'},
 ko={more='더 많은 신곡! ',songs='총 %d곡 추가!',folder='총 %d곡 수록',courses='총 %d코스 수록',play='%s에서 플레이!',playLabel='플레이 폴더',other='이 외에도 %d개!'}
}
local function fill(self,p)
    for _,a in pairs(self:GetChildren()) do a:visible(false) end
    local page=p.page if not page or #page.items==0 then return end
    local count,total=p.index or 1,p.total or 1
    local kind=page.kind
    local style=kind=='music' and (page.level>=13 and 'speed' or 'pop') or kind
    local dark=kind~='music' or style~='pop' or #page.items>1
    if kind=='music' and #page.items>1 then style='speed' end
    local fg=rgba(dark and '#FFFFFF' or '#142C49')
    local muted=rgba(dark and '#D5D7DE' or '#34435B')
    local accent=rgba(dark and (model()=='gold' and '#FFE669' or '#BDEFFF') or '#14516C')
    self:GetChild('Background'):Load(G..model()..'_'..style..'.png'):visible(true)
    local header=kind=='music' and ('music_'..style) or kind
    if kind=='charts' then
        for _,item in ipairs(page.items) do for _,s in ipairs(item.steps) do if s.difficulty~='Difficulty_Challenge' then header='steps' end end end
    end
    self:GetChild('Heading'):Load(G..'head_'..model()..'_'..lang()..'_'..header..'.png'):visible(true)
    self:GetChild('Count'):settext(count..'/'..total):visible(true)
    local w=strings[lang()]
    if kind=='music' and #page.items==1 then
        local item=page.items[1]
        fit(self:GetChild('Image1'),item.image,style=='speed' and 132 or 120,122)
        self:GetChild('Image1'):xy(style=='speed' and -115 or -121,32)
        local x=style=='speed' and -32 or -44
        text(self,'Kicker','NEW ARRIVAL',x,-20,13,210,rgba(dark and '#FFE669' or '#A32868'))
        text(self,'Title1',item.title,x,5,27,181-x,fg)
        text(self,'Artist',item.artist,x,43,13,181-x,muted)
        local phrase=string.format(w.play,item.group)
        text(self,'Footer',phrase,181,78,13,220,accent,1)
        local a=self:GetChild('Footer')
        if a:GetZoomedWidth()>215 then a:settext(w.playLabel..'\n'..item.group) end
    elseif kind=='music' then
        local n=math.min(4,#page.items)
        for i=1,n do local item=page.items[i] local x=(i-.5)*364/n-182
            fit(self:GetChild('Image'..i),item.image,78,78) self:GetChild('Image'..i):xy(x,8)
            text(self,'Title'..i,item.title,x,52,11,364/n-7,fg,.5)
        end
        local total=page.total or #page.items
        text(self,'Footer',(total>4 and w.more or '')..string.format(w.songs,total),0,94,19,362,accent,.5)
    elseif kind=='charts' and #page.items==1 then
        local item=page.items[1]
        fit(self:GetChild('Image1'),item.image,105,105) self:GetChild('Image1'):xy(-128,24)
        text(self,'Title1',item.title,-61,-8,24,241,fg)
        text(self,'Artist',item.artist,-61,25,11,241,muted)
        local sp,dp
        for _,s in ipairs(item.steps) do
            if s.style=='StepsType_Dance_Single' then sp=s.level else dp=s.level end
        end
        if sp then text(self,'Label1','SINGLE Lv.',-61,69,12,77,rgba('#D8ACEA'))
            self:GetChild('Level1'):settext(tostring(sp)):xy(34,75):visible(true) end
        if dp then text(self,'Label2','DOUBLE',68,69,12,57,rgba('#D8ACEA'))
            self:GetChild('Level2'):settext(tostring(dp)):xy(151,75):visible(true) end
    else
        local n=math.min(kind=='charts' and 2 or 2,#page.items)
        for i=1,n do
            local item=page.items[i]
            if #page.items==1 then
                fit(self:GetChild('Image'..i),item.image,370,kind=='dan' and 82 or 102)
                self:GetChild('Image'..i):xy(0,15)
                text(self,'Title'..i,item.title,0,79,kind=='dan' and 20 or 18,364,fg,.5)
                if kind=='folder' then text(self,'Footer',string.format(item.courseFolder and w.courses or w.folder,item.count),0,101,19,360,accent,.5) end
            else
                local y=-13+(i-1)*73
                fit(self:GetChild('Image'..i),item.image,kind=='charts' and 50 or 178,50)
                self:GetChild('Image'..i):xy(kind=='charts' and -150 or -85,y)
                text(self,'Title'..i,item.title,kind=='charts' and -115 or 15,y-21,15,kind=='charts' and 292 or 163,fg)
                local detail=''
                if kind=='charts' then for _,s in ipairs(item.steps) do detail=detail..(s.style=='StepsType_Dance_Single' and 'SP ' or 'DP ')..s.difficulty:gsub('Difficulty_','')..' '..s.level..'  ' end
                elseif kind=='folder' then detail=string.format(item.courseFolder and w.courses or w.folder,item.count) end
                text(self,'Label'..i,detail,kind=='charts' and -115 or 15,y+5,12,kind=='charts' and 292 or 163,accent)
            end
        end
        local total=page.total or #page.items
        if total>n then text(self,'Footer',string.format(w.other,total-n),0,103,17,360,accent,.5) end
    end
end
local t=Def.ActorFrame{
    Name='ContentNotice'..ToEnumShortString(pn),
    InitCommand=function(s) s:xy(opts.x or 0,opts.y or 0):zoom(opts.zoom or .667):draworder(opts.draworder or 210):visible(false) end,
    ContentShowCommand=function(s,p) s.noticeOnClosed=nil s:stoptweening():visible(true) fill(s,p) s:zoomy(0):linear(.15):zoomy(opts.zoom or .667) end,
    ContentCloseCommand=function(s,p)
        s.noticeOnClosed=p and p.onClosed
        s:stoptweening():linear(.1):zoomy(0):queuecommand('ContentHide')
    end,
    ContentHideCommand=function(s)
        s:visible(false)
        local done=s.noticeOnClosed s.noticeOnClosed=nil
        if done then done() end
    end,
    OffCommand=function(s) s:stoptweening():sleep(.3):linear(.1):zoomy(0) end,
    Def.Sprite{Name='Background'},
    Def.Sprite{Name='Heading',InitCommand=function(s) s:xy(0,-62) end},
    Def.BitmapText{Name='Count',Font='GrooveRadar numbers',InitCommand=function(s) s:xy(-141,-106):zoom(.77) end},
}
for i=1,4 do
    t[#t+1]=Def.Sprite{Name='Image'..i}
    t[#t+1]=Def.BitmapText{Name='Title'..i,Font=font()}
end
for _,name in ipairs({'Kicker','Artist','Footer','Label1','Label2'}) do t[#t+1]=Def.BitmapText{Name=name,Font=font()} end
for i=1,2 do t[#t+1]=Def.BitmapText{Name='Level'..i,Font='BreakNumber',InitCommand=function(s) s:zoom(.32):diffuse(rgba('#F1D3FF')) end} end
return t
