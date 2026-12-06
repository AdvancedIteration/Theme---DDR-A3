-- DDR SELECTION [2001-2002] DDRMAX - EXTREME スキンの「ドア」(閉じる側)。元は DDR SELECTION/DDRExtreme-main/BGAnimations/ScreenStageInformation decorations
-- (ドアは無く**黒画面**。ステージ名 `_stage N.png`(640x120)が cy+130 の 90px 下から 0.184 秒で上がってくる / 下線が横に開いて閉じる)。
-- → docs/ddr-selection.md「段階 5」。0.6 秒(Normal.lua の待ち)で黒に落とし、その後にステージ名。
-- DDR SELECTION の導入ムービー(2026-09-20)。動画のぶんだけドアを後ろへずらす。
-- DOOR_WAIT はこのファイルの飾り(ステージ名 / バナー / 雷 / ロゴ / 効果音)全部の起点なので、ここ 1 行で追従する。
local INTRO = 0
if type(DDRSelectionIntroDelay) == "function" then
	local ok, d = pcall(DDRSelectionIntroDelay)
	if ok and type(d) == "number" then INTRO = d end
end
local DOOR_WAIT   = INTRO + 0.6
local BLACK_IN    = 0.15
-- 2026-09-24 ユーザー指定: ステージ名(と下線)を 0.5 秒遅らせる。発声は Scripts/07 DDRSelection.lua の
--   DDRSELECTION_ANNOUNCE_AT.Extreme、事前読み込みは in.lua の IN_PREP_ADD.Extreme を同じだけずらしてある(3 か所そろえること)
local STAGE_DELAY = 0.5
-- 2026-09-17 実機: 原典の cy+130 では下に寄りすぎる → 画面中央で止まるように(STAGE_Y = 着地点)
local STAGE_Y     = SCREEN_CENTER_Y
local STAGE_RISE  = 90
local STAGE_SEC   = 0.184
local UNDERLINE_Y = SCREEN_CENTER_Y + 160   -- 原典 _underline(640x200)は cy+160
local BOARD_Y     = SCREEN_CENTER_Y + 130   -- 原典: 上がってくる途中を隠す黒板(640x128)は cy+130
-- 下線の開閉(2026-09-22 ユーザー指定「一度止まる。スムーズに」)。原典は linear 0.083 / 保持 0.15 / linear 0.083。
-- 開くときは減速・閉じるときは加速で、途中で止まって見えないようにする。
-- IMPORTANT: 止まって見えた主因は**次の画面の事前読み込み(主スレッドが約 4 秒止まる)がこの開閉に重なっていた**こと。
--   in.lua の IN_PREP_AFTER_INTRO(Extreme は上乗せあり)で、開閉が終わってから読み込ませている。
local UL_IN   = 0.16
local UL_HOLD = 0.10
local UL_OUT  = 0.16

local base = "_doors/DDRSelection/Extreme/"
local function G(n) return THEME:GetPathG("", base .. n, true) end
local t = Def.ActorFrame{
	Def.ActorFrame{
		AnimOffCommand=cmd(diffusealpha,1;accelerate,0.4;diffusealpha,0);
		Def.Quad{
			InitCommand=function(s) s:FullScreen():diffuse(Color.Black):diffusealpha(0) end,
			OnCommand=function(s) s:sleep(DOOR_WAIT):linear(BLACK_IN):diffusealpha(1) end,
		};
	};
}
-- ステージ名(版の画像。StageDisplay の selection 分岐は Extreme では何も出さない = motion "none")
if type(DDRSelectionStageImage) == "function" and type(DDRSelectionStageShort) == "function" then
	local ok, p = pcall(function() return DDRSelectionStageImage(DDRSelectionStageShort()) end)
	if ok and type(p) == "string" and p ~= "" then
		t[#t+1] = Def.Sprite{ Texture=p,
			InitCommand=function(s) s:xy(SCREEN_CENTER_X, STAGE_Y + STAGE_RISE):diffusealpha(0) end,
			OnCommand=function(s) s:sleep(DOOR_WAIT + BLACK_IN + 0.1 + STAGE_DELAY):diffusealpha(1):decelerate(STAGE_SEC):addy(-STAGE_RISE) end,
		}
		-- ステージ名の下を黒で隠す(原典: 上がってくる途中を隠す板)
		t[#t+1] = Def.Quad{
			InitCommand=function(s) s:xy(SCREEN_CENTER_X, BOARD_Y):zoomto(SCREEN_WIDTH, 128):diffuse(Color.Black):diffusealpha(0) end,
			OnCommand=function(s) s:sleep(DOOR_WAIT + BLACK_IN):diffusealpha(1) end,
		}
	end
end
local ul = G("underline")
if ul ~= "" then
	t[#t+1] = Def.Sprite{ Texture=ul,
		InitCommand=function(s) s:xy(SCREEN_CENTER_X, UNDERLINE_Y):zoomx(0):diffusealpha(0) end,
		OnCommand=function(s) s:sleep(DOOR_WAIT + BLACK_IN + STAGE_DELAY):diffusealpha(1):decelerate(UL_IN):zoomx(1):sleep(UL_HOLD):accelerate(UL_OUT):zoomx(0) end,
	}
end
return t
