-- 408x252 approved notice frame. Shared by P1/P2; all coordinates are frame pixels.
local pn,opts=... opts=opts or {}
local OPEN_SEC,CLOSE_SEC=.15,.1
local WINDOW_Y=13
local function graphic(file) return THEME:GetPathG('',file) end
-- The league frame has a 364x206 window at (21,36) and a printed 01/01.
-- Only content notices cover the printed counter and draw the actual page.
local frame=Model()=='blue_' and 'White' or 'Gold'
local bgIndex={pop=0,speed=1,charts=2,course=3,folder=4,dan=5}
-- Three consecutive cells per heading, ordered ja / en / ko.
local headIndex={pop=0,speed=1,charts=2,steps=3,course=4,folder=5,dan=6}
local langIndex={ja=0,en=1,ko=2}
local accents={pop='#14516C',speed='#82F5FF',charts='#F6C0FF',course='#FFE669',folder='#79FFF0',dan='#FFE2A9'}
local locale=ThemeLangIni()
local language=langIndex[locale] and locale or 'ja'
-- _notosansjp is a Japanese fallback atlas, not an ASCII/JP mixed font.
-- This primary font has explicit Latin mappings and imports the JP/LCYL atlases.
local function font() return language=='ko' and 'Korean/_ddrkorean mixed 20px' or 'Japanese/_dfghsgothic-w9 20px' end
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
    local base=language=='ko' and name~='EventTitle' and 24 or 20
    a:settext(tostring(value or '')):xy(x,y):halign(align or 0):valign(0):zoom(size/base)
        :diffuse(col):maxwidth(width/(size/base)):visible(value~=nil and value~='')
end
-- A user banner is optional. Share the wheel's fallback decision with it.
local function eventImage(actor,event)
    local path=event.path
    for attempt=1,2 do
        if not path or path=='' then return false end
        local ok,loaded=pcall(function()
            if not FILEMAN:DoesFileExist(path) then return false end
            actor:Load(path)
            local w,h=actor:GetWidth(),actor:GetHeight()
            if w<=0 or h<=0 then return false end
            actor:xy(-1,5):zoom(math.min(345/w,76/h)):visible(true)
            return true
        end)
        if ok and loaded then return true end
        if type(EventBannerFailed)~='function' then return false end
        path=EventBannerFailed('event/'..event.id,path)
    end
    return false
end
local strings={
 ja={event='イベント開催中！',more='ほかにも続々！ ',songs='全%d曲追加！',folder='全%d曲収録',courses='全%dコース収録',play='%sでプレー！',playLabel='プレーフォルダ',other='ほか%d件！'},
 en={event='EVENT NOW LIVE!',more='AND MORE! ',songs='%d NEW TRACKS!',folder='%d TRACKS INCLUDED',courses='%d COURSES INCLUDED',play='Play in %s!',playLabel='PLAY FOLDER',other='AND %d MORE!'},
 ko={event='이벤트 진행 중!',more='더 많은 신곡! ',songs='총 %d곡 추가!',folder='총 %d곡 수록',courses='총 %d코스 수록',play='%s에서 플레이!',playLabel='플레이 폴더',other='이 외에도 %d개!'}
}
local months={'Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'}
local periodFormats={
    ja='開催期間　%d月%d日～%d月%d日',
    en='Event Period  %s %d - %s %d',
    ko='진행 기간  %d월 %d일 ~ %d월 %d일',
}
local function eventPeriod(event)
    if not event.first or not event.last then return '' end
    local m1,m2=math.floor(event.first/100),math.floor(event.last/100)
    if language=='en' then m1,m2=months[m1],months[m2] end
    return string.format(periodFormats[language],m1,event.first%100,m2,event.last%100)
end
local function fill(self,p)
    for _,a in pairs(self:GetChildren()) do a:visible(false) end
    local page=p.page if not page or #page.items==0 then return end
    local kind=page.kind
    local style=kind=='event' and 'folder' or kind
    if kind=='music' then
        style=(#page.items>1 or page.level>=13) and 'speed' or 'pop'
    end
    local dark=style~='pop'
    local fg=rgba(dark and '#FFFFFF' or '#142C49')
    local muted=rgba(dark and '#D5D7DE' or '#34435B')
    local accent=rgba(accents[style])
    self:GetChild('Background'):pause():setstate(bgIndex[style]):visible(true)
    local w=strings[language]
    if kind=='event' then
        local event=page.items[1]
        local image=eventImage(self:GetChild('Image1'),event)
        text(self,'EventHeading',w.event,-1,-80,28,300,accent,.5)
        self:GetChild('EventHeading'):diffusetopedge(fg)
        text(self,'EventTitle',event.title,-1,image and 50 or 6,image and 22 or 28,344,fg,.5)
        text(self,'Footer',eventPeriod(event),-1,image and 82 or 61,17,344,accent,.5)
        return
    end
    local header=style
    if kind=='charts' then
        for _,item in ipairs(page.items) do for _,s in ipairs(item.steps) do if s.difficulty~='Difficulty_Challenge' then header='steps' end end end
    end
    self:GetChild('Heading'):pause():setstate(headIndex[header]*3+langIndex[language]):visible(true)
    if kind=='music' and #page.items==1 then
        local item=page.items[1]
        fit(self:GetChild('Image1'),item.image,style=='speed' and 124 or 116,120)
        self:GetChild('Image1'):xy(style=='speed' and -113 or -117,35)
        local x=style=='speed' and -38 or -46
        text(self,'Kicker','NEW ARRIVAL',x,-20,13,210,rgba(dark and '#FFE669' or '#A32868'))
        text(self,'Title1',item.title,x,5,27,175-x,fg)
        text(self,'Artist',item.artist,x,43,13,175-x,muted)
        local phrase=string.format(w.play,item.group)
        text(self,'Footer',phrase,175,75,13,220,accent,1)
        local a=self:GetChild('Footer')
        if a:GetZoomedWidth()>215 then a:settext(w.playLabel..'\n'..item.group) end
    elseif kind=='music' then
        local n=math.min(4,#page.items)
        for i=1,n do local item=page.items[i] local x=(i-.5)*364/n-182
            fit(self:GetChild('Image'..i),item.image,78,78) self:GetChild('Image'..i):xy(x,7)
            text(self,'Title'..i,item.title,x,50,11,364/n-7,fg,.5)
        end
        local total=page.total or #page.items
        text(self,'Footer',(total>4 and w.more or '')..string.format(w.songs,total),-1,87,17,350,accent,.5)
    elseif kind=='charts' and #page.items==1 then
        local item=page.items[1]
        fit(self:GetChild('Image1'),item.image,102,102) self:GetChild('Image1'):xy(-125,27)
        text(self,'Title1',item.title,-61,-8,23,235,fg)
        text(self,'Artist',item.artist,-61,25,11,235,muted)
        local sp,dp
        for _,s in ipairs(item.steps) do
            if s.style=='StepsType_Dance_Single' then sp=s.level else dp=s.level end
        end
        if sp then text(self,'Label1','SINGLE Lv.',-61,69,12,66,rgba('#D8ACEA'))
            self:GetChild('Level1'):settext(tostring(sp)):xy(34,75):visible(true) end
        if dp then text(self,'Label2','DOUBLE',68,69,12,52,rgba('#D8ACEA'))
            self:GetChild('Level2'):settext(tostring(dp)):xy(151,75):visible(true) end
    else
        local n=math.min(2,#page.items)
        for i=1,n do
            local item=page.items[i]
            if #page.items==1 then
                fit(self:GetChild('Image'..i),item.image,345,kind=='dan' and 82 or (kind=='folder' and 91 or 100))
                self:GetChild('Image'..i):xy(-1,kind=='folder' and 12 or 22)
                text(self,'Title'..i,item.title,-1,kind=='folder' and 63 or 81,kind=='dan' and 20 or 17,350,fg,.5)
                if kind=='folder' then text(self,'Footer',string.format(item.courseFolder and w.courses or w.folder,item.count),-1,87,17,350,accent,.5) end
            else
                local y=-8+(i-1)*61
                fit(self:GetChild('Image'..i),item.image,kind=='charts' and 50 or 178,50)
                self:GetChild('Image'..i):xy(kind=='charts' and -150 or -85,y)
                text(self,'Title'..i,item.title,kind=='charts' and -115 or 15,y-21,15,kind=='charts' and 289 or 159,fg)
                local detail=''
                if kind=='charts' then for _,s in ipairs(item.steps) do detail=detail..(s.style=='StepsType_Dance_Single' and 'SP ' or 'DP ')..s.difficulty:gsub('Difficulty_','')..' '..s.level..'  ' end
                elseif kind=='folder' then detail=string.format(item.courseFolder and w.courses or w.folder,item.count) end
                text(self,'Label'..i,detail,kind=='charts' and -115 or 15,y+5,12,kind=='charts' and 289 or 159,accent)
            end
        end
        local total=page.total or #page.items
        if total>n then text(self,'Footer',string.format(w.other,total-n),-1,90,16,350,accent,.5) end
    end
end
local panel=Def.ActorFrame{
    Name='ContentNotice'..ToEnumShortString(pn),
    InitCommand=function(s) s:xy(opts.x or 0,opts.y or 0):zoom(opts.zoom or .667):draworder(opts.draworder or 210):visible(false) end,
    ContentShowCommand=function(s,p)
        s.noticeOnClosed=nil
        s:stoptweening():zoomy(opts.zoom or .667):visible(true)
        s:GetChild('Count'):settext(string.format('%02d/%02d',p.index or 1,p.total or 1))
        local window=s:GetChild('Window')
        fill(window:GetChild('Page'),p)
        window:stoptweening():zoomy(0):linear(OPEN_SEC):zoomy(1)
    end,
    ContentCloseCommand=function(s,p)
        s.noticeOnClosed=p and p.onClosed
        local window=s:GetChild('Window')
        s:stoptweening()
        if p and p.keepFrame then
            window:stoptweening():linear(CLOSE_SEC):zoomy(0)
            s:sleep(CLOSE_SEC)
        else
            window:stoptweening()
            s:linear(CLOSE_SEC):zoomy(0)
        end
        s:queuecommand('ContentHide')
    end,
    ContentHideCommand=function(s)
        s:visible(false)
        local done=s.noticeOnClosed s.noticeOnClosed=nil
        if done then done() end
    end,
    OffCommand=function(s) s:stoptweening():sleep(.3):linear(CLOSE_SEC):zoomy(0) end,
    Def.Sprite{Name='Frame',Texture=graphic('GoldenLeague/advance_Frame-'..frame..'.png'),
        InitCommand=function(s) s:zoomto(408,252) end},
    -- The frame PNG has a transparent window. Keep the profile behind it covered during the swap.
    Def.Quad{InitCommand=function(s) s:xy(-1,WINDOW_Y):zoomto(364,206):diffuse(rgba('#000000')) end},
    Def.Quad{Name='CounterMask',InitCommand=function(s) s:xy(-142,-107):zoomto(80,22):diffuse(rgba('#000000')) end},
    Def.BitmapText{Name='Count',Font='GrooveRadar numbers',InitCommand=function(s) s:xy(-142,-107):zoom(.96) end},
}
-- Keep artwork in frame coordinates but scale around the centre of the inner window.
local t=Def.ActorFrame{
    Name='Page',InitCommand=function(s) s:y(-WINDOW_Y) end,
    Def.Sprite{Name='Background',Texture=graphic('ContentNotice/Backdrop 2x3.png'),
        InitCommand=function(s) s:pause():xy(-1,WINDOW_Y):zoomto(364,206) end},
    Def.Sprite{Name='Heading',Texture=graphic('ContentNotice/Heading 2x11.png'),
        InitCommand=function(s) s:pause():xy(-1,-65):zoomto(364,50) end},
    -- Match the wheel, including JP/KR fallback glyphs, even in other locales.
    Def.BitmapText{Name='EventTitle',Font='Japanese/_dfghsgothic-w9 20px'},
    Def.BitmapText{Name='EventHeading',Font=font(),InitCommand=function(s) s:shadowlength(2) end},
}
for i=1,4 do
    t[#t+1]=Def.Sprite{Name='Image'..i}
    t[#t+1]=Def.BitmapText{Name='Title'..i,Font=font()}
end
for _,name in ipairs({'Kicker','Artist','Footer','Label1','Label2'}) do t[#t+1]=Def.BitmapText{Name=name,Font=font()} end
for i=1,2 do t[#t+1]=Def.BitmapText{Name='Level'..i,Font='BreakNumber',InitCommand=function(s) s:zoom(.32):diffuse(rgba('#F1D3FF')) end} end
panel[#panel+1]=Def.ActorFrame{
    Name='Window',InitCommand=function(s) s:y(WINDOW_Y) end,
    t,
}
return panel
