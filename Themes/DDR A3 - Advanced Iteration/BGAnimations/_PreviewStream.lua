-- _SelectPreviewの動的音声アクター。load()は0.4.19でPrecache=true固定なので使わない。
local p = SELECT_PREVIEW_BUILD
if type(p) ~= "table" or type(p.Path) ~= "string" or p.Path == "" then
	error("[SelectPreview] 音声アクターの構築パラメータがありません")
end
return Def.Sound{
	Name = p.Name,
	File = p.Path,
	Precache = false,
	IsAction = false,
	SupportPan = false,
	SupportRateChanging = false,
}
