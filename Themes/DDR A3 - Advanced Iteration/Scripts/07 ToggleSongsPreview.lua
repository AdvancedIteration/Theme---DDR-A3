local selectedGroup, focusedSongTitle

-- The native song subpage does not expose ScreenOptions row methods in 0.5.0.
function ToggleSongsNativeTitleFocused(actor)
    focusedSongTitle = actor:GetText()
end

local function songArt(song)
    if type(GetJacketPath) == "function" then
        local ok, path = pcall(GetJacketPath, song)
        if ok and path and path ~= "" then return path end
    end
    return song:GetJacketPath()
end
local pageSize = 8

local function invoke(actor, method, ...)
    if not actor then return nil end
    local ok, result = pcall(function(target, key, ...) return target[key](target, ...) end,
        actor, method, ...)
    if ok then return result end
end

local function rowTitle(actor, depth)
    if depth < 0 then return nil end
    local title = invoke(invoke(actor, "GetChild", "Title"), "GetText")
    if title and title ~= "" then return title end
    for _, child in pairs(invoke(actor, "GetChildren") or {}) do
        title = rowTitle(child, depth - 1)
        if title then return title end
    end
end

local function asset(path)
    return type(path) == "string" and path ~= "" and FILEMAN:DoesFileExist(path)
end

local function titleKey(title)
    return (title:lower():gsub("%s+", ""))
end

local function indexSongs(group)
    local byTitle = {}
    local songs = invoke(SONGMAN, "GetSongsInGroup", group)
    if not songs or #songs == 0 then songs = invoke(SONGMAN, "GetAllSongs") end
    for _, song in ipairs(songs or {}) do
        for _, getter in ipairs({"GetDisplayFullTitle", "GetTranslitFullTitle", "GetDisplayMainTitle", "GetTranslitMainTitle"}) do
            local name = invoke(song, getter)
            if name and name ~= "" then
                local key = titleKey(name)
                if byTitle[key] == nil or byTitle[key] == song then
                    byTitle[key] = song
                else
                    byTitle[key] = false
                end
            end
        end
    end
    return byTitle
end


local function groupArt(group)
    local explicit = invoke(SONGMAN, "GetSongGroupBannerPath", group)
    if asset(explicit) then return explicit end
    local songs = invoke(SONGMAN, "GetSongsInGroup", group) or {}
    local checked = {}
    for _, song in ipairs(songs) do
        local dir = invoke(song, "GetSongDir")
        local root = type(dir) == "string" and dir:gsub("/+$", ""):match("^(.*)/[^/]+$")
        if root and not checked[root] then
            checked[root] = true
            local files = invoke(FILEMAN, "GetDirListing", root.."/", false, false) or {}
            table.sort(files)
            local firstImage
            for _, file in ipairs(files) do
                local name = file:lower()
                local ext = name:match("%.([a-z0-9]+)$")
                if ext == "png" or ext == "jpg" or ext == "jpeg" or ext == "webp" or ext == "bmp" then
                    local path = root.."/"..file
                    if asset(path) then
                        if name:find("groupjacket", 1, true) or name:find("banner", 1, true) or name:find("jacket", 1, true) then
                            return path
                        end
                        firstImage = firstImage or path
                    end
                end
            end
            if firstImage then return firstImage end
        end
    end
end

function ToggleSongsPreview(isGroup)
    local left = SCREEN_CENTER_X - SCREEN_WIDTH * 0.397
    local top = SCREEN_CENTER_Y - SCREEN_HEIGHT * 0.335
    local width = SCREEN_WIDTH * 0.794
    local height = SCREEN_HEIGHT * 0.636
    local listWidth = width * 0.59
    local cardWidth = width - listWidth
    local cardX = listWidth + cardWidth / 2
    local rowHeight = height * 0.091
    local rowTop = height * 0.135
    local rowInset = width * 0.024
    local artWidth, artHeight = cardWidth * 0.84, height * 0.55
    local artY = height * 0.39
    local language = tostring(THEME:GetCurLanguage()):sub(1, 2)
    local labels = ({
        ja={"グループを選択","曲の公開設定","戻る","上下で移動　決定で開く","上下で移動　左右で ON / OFF　Exitで確定"},
        ko={"그룹 선택","곡 공개 설정","뒤로","상하 이동   결정: 열기","상하 이동   左右で ON / OFF   Exit: 적용"},
    })[language] or {"Select group","Song availability","Back","Up / Down: move   Start: open",
        "Up / Down: move   Left / Right: ON / OFF   Exit: apply"}

    local screen, rows, songs, groups, reported
    local lastNativeTitle, nativeOnly
    local nativeTraceCount = 0
    local function nativeSongPreview(panel)
        if isGroup or not focusedSongTitle or lastNativeTitle == focusedSongTitle then return end
        lastNativeTitle = focusedSongTitle
        songs = songs or indexSongs(selectedGroup)
        local song = songs[titleKey(focusedSongTitle)]
        local card = panel:GetChild("NativeCard")
        card:visible(song ~= nil and song ~= false)
        panel:visible(song ~= nil and song ~= false)
        local path = song and songArt(song)
        local hasArt = asset(path)
        if nativeTraceCount < 8 then
            nativeTraceCount = nativeTraceCount + 1
            Trace("[ToggleSongsUI] Song focus: " .. focusedSongTitle .. " match=" .. tostring(not not song)
                .. " art=" .. tostring(not not hasArt))
        end
        if not song then return end
        local picture = card:GetChild("Art")
        picture:visible(hasArt and pcall(function()
            picture:Load(path):scaletofit(-artWidth/2, -artHeight/2, artWidth/2, artHeight/2):xy(0, artY)
        end))
        card:GetChild("Detail"):settext(invoke(song, "GetDisplayFullTitle") or focusedSongTitle)
        card:GetChild("Artist"):settext(invoke(song, "GetDisplayArtist") or "")
    end
    local elapsed, lastRow, lastChoice, pageStart = 0, nil, nil, 0
    local function refresh(panel)
        screen = SCREENMAN:GetTopScreen()
        if not screen then return end
        if not rows then
            local found = {}
            local count = invoke(screen, "GetNumRows")
            if type(count) ~= "number" or count <= 0 then count = nil end
            local first = invoke(screen, "GetOptionRow", 0)
            if not first then
                if not reported then
                    reported = true
                    Trace("[ToggleSongsUI] Native row access unavailable: " .. tostring(invoke(screen, "GetName"))
                        .. " count=" .. tostring(count))
                end
                nativeSongPreview(panel)
                return
            end
            for i = 0, (count or 10000) - 1 do
                local row = i == 0 and first or invoke(screen, "GetOptionRow", i)
                if not row then break end
                local name = invoke(row, "GetName")
                local title = rowTitle(row, 3)
                found[i + 1] = {actor=row, title=title or name or "", exit=name == "Exit"}
            end
            if #found == 0 then return end
            rows = found
            if isGroup then
                groups = {}
                for _, group in ipairs(invoke(SONGMAN, "GetSongGroupNames") or {}) do groups[group] = true end
            else
                songs = indexSongs(selectedGroup)
            end
        end

        local count = #rows
        local pn = GAMESTATE:GetMasterPlayerNumber() or PLAYER_1
        local focus = invoke(screen, "GetCurrentRowIndex", pn)
        if not focus or not rows[focus + 1] then
            pn = PLAYER_1
            focus = invoke(screen, "GetCurrentRowIndex", pn)
        end
        local current = focus and rows[focus + 1]
        if not current then
            focus = invoke(screen, "GetCurrentRowIndex", PLAYER_2)
            pn = PLAYER_2
            current = focus and rows[focus + 1]
        end
        if not current then
            panel:visible(false)
            return
        end
        local choice = not isGroup and invoke(current.actor, "GetChoiceInRowWithFocus", pn)
        if focus == lastRow and choice == lastChoice then panel:visible(true); return end
        local changedRow = focus ~= lastRow
        lastRow, lastChoice = focus, choice
        if focus < pageStart then pageStart = focus end
        if focus >= pageStart + pageSize then pageStart = focus - pageSize + 1 end

        for i = 1, pageSize do
            local item = rows[pageStart + i]
            local line = panel:GetChild("Line"..i)
            line:visible(item ~= nil)
            if item then
                local active = item == current
                line:GetChild("Focus"):visible(active)
                line:GetChild("Title"):settext(item.exit and labels[3] or item.title):diffusealpha(active and 1 or 0.72)
                local state = not isGroup and not item.exit and invoke(item.actor, "GetChoiceInRowWithFocus", pn)
                line:GetChild("Value"):settext(state == 0 and "ON" or state == 1 and "OFF" or "")
            end
        end
        panel:GetChild("Counter"):settext(string.format("%d / %d", focus + 1, count))
        if not changedRow then panel:visible(true); return end
        local title, artist, image = current.title, "", nil
        if current.exit then
            title = labels[3]
        elseif isGroup and groups[title] then
            selectedGroup = title
            image = groupArt(title)
        elseif not isGroup then
            local song = songs[titleKey(title)]
            if song then
                title = invoke(song, "GetDisplayFullTitle") or title
                artist = invoke(song, "GetDisplayArtist") or ""
                image = songArt(song)
                if not asset(image) then image = invoke(song, "GetBannerPath") end
            end
        end

        local picture = panel:GetChild("Art")
        picture:visible(false)
        local hasArt = asset(image) and pcall(function()
            picture:Load(image):scaletofit(-artWidth/2, -artHeight/2, artWidth/2, artHeight/2):xy(cardX, artY)
        end)
        picture:visible(hasArt == true)
        panel:GetChild("Detail"):settext(title):y(height * (hasArt and 0.745 or 0.43))
        panel:GetChild("Artist"):settext(artist):y(height * (hasArt and 0.835 or 0.57))
        panel:visible(true)
        if not reported then
            reported = true
            Trace("[ToggleSongsUI] Rendering " .. tostring(count) .. " native rows")
        end
    end

    local custom = Def.ActorFrame {
        Name="Custom",
        InitCommand=function(self) self:visible(false) end,
        Def.Quad {
            InitCommand=function(self) self:xy(width/2,height/2):setsize(width,height):diffuse(0.036,0.053,0.075,1) end
        },
        Def.Quad {
            InitCommand=function(self) self:xy(cardX,height/2):setsize(cardWidth,height):diffuse(0.068,0.093,0.12,1) end
        },
        Def.BitmapText {
            Text=isGroup and labels[1] or labels[2], Font="Common Normal",
            InitCommand=function(self) self:xy(rowInset,height*0.062):horizalign("HorizAlign_Left"):zoom(0.66) end
        },
        Def.BitmapText {
            Name="Counter", Font="Common Normal",
            InitCommand=function(self) self:xy(listWidth-rowInset,height*0.062):horizalign("HorizAlign_Right"):zoom(0.52) end
        },
        Def.Sprite {Name="Art"},
        Def.BitmapText {
            Name="Detail", Font="Common Normal",
            InitCommand=function(self) self:x(cardX):zoom(0.72):wrapwidthpixels(artWidth/0.72):maxwidth(artWidth/0.72):maxheight(height*0.14) end
        },
        Def.BitmapText {
            Name="Artist", Font="Common Normal",
            InitCommand=function(self) self:x(cardX):zoom(0.52):maxwidth(artWidth/0.52):diffuse(0.72,0.81,0.87,1) end
        },
        Def.BitmapText {
            Text=isGroup and labels[4] or labels[5], Font="Common Normal",
            InitCommand=function(self) self:xy(rowInset,height*0.938):horizalign("HorizAlign_Left"):zoom(0.5):maxwidth((listWidth-2*rowInset)/0.5) end
        }
    }
    for i = 1, pageSize do
        local y = rowTop + (i - 1) * rowHeight
        custom[#custom + 1] = Def.ActorFrame {
            Name="Line"..i,
            InitCommand=function(self) self:y(y):visible(false) end,
            Def.Quad {
                Name="Focus",
                InitCommand=function(self) self:x(listWidth/2):setsize(listWidth-2*rowInset,rowHeight*0.88):diffuse(0.064,0.36,0.38,1) end
            },
            Def.BitmapText {
                Name="Title", Font="Common Normal",
                InitCommand=function(self)
                    local limit = listWidth - 3.6*rowInset - (isGroup and 0 or width*0.09)
                    self:x(rowInset*1.7):horizalign("HorizAlign_Left"):zoom(0.66):maxwidth(limit/0.66):wrapwidthpixels(-1)
                end
            },
            Def.BitmapText {
                Name="Value", Font="Common Normal",
                InitCommand=function(self) self:x(listWidth-rowInset*1.7):horizalign("HorizAlign_Right"):zoom(0.56):diffuse(0.65,0.94,0.9,1) end
            }
        }
    end
    return Def.ActorFrame {
        InitCommand=function(self) self:xy(left, top):visible(false) end,
        OnCommand=function(self)
            self:SetUpdateFunction(function(panel, delta)
                elapsed = elapsed + delta
                if elapsed < 0.04 then return end
                elapsed = 0
                local container = panel:GetChild("Custom")
                local screen = SCREENMAN:GetTopScreen()
                if nativeOnly == nil and screen and not isGroup then
                    nativeOnly = not invoke(screen, "GetOptionRow", 0)
                end
                if nativeOnly then
                    nativeSongPreview(panel)
                else
                    refresh(container)
                    panel:visible(rows ~= nil and lastRow ~= nil)
                end
            end)
        end,
        ChangeRowMessageCommand=function(self, param)
            if nativeOnly and param and param.ChangedToExit then
                focusedSongTitle, lastNativeTitle = nil, nil
                self:visible(false)
            end
        end,
        OffCommand=function(self)
            self:SetUpdateFunction(nil)
            if isGroup then focusedSongTitle = nil end
        end,
        custom,
        Def.ActorFrame {
            Name="NativeCard",
            InitCommand=function(self) self:x(cardX):visible(false) end,
            Def.Quad {InitCommand=function(self) self:y(height/2):setsize(cardWidth,height):diffuse(0.068,0.093,0.12,1) end},
            Def.Sprite {Name="Art"},
            Def.BitmapText {
                Name="Detail", Font="Common Normal",
                InitCommand=function(self) self:y(height*0.745):zoom(0.72):wrapwidthpixels(artWidth/0.72):maxwidth(artWidth/0.72):maxheight(height*0.14) end
            },
            Def.BitmapText {
                Name="Artist", Font="Common Normal",
                InitCommand=function(self) self:y(height*0.835):zoom(0.52):maxwidth(artWidth/0.52):diffuse(0.72,0.81,0.87,1) end
            }
        }
    }
end
