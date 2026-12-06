-- DDR SELECTION(段階 8。2026-09-17): 版の DANGER があるときは A3 の縄 + DANGER 文字を出さない。
--   center(1st)= ここで中央の danger!! を点滅させる。movie(Extreme)/ inori(X2 / 2014)= ScreenGameplay underlay.lua 側(矢印の下)
local DSTYLE = (type(DDRSelectionDangerStyle) == "function") and DDRSelectionDangerStyle() or nil
if DSTYLE == "center" then
	-- 原典 DDR1st lbldngr.lua: danger.png(502x104)を (cx, cy+4) に 1 枚、diffuseblink 0.517 秒(白 <-> 透明)。参加者全員が DANGER のとき表示
	local path = ""
	pcall(function() path = THEME:GetPathB("", "ScreenGameplay decorations/ScreenGameplay Danger/DDRSelection/1st/danger", true) end)
	local inDanger, failed = {}, {}
	local function IsRisky(pn)
		local options = GAMESTATE:GetPlayerState(pn):GetPlayerOptionsArray("ModsLevel_Preferred")
		return options and table.search(options, '1Lives') and true or false
	end
	if path == "" then
		Trace("[DDRSelection] DANGER(center)の画像が無いので何も出しません")
		return Def.ActorFrame{}
	end
	Trace("[DDRSelection] DANGER は版の中央点滅(center)")
	return Def.ActorFrame{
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
		LoadActor(path)..{
			InitCommand=function(s) s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y + 4):visible(false) end,
			ShowCommand=function(s) s:visible(true):diffuseblink():effectperiod(0.517):effectcolor1(1,1,1,1):effectcolor2(0,0,0,0) end,
			HideCommand=function(s) s:stopeffect():visible(false) end,
		};
	}
elseif DSTYLE ~= nil then
	Trace("[DDRSelection] DANGER は版のもの(" .. DSTYLE .. ")。A3 の縄 / 文字は出しません")
	return Def.ActorFrame{}
end

local t = Def.ActorFrame{};
local Center1Player = Center1Player();
local NumPlayers = GAMESTATE:GetNumPlayersEnabled();
local NumSides = GAMESTATE:GetNumSidesJoined();
local st = GAMESTATE:GetCurrentStyle():GetStepsType();

local function GetPosition(pn)
	if st == "StepsType_Dance_Double" or st == "StepsType_Dance_Solo" or Center1Player then 
		return SCREEN_WIDTH/2;
	else
	local strPlayer = (NumPlayers == 1) and "OnePlayer" or "TwoPlayers";
	local strSide = (NumSides == 1) and "OneSide" or "TwoSides";
		return THEME:GetMetric("ScreenGameplay","Player".. ToEnumShortString(pn)..strPlayer..strSide.."X");
	end;
end;

--LoadFilters
for pn in ivalues(GAMESTATE:GetHumanPlayers()) do
	t[#t+1] = LoadActor("DangerAnim"..ToEnumShortString(pn))..{
		InitCommand=function(self)
			self:x(GetPosition(pn));
		end;
		ShowCommand=cmd(diffusealpha,1);
		HideCommand=cmd(diffusealpha,1);
	}
end

return t