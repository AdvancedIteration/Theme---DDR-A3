-- =============================================================
-- ショックアローの O.K./N.G. ラベル(描画だけ)
--
-- **2 つの層から同じファイルを読み込み、判定表示優先度に応じてどちらか一方だけが描く。**
--   layer = "over"  … ScreenGameplay decorations(ShockArrow から読む)= 矢印より手前
--   layer = "under" … ScreenGameplay background = **矢印より奥**(BGA より手前)
--
-- IMPORTANT: **decorations 層は Player より上**なので、その中で draworder を下げても
--   矢印の奥には行かない(2026-09-09 に実機で確認。下げたらラベルが消えた)。
--   奥に出す唯一の方法が background 層に置くこと。→ docs/score.md
--
-- IMPORTANT: **位置とアニメーションの定義はこの 1 ファイルだけに置く。**
--   2 つの層へ写すと必ず食い違う。ノートフィールドの中心 x は
--   `Scripts/07 ShockArrow.lua` の `ShockFieldX(pn)` を共有している
--   (感電演出も同じ関数を使う)。
--
-- 呼び出し: LoadActor(THEME:GetPathB("", "_ShockLabel"), "over" | "under")
-- 表示の指示は ShockArrow 本体からのメッセージ:
--   ShockLabelShow { pn = ..., isHit = bool }
--   ShockLabelHide { pn = ... }
-- =============================================================

local layer = ...
if layer ~= "under" then layer = "over" end

-- 位置は**通常判定(PERFECT / GREAT)と同じ**にする(2026-09-08 ユーザー確認)。
-- 出どころは Scripts/04 Other.lua の JudgmentTransformCommand(y=-76 / リバース時 67)。
local Y_UP   = -76
local Y_DOWN = 67
-- 大きさも通常判定と同じ縦幅に。実測: 通常判定の字面 82px / O.K.・N.G. の字面 71px。
local ZOOM_SCALE = 82 / 71
local FRAME_OK = 0     -- 1x2 画像のコマ。0 = O.K. / 1 = N.G.
local FRAME_NG = 1
-- decorations 側の層。ドア(99)や message(99) と同じ。
local DRAWORDER_OVER = 99

local warned = false
-- 切り分け用。2 層に分けた直後は true にして、層の原点と実際の描画位置を実測する。

-- IMPORTANT: **判定表示優先度への追従は 2026-09-09 に断念した。**
--   "under"(ScreenGameplay background)へ置く案は、位置も原点も正しかったのに
--   **ScreenFilter(最大 alpha 0.95)の下になって見えなかった**(実機ログ:
--   `描画 層=under x=186.8 y=162.0` が出ているのに不可視)。
--   decorations 層で draworder を下げる案も既に失敗している。→ docs/score.md
--   **どちらも再試行しないこと。** 今は "over" の 1 枚だけが読み込まれる。
local function ThisLayerIsActive()
	return true
end

local function Sprite(pn)
	return Def.Sprite{
		Name = "ShockLabel" .. ToEnumShortString(pn),
		InitCommand = function(s)
			-- IMPORTANT: **`Graphics/HoldJudgment label 1x2` はファイルではなくフォルダ**で、
			-- 中に default.lua と png が入っている。`GetPathG("","HoldJudgment label")` は
			-- **フォルダの方に解決してしまう**のでテクスチャとして読めない(2026-09-08 に踏んだ)。
			s:Load(THEME:GetPathG("", "HoldJudgment label 1x2/HoldJudgment label"))
			s:animate(false):visible(false)
		end,
	}
end

return Def.ActorFrame{
	Name = "ShockLabelLayer_" .. layer,
	InitCommand = function(self)
		if layer == "over" then self:draworder(DRAWORDER_OVER) end
		self.active = ThisLayerIsActive()
		-- IMPORTANT: **層ごとにフレームの原点が違うと、同じ絶対座標でも別の場所に出る。**
		-- decorations と background で GetX/GetY を突き合わせること。
		local ox, oy = -1, -1
		pcall(function() ox, oy = self:GetX(), self:GetY() end)
		Trace(string.format("[Shock] ラベル層 %s active=%s 原点=(%.1f,%.1f)",
			layer, tostring(self.active), ox, oy))
	end,

	ShockLabelShowMessageCommand = function(self, params)
		if not self.active then return end
		if params == nil or params.pn == nil then return end
		local spr = self:GetChild("ShockLabel" .. ToEnumShortString(params.pn))
		if spr == nil then
			if not warned then
				warned = true
				Trace("[Shock] ラベルが見つかりません(層 " .. layer .. ")")
			end
			return
		end
		local ok, err = pcall(function()
			local zx = 0.34 * ZOOM_SCALE
			local zy = JudgmentZoom() * ZOOM_SCALE
			spr:finishtweening()
			spr:setstate(params.isHit and FRAME_NG or FRAME_OK)
			spr:x(ShockFieldX(params.pn))
			spr:y(_screen.cy + (IsReverse(params.pn) and Y_DOWN or Y_UP))
			spr:visible(true):diffusealpha(1)
			-- metrics [Judgment] JudgmentW2Command と同じ動き
			spr:zoomx(zx):zoomy(zy):addy(JudgmentYM())
			spr:linear(0.036):zoom(zx):addy(JudgmentYP())
			spr:sleep(0.434):diffusealpha(0)
		end)
		if not ok and not warned then
			warned = true
			Trace("[Shock] ラベルの表示で例外(層 " .. layer .. "): " .. tostring(err))
		end
	end,

	ShockLabelHideMessageCommand = function(self, params)
		if params == nil or params.pn == nil then return end
		local spr = self:GetChild("ShockLabel" .. ToEnumShortString(params.pn))
		if spr == nil then return end
		pcall(function() spr:finishtweening():diffusealpha(0):visible(false) end)
	end,

	children = {
		Sprite(PLAYER_1),
		Sprite(PLAYER_2),
	},
};
