local c;
local cf;
local cfInv;
local player = Var "Player";
local ShowComboAt = THEME:GetMetric("Combo", "ShowComboAt");
local Pulse = THEME:GetMetric("Combo", "PulseCommand");
local PulseLabel = THEME:GetMetric("Combo", "PulseLabelCommand");
local xxState;
local currentComboType = "W1";

-- DDR SELECTION の版スキン(→ docs/ddr-selection.md「段階 2b」)。数字のフォントと combo ラベルを版のものに差し替える。
-- 置き場: Fonts/DDRSelection <skin> combo {marv,perf,great,normal}.ini / Graphics/Player combo/DDRSelection/<skin>/combo 1x4.png
-- (ラベルのコマ順は A3 と同じ W1, W2, W3, W4)。大きさは basezoom で A3 と同じ見た目に合わせる(metrics [Combo] は 1 値)。
local COMBO_FONT  = { W1 = "combo marv", W2 = "combo perf", W3 = "combo great", W4 = "combo good" }
local COMBO_LABEL = "combo"
local COMBO_NUM_BASEZOOM   = 1
local COMBO_LABEL_BASEZOOM = 1
-- 版ごとの寸法: 数字フォントのセル高さ(A3 は 160)/ ラベル 1 コマの幅(A3 は 158)。scale は実機で追い込む倍率
-- labelDY: combo ラベルだけを下へずらす px(数字は動かさない。2026-09-16 ユーザー指定: X2 は 10 → 5 → 6)
local COMBO_SKIN_DIM = {
	-- IMPORTANT: 数字(BitmapText)には basezoom が効かない(2026-09-17 実機: 9.6 を渡しても素の大きさ)。数字の倍率は
	--   ComboCommand で param.Zoom に COMBO_NUM_BASEZOOM を掛けて Pulse に渡す。X2 の numScale 0.42 は「basezoom が効いていなかった頃の見た目」
	--   (ユーザーが OK を出した大きさ)をそのまま再現する値(160/68 x 0.42 ≒ 1.0)
	-- X2(Inori 版原典): 数字 combo * [numbers] 1x10(72x82)/ ラベル _combo*.png 136x44 を 4 段に
	X2 = { cellH = 82, labelW = 136, numScale = 0.55 * 1.4, labelScale = 1.0 / 1.4, labelDY = 5 * 0.667 + 9, dx = -20 },   -- 2026-09-26: 原典の矢印比に合わせ 数字 x1.4 / COMBO ÷1.4   -- 2026-09-22: COMBO の文字だけ 10px 下 → 1px 上へ戻す(数字は動かさない)
	-- 2014(Inori 版原典): 数字 combo * [numbers] 4x4(56x62)/ ラベル 148x48 を 4 段に
	["2014"] = { cellH = 62, labelW = 148, numScale = 0.35 * 1.5 * 1.2,   -- 2026-09-23: 数字を 1.5 倍 → さらに 1.2 倍
	 labelScale = 1.0, labelDY = 0, numDY = -6, dx = -20 },   -- numDY: 2026-09-23 数字だけ 9px 上 → 1.5 倍にしたので 2px 戻して 7 → クローズ時 1px 下げて 6(combo はそのまま)
	-- 1st: 数字 Combo numbers 5x3(120x120 = セル 24x40)/ ラベル _combo.png 90x26 を 4 段に積んだ 1x4(色は 4 段とも同じ)
	-- 2026-09-17 実機: 数字が極端に小さく右寄り → numScale 2.4 / dx -40(数字とラベルをまとめて左へ)
	-- 2026-09-21 実機: 数字が小さい / COMBO の文字が大きい → **原典と同じ実寸**に合わせた。
	--   数字: 原典は Combo numbers 5x3(セル 24x40)を zoom 1 固定 = 画面 40px。
	--         こちらは param.Zoom(0.40 前後)x 160/40 x numScale なので numScale = 1/(4 x 0.40) = 0.625。
	--   ラベル: 原典は _combo.png(90x26)を zoom 1 固定 = 画面 90px。
	--         こちらは 90 x (158/90) x labelScale x 0.67(param.LabelZoom)= 105.9 x labelScale なので 0.85。
	["1st"] = { cellH = 40, labelW = 90, numScale = 0.625, labelScale = 0.85, labelDY = 0, dx = -40 },
	-- SuperNOVA2: 数字 Numbers/Combo 5x3(150x114 = セル 30x38)/ ラベル Combo label.png 85x29 を 4 段に
	SuperNOVA2 = { cellH = 38, labelW = 85, numScale = 0.6, labelScale = 1.0, labelDY = 7, numDY = 2, dx = -40 },   -- labelDY 3 → 5 → 7: 2026-09-22 ユーザー指定 / numDY 2: 2026-09-23 数字だけ 2px 下
	-- Extreme: 数字 Combo numbers 5x3(180x180 = セル 36x60)/ ラベル _combo.png 100x24 を 4 段に
	Extreme = { cellH = 60, labelW = 100, numScale = 0.62, labelScale = 1.0, labelDY = 0, dx = -40 },
}
local COMBO_LABEL_DY = 0
local COMBO_NUM_DY = 0      -- 数字だけを縦にずらす px(版ごと。numDY。- で上)
local COMBO_DX = 0          -- 数字とラベルをまとめて横にずらす px(版ごと。dx)
do
	local skin = (type(DDRSelectionSkin) == "function") and DDRSelectionSkin() or nil
	local dim  = skin and COMBO_SKIN_DIM[skin]
	if dim then
		local ok = true
		for _, f in ipairs({ "marv", "perf", "great", "normal" }) do
			local p = ""
			pcall(function() p = THEME:GetPathF("", "DDRSelection " .. skin .. " combo " .. f, true) end)
			if p == "" then ok = false end
		end
		local lp = ""
		pcall(function() lp = THEME:GetPathG("", "Player combo/DDRSelection/" .. skin .. "/combo", true) end)
		if ok and lp ~= "" then
			COMBO_FONT = { W1 = "DDRSelection " .. skin .. " combo marv", W2 = "DDRSelection " .. skin .. " combo perf",
			               W3 = "DDRSelection " .. skin .. " combo great", W4 = "DDRSelection " .. skin .. " combo normal" }
			COMBO_LABEL = "DDRSelection/" .. skin .. "/combo"
			COMBO_NUM_BASEZOOM   = 160 / dim.cellH * dim.numScale
			COMBO_LABEL_BASEZOOM = 158 / dim.labelW * dim.labelScale
			COMBO_LABEL_DY = dim.labelDY or 0
			COMBO_DX = dim.dx or 0
			COMBO_NUM_DY = dim.numDY or 0
			Trace("[DDRSelection] コンボ skin=" .. skin .. " num=" .. tostring(COMBO_NUM_BASEZOOM) .. " label=" .. tostring(COMBO_LABEL_BASEZOOM))
		else
			Trace("[DDRSelection] コンボの素材が揃っていないので従来のまま skin=" .. tostring(skin))
		end
	end
end

local NumberMinZoom = THEME:GetMetric("Combo", "NumberMinZoom");
local NumberMaxZoom = THEME:GetMetric("Combo", "NumberMaxZoom");
local NumberMaxZoomAt = THEME:GetMetric("Combo", "NumberMaxZoomAt");

local LabelMinZoom = THEME:GetMetric("Combo", "LabelMinZoom");
local LabelMaxZoom = THEME:GetMetric("Combo", "LabelMaxZoom");

local function cfShowOnly(...)
	local cfMembersToShow = {...}

	local cfMTSInv = {}
	for _, name in pairs(cfMembersToShow) do
		cfMTSInv[name] = true
	end

	for name, a in pairs(cf) do
		a:visible(cfMTSInv[name] == true)
	end
end

local t = Def.ActorFrame {
	Def.ActorFrame {
		Name="ComboFrame";
		Def.BitmapText{
			Name="NumberW1";
			Font=COMBO_FONT.W1,
			InitCommand=function(s) s:basezoom(COMBO_NUM_BASEZOOM):addx(COMBO_DX):addy(COMBO_NUM_DY) end,
			OnCommand = THEME:GetMetric("Combo", "NumberOnCommand");
		};
		Def.BitmapText{
			Name="NumberW2";
			Font=COMBO_FONT.W2,
			InitCommand=function(s) s:basezoom(COMBO_NUM_BASEZOOM):addx(COMBO_DX):addy(COMBO_NUM_DY) end,
			OnCommand = THEME:GetMetric("Combo", "NumberOnCommand");
		};
		Def.BitmapText{
			Name="NumberW3";
			Font=COMBO_FONT.W3,
			InitCommand=function(s) s:basezoom(COMBO_NUM_BASEZOOM):addx(COMBO_DX):addy(COMBO_NUM_DY) end,
			OnCommand = THEME:GetMetric("Combo", "NumberOnCommand");
		};
		Def.BitmapText{
			Name="NumberW4";
			Font=COMBO_FONT.W4,
			InitCommand=function(s) s:basezoom(COMBO_NUM_BASEZOOM):addx(COMBO_DX):addy(COMBO_NUM_DY) end,
			OnCommand = THEME:GetMetric("Combo", "NumberOnCommand");
		};
		Def.Sprite{
			Name="LabelW1";
			Texture=COMBO_LABEL,
			InitCommand=function(s) s:pause():setstate(0):basezoom(COMBO_LABEL_BASEZOOM):addy(COMBO_LABEL_DY):addx(COMBO_DX) end,
			OnCommand = THEME:GetMetric("Combo", "LabelOnCommand");
		};
		Def.Sprite{
			Name="LabelW2";
			Texture=COMBO_LABEL,
			InitCommand=function(s) s:pause():setstate(1):basezoom(COMBO_LABEL_BASEZOOM):addy(COMBO_LABEL_DY):addx(COMBO_DX) end,
			OnCommand = THEME:GetMetric("Combo", "LabelOnCommand");
		};
		Def.Sprite{
			Name="LabelW3";
			Texture=COMBO_LABEL,
			InitCommand=function(s) s:pause():setstate(2):basezoom(COMBO_LABEL_BASEZOOM):addy(COMBO_LABEL_DY):addx(COMBO_DX) end,
			OnCommand = THEME:GetMetric("Combo", "LabelOnCommand");
		};
		Def.Sprite{
			Name="LabelW4";
			Texture=COMBO_LABEL,
			InitCommand=function(s) s:pause():setstate(3):basezoom(COMBO_LABEL_BASEZOOM):addy(COMBO_LABEL_DY):addx(COMBO_DX) end,
			OnCommand = THEME:GetMetric("Combo", "LabelOnCommand");
		};
	};
	InitCommand = function(self)
		c = self:GetChildren();
		cf = c.ComboFrame:GetChildren();
		cfShowOnly(nil);
		currentComboType = "W1";
	end;

	-- [Instant Judgment Listener & Overwrite Updater]
	JudgmentMessageCommand=function(self, params)
		if params.Player ~= player then return end
		if params.HoldNoteScore then return end
		
		local tns = params.TapNoteScore
		if tns == 'TapNoteScore_W5' or tns == 'TapNoteScore_Miss' then
			currentComboType = "W1"
			cfShowOnly(nil)
			return
		end
		
		local p = nil
		if tns == 'TapNoteScore_W1' then p = "W1"
		elseif tns == 'TapNoteScore_W2' then p = "W2"
		elseif tns == 'TapNoteScore_W3' then p = "W3"
		elseif tns == 'TapNoteScore_W4' then p = "W4"
		end
		
		if p then
			if currentComboType == "W1" or 
			   (currentComboType == "W2" and (p == "W3" or p == "W4")) or 
			   (currentComboType == "W3" and p == "W4") then
				currentComboType = p
			end
		end
		
		local stats = STATSMAN:GetCurStageStats()
		if stats then
			local pss = stats:GetPlayerStageStats(player)
			if pss and pss:GetCurrentCombo() >= ShowComboAt then
				local Number = "Number" .. currentComboType
				local Label = "Label" .. currentComboType
				cfShowOnly(Number, Label)
			end
		end
	end,

	-- [Combo Display Controller]
	ComboCommand=function(self, param)
		if param.Misses then
			currentComboType = "W1"
			cfShowOnly(nil);
			return;
		end
		local iCombo = param.Combo;
		if not iCombo or iCombo < ShowComboAt then
			cfShowOnly(nil);
			return;
		end

		local Number = "Number" .. currentComboType
		local Label = "Label" .. currentComboType

		param.LabelZoom = scale( iCombo, 0, 4, 0.67, 0.67 );
		param.LabelZoom = clamp( param.LabelZoom, 0.67, 0.67);

		-- 1 to 9
		if iCombo < 10 then
			param.Zoom = scale( iCombo, 0, 4, 0.38, 0.38 );
			param.Zoom = clamp( param.Zoom, 0.38, 0.38 );
		end
		if iCombo > 9 then
			param.Zoom = scale( iCombo, 0, 4, 0.39, 0.39 );
			param.Zoom = clamp( param.Zoom, 0.39, 0.39 );
		end
		if iCombo > 19 then
			param.Zoom = scale( iCombo, 0, 4, 0.40, 0.40 );
			param.Zoom = clamp( param.Zoom, 0.40, 0.40 );
		end
		if iCombo > 29 then
			param.Zoom = scale( iCombo, 0, 4, 0.41, 0.41 );
			param.Zoom = clamp( param.Zoom, 0.41, 0.41 );
		end
		if iCombo > 39 then
			param.Zoom = scale( iCombo, 0, 4, 0.425, 0.425 );
			param.Zoom = clamp( param.Zoom, 0.425, 0.425 );
		end
		if iCombo > 49 then
			param.Zoom = scale( iCombo, 0, 4, 0.435, 0.435 );
			param.Zoom = clamp( param.Zoom, 0.435, 0.435 );
		end
		if iCombo > 59 then
			param.Zoom = scale( iCombo, 0, 4, 0.45, 0.45 );
			param.Zoom = clamp( param.Zoom, 0.45, 0.45 );
		end
		if iCombo > 69 then
			param.Zoom = scale( iCombo, 0, 4, 0.46, 0.46 );
			param.Zoom = clamp( param.Zoom, 0.46, 0.46 );
		end
		if iCombo > 79 then
			param.Zoom = scale( iCombo, 0, 4, 0.48, 0.48 );
			param.Zoom = clamp( param.Zoom, 0.48, 0.48 );       
		end
		if iCombo > 89 then
			param.Zoom = scale( iCombo, 0, 4, 0.50, 0.50 );
			param.Zoom = clamp( param.Zoom, 0.50, 0.50 );
		end
		if iCombo > 99 then
			param.Zoom = scale( iCombo, 0,  4, 0.55, 0.55 );
			param.Zoom = clamp( param.Zoom, 0.55, 0.55 );
		end
		if iCombo > 999 then
			param.Zoom = scale( iCombo, 0,  4, 0.478, 0.478 );
			param.Zoom = clamp( param.Zoom, 0.478, 0.478 );
		end
		
		-- DDR SELECTION: 数字の倍率(basezoom が BitmapText に効かないので、ここで Pulse の zoom に掛ける)
		param.Zoom = param.Zoom * COMBO_NUM_BASEZOOM

		-- 【バグ解消の核心：一括全同期ロジック】
		-- 裏に隠れているアクターも含め、全ての文字・数字に「現在の正しい数値」と「アニメーション」を同時に送り込みます。
		local cstr = tostring(iCombo);
		for _, prefix in pairs({"W1", "W2", "W3", "W4"}) do
			local numAct = cf["Number" .. prefix]
			local labAct = cf["Label" .. prefix]
			
			if numAct then
				numAct:settext(cstr)
				Pulse(numAct, param)
			end
			if labAct then
				PulseLabel(labAct, param)
			end
		end
      
        cfShowOnly(Number, Label);

        -- Pulse
        Pulse( cf[Number], param );
        PulseLabel( cf[Label], param)
        
        local cstr = tostring(iCombo);
        cf[Number]:settext( cstr );
        
	end;
	AfterStatsEngineMessageCommand=function(s, param)
		-- Do nothing
	end;
};

return t;