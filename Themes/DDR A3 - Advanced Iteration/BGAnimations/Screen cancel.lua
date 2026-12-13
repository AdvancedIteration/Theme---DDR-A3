-- ScreenAttract uses its Cancel transition to advance to the title on Start.
-- That route is an entry confirmation, while menu/payment cancellation stays cancel.
local screen=Var("LoadingScreen")
local titleEntry={ScreenClear=true,ScreenWarning=true,ScreenCompany=true,ScreenLogo=true,ScreenHowToPlay=true,ScreenDemonstration=true,ScreenGameOver=true}
local optionsClose=type(screen)=="string" and screen:find("^ScreenPlayerOptions")~=nil
local cancelSound=optionsClose and THEME:GetPathS("","_silent") or titleEntry[screen] and THEME:GetPathS("Common","start") or THEME:GetPathS("_Screen","cancel")
return Def.ActorFrame {
	Def.Quad {
		InitCommand=cmd(Center;zoomto,SCREEN_WIDTH+1,SCREEN_HEIGHT);
		OnCommand=cmd(diffuse,color("0,0,0,0.5");sleep,0.15;diffusealpha,1;sleep,0.15);
	};
	LoadActor(cancelSound) .. {
		StartTransitioningCommand=function(s)
            if titleEntry[screen] then
                DDRSideSound.PlayEntryConfirm(screen)
            elseif screen=='ScreenSelectProfile' or screen=='ScreenSelectLanguage' then
                local sides=DDRSideSound.cancelSides or DDRSideSound.EntryPlayer(screen)
                DDRSideSound.cancelSides=nil
                DDRSideSound.Play('_Screen','Cancel',sides)
            else s:play() end
        end;
	};
};
