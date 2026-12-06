-- DDR SELECTION [2013-] DDR 2013 / 2014 スキン(開く側)。原典 ScreenGameplay in/default.lua: ドアはステージ情報画面で既に開いている。
-- 2026-09-23 ユーザー指定: プレイ画面に変わった瞬間に背景(StageinBG)を消す。ジャケットだけ READY が出るまで残す
-- (decorations/default.lua の 2014 分岐が BeginReadyDelay() で縦に潰す)。
-- ステージ名はジャケットより手前に描くため、ここではなく decorations/default.lua(ジャケットの後ろ)で消す
local base = "_doors/DDRSelection/2014/"
local BG_OUT = 0.1       -- 背景が消える秒数(待ちなし)
local bg = THEME:GetPathG("", base .. "bg", true)
local t = Def.ActorFrame{}
if bg ~= "" then
	t[#t+1] = Def.Sprite{ Texture=bg, InitCommand=function(s) s:FullScreen() end,
		OnCommand=function(s) s:linear(BG_OUT):diffusealpha(0) end }
end
return t
