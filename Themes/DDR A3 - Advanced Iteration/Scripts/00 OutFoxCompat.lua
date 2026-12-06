-- Identity logging only. Lua version is not an OutFox version check.
local logged = false
function OFCompatLogIdentity()
    if logged then return end
    logged = true
    local values = {}
    for _, name in ipairs({ "ProductFamily", "ProductVersion", "VersionDate" }) do
        local value = "unavailable"
        if type(_G[name]) == "function" then
            local ok, result = pcall(_G[name])
            value = ok and tostring(result) or "error"
        end
        values[#values+1] = name .. "=" .. value
    end
    Trace("[OFCompat] " .. table.concat(values, " ") .. " Lua=" .. tostring(_VERSION))
end

-- GimmickMode(2026-10-31): 0.5 で CONSTANT と SUDDEN / HIDDEN を透明度でフェードさせるには、エンジンの GimmickMode が ON
-- であることが前提(OFF だと矢印の描き方が ArrowEffectsOriginal になり、透明度の口が効かない → Constant/default.lua が
-- 暗いグローの代わりの方式に落ち、一定の線から突然現れる)。本番機は OFF のままで、10/30 にこの見え方になった。
-- 0.5 で OFF なら一度だけ ON にして Preferences.ini にも保存する。戻さない(エンジンは描き方を最初に使った時点で作り、
-- 以後は使い回すので、プレイごとの切り替えは当てにならない。テスト環境はずっと ON で確認してきた)。
local GIMMICK_MODE_ENSURE = true   -- false でエンジンの設定に触らない
local function EnsureGimmickMode()
    if not GIMMICK_MODE_ENSURE or type(ProductVersion) ~= "function" then return end
    local okV, version = pcall(ProductVersion)
    if not okV or not tostring(version):match("^0%.5") then return end
    local okG, current = pcall(function() return PREFSMAN:GetPreference("GimmickMode") end)
    if not okG then Trace("[OFCompat] GimmickMode を読めません: " .. tostring(current)) return end
    if current == true then return end
    local okS, err = pcall(function()
        PREFSMAN:SetPreference("GimmickMode", true)
        PREFSMAN:SavePreferences()
    end)
    Trace("[OFCompat] GimmickMode が OFF だったので ON にして保存しました(CONSTANT の透明度に必要) ok=" .. tostring(okS) .. (okS and "" or (" " .. tostring(err))))
end
EnsureGimmickMode()
