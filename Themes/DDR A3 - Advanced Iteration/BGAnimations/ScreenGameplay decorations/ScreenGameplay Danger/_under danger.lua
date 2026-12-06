-- DDR SELECTION(段階 8。2026-09-17): 版の DANGER のうち underlay 層(背景動画の上・矢印の下)に置くもの。
-- ScreenGameplay underlay.lua から読まれる。版の DANGER が無い(A3 / SuperNOVA2)ときは空。
--   movie(Extreme)= 原典 ScreenGameplay underlay/default.lua: _danger.avi(→ danger.mp4)を全画面に、
--                   HealthState_Danger の間 diffuseblink(白 <-> 透明)を拍に同期(effectclock music、周期は既定 = 1 拍)。
--                   原典は SINGLE / VERSUS だけ(DOUBLE = OnePlayerTwoSides では出さない)。原典の 640x480 を画面いっぱいに伸ばす
--   inori(X2 / 2014)= 原典 NoteField board.lua: レーン幅 + 32(1280 基準)の赤い Quad を拍に同期して脈動(diffuseshift 0.8 <-> 0)、
--                   左右 1/32 をフェード、DANGER の出入りは linear 0.1
-- B-5(ライフ 0 の後は出さない)も A3 と同じに扱う。
local DSTYLE = (type(DDRSelectionDangerStyle) == "function") and DDRSelectionDangerStyle() or nil
--   center(1st)= 原典 _dangerbg/default.lua: warningbg.png(128x128)を全画面に敷き詰め、
--                 customtexturerect で繰り返し + texcoordvelocity(0.5,0) で横に流し、diffuseblink 0.517 秒。
--                 中央の danger!! は decorations 側。**両方出す**(2026-09-21 ユーザー指定)
if DSTYLE ~= "movie" and DSTYLE ~= "inori" and DSTYLE ~= "center" then return Def.ActorFrame{} end

local K = SCREEN_WIDTH / 1280
local FADE_IN_SEC = 0.1          -- inori: 出入り
local LANE_PAD_1280 = 32         -- inori: レーン幅に足す(1280 基準)
local MOVIE_PERIOD = nil         -- movie: nil = 原典どおり既定(1 拍)。数値なら effectperiod
-- center(1st): 敷き詰めの 1 枚の大きさ(テーマ座標 853x480 での px。原典は 128px)/ 流れる速さ / 点滅の周期
local TILE_PX     = 128
local TILE_SCROLL = 0.5
local TILE_BLINK  = 0.517

local function IsRisky(pn)
	local options = GAMESTATE:GetPlayerState(pn):GetPlayerOptionsArray("ModsLevel_Preferred")
	return options and table.search(options, '1Lives') and true or false
end

local function ColumnX(pn)
	local st = GAMESTATE:GetCurrentStyle():GetStepsType()
	if PREFSMAN:GetPreference('Center1Player') and GAMESTATE:GetNumPlayersEnabled() == 1 and GAMESTATE:GetNumSidesJoined() == 1 then
		return SCREEN_CENTER_X
	elseif st == 'StepsType_Dance_Double' or st == 'StepsType_Dance_Solo' then
		return SCREEN_CENTER_X
	end
	return (pn == PLAYER_1) and ScreenGameplay_P1X() or ScreenGameplay_P2X()
end

local t = Def.ActorFrame{}

-- ---- center(1st): 敷き詰めた警告背景 ----------------------------------------
if DSTYLE == "center" then
	local path = ""
	pcall(function() path = THEME:GetPathB("", "ScreenGameplay decorations/ScreenGameplay Danger/DDRSelection/1st/warningbg", true) end)
	if path == "" then
		Trace("[DDRSelection] DANGER(center)の警告背景が無いので敷きません")
		return t
	end
	local inDanger, failed = {}, {}
	Trace("[DDRSelection] DANGER は版の敷き詰め警告背景(center): " .. path)
	t[#t+1] = Def.ActorFrame{
		InitCommand=function(s) inDanger, failed = {}, {} end,
		CurrentSongChangedMessageCommand=function(s) inDanger, failed = {}, {} s:playcommand("Refresh") end,
		HealthStateChangedMessageCommand=function(s, param)
			if type(FloatingHealthParam) == "function" then param = FloatingHealthParam(param) end -- FLOATING: II 以上は DANGER を出さない
			local pn = param.PlayerNumber
			inDanger[pn] = (param.HealthState == "HealthState_Danger" and not IsRisky(pn) and not GAMESTATE:IsExtraStage2())
			s:playcommand("Refresh")
		end,
		LifeChangedMessageCommand=function(s, param)
			if not param or not param.Player or not param.LifeMeter then return end
			if param.LifeMeter:GetLife() <= 0 then failed[param.Player] = true s:playcommand("Refresh") end
		end,
		RefreshCommand=function(s) s:RunCommandsOnChildren(cmd(playcommand, DDRSelectionAllPlayersInDanger(inDanger, failed) and "Show" or "Hide")) end,
		Def.Sprite{
			Texture=path,
			InitCommand=function(s)
				s:FullScreen():visible(false)
				-- 原典は DISPLAY の実解像度で割っていたが、ここはテーマ座標で決める(どの解像度でも同じ見え方)
				s:customtexturerect(0, 0, SCREEN_WIDTH / TILE_PX, SCREEN_HEIGHT / TILE_PX)
				s:texcoordvelocity(TILE_SCROLL, 0)
			end,
			ShowCommand=function(s)
				s:visible(true):diffuseblink():effectperiod(TILE_BLINK):effectcolor1(1,1,1,1):effectcolor2(0,0,0,0)
			end,
			HideCommand=function(s) s:stopeffect():visible(false) end,
		};
	}
	return t
end

if DSTYLE == "movie" then
	local path = ""
	pcall(function() path = THEME:GetPathB("", "ScreenGameplay decorations/ScreenGameplay Danger/DDRSelection/Extreme/danger", true) end)
	if path == "" then
		Trace("[DDRSelection] DANGER(movie)の動画が無いので何も出しません")
		return t
	end
	local inDanger, failed = {}, {}
	Trace("[DDRSelection] DANGER は版の全画面動画(movie): " .. path)
	t[#t+1] = Def.ActorFrame{
		InitCommand=function(s)
			inDanger, failed = {}, {}
			-- 原典: DOUBLE(OnePlayerTwoSides / TwoPlayersSharedSides)では出さない
			local styleType = GAMESTATE:GetCurrentStyle():GetStyleType()
			local bDoubles = (styleType == 'StyleType_OnePlayerTwoSides' or styleType == 'StyleType_TwoPlayersSharedSides')
			s:visible(not bDoubles)
		end,
		CurrentSongChangedMessageCommand=function(s) inDanger, failed = {}, {} s:playcommand("Refresh") end,
		HealthStateChangedMessageCommand=function(s, param)
			if type(FloatingHealthParam) == "function" then param = FloatingHealthParam(param) end -- FLOATING: II 以上は DANGER を出さない
			local pn = param.PlayerNumber
			inDanger[pn] = (param.HealthState == "HealthState_Danger" and not IsRisky(pn) and not GAMESTATE:IsExtraStage2())
			s:playcommand("Refresh")
		end,
		LifeChangedMessageCommand=function(s, param)
			if not param or not param.Player or not param.LifeMeter then return end
			if param.LifeMeter:GetLife() <= 0 then failed[param.Player] = true s:playcommand("Refresh") end
		end,
		RefreshCommand=function(s) s:RunCommandsOnChildren(cmd(playcommand, DDRSelectionAllPlayersInDanger(inDanger, failed) and "Show" or "Hide")) end,
		LoadActor(path)..{
			InitCommand=function(s) s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y):zoomto(SCREEN_WIDTH, SCREEN_HEIGHT):visible(false) end,
			ShowCommand=function(s)
				s:visible(true):diffuseblink():effectcolor1(1,1,1,1):effectcolor2(0,0,0,0):effectclock("music")
				if MOVIE_PERIOD then s:effectperiod(MOVIE_PERIOD) end
			end,
			HideCommand=function(s) s:stopeffect():visible(false) end,
		};
	}
	return t
end

-- inori: プレイヤーごとのレーン幅の赤い覆い
Trace("[DDRSelection] DANGER は版のレーン覆い(inori)")
for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
	local failed = false
	t[#t+1] = Def.Quad{
		InitCommand=function(s)
			failed = false
			local width = SCREEN_WIDTH
			pcall(function() width = GAMESTATE:GetCurrentStyle():GetWidth(pn) end)
			s:x(ColumnX(pn)):y(SCREEN_CENTER_Y):zoomto(width + LANE_PAD_1280 * K, SCREEN_HEIGHT * 3)
			 :diffusealpha(0):diffuseshift():effectcolor1(1,0,0,0.8):effectcolor2(1,0,0,0):effectclock("music")
			 :fadeleft(1/32):faderight(1/32)
		end,
		CurrentSongChangedMessageCommand=function(s) failed = false end,
		LifeChangedMessageCommand=function(s, param)
			if not param or param.Player ~= pn or not param.LifeMeter then return end
			if param.LifeMeter:GetLife() <= 0 then failed = true s:stoptweening():linear(FADE_IN_SEC):diffusealpha(0) end
		end,
		HealthStateChangedMessageCommand=function(s, param)
			if type(FloatingHealthParam) == "function" then param = FloatingHealthParam(param) end -- FLOATING: II 以上は DANGER を出さない
			if param.PlayerNumber ~= pn then return end
			local on = (param.HealthState == "HealthState_Danger") and not failed and not IsRisky(pn) and not GAMESTATE:IsExtraStage2()
			s:stoptweening():linear(FADE_IN_SEC):diffusealpha(on and 1 or 0)
		end,
	}
end
return t
