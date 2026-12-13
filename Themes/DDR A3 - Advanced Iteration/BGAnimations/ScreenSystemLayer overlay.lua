local function CreditsText()
	local text = LoadFont("_futura lt medium 24px") .. {
		InitCommand=cmd(zoom,0.43;x,SCREEN_CENTER_X;y,SCREEN_BOTTOM-7.3;strokecolor,color("0.3,0.3,0.3,1");playcommand,"Refresh");
		RefreshCommand=function(self)
		--Other coin modes
			if GAMESTATE:IsEventMode() then self:settext('EVENT MODE') return end
			if GAMESTATE:GetCoinMode()=='CoinMode_Free' then self:settext('FREE PLAY') return end
			if GAMESTATE:GetCoinMode()=='CoinMode_Home' then self:settext('HOME MODE') return end
		--Normal pay
			local coins=GAMESTATE:GetCoins()
			local coinsPerCredit=PREFSMAN:GetPreference('CoinsPerCredit')
			local credits=math.floor(coins/coinsPerCredit)
			local remainder=math.mod(coins,coinsPerCredit)
			local s='CREDIT:'
			if credits > 1 then
				s='CREDITS:'..credits
			elseif credits == 1 then
				s=s..credits
			else
				s=s..0
			end
			self:horizalign(center)
			self:settext(s)
		end;
		UpdateVisibleCommand=function(self)
			local screen = SCREENMAN:GetTopScreen();
			local bShow = true;
			if screen then
				local sClass = screen:GetName();
				bShow = THEME:GetMetric( sClass, "ShowCreditDisplay" );
			end;

			self:visible( bShow );
		end;
		CoinInsertedMessageCommand=cmd(stoptweening;playcommand,"Refresh");
		RefreshCreditTextMessageCommand=cmd(stoptweening;playcommand,"Refresh");
		PlayerJoinedMessageCommand=cmd(stoptweening;playcommand,"Refresh");
		ScreenChangedMessageCommand=cmd(stoptweening;playcommand,"Refresh");
	};
	return text;
end;

local function CoinsText()
	local text = LoadFont("_futura lt medium 24px") .. {
		InitCommand=cmd(x,SCREEN_CENTER_X;y,SCREEN_BOTTOM-10.5;strokecolor,color("0.3,0.3,0.3,1");horizalign,center;playcommand,"Refresh");
		RefreshCommand=function(self)
			local coins=GAMESTATE:GetCoins()
			local coinsPerCredit=PREFSMAN:GetPreference('CoinsPerCredit')
			local remainder=math.mod(coins,coinsPerCredit)
			local s='COIN(S):'
			if coinsPerCredit > 1 then
				s=s..remainder..'/'..coinsPerCredit
			else
				s=''
			end

			if GAMESTATE:GetCoinMode() == 'CoinMode_Pay' then
				self:visible(true);
			else
				self:visible(false);
			end

			self:settext(s)
		end;
		UpdateVisibleCommand=function(self)
			local screen = SCREENMAN:GetTopScreen();
			local bShow = true;
			if screen then
				local sClass = screen:GetName();
				bShow = THEME:GetMetric( sClass, "ShowCreditDisplay" );
			end;

			self:visible( bShow );
		end;
		CoinInsertedMessageCommand=cmd(stoptweening;playcommand,"Refresh");
		RefreshCreditTextMessageCommand=cmd(stoptweening;playcommand,"Refresh");
		PlayerJoinedMessageCommand=cmd(stoptweening;playcommand,"Refresh");
		ScreenChangedMessageCommand=cmd(stoptweening;playcommand,"Refresh");
	};
	return text;
end;

local function NetworkText()
	local text = LoadFont("_futura lt medium 24px") .. {
		InitCommand=function (self)
			self:name("NetworkStatus");
			self:settext("-----");
			self:x(SCREEN_CENTER_X-177);
			self:y(SCREEN_BOTTOM-7.3);
			self:horizalign(right);
			self:zoom(0.43);
			self:strokecolor(color("0.3,0.3,0.3,1"));
		end;
		RefreshCommand=function (self)
		self:playcommand("UpdateVisible");
		local netConnected = IsNetConnected();
		local loggedOnSMO = IsNetSMOnline();
			if netConnected then
				self:diffuse(color("#00FF00"));
				self:settext("ONLINE");
			else
				self:diffuse(color("#00FF00"));
				self:settext("ONLINE");
			end;
		end;
		UpdateVisibleCommand=function(self)
			local screen = SCREENMAN:GetTopScreen();
			local bShow = true;
			if screen then
				local sClass = screen:GetName();
				bShow = THEME:GetMetric( sClass, "ShowCreditDisplay" );
			end

			self:visible( bShow and GAMESTATE:GetCoinMode()~="CoinMode_Home" );
		end;
		CoinModeChangedMessageCommand=function(self)self:playcommand("Refresh")end,
		CoinInsertedMessageCommand=cmd(stoptweening;playcommand,"Refresh");
		RefreshCreditTextMessageCommand=cmd(stoptweening;playcommand,"Refresh");
		PlayerJoinedMessageCommand=cmd(stoptweening;playcommand,"Refresh");
		ScreenChangedMessageCommand=cmd(stoptweening;playcommand,"Refresh");
	};
	return text;
end;

local function Paseli()
	local textP1 = LoadFont("_futura lt medium 24px") .. {
	InitCommand=function(self)  
		self:settext("PASELI:******")
		self:x(_screen.cx-390);
		self:y(SCREEN_BOTTOM-7.3);
		self:zoom(0.43);
		self:strokecolor(color("0.3,0.3,0.3,1")) 
	end,
	};
	
	local textP2 = LoadFont("_futura lt medium 24px") .. {
	InitCommand=function(self)  
		self:settext("PASELI:******")
		self:x(_screen.cx+341);
		self:y(SCREEN_BOTTOM-7.3);
		self:zoom(0.43);
		self:strokecolor(color("0.3,0.3,0.3,1")) 
	end,
	};
	
	return Def.ActorFrame { textP1; textP2; };
end


local t = Def.ActorFrame {}

-- Return from SETTING to the menu that opened it, including after a subsection.
local lastScreen, settingsReturn
local settingsChildren = {
	ScreenGameSettingDetail = true,
	ScreenGameSettingSystem = true,
	ScreenGameSettingShortcut = true,
}
t[#t+1] = Def.Actor{
	ScreenChangedMessageCommand=function()
		local top = SCREENMAN:GetTopScreen()
		if not top then return end
		local name = top:GetName()
		if name == "ScreenGameSettingMenu" then
			if lastScreen == "ScreenOptionsService" then
				settingsReturn = lastScreen
			elseif lastScreen ~= name and not settingsChildren[lastScreen] then
				settingsReturn = "ScreenTitleMenu"
			end
			local destination = settingsReturn or "ScreenTitleMenu"
			top:SetPrevScreenName(destination)
			top:SetNextScreenName(destination)
		end
		lastScreen = name
	end,
};

-- 選曲系画面(選曲 / コース / 段位)の BGM の実体。画面をまたいで鳴らし続けるためにここに置く
-- (各画面は MESSAGEMAN:Broadcast("SelectBGM", ...) で頼むだけ)。→ BGAnimations/_SelectBGM.lua
t[#t+1] = LoadActor(THEME:GetPathB("", "_SelectBGM"))
t[#t+1] = LoadActor(THEME:GetPathB("", "_SelectPreview.lua")) -- 共通選曲の専用ActorSound試聴

-- リザルト系画面(リザルト / トータルリザルト)の BGM。
-- トータルには背景レイヤーが読み込まれないため、画面ごとの ActorSound では鳴らせない。
-- → BGAnimations/_ResultBGM.lua
t[#t+1] = LoadActor(THEME:GetPathB("", "_ResultBGM"))



-- フリーズアローを離してよい時間(全テーマ共通の設定)を、ゲームプレイ以外の画面に移ったら元に戻す。
-- 書き換えるのは ScreenGameplay decorations の HoldWindowApply。→ Scripts/07 HoldWindow.lua
t[#t+1] = Def.Actor{
	ScreenChangedMessageCommand=function(s)
		if type(HoldWindowRestore) ~= "function" then return end
		local top = SCREENMAN:GetTopScreen()
		local name = top and top:GetName() or ""
		if not string.find(name, "^ScreenGameplay") then HoldWindowRestore(name) end
	end,
};

-- Shared AllowW1 is overridden only during this theme's gameplay.
t[#t+1] = Def.Actor{
	ScreenChangedMessageCommand=function()
		local top = SCREENMAN:GetTopScreen()
		local name = top and top:GetName() or ""
		if name ~= "" and not name:match("^ScreenGameplay") then
			if type(StatsEngineFinalizePending) == "function" then StatsEngineFinalizePending(name) end
			if type(DDRScoreW1Restore) == "function" then DDRScoreW1Restore(name) end
		end
	end,
	OffCommand=function()
		if type(StatsEngineFinalizePending) == "function" then StatsEngineFinalizePending("system layer off", true) end
		if type(DDRScoreW1Restore) == "function" then DDRScoreW1Restore("system layer off") end
	end,
};

-- Restore SN2's temporary W5 timing for results, menus and the next non-SN2 stage.
t[#t+1] = Def.Actor{
	ScreenChangedMessageCommand=function()
		if type(DDRSelectionNoAlmostRestore) ~= "function" then return end
		local top = SCREENMAN:GetTopScreen()
		local name = top and top:GetName() or ""
		if name ~= "" and not name:match("^ScreenGameplay") then DDRSelectionNoAlmostRestore(name) end
	end,
	OffCommand=function()
		if type(DDRSelectionNoAlmostRestore) == "function" then DDRSelectionNoAlmostRestore("system layer off") end
	end,
};

t[#t+1]=Def.Actor{
    InitCommand=function(s)s:queuecommand("Recover")end,
    RecoverCommand=function()DDRBookkeeping.Recover()end,
    ScreenChangedMessageCommand=function()
        local top=SCREENMAN:GetTopScreen();local name=top and top:GetName()or ""
        if name~="" and not name:match("^ScreenGameplay")then DDRTiming.Restore(name)end
    end,
    OffCommand=function()DDRTiming.Restore("system layer off")end,
};
-- 保険(2026-10-02): 選曲画面の難易度パネルが握った入力(set_input_redirected)が解かれないまま
-- 画面を出ると、その人が以後どの画面でも操作不能になる。選曲画面の外の決まった画面に入ったら全員分を解く。
-- 自分で握る画面(GAME SETTING のダイアログ等)は入った後に握るので、ここで解いても影響しない。
local REDIRECT_RELEASE_SCREENS = {
	ScreenTitleMenu = true, ScreenTitleJoin = true, ScreenLogo = true, ScreenSelectLanguage = true,
	ScreenSelectProfile = true, ScreenSelectStyle = true, ScreenStageInformation = true,
	ScreenGameplay = true, ScreenEvaluationNormal = true, ScreenProfileSave = true,
}
t[#t+1] = Def.Actor{
	ScreenChangedMessageCommand=function(s)
		local top = SCREENMAN:GetTopScreen()
		local name = top and top:GetName() or ""
		if not REDIRECT_RELEASE_SCREENS[name] then return end
		for _, pn in ipairs({PLAYER_1, PLAYER_2}) do
			pcall(function() SCREENMAN:set_input_redirected(pn, false) end)
		end
	end,
};

-- ゲストだけのセッションで変えられた共通設定(表示タイミング / DanceStage)を、タイトル系の画面に戻ったら元に戻す。
-- → Scripts/07 Card.lua の GuestSharedRestore(次のセッションの開始とテーマ読み込みでも戻す)
local GUEST_SHARED_RESTORE_SCREENS = { ScreenTitleMenu = true, ScreenTitleJoin = true, ScreenLogo = true }
t[#t+1] = Def.Actor{
	ScreenChangedMessageCommand=function(s)
		if type(GuestSharedRestore) ~= "function" then return end
		local top = SCREENMAN:GetTopScreen()
		local name = top and top:GetName() or ""
		if GUEST_SHARED_RESTORE_SCREENS[name] then pcall(GuestSharedRestore, name) end
	end,
};

-- タイトル / デモ等でカードを受ける(→ Scripts/07 Card.lua)
t[#t+1] = LoadActor(THEME:GetPathB("", "_CardListener"))

-- Old native demos need this listener before their song/chart selection.
if type(DemoSingleGuardActor) == "function" then
    t[#t+1] = DemoSingleGuardActor()
else
    Trace("[DemoSingleCompat] ERROR: helper missing; full Theme reload required")
end

-- LEVEL CONVERT preparation lives across Company/title/language/service/editor screens.
-- This is the only calculation driver; the title overlay no longer owns a job.
t[#t+1] = LoadActor(THEME:GetPathB("", "_LevelConvertWorker"))

-- (F7 行移動テスト用の _ProfileRowProbe.lua は 2026-10-18 に撤去。退避/regist-test-20261018/)

-- Result popup inputs must be consumed before native evaluation MenuStart.
t[#t+1] = LoadActor(THEME:GetPathB("", "_LCYLInputGuard.lua"))

-- Block the F3 menu before native debug input; retain F7 assist and F8 status text.
t[#t+1] = LoadActor(THEME:GetPathB("", "_DebugMenuGuard.lua"))
t[#t+1] = LoadActor(THEME:GetPathB("", "_CoinModeRecovery.lua"))
t[#t+1] = DDRPayEntry()

-- オプション画面が閉じる途中の押下を捨てる(2026-10-30。閉じる処理と決定音が 2 重になっていた)
t[#t+1] = LoadActor(THEME:GetPathB("", "_OptionsCloseGuard.lua"))

-- 本番の新規登録中だけ、本体の管理画面・名前入力へ届く入力を先取りする(→ BGAnimations/_DDRRegister.lua)。
t[#t+1] = LoadActor(THEME:GetPathB("", "_B2LKeypadGateTest.lua"))
t[#t+1] = LoadActor(THEME:GetPathB("", "_B2LCardBridgeTest.lua"))
t[#t+1] = LoadActor(THEME:GetPathB("", "_DDRRegister.lua"), "guard")

-- 画面をまたいで残る覆い(GALAXY の Extra / Encore 進出のドアと白)。
-- Cover the screen content; the persistent credit strip is drawn after this cover.
-- リザルトの次に ScreenProfileSave が素で挟まるため、画面のレイヤーでは覆えない。
-- → BGAnimations/_ScreenCover.lua
t[#t+1] = LoadActor(THEME:GetPathB("", "_ScreenCover"))

-- Keep all status text above the cross-screen door/white cover, including title exit.
-- Order matters here: sibling actors render in insertion order.
t[#t+1] = Def.ActorFrame {
	Name = "PersistentCreditStrip",
	NetworkText();
	CreditsText();
	CoinsText();
	DDRPayFooter();
};

-- Native SM/ITG digits acquire their timer owner after construction.
t[#t+1] = Def.ActorFrame{
 Name="CompatTimerFontPump",
 InitCommand=function(s)
  local elapsed=0
  s:SetUpdateFunction(function(host,dt)
   elapsed=elapsed+dt
   if elapsed>=0.1 then elapsed=0;MenuTimerPumpFonts(host) end
  end)
 end,
}

-- Screen lockinput drops events before SystemLayer input callbacks as well.
-- Keep the transition itself, but allow the ingress guard to process join presses.
t[#t+1]=Def.ActorFrame{
    Name="TransitionStartJoinPump",
    InitCommand=function(s)
        Trace("[StartJoin] transition input pump installed")
        s:SetUpdateFunction(function()
            local top=SCREENMAN:GetTopScreen()
            if not top then return end
            local titleOutgoing=CardTitleOutgoing(top)
            if not top:IsTransitioning() and not titleOutgoing then return end
            local name=top:GetName()
            if not ((CARD_PRE_GAME_SCREENS and CARD_PRE_GAME_SCREENS[name]) or name=="ScreenSelectLanguage" or name=="ScreenSelectProfile") then return end
            if (GAMESTATE:GetNumSidesJoined()~=1 and not titleOutgoing) or CARD_LANGUAGE_CANCELLED then return end
            top:lockinput(0)
            if s.unlockedScreen~=top then
                s.unlockedScreen=top
                Trace("[StartJoin] transition input unlocked screen="..name)
            end
        end)
    end,
}
t[#t+1]=Def.ActorFrame{
    Name="OperatorF10",
    InitCommand=function(s)s:queuecommand("Bind")end,
    BindCommand=function(s)
        local screen=s:GetParent()
        while screen and screen:GetName()~="ScreenSystemLayer"do screen=screen:GetParent()end
        if not screen then return end
        s.operatorLayer=screen
        s.operatorInput=function(e)
            if not e or e.type~="InputEventType_FirstPress"or not e.DeviceInput or tostring(e.DeviceInput.button)~="DeviceButton_F10"then return false end
            local top=SCREENMAN:GetTopScreen();local name=top and top:GetName()or ""
            if not top or top:IsTransitioning()or not ((CARD_PRE_GAME_SCREENS and CARD_PRE_GAME_SCREENS[name])or name=="ScreenSelectLanguage"or name=="ScreenSelectProfile")then return false end
            GAMESTATE:Reset();SCREENMAN:SetNewScreen("ScreenOptionsService");return true
        end
        screen:AddInputCallback(s.operatorInput)
    end,
    OffCommand=function(s)if s.operatorLayer and s.operatorInput then pcall(function()s.operatorLayer:RemoveInputCallback(s.operatorInput)end)end end,
}
t[#t+1]=Def.ActorFrame{
 Name="OperatorBookkeepingInput",
 InitCommand=function(s)s:queuecommand("Bind")end,
 BindCommand=function(s)
  local layer=s:GetParent()
  while layer and layer:GetName()~="ScreenSystemLayer"do layer=layer:GetParent()end
  if not layer then return end
  s.layer=layer
  s.callback=function(event)
   local top=SCREENMAN:GetTopScreen()
   if not top or top:GetName()~="ScreenOptionsArcade"then return false end
   return DDROperator.BookkeepingInput(top,event)
  end
  layer:AddInputCallback(s.callback)
  Trace("[OperatorBookkeeping] SystemLayer input bound")
 end,
 OffCommand=function(s)if s.layer and s.callback then pcall(function()s.layer:RemoveInputCallback(s.callback)end)end end,
}
t[#t+1]=LoadActor(THEME:GetPathB("","_ManagerCacheLifecycle"))
t[#t+1]=DDRSideSound.Actor()
t[#t+1]=DDROperator.ExitLabelActor()
return t;
