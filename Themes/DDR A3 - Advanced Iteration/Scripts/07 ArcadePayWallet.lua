-- Local virtual points. Settings and balance belong to the selected profile.
local cache={}
local MAX_POINTS=100000
function DDRPayProfileID(pn)
    if not pn or not PROFILEMAN:IsPersistentProfile(pn) then return nil end
    local profile=PROFILEMAN:GetProfile(pn)
    if not profile then return nil end
    for i=0,PROFILEMAN:GetNumLocalProfiles()-1 do
        local other=PROFILEMAN:GetLocalProfileFromIndex(i)
        if other and other:GetGUID()==profile:GetGUID() then return PROFILEMAN:GetLocalProfileIDFromIndex(i) end
    end
end
function DDRPayAccount(id)
    if not id or id=="" then return nil end
    local d=LoadDDRProfileDataByProfileID(id)
    if type(d)~="table" then return nil end
    local a=type(d.Paseli)=="table" and d.Paseli or {}
    local balance=tonumber(a.Balance)
    if not balance or balance<0 or balance~=math.floor(balance) then balance=1000 end
    balance=math.min(MAX_POINTS,balance)
    local amount=tonumber(a.AutoAmount) or 1000
    amount=math.max(1000,math.min(MAX_POINTS,math.floor(amount/1000)*1000))
    local result={Balance=balance,Auto=a.Auto~=false,AutoAmount=amount}
    cache[id]=result
    return result,d
end
function DDRPayBalance(id)
    local a=id and cache[id] or nil
    if not a then a=DDRPayAccount(id) end
    if not a then return 0 end
    if a.Balance==0 and a.Auto then return a.AutoAmount end
    return a.Balance
end
function DDRPayConfigure(id,amount,auto)
    if type(amount)~="number" or amount<0 or amount>MAX_POINTS or amount%1000~=0 then return false end
    local a,d=DDRPayAccount(id)
    if not a or a.Balance+amount>MAX_POINTS then return false end
    d.Paseli={Balance=a.Balance+amount,Auto=auto==true,AutoAmount=amount>0 and amount or a.AutoAmount}
    local ok=SaveDDRProfileDataByProfileID(id,d)==true
    if ok then cache[id]=d.Paseli end
    return ok
end
function DDRPayCanSpend(spend)
    for id,amount in pairs(spend) do
        if amount<0 or amount~=math.floor(amount) or DDRPayBalance(id)<amount then return false end
    end
    return true
end
function DDRPaySpend(spend)
    if not DDRBookkeeping or not DDRBookkeeping.Recover()then return false end
    cache={} -- recovery may have restored a wallet on disk
    if not DDRPayCanSpend(spend) then return false end
    local prepared={}
    for id,amount in pairs(spend) do
        local a,d=DDRPayAccount(id)
        if not a then return false end
        local old=d.Paseli
        local b=a.Balance
        if b==0 and a.Auto then b=a.AutoAmount end
        if b<amount then return false end
        b=b-amount
        if b==0 and a.Auto then b=a.AutoAmount end
        prepared[#prepared+1]={id=id,data=d,old=old,next={Balance=b,Auto=a.Auto,AutoAmount=a.AutoAmount}}
    end
    local usage
    local sum=0;for _,amount in pairs(spend)do sum=sum+amount end
    if sum>0 then
        if not DDRBookkeeping or not DDRBookkeeping.Recover()then return false end
        usage=DDRBookkeeping.Prepare(prepared,spend)
        if not usage then return false end
    end
    local function rollback()
        local ok=true
        for _,item in ipairs(prepared)do
            cache[item.id]=nil;item.data.Paseli=item.old
            if not SaveDDRProfileDataByProfileID(item.id,item.data)then ok=false end
        end
        if ok and usage then DDRBookkeeping.Abort()end
        return ok
    end
    for i,item in ipairs(prepared) do
        item.data.Paseli=item.next
        if not SaveDDRProfileDataByProfileID(item.id,item.data) then
            if not rollback()then Trace("[ArcadePay] balance rollback failed; journal retained")end
            return false
        end
    end
    if usage and not DDRBookkeeping.Commit(usage)then
        if not rollback()then Trace("[ArcadePay] accounting rollback failed; journal retained")end
        return false
    end
    for _,item in ipairs(prepared) do cache[item.id]=item.next end
    return true
end
function OptionRowPaseliCharge()
    local lang=tostring(THEME:GetCurLanguage()):sub(1,2)
    local words=({ja={"ポイント","チャージ（残高：%d %s）"},ko={"포인트","충전 (잔액: %d %s)"},en={"points","Charge (Balance: %d %s)"}})[lang] or {"points","Charge (Balance: %d %s)"}
    local amount=DDRPayBalance(GetGameSettingProfileID())
    return {Name="Paseli",LayoutType="ShowAllInRow",SelectType="SelectOne",OneChoiceForAllPlayers=true,
        ExportOnChange=false,Choices={string.format(words[2],amount,words[1])},
        LoadSelections=function(_,list) list[1]=true end,SaveSelections=function() end}
end
