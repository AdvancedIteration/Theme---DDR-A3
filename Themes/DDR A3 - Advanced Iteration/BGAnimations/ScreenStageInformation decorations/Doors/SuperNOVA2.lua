-- DDR SELECTION [2006-2007] SuperNOVA スキンのドア(閉じる側)+ ステージ情報の飾り。元は DDR SELECTION/DDR SuperNOVA2/BGAnimations/Stage_In と door_close
-- (円形の機械のドアが左右から 0.198 秒で閉まる / 上下の白い帯が 0.396 秒後に 0.198 秒で入る / 曲バナーが枠の中に縦に開く / 左上にプレイスタイル)。
-- → docs/ddr-selection.md「段階 4a」。素材は Graphics/_doors/DDRSelection/SuperNOVA2/(4:3 原典。ドアは 16:9 化、帯は横に引き伸ばす)
-- タイミングは現テーマの Normal.lua に合わせて 0.6 秒待ってから閉じる。モデル(GOLD / WHITE)は見ない。
local DOOR_ZOOM  = 0.667
-- DDR SELECTION の導入ムービー(2026-09-20)。動画のぶんだけドアを後ろへずらす。
-- DOOR_WAIT はこのファイルの飾り(ステージ名 / バナー / 雷 / ロゴ / 効果音)全部の起点なので、ここ 1 行で追従する。
local INTRO = 0
if type(DDRSelectionIntroDelay) == "function" then
	local ok, d = pcall(DDRSelectionIntroDelay)
	if ok and type(d) == "number" then INTRO = d end
end
-- 2026-09-22(ユーザー指定): ドアが閉じ始めるのを 0.7 秒遅らせる(DDRSELECTION_DOOR_DELAY_ADD。音・ScoreDisplay・事前読み込みも同じ値を足す)
local DOOR_ADD = 0
if type(DDRSelectionDoorDelayAdd) == "function" then
	local ok, d = pcall(DDRSelectionDoorDelayAdd)
	if ok and type(d) == "number" then DOOR_ADD = d end
end
local DOOR_WAIT  = INTRO + 0.6 + DOOR_ADD
local DOOR_SLIDE = 0.198   -- 原典
local SX = SCREEN_WIDTH / 640      -- 4:3 の帯を横に引き伸ばす倍率
-- 2026-09-22(ユーザー指定): 雷 / 曲バナー / 上下の帯 / スタイルのアイコンは**ドアが閉じ切って DECO_AFTER 秒後に全部同時**に始める
--   (旧: 雷はドアが閉じた瞬間、帯は 0.396 秒後、バナーはさらに 0.099 秒後の原典どおり)
-- 2026-09-22(2 回目): ステージ名をドアが閉じ切って 1 秒後にしたので、飾りも同じ時刻へ(0.3 → 1.0)。
--   ステージ名の時刻は Scripts/07 DDRSelection.lua の DDRSELECTION_STAGE_MOTION.SuperNOVA2.delay。**片方だけ動かさないこと**
local DECO_AFTER = 1.0
local DECO_START = DOOR_WAIT + DOOR_SLIDE + DECO_AFTER
-- 2026-09-22(3 回目): バナー等が出そろった状態を 1 秒長く保つ(ユーザー指定)。
--   この画面は「子の tween が全部終わるまで」続く(WaitForChildrenBeforeTweeningOut)ので、何も描かない Actor を
--   「ステージ名のフェードイン(0.264 秒)が終わってから DECO_HOLD_EXTRA 秒」まで眠らせて画面を延ばす。
--   それまでの最長はステージ名のフェードイン(DECO_START + 0.264)だった
local DECO_HOLD_EXTRA = 1.0
local DECO_SLIDE = 0.198
local BANNER_W, BANNER_H = 256 * SX, 80   -- 曲バナー(原典 256x80 を scaletoclipped)
local BANNER_Y   = 110                     -- 原典 y 110(枠は 116)
local BANNER_OPEN = 0.099

local base = "_doors/DDRSelection/SuperNOVA2/"
local function G(n) return THEME:GetPathG("", base .. n, true) end
local function StyleIcon()
	local st = GAMESTATE:GetCurrentStyle()
	local name = st and string.lower(st:GetName()) or ""
	local both = GAMESTATE:IsHumanPlayer(PLAYER_1) and GAMESTATE:IsHumanPlayer(PLAYER_2)
	if both or name == "versus" then return "style versus" end
	local p2 = GAMESTATE:IsHumanPlayer(PLAYER_2) and not GAMESTATE:IsHumanPlayer(PLAYER_1)
	if name == "double" then return p2 and "style double2P" or "style double1P" end
	return p2 and "style single2P" or "style single1P"
end

local t = Def.ActorFrame{
	Def.ActorFrame{
		AnimOffCommand=cmd(diffusealpha,1;accelerate,0.4;diffusealpha,0);
		LoadActor(THEME:GetPathG("", base .. "left"))..{
			InitCommand=function(s) s:zoom(DOOR_ZOOM):xy(SCREEN_CENTER_X - SCREEN_WIDTH, SCREEN_CENTER_Y) end,
			OnCommand=function(s) s:sleep(DOOR_WAIT):linear(DOOR_SLIDE):x(SCREEN_CENTER_X) end,
		};
		LoadActor(THEME:GetPathG("", base .. "right"))..{
			InitCommand=function(s) s:zoom(DOOR_ZOOM):xy(SCREEN_CENTER_X + SCREEN_WIDTH, SCREEN_CENTER_Y) end,
			OnCommand=function(s) s:sleep(DOOR_WAIT):linear(DOOR_SLIDE):x(SCREEN_CENTER_X) end,
		};
	};
}
-- 雷(原典 rayo_ani.sprite: rayo 1x2 を 0.082 秒ごとに 2 コマ。中央)。ドアが閉まり切ってから出す。
-- このファイルは StageDisplay(ステージ名)より先に読まれる = ステージ名の**後ろ**に描かれる
local LIGHTNING_DELAY = 0.082
local light = G("lightning")
if light ~= "" then
	t[#t+1] = Def.Sprite{ Texture=light,
		InitCommand=function(s) s:zoomx(SX):xy(SCREEN_CENTER_X, SCREEN_CENTER_Y):SetAllStateDelays(LIGHTNING_DELAY):diffusealpha(0) end,
		OnCommand=function(s) s:sleep(DECO_START):diffusealpha(1) end,
	}
end
-- 上下の白い帯(原典 top_stage y 52 / bottom_stage y 453。画面の上下から滑り込む)
local top, bottom, banner = G("top"), G("bottom"), G("banner")
if top ~= "" and bottom ~= "" then
	t[#t+1] = Def.Sprite{ Texture=top,
		InitCommand=function(s) s:zoomx(SX):xy(SCREEN_CENTER_X, 52 - 104) end,
		OnCommand=function(s) s:sleep(DECO_START):linear(DECO_SLIDE):y(52) end,
	}
	t[#t+1] = Def.Sprite{ Texture=bottom,
		InitCommand=function(s) s:zoomx(SX):xy(SCREEN_CENTER_X, 453 + 54) end,
		OnCommand=function(s) s:sleep(DECO_START):linear(DECO_SLIDE):y(453) end,
	}
end
-- 曲バナーの枠 + 曲バナー(縦に開く)
if banner ~= "" then
	t[#t+1] = Def.Sprite{ Texture=banner,
		InitCommand=function(s) s:zoomx(SX):xy(SCREEN_CENTER_X, 116):zoomy(0) end,
		OnCommand=function(s) s:sleep(DECO_START):linear(BANNER_OPEN):zoomy(1) end,
	}
	t[#t+1] = Def.Sprite{
		InitCommand=function(s)
			local song = GAMESTATE:GetCurrentSong()
			if song and song:HasBanner() then
				s:Load(song:GetBannerPath()):scaletoclipped(BANNER_W, BANNER_H)
			else
				s:visible(false)
			end
			s:xy(SCREEN_CENTER_X, BANNER_Y):zoomy(0)
		end,
		OnCommand=function(s) s:sleep(DECO_START):linear(BANNER_OPEN):zoomy(1) end,
	}
end
-- プレイスタイルのアイコン(左上。上から滑り込む)
local icon = G(StyleIcon())
if icon ~= "" then
	t[#t+1] = Def.Sprite{ Texture=icon,
		InitCommand=function(s) s:xy(50 * SX, 35 - 104) end,
		OnCommand=function(s) s:sleep(DECO_START):linear(DECO_SLIDE):y(35) end,
	}
end
-- 画面を延ばすだけの Actor(上の DECO_HOLD_EXTRA)
t[#t+1] = Def.Actor{ OnCommand=function(s) s:sleep(DECO_START + math.max(DECO_SLIDE, 0.264) + DECO_HOLD_EXTRA) end }
return t
