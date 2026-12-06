local loader
-- 2026-09-12: 赤ドア(Extra.lua / _doors/Extra)。条件は Scripts/07 Galaxy.lua の IsExtraDoorRed
-- (GALAXY なら Extra も Encore も / NORMAL なら Encore だけ)。関数が無ければ Encore だけ
local function DoorRed()
	if type(IsExtraDoorRed) == "function" then return IsExtraDoorRed() end
	return (tonumber(ManualExtraStageLevel) or 0) >= 2
end
-- DDR SELECTION の版スキン(→ docs/ddr-selection.md「段階 2a」)。GALAXY / リーグ / Extra より優先(ユーザー判断③)。
-- 判定はこの画面でも行う(ゲームプレイ側の判定より前にドアを選ぶため)。Scripts が古ければ従来どおり。
local selSkin = nil
if type(DDRSelectionDetect) == "function" and type(DDRSelectionDoorSkin) == "function" then
	pcall(DDRSelectionDetect)
	-- 版のアナウンサー(1st = DDR 1st Mix 等)。戻すのはリザルトの decorations(→ Scripts/07 DDRSelection.lua)
	if type(DDRSelectionApplyAnnouncer) == "function" then pcall(DDRSelectionApplyAnnouncer) end
	local ok, s = pcall(DDRSelectionDoorSkin)
	if ok and type(s) == "string" then selSkin = s end
end
if selSkin then
	loader = selSkin
elseif DoorRed() then
	loader = "Extra"
elseif IsGoldenLeague() then
	loader = "GoldenLeague"
else
	loader = "Normal"
end

return Def.ActorFrame{ LoadActor(loader); }