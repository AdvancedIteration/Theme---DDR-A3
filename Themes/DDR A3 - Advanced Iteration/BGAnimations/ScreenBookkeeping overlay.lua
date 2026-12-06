-- Keep native coin totals/period switching; add PASELI for the identical view.
local B=DDRBookkeeping
local texts,heading,total,started,help={},nil,nil,nil,nil
local previous,age
local coinColumns
local function nativeTitle(screen)
    local a=screen and (screen:GetChild("Title")or screen:GetChild("title"))
    if a and a.GetText then return a:GetText() end
    return ""
end
local function titleString(key)
    local ok,value=pcall(function()return THEME:GetString("ScreenBookkeeping",key)end)
    return ok and value or key
end
local function viewFor(title)
    if title==titleString("Coin Data by Day of Week, All-Time")then return "weekday",7 end
    if title==titleString("Coin Data by Hour of Day, All-Time")then return "hour",24 end
    for _,v in ipairs({{"days","Coin Data of Last %d Days"},{"weeks","Coin Data of Last %d Weeks"}})do
        local format=titleString(v[2])
        for count=1,366 do if title==string.format(format,count)then return v[1],count end end
    end
    return nil
end
local function refresh()
    local screen=SCREENMAN:GetTopScreen();if not screen or screen:GetName()~="ScreenBookkeeping"then return end
    local title=nativeTitle(screen)
    if title==previous then return end
    previous=title
    Trace("[Bookkeeping] native title="..title)
    local data,why=B.Load()
    for _,a in ipairs(texts)do a:visible(false)end
    if not data then started:settext(DDROperator.Text("StatsError"));Trace("[Bookkeeping] "..tostring(why));return end
    started:settext(DDROperator.Text("Started")..data.started)
    total:settext(DDROperator.Text("Total")..": "..B.Amount(data.entries,-math.huge,math.huge).." pt")
    local view,count=viewFor(title)
    if not view then return end
    if not coinColumns then
        coinColumns=DDRBookkeeping.nativeColumns
        table.sort(coinColumns,function(a,b)return a:GetX()<b:GetX()end)
        Trace("[Bookkeeping] native coin columns="..#coinColumns)
    end
    for i,a in ipairs(coinColumns)do
        local x
        if view=="weeks"then x=SCREEN_CENTER_X-320+(i-1)*80
        elseif view=="hour"then x=SCREEN_CENTER_X+({-320,-180,-150,-10})[i]
        else x=SCREEN_CENTER_X+({-320,-300,-160,-10})[i]end
        a:xy(x,SCREEN_CENTER_Y-94):valign(0):zoom(view=="weeks"and 0.40 or 0.50)
            :maxwidth(view=="weeks"and 190 or 590):maxheight(1000)
    end
    local rows=B.Rows(data,view,count)
    local columns=math.max(1,math.ceil(#rows/13));local per=math.ceil(#rows/columns)
    for i,v in ipairs(rows)do
        if texts[i]then
            local col,row
            if view=="weeks"then col=(i-1)%4;row=math.floor((i-1)/4)
            else col=math.floor((i-1)/per);row=(i-1)%per end
            texts[i]:xy(SCREEN_CENTER_X+25+col*(310/columns),SCREEN_CENTER_Y-94+row*(view=="weeks"and 12.4 or 15.5))
                :zoom(columns>2 and 0.40 or 0.50):halign(0):valign(0):maxwidth((310/columns-6)/(columns>2 and 0.40 or 0.50))
                :settext(v[1].."   "..v[2]):visible(true)
        end
    end
    if view=="days"and texts[#rows+1]then
        local sum=0;for _,v in ipairs(rows)do sum=sum+v[2]end
        texts[#rows+1]:xy(SCREEN_CENTER_X+25,SCREEN_CENTER_Y-94+#rows*15.5):zoom(0.50):halign(0):valign(0)
            :settext(DDROperator.Text("PeriodTotal").."   "..sum):visible(true)
    end
end
local t=Def.ActorFrame{
    InitCommand=function()DDRBookkeeping.nativeColumns={}end,
    OnCommand=function(s)
        previous=nil;age=0
        s:SetUpdateFunction(function(_,dt)age=age+dt;if age>=0.1 then age=0;refresh()end end)
    end,
    LoadFont("Common Normal")..{Text=DDROperator.Text("Coins"),InitCommand=function(s)s:xy(SCREEN_CENTER_X-170,130):zoom(0.50):diffuse(color("#FFE400"))end},
    LoadFont("Common Normal")..{Text=DDROperator.Text("Paseli"),InitCommand=function(s)heading=s;s:xy(SCREEN_CENTER_X+170,130):zoom(0.50):diffuse(color("#FFE400"))end},
    LoadFont("Common Normal")..{InitCommand=function(s)total=s;s:xy(SCREEN_CENTER_X+170,SCREEN_BOTTOM-104):zoom(0.42)end},
    LoadFont("Common Normal")..{InitCommand=function(s)started=s;s:xy(SCREEN_CENTER_X,SCREEN_BOTTOM-78):zoom(0.35):maxwidth(2100)end},
    LoadFont("Common Normal")..{Text=DDROperator.Text("StatsHelp"),InitCommand=function(s)help=s;s:xy(SCREEN_CENTER_X,SCREEN_BOTTOM-46):zoom(0.35):wrapwidthpixels(2100)end},
}
for i=1,104 do t[#t+1]=LoadFont("Common Normal")..{InitCommand=function(s)texts[i]=s;s:visible(false)end}end
return t
