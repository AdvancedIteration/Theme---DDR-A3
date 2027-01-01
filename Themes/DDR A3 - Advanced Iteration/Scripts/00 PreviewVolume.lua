-- 0.5 separates SongPreviewVolume from SoundVolume. Keep preview at the
-- operator's normal volume. Run before native sound initialization and on
-- native preference export; no shared music pointer/Volume API is touched.
function DDRSyncPreviewVolume(reason)
    if type(ProductVersion) ~= "function" then return false end
    local okVersion, version = pcall(ProductVersion)
    if not okVersion or not tostring(version):match("^0%.5") then return false end
    local ok, err = pcall(function()
        local main = tonumber(PREFSMAN:GetPreference("SoundVolume"))
        local preview = tonumber(PREFSMAN:GetPreference("SongPreviewVolume"))
        if not main or main ~= main or main < 0 or main > 1 or not preview then
            error("invalid volume preference")
        end
        if preview ~= main then
            PREFSMAN:SetPreference("SongPreviewVolume", main)
        end
    end)
    if not ok then Trace("[PreviewVolume] sync failed " .. tostring(err)) end
    return ok
end
DDRSyncPreviewVolume("theme-load")
