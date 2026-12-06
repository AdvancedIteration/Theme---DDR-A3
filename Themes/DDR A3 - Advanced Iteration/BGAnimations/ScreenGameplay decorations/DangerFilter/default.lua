local pn = ({...})[1]

-- DDR SELECTION(段階 8): 版の DANGER があるときは A3 の赤フィルターを出さない
if type(DDRSelectionDangerStyle) == "function" and DDRSelectionDangerStyle() ~= nil then
	return Def.ActorFrame{}
end

-- B-5: ライフが 0 になった後は DANGER の赤フィルターを出さない
local DANGER_HIDE_AFTER_FAIL = true
local playerFailed = false
-- フィルターがあるあいだは赤いレーンを出さない(重なると濃さが変わるため)。譜面の最後のステップで
-- フィルターが消えたら(ScreenFilterGone)入れ替わりで出す(2026-10-08)。
local DANGER_SWAP_SEC = 0.25   -- ScreenFilter の FILTER_OUT_SEC と同じ
local inDanger = false
local function FilterGone() return type(SCREEN_FILTER_GONE) == "table" and SCREEN_FILTER_GONE[pn] == true end

-- FAILED は曲単位ではなくプレイ単位で保持する。コースの曲替わりで解除しない。
-- メッセージの到着順に依存せず、集計側と FailHide の確定状態も参照する。
local function HasFailed()
	if not DANGER_HIDE_AFTER_FAIL then return false end
	if playerFailed then return true end
	if type(FAIL_HIDDEN) == "table" and FAIL_HIDDEN[pn] then
		playerFailed = true
	else
		local ok, failed = pcall(function()
			return STATSMAN:GetCurStageStats():GetPlayerStageStats(pn):GetFailed()
		end)
		if ok and failed then playerFailed = true end
	end
	return playerFailed
end

local function CanShow() return inDanger and not HasFailed() end

local filter
if GAMESTATE:GetCurrentStyle():GetStepsType() == 'StepsType_Dance_Double' then
	filter = "dance_danger_filter0000_filter_double.png"
else
	filter = "dance_danger_filter0000_filter.png"
end

local Position
if PREFSMAN:GetPreference('Center1Player') and GAMESTATE:GetNumPlayersEnabled() == 1 and GAMESTATE:GetNumSidesJoined() == 1 then 
	Position = _screen.cx
elseif GAMESTATE:GetCurrentStyle():GetStepsType() == 'StepsType_Dance_Double' then
	Position = _screen.cx
else
	Position = pn == PLAYER_1 and ScreenGameplay_P1X() or ScreenGameplay_P2X()
end

return Def.ActorFrame{
	InitCommand=function(s) s:x(Position); playerFailed = false; inDanger = false end,
	CurrentSongChangedMessageCommand=function(s)
		inDanger = false
		s:RunCommandsOnChildren(cmd(playcommand,"Hide"))
		Trace("[DangerFilter] song-change pn=" .. tostring(pn) .. " failed=" .. tostring(HasFailed()) .. " action=hide")
	end;
	FailHideHiddenMessageCommand=function(self, param)
		if not DANGER_HIDE_AFTER_FAIL or not param or param.Player ~= pn then return end
		playerFailed, inDanger = true, false
		self:RunCommandsOnChildren(cmd(playcommand,"Hide"))
	end;
	ScreenFilterGoneMessageCommand=function(self, param)
		if not param or param.Player ~= pn then return end
		if CanShow() then
			self:RunCommandsOnChildren(cmd(playcommand,"Swap"))
		else
			self:RunCommandsOnChildren(cmd(playcommand,"Hide"))
		end
		Trace("[DangerFilter] filter-gone pn=" .. tostring(pn) .. " failed=" .. tostring(HasFailed()) .. " danger=" .. tostring(inDanger) .. " action=" .. (CanShow() and "swap" or "hide"))
	end;
	LifeChangedMessageCommand=function(self, param)
		if not DANGER_HIDE_AFTER_FAIL then return end
		if not param or param.Player ~= pn or not param.LifeMeter then return end
		if param.LifeMeter:GetLife() <= 0 then
			playerFailed, inDanger = true, false
			self:RunCommandsOnChildren(cmd(playcommand,"Hide"))
		end
	end;
	HealthStateChangedMessageCommand=function(self, param)
			if type(FloatingHealthParam) == "function" then param = FloatingHealthParam(param) end -- FLOATING: II 以上は DANGER を出さない
		if param.PlayerNumber == pn then
			if HasFailed() then
				inDanger = false
				self:RunCommandsOnChildren(cmd(playcommand,"Hide"))
				return
			end
			local isEncore = GAMESTATE:IsExtraStage2()
			local isRisky = false
			local options = GAMESTATE:GetPlayerState(pn):GetPlayerOptionsArray("ModsLevel_Preferred")
			if options and table.search(options, '1Lives') then
				isRisky = true
			end
			inDanger = (param.HealthState == "HealthState_Danger" and not isEncore and not isRisky)
			if inDanger then
				self:RunCommandsOnChildren(cmd(playcommand,"Show"))
			else
				self:RunCommandsOnChildren(cmd(playcommand,"Hide"))
			end
		end
	end;
	LoadActor(THEME:GetPathB("ScreenGameplay", "decorations/ScreenGameplay Danger/" .. filter))..{
		InitCommand=function(s) s:zoom(0.667):y(_screen.cy):blend('BlendMode_Add'):diffusealpha(0) end,
		ShowCommand=function(s)
			if not CanShow() then s:stoptweening():diffusealpha(0) return end
			local filterLevel = FilterReadPref(pn)
			Trace("[DangerFilter] pn=" .. tostring(pn) .. " filterLevel=" .. tostring(filterLevel))
			if filterLevel == nil or filterLevel == "Off" or FilterGone() then
				s:diffusealpha(0.5)
			else
				s:diffusealpha(0.0)
			end
		end,
		SwapCommand=function(s)
			if not CanShow() then s:stoptweening():diffusealpha(0) return end
			s:stoptweening():linear(DANGER_SWAP_SEC):diffusealpha(0.5)
		end,
		HideCommand=function(s) s:stoptweening():diffusealpha(0) end,
	};
};
