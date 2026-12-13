-- Optional song-local audio variants. Random/original.ogg opts a song in.
local bridge = "/Save/DDRRandomAudio."
local previous = {}
local dirty=false
local sequence = 0
local function pathOf(path)
    if type(path) ~= "string" or path:find("[:\\%c]") or path:find("//", 1, true) then return nil end
    if path:sub(1, 1) ~= "/" then path = "/" .. path end
    for segment in path:gmatch("[^/]+") do
        if segment == "." or segment == ".." or segment:match("[%. ]$") then return nil end
    end
    return path
end

local function paths(song)
    local dir = pathOf(song:GetSongDir())
    local target = pathOf(song:GetMusicPath())
    if not dir or not target then return nil end
    dir = dir:gsub("/$", "")
    if not dir:match("^/Songs/[^/]+/[^/]+$") and not dir:match("^/AdditionalSongs/[^/]+/[^/]+$") then return nil end
    if target:sub(1, #dir + 1) ~= dir .. "/" then return nil end
    local file = target:sub(#dir + 2)
    if file:find("/", 1, true) or not file:lower():match("%.ogg$") then return nil end
    local random = dir .. "/Random/"
    local original = random .. "original.ogg"
    if FILEMAN:DoesFileExist(original) then return target, original, random end
end

local function read(path, size)
    local file = RageFileUtil:CreateRageFile()
    local mode = file:Open(path, 1)
    local data
    if mode == 1 or mode == true then
        data = file:ReadBytes(size)
        file:Close()
    end
    file:destroy()
    return data
end

local function writeRequest(id, data)
    local path = bridge .. "request-" .. id
    local file = RageFileUtil:CreateRageFile()
    local mode = file:Open(path, 2)
    local count
    if mode == 2 or mode == true then
        count = file:Write(data)
        file:Close()
    end
    file:destroy()
    return count == #data
end

local function clock()
    return Hour() * 3600 + Minute() * 60 + Second()
end

function DDRRandomAudioPreviewPath(song, defaultPath)
    if not song then return defaultPath end
    local _, original, random = paths(song)
    if random and FILEMAN:DoesFileExist(random.."preview.wav") then return random.."preview.wav" end
    return original or defaultPath
end

function DDRRandomAudioPreviewStart(song)
    if not song then return 0 end
    local _, _, random = paths(song)
    if random and FILEMAN:DoesFileExist(random.."preview.wav") then return 0 end
    return song:GetSampleStart()
end

local function fallback(target, reason)
    local playable = read(target, 4) == "OggS"
    Trace("[RandomAudio] " .. reason .. " playable=" .. tostring(playable) .. " path=" .. target)
    return playable
end

function DDRRandomAudioPrepare(song, top)
    if not song or GAMESTATE:IsCourseMode() then return true end
    local target, original, random = paths(song)
    if not target then return true end
    -- The native wheel must have a separate SSC #PREVIEW path before enabling swaps.
    if top:GetName() == "ScreenSelectMusic" and pathOf(song:GetPreviewMusicPath()) ~= DDRRandomAudioPreviewPath(song, original) then
        return fallback(target, "independent native preview not configured")
    end
    if read(target, 4) ~= "OggS" then return fallback(target, "fixed audio unavailable") end
    local now = clock()
    local heartbeat = read(bridge .. "heartbeat", 128) or ""
    local worker, stamp = heartbeat:match("^([a-f0-9]+) (%d+)")
    if not worker or (now - tonumber(stamp)) % 86400 > 2 then
        return fallback(target, "helper unavailable")
    end

    local candidates = { "original.ogg" }
    for _, name in ipairs(FILEMAN:GetDirListing(random, false, false) or {}) do
        if name ~= "original.ogg" and not name:find("[:/\\%c]") and name:lower():match("%.ogg$")
            and FILEMAN:DoesFileExist(random .. name) then
            candidates[#candidates + 1] = name
        end
    end
    local setting=read(random.."selection.tsv",2048)
    local choice,rule
    if setting then
        local ranks={Difficulty_Beginner=1,Difficulty_Easy=2,Difficulty_Medium=3,
            Difficulty_Hard=4,Difficulty_Challenge=5,Difficulty_Edit=6}
        local difficulty,best="",0
        for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
            local steps=GAMESTATE:GetCurrentSteps(pn)
            local name=steps and steps:GetDifficulty()
            local rank=ranks[name] or 0
            if rank>best then difficulty,best=name,rank end
        end
        local rules={}
        for key,mode,a,b in setting:gmatch("([^\t\r\n]+)\t(%a+)\t(%d+)\t(%d+)") do
            rules[key]={mode,tonumber(a),tonumber(b)}
        end
        rule=rules[difficulty] and difficulty or "*"
        local r=rules[rule]
        if not r or not FILEMAN:DoesFileExist(random.."alternate.ogg") then
            return fallback(target,"invalid managed audio configuration")
        end
        if r[1]=="original" then choice="original.ogg"
        elseif r[1]=="other" then choice="alternate.ogg"
        elseif r[1]=="alternate" then
            choice=previous[target..rule]=="original.ogg" and "alternate.ogg" or "original.ogg"
        elseif r[1]=="weight" and r[2]+r[3]>0 then
            local draw=math.random(r[2]+r[3])
            choice=draw<=r[2] and "original.ogg" or "alternate.ogg"
            Trace("[RandomAudio] rule="..rule.." weights="..r[2]..":"..r[3].." draw="..draw.." choice="..choice)
        else return fallback(target,"invalid managed audio rule") end
    else
        for i,name in ipairs(candidates) do
            if #candidates>1 and name==previous[target] then table.remove(candidates,i);break end
        end
        choice=candidates[math.random(#candidates)]
    end
    if top:GetName() == "ScreenSelectLevel" then
        MESSAGEMAN:Broadcast("SelectPreview", {op = "stop", who = "ScreenSelectLevel"})
    else
        SOUND:StopMusic()
    end
    sequence = sequence + 1
    local id = worker .. "-" .. sequence .. "-" .. math.floor(GetTimeSinceStart() * 1000)
    local deadline = (now + 3) % 86400
    local data = table.concat({id, deadline, target, choice, ""}, "\n")
    if not writeRequest(id, data) then return fallback(target, "could not write helper request") end
    dirty=true
    return {rule=rule,id = id, expires = GetTimeSinceStart() + 4, target = target, choice = choice}
end

function DDRRandomAudioPoll(job)
    local reply = read(bridge .. "reply", 256) or ""
    local id, status = reply:match("^([^\n]+)\n([a-z]+)\n")
    if id == job.id then
        if status == "selected" then
            previous[job.target .. (job.rule or "")] = job.choice
            Trace("[RandomAudio] selected=" .. job.choice .. " path=" .. job.target)
            return true
        end
        return fallback(job.target, "helper " .. status)
    end
    if GetTimeSinceStart() >= job.expires then
        return fallback(job.target, "helper timed out")
    end
end


-- Course playback waits for the same worker to release all replaced files.
function DDRRandomAudioRestore()
    if not dirty then return true end
    local now=clock()
    local worker,stamp=(read(bridge.."heartbeat",128) or ""):match("^([a-f0-9]+) (%d+)")
    if not worker or (now-tonumber(stamp))%86400>2 then return false end
    sequence=sequence+1
    local id=worker.."-"..sequence.."-"..math.floor(GetTimeSinceStart()*1000)
    if not writeRequest(id,table.concat({id,(now+3)%86400,"@restore","original.ogg",""},"\n")) then return false end
    return {id=id,expires=GetTimeSinceStart()+4}
end

function DDRRandomAudioRestorePoll(job)
    local id,status=(read(bridge.."reply",256) or ""):match("^([^\n]+)\n([a-z]+)\n")
    if id==job.id then
        if status=="selected" then dirty=false;return true end
        return false
    end
    if GetTimeSinceStart()>=job.expires then return false end
end
