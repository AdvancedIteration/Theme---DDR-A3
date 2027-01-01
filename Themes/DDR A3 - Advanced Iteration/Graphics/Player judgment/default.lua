local c;
local player = Var "Player";
-- BeginStage rebuilds transient options after StageInformation/decorations.
-- Player loads its judgment actor before creating the native NoteField: apply
-- the 1st-5th lock here so the field caches CLASSIC/FLAT, not the saved skin.
-- Preferred and the profile remain untouched.
if player and type(DDRSelectionApplyForcedOptions) == "function"
	and DDRSelectionApplyForcedOptions(player, true) then
	local ps = GAMESTATE:GetPlayerState(player)
end
local bShowProtiming = false;

-- DDR SELECTION の版スキン(→ docs/ddr-selection.md「段階 2b」)。判定シートを版のものに差し替える。
-- シートの置き場: Graphics/Player judgment/DDRSelection/<skin>/Judgment 1x6.png(コマ順は A3 と同じ W1..W5, Miss)。
-- A3 のシートはコマ幅 636px。版のシートが違う幅なら basezoom で同じ見た目にする(X2 は 404px)。
local JUDGE_SHEET    = "Judgment Normal"
local JUDGE_BASEZOOM = 1
local JUDGE_SHEET_WIDTH = { X2 = 388, ["1st"] = 232, SuperNOVA2 = 195, Extreme = 218, ["2014"] = 388 }   -- 版ごとのコマ幅(px)。A3 は 636
-- 原典の zoom をそのまま再現する版(basezoom = 原典 zoom x 画面倍率 / A3 の metrics zoom 0.34)。X2 0.65 / 2014 0.75(1280 基準)/ Extreme 1(480 基準)
-- 2026-09-22 ユーザー指定: X2 は原典の大きさでは小さいので 1.5 倍(JUDGE_SCALE_X2)。O.K./N.G. は HoldJudgment label 側で同じ倍率
local JUDGE_SCALE_X2 = 1.5
-- 2026-09-23 ユーザー指定: 2014 も同じく 1.5 倍
local JUDGE_SCALE_2014 = 1.25   -- 2026-09-23(2 回目): 1.5 は大きすぎた
local JUDGE_BASEZOOM_FIXED = { X2 = 0.65 * 0.667 / 0.34 * JUDGE_SCALE_X2, ["2014"] = 0.75 * 0.667 / 0.34 * JUDGE_SCALE_2014, Extreme = 1 / 0.34 }
-- 2026-09-24 ユーザー指定: SN2 の判定表示(MARVELOUS 等)を 0.7 倍。SN2 は既定式(A3 と同幅)なので後掛けの倍率で縮める
local JUDGE_EXTRA_SCALE = { SuperNOVA2 = 0.9 }   -- 2026-09-24: 0.7 は小さすぎ → 0.9
-- Fast / Slow(原典 Judgment Bias / Deviation 1x2: 0 = 早い / 1 = 遅い)。位置は原典 x 75 / y 48(1280 基準)x 0.667、zoom は原典 x 0.667
-- 2026-09-23: 2014 の FAST/SLOW が大きく見える(ユーザー指摘)。原典 zoom 1 に掛ける倍率
local BIAS_SCALE_2014 = 0.667
-- 2026-09-24 ユーザー指定(C): 1st Mix / EXTREME / X2 の Fast/Slow を 2 倍の大きさに。
--   X2 は Inori 版 Bias(zoom 0.5 x 0.667)にこの倍率を掛ける。1st / Extreme は下の BIAS_NEW の scale。
local BIAS_SCALE_X2 = 1.5   -- 2026-09-24: 2.0 → 1.4 → 1.5
local BIAS_SKIN = { X2 = { x = 75 * 0.667, y = 48 * 0.667, zoom = 0.5 * 0.667 * BIAS_SCALE_X2 }, ["2014"] = { x = 75 * 0.667, y = 48 * 0.667, zoom = 1 * 0.667 * BIAS_SCALE_2014 } }
-- 2026-09-23: 1st / Extreme / SuperNOVA2 の FAST/SLOW(原典に無いので動画のキャプチャから作った。Tools_selectionfc.py)。
-- 位置は A3 の Deviation と同じ(x 80 / y 60)。zoom は「文字の幅 inkW(px)が画面で BIAS_TARGET_W になる」倍率
local BIAS_TARGET_W = 50
local BIAS_NEW = {
	["1st"]    = { inkW = 292, scale = 1.5 },   -- 2026-09-24(C): 2 → 1.4 → 1.5
	Extreme    = { inkW = 310, scale = 1.5 },   -- 2026-09-24(C): 2 → 1.4 → 1.5
	SuperNOVA2 = { inkW = 260, scale = 1.5 },   -- 2026-09-24: SN2 の Fast/Slow を 1.5 倍
}
for k, v in pairs(BIAS_NEW) do
	BIAS_SKIN[k] = { x = 80, y = 60, zoom = BIAS_TARGET_W / v.inkW * v.scale }
end
-- B(2026-09-24 ユーザー指定): Fast/Slow は combo の上(Normal)/ 下(Reverse)に置く。
--   combo フレーム(ComboTransformCommand)は Normal=field+38 / Reverse=field-23。
--   Fast/Slow は判定フレーム(JudgmentTransformCommand)Normal=field-76 / Reverse=field+67 の子。
--   2 フレームの原点差(Normal 38-(-76)=114 / Reverse -23-67=-90)を基準に、gap で combo から上下へずらす。
--   1st は no reverse を強制されるので IsReverse=false=常に上側になる。gap は現物合わせ(この 2 つの数字だけ動かす)。
local BIAS_COMBO_DELTA_N =  114
local BIAS_COMBO_DELTA_R =  -90
local BIAS_ABOVE_GAP = 55   -- Normal: combo の上へ(大きいほど上)
local BIAS_BELOW_GAP = 40   -- Reverse: combo の下へ(大きいほど下)
local BIAS_SHEET, BIAS = nil, nil
do
	local skin = (type(DDRSelectionSkin) == "function") and DDRSelectionSkin() or nil
	if skin and JUDGE_SHEET_WIDTH[skin] then
		local p = ""
		pcall(function() p = THEME:GetPathG("", "Player judgment/DDRSelection/" .. skin .. "/Judgment", true) end)
		if p ~= "" then
			JUDGE_SHEET    = "DDRSelection/" .. skin .. "/Judgment"
			JUDGE_BASEZOOM = (JUDGE_BASEZOOM_FIXED[skin] or (636 / JUDGE_SHEET_WIDTH[skin])) * (JUDGE_EXTRA_SCALE[skin] or 1)
		end
		if BIAS_SKIN[skin] then
			local b = ""
			pcall(function() b = THEME:GetPathG("", "Player judgment/DDRSelection/" .. skin .. "/Bias", true) end)
			if b ~= "" then BIAS_SHEET, BIAS = b, BIAS_SKIN[skin] Trace("[DDRSelection] Fast/Slow の版シート skin=" .. skin) end
		end
	end
end

-- ショックアローの O.K./N.G.(2026-09-23)。**判定表示アクターの中に描く**ので、判定表示優先度
-- (TapJudgmentsUnderField)に従って矢印の下 / 上に出る。出し入れは ShockArrow からのメッセージ
-- ShockLabelShow { pn, isHit, inJudgment = true } / ShockLabelHide { pn }。
-- 位置は判定表示の原点(JudgmentTransformCommand の y=-76 / リバース 67)。→ docs/hold-shock-investigation-opus.md 末尾
local SHOCK_ZOOM_SCALE = 82 / 71   -- 通常判定の字面 82px / O.K.・N.G. の字面 71px(旧 _ShockLabel.lua と同じ)
local SHOCK_FRAME_OK = 0            -- HoldJudgment label 1x2 のコマ。0 = O.K. / 1 = N.G.
local SHOCK_FRAME_NG = 1

local function MakeAverage( t )
	local sum = 0;
	for i=1,#t do
		sum = sum + t[i];
	end
	return sum / #t
end

local tTotalJudgments = {};

local JudgeCmds = {
	TapNoteScore_W1 = THEME:GetMetric( "Judgment", "JudgmentW1Command" );
	TapNoteScore_W2 = THEME:GetMetric( "Judgment", "JudgmentW2Command" );
	TapNoteScore_W3 = THEME:GetMetric( "Judgment", "JudgmentW3Command" );
	TapNoteScore_W4 = THEME:GetMetric( "Judgment", "JudgmentW4Command" );
	TapNoteScore_W5 = THEME:GetMetric( "Judgment", "JudgmentW5Command" );
	TapNoteScore_Miss = THEME:GetMetric( "Judgment", "JudgmentMissCommand" );
};

local ProtimingCmds = {
	TapNoteScore_W1 = THEME:GetMetric( "Protiming", "ProtimingW1Command" );
	TapNoteScore_W2 = THEME:GetMetric( "Protiming", "ProtimingW2Command" );
	TapNoteScore_W3 = THEME:GetMetric( "Protiming", "ProtimingW3Command" );
	TapNoteScore_W4 = THEME:GetMetric( "Protiming", "ProtimingW4Command" );
	TapNoteScore_W5 = THEME:GetMetric( "Protiming", "ProtimingW5Command" );
	TapNoteScore_Miss = THEME:GetMetric( "Protiming", "ProtimingMissCommand" );
};

local AverageCmds = {
	Pulse = THEME:GetMetric( "Protiming", "AveragePulseCommand" );
};
local TextCmds = {
	Pulse = THEME:GetMetric( "Protiming", "TextPulseCommand" );
};

local TNSFrames = {
	TapNoteScore_W1 = 0;
	TapNoteScore_W2 = 1;
	TapNoteScore_W3 = 2;
	TapNoteScore_W4 = 3;
	TapNoteScore_W5 = 4;
	TapNoteScore_Miss = 5;
};

local t = Def.ActorFrame {};



t[#t+1] = Def.ActorFrame {
	LoadActor(BIAS_SHEET or "deviation")..{
		Name="Bias";
		InitCommand=function(s) s:diffusealpha(0):animate(false):x(BIAS and BIAS.x or 80) end,
		JudgmentMessageCommand=function(self, params)
			if not ShowFastSlow(player) then 
				return 
			end;
			
			if params.Player ~= player then 
				return 
			end;
			
			if 		params.TapNoteScore == 'TapNoteScore_W1' 
				or 	params.TapNoteScore == 'TapNoteScore_W5' 
				or	params.TapNoteScore == 'TapNoteScore_Miss'
				or	params.TapNoteScore == 'TapNoteScore_HitMine' 
				or	params.TapNoteScore == 'TapNoteScore_AvoidMine' 
				or	params.HoldNoteScore 
			then 
				return 
			end;
			
			self:finishtweening();
			
			if params.Early then
				self:setstate(0);
			else
				self:setstate(1);
			end
			
			if BIAS then
				-- B: Normal は combo の上、Reverse は combo の下(1st は no reverse 強制なので EffectiveReverse=false=常に上)
				-- IMPORTANT: A and f() or g() は f()=false で g() に落ちる(CLAUDE.md の罠)。if で分ける
				local brev = IsReverse(player)
				if type(DDRSelectionEffectiveReverse) == "function" then brev = DDRSelectionEffectiveReverse(player) end
				self:y(brev and (BIAS_COMBO_DELTA_R + BIAS_BELOW_GAP) or (BIAS_COMBO_DELTA_N - BIAS_ABOVE_GAP))
				self:queuecommand("AnimateBias")
				return
			end
			if IsReverse(player) then
				self:y(-70);
			else
				self:y(60);
			end;
			self:queuecommand("Animate");
		end;
		AnimateCommand=cmd(diffusealpha,1;zoom,0.37*1.5;linear,0.05;zoom,0.34*1.5;sleep,0.4;diffusealpha,0);
		-- 版シート(原典 JudgmentBiasCommand: diffusealpha,1;sleep,0.85;diffusealpha,0)
		AnimateBiasCommand=function(s) s:zoom(BIAS.zoom):diffusealpha(1):sleep(0.85):diffusealpha(0) end,
	};
	
	LoadActor(JUDGE_SHEET) .. {
		Name="Judgment";
		-- DDR SELECTION の版シートはコマの幅が違うので basezoom で A3 と同じ見た目の大きさに合わせる
		-- (metrics [Judgment] の zoom は 1 値で触れないため)。従来は basezoom 1。
		InitCommand=function(s) s:pause():visible(false):basezoom(JUDGE_BASEZOOM) end;
		OnCommand=THEME:GetMetric("Judgment","JudgmentOnCommand");
		ResetCommand=cmd(finishtweening;stopeffect;visible,false);
	};
	-- ショックアローの O.K./N.G.。通常判定の Reset で消える(本家は同じ枠で入れ替わる)
	Def.Sprite {
		Name="ShockLabel";
		InitCommand=function(s)
			-- IMPORTANT: `HoldJudgment label 1x2` はフォルダ。中の画像を直接指す(フォルダに解決されるため)
			s:Load(THEME:GetPathG("", "HoldJudgment label 1x2/HoldJudgment label"))
			s:animate(false):visible(false)
		end;
		ResetCommand=cmd(finishtweening;visible,false);
	};
	LoadFont("Combo Numbers") .. {
		Name="ProtimingDisplay";
		Text="";
		InitCommand=cmd(visible,false);
		OnCommand=THEME:GetMetric("Protiming","ProtimingOnCommand");
		ResetCommand=cmd(finishtweening;stopeffect;visible,false);
	};
	LoadFont("Common Normal") .. {
		Name="ProtimingAverage";
		Text="";
		InitCommand=cmd(visible,false);
		OnCommand=THEME:GetMetric("Protiming","AverageOnCommand");
		ResetCommand=cmd(finishtweening;stopeffect;visible,false);
	};
	LoadFont("Common Normal") .. {
		Name="TextDisplay";
		Text="MS";
		InitCommand=cmd(visible,false);
		OnCommand=THEME:GetMetric("Protiming","TextOnCommand");
		ResetCommand=cmd(finishtweening;stopeffect;visible,false);
	};
	Def.Quad {
		Name="ProtimingGraphBG";
		InitCommand=cmd(visible,false;y,32;zoomto,192,16);
		ResetCommand=cmd(finishtweening;diffusealpha,0.8;visible,false);
		OnCommand=cmd(diffuse,Color("Black");diffusetopedge,color("0.1,0.1,0.1,1");diffusealpha,0.8;shadowlength,2;);
	};
	Def.Quad {
		Name="ProtimingGraphWindowW3";
		InitCommand=cmd(visible,false;y,32;zoomto,192-4,16-4);
		ResetCommand=cmd(finishtweening;diffusealpha,1;visible,false);
		OnCommand=cmd(diffuse,GameColor.Judgment["JudgmentLine_W3"];);
	};
	Def.Quad {
		Name="ProtimingGraphWindowW2";
		InitCommand=cmd(visible,false;y,32;zoomto,scale(PREFSMAN:GetPreference("TimingWindowSecondsW2"),0,PREFSMAN:GetPreference("TimingWindowSecondsW3"),0,192-4),16-4);
		ResetCommand=cmd(finishtweening;diffusealpha,1;visible,false);
		OnCommand=cmd(diffuse,GameColor.Judgment["JudgmentLine_W2"];);
	};
	Def.Quad {
		Name="ProtimingGraphWindowW1";
		InitCommand=cmd(visible,false;y,32;zoomto,scale(PREFSMAN:GetPreference("TimingWindowSecondsW1"),0,PREFSMAN:GetPreference("TimingWindowSecondsW3"),0,192-4),16-4);
		ResetCommand=cmd(finishtweening;diffusealpha,1;visible,false);
		OnCommand=cmd(diffuse,GameColor.Judgment["JudgmentLine_W1"];);
	};
	Def.Quad {
		Name="ProtimingGraphUnderlay";
		InitCommand=cmd(visible,false;y,32;zoomto,192-4,16-4);
		ResetCommand=cmd(finishtweening;diffusealpha,0.25;visible,false);
		OnCommand=cmd(diffuse,Color("Black");diffusealpha,0.25);
	};
	Def.Quad {
		Name="ProtimingGraphFill";
		InitCommand=cmd(visible,false;y,32;zoomto,0,16-4;horizalign,left;);
		ResetCommand=cmd(finishtweening;diffusealpha,1;visible,false);
		OnCommand=cmd(diffuse,Color("Red"););
	};
	Def.Quad {
		Name="ProtimingGraphAverage";
		InitCommand=cmd(visible,false;y,32;zoomto,2,7;);
		ResetCommand=cmd(finishtweening;diffusealpha,0.85;visible,false);
		OnCommand=cmd(diffuse,Color("Orange");diffusealpha,0.85);
	};
	Def.Quad {
		Name="ProtimingGraphCenter";
		InitCommand=cmd(visible,false;y,32;zoomto,2,16-4;);
		ResetCommand=cmd(finishtweening;diffusealpha,1;visible,false);
		OnCommand=cmd(diffuse,Color("White");diffusealpha,1);
	};
	InitCommand = function(self)
		c = self:GetChildren();
	end;

	ShockLabelShowMessageCommand=function(self, params)
		if params == nil or not params.inJudgment or params.pn ~= player then return end
		local spr = c and c.ShockLabel
		if spr == nil then return end
		-- 直前の通常判定と Fast/Slow を消す(枠ごと消すとこのラベルまで消えるため、中身だけ)
		if c.Judgment then c.Judgment:finishtweening():visible(false) end
		if c.Bias then c.Bias:finishtweening():diffusealpha(0) end
		local zx = 0.34 * SHOCK_ZOOM_SCALE
		local zy = JudgmentZoom() * SHOCK_ZOOM_SCALE
		spr:finishtweening()
		spr:setstate(params.isHit and SHOCK_FRAME_NG or SHOCK_FRAME_OK)
		spr:xy(0, 0):visible(true):diffusealpha(1)
		-- metrics [Judgment] JudgmentW2Command と同じ動き
		spr:zoomx(zx):zoomy(zy):addy(JudgmentYM())
		spr:linear(0.036):zoom(zx):addy(JudgmentYP())
		spr:sleep(0.434):diffusealpha(0)
	end;
	ShockLabelHideMessageCommand=function(self, params)
		if params == nil or params.pn ~= player then return end
		local spr = c and c.ShockLabel
		if spr then spr:finishtweening():diffusealpha(0):visible(false) end
	end;

	JudgmentMessageCommand=function(self, param)
		if param.Player ~= player then return end;
		if param.HoldNoteScore then return end;
		local tapScore = param.TapNoteScore
		if type(DDRSelectionTapScore) == "function" then tapScore = DDRSelectionTapScore(tapScore) end
		
		local iNumStates = c.Judgment:GetNumStates();
		local iFrame = TNSFrames[tapScore];
		
		if not iFrame then return end
		if iNumStates == 12 then
			iFrame = iFrame * 2;
			if not param.Early then
				iFrame = iFrame + 1;
			end
		end
		

		local fTapNoteOffset = param.TapNoteOffset;
		if param.HoldNoteScore then
			fTapNoteOffset = 1;
		else
			fTapNoteOffset = param.TapNoteOffset; 
		end
		
		if tapScore == 'TapNoteScore_Miss' then
			fTapNoteOffset = 1;
			bUseNegative = true;
		else
-- 			fTapNoteOffset = fTapNoteOffset;
			bUseNegative = false;
		end;
		
		if fTapNoteOffset ~= 1 then
			-- we're safe, you can push the values
			tTotalJudgments[#tTotalJudgments+1] = bUseNegative and fTapNoteOffset or math.abs( fTapNoteOffset );
		end
		
		self:playcommand("Reset");

		c.Judgment:visible( not bShowProtiming );
		c.Judgment:setstate( iFrame );
		JudgeCmds[tapScore](c.Judgment);
		
		c.ProtimingDisplay:visible( bShowProtiming );
		c.ProtimingDisplay:settextf("%i",math.abs(fTapNoteOffset * 1000));
		ProtimingCmds[tapScore](c.ProtimingDisplay);
		
		c.ProtimingAverage:visible( bShowProtiming );
		c.ProtimingAverage:settextf("%.2f%%",clamp(100 - MakeAverage( tTotalJudgments ) * 1000 ,0,100));
		AverageCmds['Pulse'](c.ProtimingAverage);
		
		c.TextDisplay:visible( bShowProtiming );
		TextCmds['Pulse'](c.TextDisplay);
		
		c.ProtimingGraphBG:visible( bShowProtiming );
		c.ProtimingGraphUnderlay:visible( bShowProtiming );
		c.ProtimingGraphWindowW3:visible( bShowProtiming );
		c.ProtimingGraphWindowW2:visible( bShowProtiming );
		c.ProtimingGraphWindowW1:visible( bShowProtiming );
		c.ProtimingGraphFill:visible( bShowProtiming );
		c.ProtimingGraphFill:finishtweening();
		c.ProtimingGraphFill:decelerate(1/60);
-- 		c.ProtimingGraphFill:zoomtowidth( clamp(fTapNoteOffset * 188,-188/2,188/2) );
		c.ProtimingGraphFill:zoomtowidth( clamp(
				scale(
				fTapNoteOffset,
				0,PREFSMAN:GetPreference("TimingWindowSecondsW3"),
				0,188/2),
			-188/2,188/2)
		);
		c.ProtimingGraphAverage:visible( bShowProtiming );
		c.ProtimingGraphAverage:zoomtowidth( clamp(
				scale(
				MakeAverage( tTotalJudgments ),
				0,PREFSMAN:GetPreference("TimingWindowSecondsW3"),
				0,188),
			0,188)
		);
-- 		c.ProtimingGraphAverage:zoomtowidth( clamp(MakeAverage( tTotalJudgments ) * 1880,0,188) );
		c.ProtimingGraphCenter:visible( bShowProtiming );
		(cmd(sleep,2;linear,0.5;diffusealpha,0))(c.ProtimingGraphBG);
		(cmd(sleep,2;linear,0.5;diffusealpha,0))(c.ProtimingGraphUnderlay);
		(cmd(sleep,2;linear,0.5;diffusealpha,0))(c.ProtimingGraphWindowW3);
		(cmd(sleep,2;linear,0.5;diffusealpha,0))(c.ProtimingGraphWindowW2);
		(cmd(sleep,2;linear,0.5;diffusealpha,0))(c.ProtimingGraphWindowW1);
		(cmd(sleep,2;linear,0.5;diffusealpha,0))(c.ProtimingGraphFill);
		(cmd(sleep,2;linear,0.5;diffusealpha,0))(c.ProtimingGraphAverage);
		(cmd(sleep,2;linear,0.5;diffusealpha,0))(c.ProtimingGraphCenter);
	end;

};


return t;
