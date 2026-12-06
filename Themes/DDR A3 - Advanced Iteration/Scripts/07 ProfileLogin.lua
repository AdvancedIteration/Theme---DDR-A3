-- A profile owns one shortcut credential; manual profile selection is always available.
function ProfileLoginNormalizeID(value)
    if type(value) ~= "string" then return nil end
    local key = value:match("^KEY:([a-zA-Z])$")
    if key then return "KEY:" .. key:upper(), "Key" end
    local tech, uid = value:match("^NFC:([%w]+):([a-fA-F0-9]+)$")
    if (tech == "FeliCa" and #uid == 16) or (tech == "ISO14443A" and (#uid == 8 or #uid == 14 or #uid == 20)) then
        return "NFC:" .. tech .. ":" .. uid:upper(), "Card"
    end
    return nil
end

function ProfileLoginBinding(profileID, loaded)
    local data = loaded or LoadDDRProfileDataByProfileID(profileID)
    local id, method = ProfileLoginNormalizeID(data.CardID)
    if data.LoginMethod == "Select" then return "Select", nil end
    if data.LoginMethod and data.LoginMethod ~= method then return "Select", nil end
    return method or "Select", id
end

function ProfileLoginKeyChoices(profileID)
    if CARD_SIM_ENABLE == false then return {} end
    local used = type(CardUnavailableKeys) == "function" and CardUnavailableKeys() or {}
    for i = 0, PROFILEMAN:GetNumLocalProfiles()-1 do
        local id = PROFILEMAN:GetLocalProfileIDFromIndex(i)
        if id ~= profileID then
            local _, credential = ProfileLoginBinding(id)
            local letter = credential and credential:match("^KEY:([A-Z])$")
            if letter then used[letter:lower()] = true end
        end
    end
    local choices = {}
    for byte = 65, 90 do
        local letter = string.char(byte)
        if not used[letter:lower()] and (CARD_ID_KEYS ~= false or (CARD_SIM_KEYS or {})[letter:lower()]) then choices[#choices+1] = letter end
    end
    return choices
end

function ProfileLoginSave(profileID, method, credential)
    if not profileID or (method ~= "Select" and method ~= "Key" and method ~= "Card") then return false, "Invalid" end
    local found = false
    for i = 0, PROFILEMAN:GetNumLocalProfiles()-1 do
        if PROFILEMAN:GetLocalProfileIDFromIndex(i) == profileID then found = true end
    end
    if not found then return false, "Invalid" end
    local normalized, kind = ProfileLoginNormalizeID(credential)
    if method == "Select" then normalized = nil
    elseif kind ~= method then return false, "Invalid" end
    if method == "Key" then
        local allowed = false
        for _, key in ipairs(ProfileLoginKeyChoices(profileID)) do if normalized == "KEY:" .. key then allowed = true end end
        if not allowed then return false, "Unavailable" end
    end
    if normalized then
        for i = 0, PROFILEMAN:GetNumLocalProfiles()-1 do
            local other = PROFILEMAN:GetLocalProfileIDFromIndex(i)
            if other ~= profileID then
                local _, binding = ProfileLoginBinding(other)
                if binding == normalized then return false, "InUse" end
            end
        end
    end
    -- Do not mutate the loaded table or the prior credential until validation is complete.
    local prior = LoadDDRProfileDataByProfileID(profileID)
    local updated = {}
    for k,v in pairs(prior) do updated[k] = v end
    updated.LoginMethod, updated.CardID = method, normalized
    local success = SaveDDRProfileDataByProfileID(profileID, updated) == true
    if success then
        local actualMethod, actualID = ProfileLoginBinding(profileID)
        success = actualMethod == method and actualID == normalized
    end
    if not success then
        local restored = SaveDDRProfileDataByProfileID(profileID, prior)
        Trace("[ProfileLogin] save failed rollback=" .. tostring(restored) .. " profile=" .. tostring(profileID))
        return false, "SaveFailed"
    end
    Trace("[ProfileLogin] saved profile=" .. tostring(profileID) .. " method=" .. method)
    return true
end

function ProfileLoginLabel(method,id)
    if method=="Key" then return GSText("LoginMethodKey","疑似パス").." "..tostring(id and id:sub(5) or "") end
    if method=="Card" then
        local uid=type(id)=="string" and id:match(":([a-fA-F0-9]+)$") or nil
        return GSText("LoginMethodCard","カード")..(uid and (" …"..uid:sub(-4):upper()) or "")
    end
    return GSText("LoginMethodSelect","選択のみ")
end

function OptionRowProfileLoginMethod()
    local method,id=ProfileLoginBinding(GetGameSettingProfileID())
    local label=GSText("LoginCurrent","現在の設定：")..ProfileLoginLabel(method,id)
    local t = {Name="ProfileLoginMethod",LayoutType="ShowAllInRow",SelectType="SelectOne",OneChoiceForAllPlayers=true,ExportOnChange=false,
        Choices={label,GSText("Change","変更")},LoadSelections=function(self,list)list[1]=true end,SaveSelections=function()end}
    return setmetatable(t,t)
end
