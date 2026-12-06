-- リザルト右下の「測定結果」のページ(適正レベル測定。→ Scripts/07 LCYL.lua)。
-- 本家(検証/LCYL の画面): 明るい枠の中に足あと 6 個、下に黒い帯で「適正レベル  5」(6 段階すべてで 6↑)。
-- 足あとは 1 段階目から続けて合格した数だけ点灯する(= 適正レベル)。画像は Tools_lcylart.py で生成。
-- 2026-09-25: 枠の上下の帯は BASE.png(rival / kcal / data と同じ作りで橙。ユーザー指定)。
-- 2026-09-25: 窓(LCYLPopup)を出す回は、最初は足あと消灯・値「ー」。窓の足あとと**同じ時刻**に 1 つずつ点く
--   (LCYLPopup が LCYLFoot { Player, Index } を送る)。値は窓の数字と同時(LCYLLevel { Player })。
--   窓を途中で閉じた回は、窓の終わりの LCYLReveal { Player } で残りをまとめて出す。
local pn = ...
local res = (type(LCYL_RESULT) == "table") and LCYL_RESULT[pn] or nil

-- 調整値
local FOOT_N, FOOT_Y, FOOT_GAP, FOOT_ZOOM = 6, -18, 62, 0.62
local BAR_Y, BAR_W, BAR_H = 62, 458, 38          -- 2026-09-25: 4px 細く(42 -> 38)
local TEXT_FONT = "_helveticaneuelt w1g 75 bd 24px"
local LABEL_X, VALUE_X, TEXT_ZOOM = -70, 110, 1.15
local LABEL = { jp_ = "適正レベル", en_ = "Your Level:", kor_ = "적정 레벨" }
local HIDDEN_TEXT = { jp_ = "ー", en_ = "-", kor_ = "ー" }   -- 窓が閉じるまでの値
local REVEAL_FADE = 0.2                           -- 窓を途中で閉じたとき、残りの足あとと値を出す速さ
local LIGHT_FROM, LIGHT_SEC = 1.4, 0.12           -- 窓と同時に点くときの動き(窓の足あとと同じ)

local lit = res and (res.lit or res.level) or 0
local valueText = "-"
if res then valueText = tostring(res.level) .. (res.over and "↑" or "") end
local hidden = (type(LCYLPopupWanted) == "function") and LCYLPopupWanted(pn) or false

local t = Def.ActorFrame{}
-- 枠の上下の橙の帯(458x256。中心が原点)
t[#t+1] = Def.Sprite{ Texture = "BASE.png" }
for i = 1, FOOT_N do
	local x = (i - (FOOT_N + 1) / 2) * FOOT_GAP
	t[#t+1] = Def.Sprite{
		Texture = "foot_off.png",
		InitCommand=function(s) s:xy(x, FOOT_Y):zoom(FOOT_ZOOM) end,
	}
	if i <= lit then
		local shown = not hidden
		t[#t+1] = Def.Sprite{
			Texture = "foot_on.png",
			InitCommand=function(s) shown = not hidden; s:xy(x, FOOT_Y):zoom(FOOT_ZOOM):diffusealpha(hidden and 0 or 1) end,
			LCYLFootMessageCommand=function(s, p)
				if shown or not p or p.Player ~= pn or p.Index ~= i then return end
				shown = true
				s:stoptweening():zoom(FOOT_ZOOM * LIGHT_FROM):diffusealpha(0):decelerate(LIGHT_SEC):zoom(FOOT_ZOOM):diffusealpha(1)
			end,
			LCYLRevealMessageCommand=function(s, p)
				if shown or not p or p.Player ~= pn then return end
				shown = true
				s:stoptweening():zoom(FOOT_ZOOM):diffusealpha(0):linear(REVEAL_FADE):diffusealpha(1)
			end,
		}
	end
end
t[#t+1] = Def.Quad{
	InitCommand=function(s) s:y(BAR_Y):zoomto(BAR_W, BAR_H):diffuse(color("#000000")) end,
}
t[#t+1] = Def.BitmapText{
	Font = TEXT_FONT,
	Text = LABEL[Language()] or LABEL.en_,
	InitCommand=function(s) s:xy(LABEL_X, BAR_Y):zoom(TEXT_ZOOM):diffuse(color("#FFFFFF")) end,
}
t[#t+1] = Def.BitmapText{
	Font = TEXT_FONT,
	Text = hidden and (HIDDEN_TEXT[Language()] or "-") or valueText,
	InitCommand=function(s) s:xy(VALUE_X, BAR_Y):zoom(TEXT_ZOOM * 1.2):diffuse(color("#FFFFFF")) end,
	LCYLLevelMessageCommand=function(s, p)
		if not p or p.Player ~= pn or s:GetText() == valueText then return end
		s:stoptweening():settext(valueText):diffusealpha(0):linear(REVEAL_FADE):diffusealpha(1)
	end,
	LCYLRevealMessageCommand=function(s, p)
		if not p or p.Player ~= pn or s:GetText() == valueText then return end
		s:stoptweening():settext(valueText):diffusealpha(0):linear(REVEAL_FADE):diffusealpha(1)
	end,
}
return t
