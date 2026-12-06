-- B-5: ライフが 0 になった後は DANGER を出さない(Legacy 準拠)
-- false にすると従来どおり(失敗後も DANGER が残る)
local DANGER_HIDE_AFTER_FAIL = true
local playerFailed = false

local filter
if GAMESTATE:GetCurrentStyle():GetStepsType() == 'StepsType_Dance_Double' then
	filter = "dance_danger_filter0000_filter_double.png"
else
	filter = "dance_danger_filter0000_filter.png"
end;

local StyleX
if GAMESTATE:GetCurrentStyle():GetStepsType() == 'StepsType_Dance_Double' then
	StyleX = 270
else	
	StyleX = 142
end;

return Def.ActorFrame{
	Def.ActorFrame{
		Name="Danger";
		Def.ActorFrame{
			Name="Danger";
			InitCommand=function(self) playerFailed = false end;
			CurrentSongChangedMessageCommand=function(self) playerFailed = false end;
			HealthStateChangedMessageCommand=function(self, param)
			if type(FloatingHealthParam) == "function" then param = FloatingHealthParam(param) end -- FLOATING: II 以上は DANGER を出さない
                if param.PlayerNumber == PLAYER_1 then
                    if DANGER_HIDE_AFTER_FAIL and playerFailed then
                        self:RunCommandsOnChildren(cmd(playcommand,"Hide"))
                        return
                    end
                    local isEncore = GAMESTATE:IsExtraStage2()
                    local isRisky = false
                    local options = GAMESTATE:GetPlayerState(PLAYER_1):GetPlayerOptionsArray("ModsLevel_Preferred")
                    if options and table.search(options, '1Lives') then
                        isRisky = true
                    end
                    if param.HealthState == "HealthState_Danger" and not isEncore and not isRisky then
                        self:RunCommandsOnChildren(cmd(playcommand,"Show"))
                    else
                        self:RunCommandsOnChildren(cmd(playcommand,"Hide"))
                    end
                end
            end;
			LifeChangedMessageCommand=function(self, param)
                if not DANGER_HIDE_AFTER_FAIL then return end
                if not param or param.Player ~= PLAYER_1 or not param.LifeMeter then return end
                if param.LifeMeter:GetLife() <= 0 then
                    playerFailed = true
                    self:RunCommandsOnChildren(cmd(playcommand,"Hide"))
                end
            end;
			--Left
			LoadActor("dance_danger0000_rope")..{
				InitCommand=function(s) s:x(-StyleX):y(_screen.cy):zoomx(0.6):zoomy(1):customtexturerect(0,0,1,2):texcoordvelocity(0,-0.5):diffusealpha(0) end,
				ShowCommand=function(s) s:diffusealpha(0.85) end,
				HideCommand=function(s) s:diffusealpha(0) end,
			};
			LoadActor("dance_danger0000_danger")..{
				InitCommand=function(s) s:x(-StyleX):y(_screen.cy+5):zoom(0.6):diffusealpha(0) end,
				ShowCommand=function(s) s:diffusealpha(1) end,
				HideCommand=function(s) s:diffusealpha(0) end,
			};
			LoadActor("dance_danger0000_danger")..{
				InitCommand=function(s) s:x(-StyleX):y(_screen.cy+5):zoom(0.6):diffusealpha(0):blend('BlendMode_Add'):heartbeat():effectmagnitude(1.1,1,0):effectperiod(0.7) end,
				ShowCommand=function(s) s:diffusealpha(0.4) end,
				HideCommand=function(s) s:diffusealpha(0) end,
			};
			--Right
			LoadActor("dance_danger0000_rope")..{
				InitCommand=function(s) s:x(StyleX):y(_screen.cy):zoomx(0.6):zoomy(1):customtexturerect(0,0,1,2):texcoordvelocity(0,-0.5):diffusealpha(0) end,
				ShowCommand=function(s) s:diffusealpha(0.85) end,
				HideCommand=function(s) s:diffusealpha(0) end,
			};
			LoadActor("dance_danger0000_danger")..{
				InitCommand=function(s) s:x(StyleX):y(_screen.cy+5):zoom(0.6):diffusealpha(0) end,
				ShowCommand=function(s) s:diffusealpha(1) end,
				HideCommand=function(s) s:diffusealpha(0) end,
			};
			LoadActor("dance_danger0000_danger")..{
				InitCommand=function(s) s:x(StyleX):y(_screen.cy+5):zoom(0.6):diffusealpha(0):blend('BlendMode_Add'):heartbeat():effectmagnitude(1.1,1,0):effectperiod(0.7) end,
				ShowCommand=function(s) s:diffusealpha(0.4) end,
				HideCommand=function(s) s:diffusealpha(0) end,
			};
		};
	};
};