-- DDR SELECTION [2006-2007] SuperNOVA スキンのドア(開く側)。元は DDR SELECTION/DDR SuperNOVA2/BGAnimations/door_open(0.198 秒で左右へ)。
-- 開く音は無い(Sounds/DDRSelection SuperNOVA2 DoorOpen.redir = _silent)。→ docs/ddr-selection.md「段階 4a」
local DOOR_ZOOM  = 0.667
local DOOR_SLIDE = 0.198

local SX = SCREEN_WIDTH / 640
local STAGE_ZOOM = 1.5          -- ステージ名画像(640 基準)の zoom(ステージ情報の StageDisplay と同じ = 親 0.667 x 1.5 x ... ≒ 画面で 1.0)
local base = "_doors/DDRSelection/SuperNOVA2/"
local function G(n) return THEME:GetPathG("", base .. n, true) end
local t = Def.ActorFrame{
	Def.Quad{
		InitCommand=function(s) s:FullScreen():diffuse(Color.Black):diffusealpha(1) end,
		OnCommand=function(s) s:linear(0.05):diffusealpha(0) end,
	};
	LoadActor(THEME:GetPathG("", base .. "left"))..{
		InitCommand=function(s) s:zoom(DOOR_ZOOM):xy(SCREEN_CENTER_X, SCREEN_CENTER_Y) end,
		OnCommand=function(s) s:linear(DOOR_SLIDE):x(SCREEN_CENTER_X - SCREEN_WIDTH) end,
	};
	LoadActor(THEME:GetPathG("", base .. "right"))..{
		InitCommand=function(s) s:zoom(DOOR_ZOOM):xy(SCREEN_CENTER_X, SCREEN_CENTER_Y) end,
		OnCommand=function(s) s:linear(DOOR_SLIDE):x(SCREEN_CENTER_X + SCREEN_WIDTH) end,
	};
}
-- 原典 ScreenStage out: 上下の帯は画面外へ、バナー枠と曲バナーは縦に閉じ、ステージ名はドアが開くのと同時に消える(2026-09-17 ユーザー指摘)
local top, bottom, banner = G("top"), G("bottom"), G("banner")
if top ~= "" then t[#t+1] = Def.Sprite{ Texture=top, InitCommand=function(s) s:zoomx(SX):xy(SCREEN_CENTER_X, 52) end, OnCommand=function(s) s:linear(DOOR_SLIDE):y(52 - 104) end } end
if bottom ~= "" then t[#t+1] = Def.Sprite{ Texture=bottom, InitCommand=function(s) s:zoomx(SX):xy(SCREEN_CENTER_X, 453) end, OnCommand=function(s) s:linear(DOOR_SLIDE):y(453 + 54) end } end
if banner ~= "" then
	t[#t+1] = Def.Sprite{ Texture=banner, InitCommand=function(s) s:zoomx(SX):xy(SCREEN_CENTER_X, 116) end, OnCommand=function(s) s:linear(0.099):zoomy(0) end }
	t[#t+1] = Def.Sprite{
		InitCommand=function(s)
			local song = GAMESTATE:GetCurrentSong()
			if song and song:HasBanner() then s:Load(song:GetBannerPath()):scaletoclipped(256 * SX, 80) else s:visible(false) end
			s:xy(SCREEN_CENTER_X, 110)
		end,
		OnCommand=function(s) s:linear(0.099):zoomy(0) end,
	}
end
if type(DDRSelectionStageImage) == "function" and type(DDRSelectionStageShort) == "function" then
	local ok, p = pcall(function() return DDRSelectionStageImage(DDRSelectionStageShort()) end)
	if ok and type(p) == "string" and p ~= "" then
		t[#t+1] = Def.Sprite{ Texture=p,
			InitCommand=function(s) s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y + 5 * 0.667):zoom(STAGE_ZOOM * 0.667) end,
			OnCommand=function(s) s:linear(DOOR_SLIDE):diffusealpha(0) end,
		}
	end
end
return t
