-- DDR SELECTION [2013-] DDR 2013 / 2014 スキン(閉じる側)。原典 DDR-2014-Inori-master/BGAnimations/ScreenStageInformation in/default.lua(1280x720)を 0.667 倍。
-- 原典の時系列(t=0 がドアの動き始め。こちらは Normal.lua に合わせて 0.6 秒後):
--   0.00-0.25 上下のドア(2013Door01/02)が y ∓360 → 0 で閉じる / 0.25-2.05 閉じたまま / 2.05-2.50 ∓380 へ開く
--   0.25-0.50 ロゴ(DDR_logo_Doors)が出て 2.00-2.25 で消える(+ 0.30 に加算の一瞬の光)
--   1.00-1.50 背景(StageinBG)がフェードイン(ドアの下。以後ずっと。ゲームプレイの Doors/2014.lua が消す)
--   2.50-2.95 flashsongbanner が zoom 0.3 → 5 で広がって消える
--   ジャケット(1.9 秒)は decorations/default.lua の board 方式、ステージ名(3.2 秒)は StageDisplay.lua の 2014 分岐
local K = 0.667
-- E(2026-09-24 ユーザー指定): 導入ムービー中にドアの合わせ目が上下に見える件。
--   ドア画像(720 高)の不透明領域は top=y0..370 / bottom=355..720。init 位置 ∓360 だと合わせ目が画面端に 6.7px 出る。
--   init と open を ∓DOOR_HIDE(390。合わせ目が画面外へ 13px 余裕)にして、導入ムービー中は完全に隠す。
local DOOR_HIDE = 390
-- DDR SELECTION の導入ムービー(2026-09-20)。動画のぶんだけドアを後ろへずらす。
-- DOOR_WAIT はこのファイルの飾り(ステージ名 / バナー / 雷 / ロゴ / 効果音)全部の起点なので、ここ 1 行で追従する。
local INTRO = 0
if type(DDRSelectionIntroDelay) == "function" then
	local ok, d = pcall(DDRSelectionIntroDelay)
	if ok and type(d) == "number" then INTRO = d end
end
local DOOR_WAIT = INTRO + 0.6
-- 2026-09-23 ユーザー指定: 閉まり切ってから 0.5 秒でドアを開け、その後の画面を 2 秒に。時刻は Scripts の
-- DDRSELECTION_STAGEIN_TIMING["2014"](INTRO からの秒数)。無ければ原典の間(閉じたまま 1.80 秒)
local DOOR_CLOSE = 0.25        -- 閉じる秒数(原典)
local DOOR_OPEN  = 0.45        -- 開く秒数(原典)
local HOLD = 1.80              -- 閉じたままの秒数
local BG_AT, BG_IN = DOOR_WAIT + 1.0, 0.5        -- 背景のフェードイン(ドアの下)
local LOGO_AT, LOGO_IN, LOGO_HOLD, LOGO_OUT = DOOR_WAIT + 0.25, 0.25, 1.50, 0.25
local FLASH_AT = DOOR_WAIT + 2.5
local END_AT = nil             -- この画面が終わる時刻(背景はそこまで保つ)
do
	local T = (type(DDRSelectionStageInTiming) == "function") and DDRSelectionStageInTiming("2014") or nil
	if type(T) == "table" and T.closed and T.doorOpen then
		DOOR_WAIT = INTRO + T.closed - DOOR_CLOSE
		HOLD = T.doorOpen - T.closed
		-- 背景は閉じている間にフェードイン(開くときには出そろっている)
		--   (閉じている時間が短いときは開いていく間もフェードを続ける。背景はドアの下なので開きながら見えてくる)
		BG_AT, BG_IN = INTRO + T.closed, math.max(0.3, HOLD)
		-- ロゴは閉じている間だけ(開き始めるまでに消し切る)。短いときは出入りを半分ずつに
		LOGO_AT = INTRO + T.closed
		LOGO_IN = math.min(0.1, HOLD / 2); LOGO_OUT = LOGO_IN
		LOGO_HOLD = math.max(0, HOLD - LOGO_IN - LOGO_OUT)
		FLASH_AT = INTRO + (T.flash or (T.doorOpen + DOOR_OPEN))
		if T.open then END_AT = INTRO + T.open end
	end
end
local base = "_doors/DDRSelection/2014/"
local function G(n) return THEME:GetPathG("", base .. n, true) end
local bg, logo, flash = G("bg"), G("logo"), G("flash")
local t = Def.ActorFrame{}
if bg ~= "" then
	t[#t+1] = Def.Sprite{ Texture=bg, InitCommand=function(s) s:FullScreen():diffusealpha(0) end,
		OnCommand=function(s)
			s:sleep(BG_AT):linear(BG_IN):diffusealpha(1)
			if END_AT then s:sleep(math.max(0, END_AT - BG_AT - BG_IN)) else s:sleep(3.0) end
		end }
end
t[#t+1] = Def.ActorFrame{
	LoadActor(THEME:GetPathG("", base .. "left"))..{
		InitCommand=function(s) s:zoom(K):xy(SCREEN_CENTER_X, SCREEN_CENTER_Y - DOOR_HIDE * K) end,
		OnCommand=function(s) s:sleep(DOOR_WAIT):linear(DOOR_CLOSE):y(SCREEN_CENTER_Y):sleep(HOLD):linear(DOOR_OPEN):y(SCREEN_CENTER_Y - DOOR_HIDE * K) end,
	};
	LoadActor(THEME:GetPathG("", base .. "right"))..{
		InitCommand=function(s) s:zoom(K):xy(SCREEN_CENTER_X, SCREEN_CENTER_Y + DOOR_HIDE * K) end,
		OnCommand=function(s) s:sleep(DOOR_WAIT):linear(DOOR_CLOSE):y(SCREEN_CENTER_Y):sleep(HOLD):linear(DOOR_OPEN):y(SCREEN_CENTER_Y + DOOR_HIDE * K) end,
	};
}
if logo ~= "" then
	t[#t+1] = Def.Sprite{ Texture=logo, InitCommand=function(s) s:zoom(K):xy(SCREEN_CENTER_X, SCREEN_CENTER_Y):diffusealpha(0) end,
		OnCommand=function(s) s:sleep(LOGO_AT):linear(LOGO_IN):diffusealpha(1):sleep(LOGO_HOLD):linear(LOGO_OUT):diffusealpha(0) end }
	t[#t+1] = Def.Sprite{ Texture=logo, InitCommand=function(s) s:zoom(K):xy(SCREEN_CENTER_X, SCREEN_CENTER_Y):diffuse(color("1,1,1,0.5")):blend(Blend.Add):diffusealpha(0) end,
		OnCommand=function(s) s:sleep(LOGO_AT + 0.05):linear(0.05):diffusealpha(1):linear(0.05):diffusealpha(0) end }
end
if flash ~= "" then
	t[#t+1] = Def.Sprite{ Texture=flash, InitCommand=function(s) s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y):zoom(0.3 * K):diffusealpha(0) end,
		OnCommand=function(s) s:sleep(FLASH_AT):diffusealpha(0.5):linear(0.45):zoom(5 * K):diffusealpha(0) end }
end
return t
