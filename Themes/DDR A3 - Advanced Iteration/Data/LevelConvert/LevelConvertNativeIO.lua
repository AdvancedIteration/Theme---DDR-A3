-- Narrow engine IO adapter. Staging only; does not start preparation on load.
local I={}
local function SourcePath(path)
    if type(path)~="string" then return nil end
    path=path:gsub("\\","/"):gsub("^/","")
    -- 2026-10-30: AdditionalSongFolders の曲は GetSongDir() が /AdditionalSongs/... を返す(本番機・0.5.0)。
    -- 以前は songs/ だけを受け付け、追加フォルダの曲がすべて対象外(prepare files=0、旧計算)になっていた
    local lower=path:lower()
    if not (lower:match("^songs/") or lower:match("^additionalsongs/")) or path:find("%z") or path:find(":",1,true)
        or path:match("^%.%./") or path:find("/../",1,true) or path:match("/%.%.$") then return nil end
    return path
end
local function Read(path)
    local file=RageFileUtil.CreateRageFile()
    local ok,value=pcall(function()
        if not file:Open(path,1) then return nil end
        local text=file:Read()
        if file:GetError()~="" then return nil end
        return text
    end)
    pcall(function() file:Close() end) pcall(function() file:destroy() end)
    if ok and type(value)=="string" then return value end
    return nil
end
function I.ReadSource(path)
    local safe=SourcePath(path) if not safe then return nil end return Read(safe)
end
function I.Storage()
    local function Path(slot)
        assert(slot==1 or slot==2,"invalid slot")
        return "Save/LevelConvert/native-"..slot..".cache"
    end
    return {read=function(slot) return Read(Path(slot)) end,
        write=function(slot,text)
            local file=RageFileUtil.CreateRageFile()
            local ok,result=pcall(function()
                if not file:Open(Path(slot),10) then return false end -- WRITE + flush on close
                file:Write(text) file:Flush()
                local success=file:GetError()==""
                file:Close()
                return success and file:GetError()==""
            end)
            pcall(function() file:Close() end) pcall(function() file:destroy() end)
            return ok and result==true
        end}
end
function I.SelectedFiles(songs,eligible)
    local paths,byDirectory,seen={},{},{}
    local targets=0
    for _,song in ipairs(songs or {}) do
        local selected=not eligible or eligible(song)
        if selected then targets=targets+1 end
        local dir=selected and SourcePath(song:GetSongDir())
        if dir then
            if dir:sub(-1)~="/" then dir=dir.."/" end
            local choices={ssc={},sm={},dwi={}}
            for _,name in ipairs(FILEMAN:GetDirListing(dir,false,false) or {}) do
                if not name:find("/",1,true) and not name:find("\\",1,true) then
                    local extension=(name:match("%.([^%.]+)$") or ""):lower()
                    if choices[extension] then choices[extension][#choices[extension]+1]=name end
                end
            end
            local chosen
            for _,extension in ipairs({"ssc","sm","dwi"}) do
                table.sort(choices[extension])
                if #choices[extension]>0 then
                    -- More than one DWI-only source is ambiguous, not arbitrary.
                    if extension~="dwi" or #choices.dwi==1 then chosen=choices[extension][1] end
                    break
                end
            end
            if chosen then
                local path=dir..chosen byDirectory[dir:lower()]=path
                if not seen[path:lower()] then paths[#paths+1]=path seen[path:lower()]=true end
            end
        end
    end
    table.sort(paths)
    return paths,byDirectory,{songs=#(songs or {}),targets=targets}
end
return I
