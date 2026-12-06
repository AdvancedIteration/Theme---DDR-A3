-- Official DDR A3 green-highlight defaults. Applied only to a newly-created ID.
-- Do not put these in the merge defaults: that would change existing profiles.
function DDRTraceNewProfileDefaults(data, where)
    local option = type(data) == "table" and data.Option or nil
    Trace("[NewProfileDefaults] checkpoint=" .. tostring(where)
        .. " version=" .. tostring(data and data.NewProfileDefaultsVersion)
        .. " pending=" .. tostring(data and data.NewProfileOptionsPending)
        .. " filter=" .. tostring(option and option.ScreenFilter)
        .. " guidelines=" .. tostring(option and option.Guidelines))
end

function DDRNewProfileDefaults(data)
    if data.NewProfileDefaultsVersion then
        DDRTraceNewProfileDefaults(data, "seed-already-marked")
        return false
    end
    data.Option = data.Option or {}
    local values = {
        ArrowType = 0, ArrowColor = "Rainbow", ScreenFilter = 1,
        Guidelines = 1, JudgePriority = 0, FastSlow = false, Constant = false,
    }
    for key, value in pairs(values) do data.Option[key] = value end
    data.Flare, data.FlareLevel = 0, 0
    data.NewProfileDefaultsVersion = 1
    data.NewProfileOptionsPending = true
    data.PickupFirstPlayPending = true
    DDRTraceNewProfileDefaults(data, "seed")
    return true
end

function DDRApplyNewProfileDefaults()
    for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
        local data = LoadDDRProfileData(pn)
        DDRTraceNewProfileDefaults(data, "SelectStyle:" .. tostring(pn))
        if data and data.NewProfileOptionsPending == true then
            local ok, err = pcall(function()
                GAMESTATE:ResetPlayerOptions(pn)
                local po = GAMESTATE:GetPlayerState(pn):GetPlayerOptions("ModsLevel_Preferred")
                po:XMod(1)
                for _, name in ipairs({ "Boost", "Brake", "Wave", "Expand", "Boomerang",
                    "Hidden", "Sudden", "Stealth", "Blink", "RandomVanish", "Dark",
                    "Reverse", "Split", "Alternate", "Cross", "Centered" }) do
                    po[name](po, 0)
                end
                for _, name in ipairs({ "Mirror", "Left", "Right", "Shuffle", "SuperShuffle",
                    "Little", "DizzyHolds", "NoHolds", "NoJumps" }) do
                    po[name](po, false)
                end
                po:LifeSetting("LifeType_Bar")
                po:FailSetting("FailType_Immediate")
                local skin = "SCH-NORMAL-RAINBOW"
                if type(ValidatedNoteSkinName) == "function" then
                    skin = ValidatedNoteSkinName(skin, pn)
                end
                po:NoteSkin(skin)
                -- 新規登録の初回だけ。既存プロフィールの難易度履歴は維持する。
                GAMESTATE:SetPreferredDifficulty(pn, "Difficulty_Beginner")
                local profile = PROFILEMAN:GetProfile(pn)
                if profile and type(SaveAppearancePlusValueForPlayer) == "function" then
                    SaveAppearancePlusValueForPlayer(profile:GetGUID(), "Visible")
                end
                if type(setenv) == "function" then setenv("AppearancePlus" .. ToEnumShortString(pn), "Visible") end
                data.NewProfileOptionsPending = nil
                if SaveDDRProfileData(pn, data) ~= true then
                    data.NewProfileOptionsPending = true
                    error("could not save new-profile options marker")
                end
                Trace("[NewProfileDefaults] applied player=" .. tostring(pn)
                    .. " speed=1x color=Rainbow filter=Dark guidelines=Center judge=Judge fastslow=Off skin=" .. skin)
            end)
            if not ok then Trace("[NewProfileDefaults] ERROR player=" .. tostring(pn) .. " " .. tostring(err)) end
        end
    end
end
