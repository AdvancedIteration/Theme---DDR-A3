local loader
-- 2026-09-12: 赤いドア(Extra.lua)。条件はステージ情報側と同じ Scripts/07 Galaxy.lua の IsExtraDoorRed
local function DoorRed()
	if type(IsExtraDoorRed) == "function" then return IsExtraDoorRed() end
	return (tonumber(ManualExtraStageLevel) or 0) >= 2 and not GAMESTATE:IsCourseMode()
end
-- DDR SELECTION の版スキン(→ docs/ddr-selection.md「段階 2a」)。GALAXY / リーグ / Extra より優先(ユーザー判断③)。
local selSkin = nil
if type(DDRSelectionDetect) == "function" and type(DDRSelectionDoorSkin) == "function" then
	pcall(DDRSelectionDetect)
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

return Def.ActorFrame{
	Def.ActorFrame{
		OnCommand=function(s) s:queuecommand("Play") end,
		PlayCommand=function(s)
			-- 版スキンの音があればそれ(Sounds/DDRSelection <skin> DoorOpen)。無ければ従来の DoorOpen
			local snd = nil
			if selSkin and type(DDRSelectionSoundPath) == "function" then
				local ok, p = pcall(DDRSelectionSoundPath, "DoorOpen")
				if ok and type(p) == "string" then snd = p end
			end
			SOUND:PlayOnce(snd or THEME:GetPathS("","DoorOpen"))
		end,
	};
	LoadActor(loader);
}