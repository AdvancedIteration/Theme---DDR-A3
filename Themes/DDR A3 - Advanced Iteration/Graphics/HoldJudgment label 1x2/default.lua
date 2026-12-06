-- フリーズの O.K. / N.G.。DDR SELECTION の版スキンでは版のシート(HoldJudgment label 1x2/DDRSelection/<skin>/HoldJudgment label 1x2.png)に差し替え、
-- 原典の zoom を basezoom で再現する(metrics [HoldJudgment] の zoom 0.27 は 1 値で触れないため)。2026-09-17。→ docs/ddr-selection.md「段階 7」
--   X2 / 2014: 原典 zoom 0.5(1280 基準)→ 0.5 x 0.667 / 0.27。2014 は横 0.35 相当 / Extreme・1st・SuperNOVA2: 原典 zoom 1(480 基準)→ 1 / 0.27
-- 2026-09-22 ユーザー指定: X2 は判定表示(Player judgment)と同じく 1.5 倍
local HOLD_SCALE_X2 = 1.5
local HOLD_SCALE_2014 = 1.75  -- 2026-09-23: 1.5 → 1.25。2026-09-24(D): 2 倍(2.5)は大きすぎ → 0.7 倍(1.75)
-- 2026-09-24 ユーザー指定: 全版まとめて今の 80% に(版ごとの倍率は下の表のまま、最後にこれを掛ける)
local HOLD_SELECTION_SCALE = 0.8
local HOLD_SKIN = {
	X2 = { bx = 0.5 * 0.667 / 0.27 * HOLD_SCALE_X2, by = 0.5 * 0.667 / 0.27 * HOLD_SCALE_X2 },
	["2014"] = { bx = 0.35 * 0.667 / 0.27 * HOLD_SCALE_2014, by = 0.5 * 0.667 / 0.27 * HOLD_SCALE_2014 },
	Extreme = { bx = 1 / 0.27, by = 1 / 0.27 },
	["1st"] = { bx = 1 / 0.27, by = 1 / 0.27 },
	SuperNOVA2 = { bx = 1 / 0.27, by = 1 / 0.27 },
}
local sheet, dim = THEME:GetPathG("", "HoldJudgment label 1x2/HoldJudgment label"), nil
do
	local skin = (type(DDRSelectionSkin) == "function") and DDRSelectionSkin() or nil
	if skin and HOLD_SKIN[skin] then
		local p = ""
		pcall(function() p = THEME:GetPathG("", "HoldJudgment label 1x2/DDRSelection/" .. skin .. "/HoldJudgment label", true) end)
		if p ~= "" then
			local d = HOLD_SKIN[skin]
			dim = { bx = d.bx * HOLD_SELECTION_SCALE, by = d.by * HOLD_SELECTION_SCALE }
			sheet = p
			Trace("[DDRSelection] O.K./N.G. のシート skin=" .. skin .. " x" .. HOLD_SELECTION_SCALE)
		end
	end
end
return Def.Sprite {
	InitCommand=function(self)
		self:Load(sheet)
		if dim then self:basezoomx(dim.bx):basezoomy(dim.by) end
	end;
};
