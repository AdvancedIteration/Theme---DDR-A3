-- ============================================================
-- プレイスタイルのアナウンス(2026-09-14。本家の挙動に合わせた)
--
-- 本家: **カーソルを当てたときに発声。決定後は発声しない**(決定 SE だけ)。
-- 1 人なら「SELECT STYLE」->「SINGLE PLAY」と流れるように聞こえる。
--
-- IMPORTANT: **エンジンが鳴らしているのは決定のときだけ**(`ScreenSelectMaster::MenuStart`
-- の中で `"%s comment %s"` を組んで `PlayOnceFromDir`。exe 逆アセンブルで確定。
-- `ChangeSelection` にはアナウンサーの呼び出しが 1 つも無い)。つまり本家と真逆だった。
--
-- IMPORTANT: **エンジンの発声はテーマからは止められない**ので、
-- **音源のフォルダ名を変えて engine の検索を空振りさせた**:
--   Announcers/DDR A/ScreenSelectStyle comment {Single,Double,Versus}
--     -> Announcers/DDR A/style voice {Single,Double,Versus}    (中の mp3 はそのまま)
-- **元に戻したいときはフォルダ名を戻すだけ**(engine が決定時に鳴らす形へ復帰する)。
-- `ScreenSelectStyle intro` は触っていない(入場時の「SELECT STYLE」)。
--
-- IMPORTANT: 選択が変わったことを知る手段は **`GetSelectionIndex(pn)` の毎フレーム監視**
-- しかない(選択変更のメッセージは飛んでこない)。
-- ============================================================

local VOICE_ENABLE      = true
local VOICE_PREFIX      = "style voice "
-- metrics.ini [ScreenSelectStyle] ChoiceNames="Single,Versus,Double" と同じ並び(0 始まり)。
-- IMPORTANT: **あちらを触ったらここも直すこと。**
local VOICE_NAMES       = { [0] = "Single", [1] = "Versus", [2] = "Double" }
local VOICE_INTRO_DELAY = 1.5   -- 入場時。intro の「SELECT STYLE」に続けて鳴らす

-- CoinsChanged may arrive during settlement, including an automatic timeout fallback.
-- A queued Set must never reopen prompts after Off has started.
local paymentOpen = false
local styleExiting = false
local promptShown = {}
local function PromptsClosing()
    -- IsTransitioning also includes the incoming transition on OutFox 0.4.19.
    -- Only our Off command marks departure; incoming Set must still run.
    return styleExiting
end
-- A coin refresh changes availability; it is not a new screen entrance.
-- Keep the current animation running when the visible prompt is unchanged.
local function HidePrompt(actor)
    promptShown[actor] = nil
    actor:stoptweening():visible(false)
end
local function SetPlayerMessage(actor, pn)
    if PromptsClosing() or (not GAMESTATE:IsSideJoined(pn) and not DDRAdditionalLogin.CanInvite(pn)) then HidePrompt(actor); return end
    local other = pn == PLAYER_1 and PLAYER_2 or PLAYER_1
    local path
    if GAMESTATE:IsPlayerEnabled(pn) then
        path = "ScreenSelectStyle overlay/" .. Model() .. Language() .. (pn == PLAYER_1 and "1p_start" or "2p_start")
    -- Theme PAY joins also support PASELI with zero credits on either side.
    -- CanInvite already applies the registration and payment locks.
    elseif DDRAdditionalLogin.CanInvite(pn) and GAMESTATE:GetMasterPlayerNumber() == other then
        path = "ScreenSelectStyle overlay/" .. Model() .. Language() .. (pn == PLAYER_1 and "1p_join" or "2p_join")
    end
    if not path then HidePrompt(actor); return end
    if promptShown[actor] == path then return end
    local entering = promptShown[actor] == nil
    promptShown[actor] = path
    actor:stoptweening():visible(true):Load(THEME:GetPathB("", path))
    if entering then actor:diffusealpha(0):zoomy(0):sleep(0.5):linear(0.3) end
    actor:zoomy(0.67):diffusealpha(1)
end
local function SetPressButton(actor, pn)
    if paymentOpen then return end
    local show = not PromptsClosing() and GAMESTATE:IsPlayerEnabled(pn)
        and (GAMESTATE:GetCoinMode() == "CoinMode_Pay" or GAMESTATE:GetCoins() == GAMESTATE:GetCoinsNeededToJoin())
    if not show then HidePrompt(actor); return end
    if promptShown[actor] then return end
    promptShown[actor] = true
    actor:stoptweening():visible(true):zoom(0):rotationz(-720):linear(0.35):rotationz(720):diffusealpha(1):zoom(0.67):playcommand("Animate")
end
local t = Def.ActorFrame {
    InitCommand=function() styleExiting=false; paymentOpen=false; promptShown={} end,
    OnCommand=function() styleExiting=false; paymentOpen=false; promptShown={} end,
    ArcadePayOpenedMessageCommand=function() paymentOpen=true end,
    OffCommand=function() styleExiting=true end,
};

t[#t+1] = Def.ActorFrame {
	InitCommand=cmd(draworder,99);
	Name="Frames";
	LoadActor("frame")..{
	Name="P1 Frame";
		InitCommand=cmd(x,SCREEN_LEFT-1;y,SCREEN_BOTTOM-53;halign,1;zoomx,-0.67);
		OnCommand=function(self)
			if GAMESTATE:GetNumPlayersEnabled() == 0 then
				self:visible(false)
			else
				self:visible(true)
				self:diffusealpha(0):zoomy(0):linear(0.3):zoomy(0.67):diffusealpha(1)
			end;
		end;
		OffCommand=cmd(stoptweening;smooth,0.2;diffusealpha,0;);
		PlayerJoinedMessageCommand=function(self,param)
			if param.Player == PLAYER_1 then
				self:queuecommand("Off")
			end;
			if param.Player == PLAYER_2 then
				self:queuecommand("Off")
			end;
		end;
	};
	LoadActor("frame")..{
	Name="P2 Frame";
		InitCommand=cmd(x,SCREEN_RIGHT+1;y,SCREEN_BOTTOM-53;halign,1;zoomx,0.67);
		OnCommand=function(self)
			if GAMESTATE:GetNumPlayersEnabled() == 0 then
				self:visible(false)
			else
				self:diffusealpha(0):zoomy(0):linear(0.3):zoomy(0.67):diffusealpha(1)
			end;
		end;
		OffCommand=cmd(stoptweening;smooth,0.2;diffusealpha,0;);
		PlayerJoinedMessageCommand=function(self,param)
			if param.Player == PLAYER_1 then
				self:queuecommand("Off")
			end;
			if param.Player == PLAYER_2 then
				self:queuecommand("Off")
			end;
		end;
	};
};

t[#t+1] = Def.ActorFrame {
	InitCommand=cmd(draworder,99);
	Name="Badges";
	LoadActor("play_1p")..{
    Name="P1 Badge";
		InitCommand=cmd(visible,false;x,SCREEN_LEFT+69;y,SCREEN_BOTTOM-69;zoom,0.67);
		OnCommand=function(self)
			if GAMESTATE:GetNumPlayersEnabled() == 0 then
				self:visible(false)
			else
				self:visible(true)
				self:diffusealpha(0):rotationz(45):sleep(0.3):linear(0.3):rotationz(0):diffusealpha(1)
			end;
		end;
		OffCommand=cmd(stoptweening;smooth,0.2;diffusealpha,0;);
		PlayerJoinedMessageCommand=function(self)
			self:queuecommand("Off")
		end;
	};
	LoadActor("play_2p")..{
    Name="P2 Badge";
		InitCommand=cmd(visible,false;x,SCREEN_RIGHT-69;y,SCREEN_BOTTOM-69;zoom,0.67);
		OnCommand=function(self)
			if GAMESTATE:GetNumPlayersEnabled() == 0 then
				self:visible(false)
			else
				self:visible(true)
				self:diffusealpha(0):rotationz(45):sleep(0.3):linear(0.3):rotationz(0):diffusealpha(1)
			end;
		end;
		OffCommand=cmd(stoptweening;smooth,0.2;diffusealpha,0;);
		PlayerJoinedMessageCommand=function(self)
			self:queuecommand("Off")
		end;
	};
};

t[#t+1] = Def.ActorFrame{
	InitCommand=cmd(draworder,99);
	Def.Sprite{
    Name="P1 Messages";
		InitCommand=cmd(visible,false;x,SCREEN_LEFT+183;y,SCREEN_BOTTOM-54.5;zoom,0.67);
		OnCommand=function(self)
			if GAMESTATE:GetNumPlayersEnabled() == 0 then
				self:visible(false)
			else
				self:queuecommand("Set")
			end;
		end;
		SetCommand=function(self) SetPlayerMessage(self, PLAYER_1) end;
		OffCommand=cmd(stoptweening;smooth,0.2;diffusealpha,0);
		CoinsChangedMessageCommand=function(self)
			self:queuecommand("Set");
		end;
		PlayerJoinedMessageCommand=function(self)
			self:queuecommand("Off")
		end;
	};
	Def.Sprite{
	Name="P2 Messages";
		InitCommand=cmd(visible,false;x,SCREEN_RIGHT-189;y,SCREEN_BOTTOM-54.5;zoom,0.67);
		OnCommand=function(self)
			if GAMESTATE:GetNumPlayersEnabled() == 0 then
				self:visible(false)
			else
				self:queuecommand("Set")
			end;
		end;
		SetCommand=function(self) SetPlayerMessage(self, PLAYER_2) end;
		OffCommand=cmd(stoptweening;smooth,0.2;diffusealpha,0);
		CoinsChangedMessageCommand=function(self)
			self:queuecommand("Set");
		end;
		PlayerJoinedMessageCommand=function(self)
			self:queuecommand("Off")
		end;
	};
};

t[#t+1] = Def.ActorFrame{
	InitCommand=cmd(draworder,200;xy,SCREEN_CENTER_X,SCREEN_CENTER_Y+129.5;zoom,0.67);
	Def.ActorFrame{
		InitCommand=cmd(x,-263;diffusealpha,0);
		OnCommand=cmd(smooth,0.3;diffusealpha,1;);
		OffCommand=cmd(smooth,0.2;addx,50;diffusealpha,0;);			
		LoadActor("arrow_green") .. {
			MenuLeftP1MessageCommand=cmd(smooth,0.1;addx,-20;smooth,0.1;addx,20;);
			MenuLeftP2MessageCommand=cmd(smooth,0.1;addx,-20;smooth,0.1;addx,20;);
		};
		LoadActor("arrow_red") .. {
			OnCommand=cmd(diffusealpha,0;);
			MenuLeftP1MessageCommand=cmd(diffusealpha,1;smooth,0.1;addx,-20;smooth,0.1;addx,20;diffusealpha,0);
			MenuLeftP2MessageCommand=cmd(diffusealpha,1;smooth,0.1;addx,-20;smooth,0.1;addx,20;diffusealpha,0);
		};
	};
	Def.ActorFrame{
		InitCommand=cmd(x,263;zoomx,-0.5;zoomy,0.5;diffusealpha,0);
		OnCommand=cmd(smooth,0.3;zoomx,-1;zoomy,1;diffusealpha,1;);
		OffCommand=cmd(smooth,0.2;addx,50;diffusealpha,0;);	
		LoadActor("arrow_green") .. {
			MenuRightP1MessageCommand=cmd(smooth,0.1;addx,-20;smooth,0.1;addx,20;);
			MenuRightP2MessageCommand=cmd(smooth,0.1;addx,-20;smooth,0.1;addx,20;);
		};
		LoadActor("arrow_red") .. {
			OnCommand=cmd(diffusealpha,0);
			MenuRightP1MessageCommand=cmd(diffusealpha,1;smooth,0.1;addx,-20;smooth,0.1;addx,20;diffusealpha,0);
			MenuRightP2MessageCommand=cmd(diffusealpha,1;smooth,0.1;addx,-20;smooth,0.1;addx,20;diffusealpha,0);
		};
	};
};

t[#t+1] = LoadActor(Model().."button")..{
	Name = "PressStartP1";
	InitCommand=function(self)
		self:zoom(0)
		self:x(SCREEN_RIGHT-160):y(SCREEN_CENTER_Y+109.8)
		self:diffusealpha(0)
	end;
	OnCommand=function(self) self:queuecommand("Set") end;
	AnimateCommand=cmd(zoomy,0.67;linear,0.25;zoomx,0.67;linear,0.25;zoomx,0.72;queuecommand,"Animate");
	OffCommand=cmd(stoptweening;linear,0.25;zoomy,0;diffusealpha,0);
    ArcadePayOpenedMessageCommand=function(self)
        self:playcommand("Off")
    end;
	SetCommand=function(self) SetPressButton(self, PLAYER_1) end;
	CoinsChangedMessageCommand=function(self)
		self:queuecommand("Set");
	end;
	PlayerJoinedMessageCommand=function(self,param)
        if GAMESTATE:GetCoinMode() == "CoinMode_Pay" then self:queuecommand("Set"); return end
		if param.Player == PLAYER_1 then
			self:linear(0.15):zoomy(0)
		end;
	end;
};

t[#t+1] = LoadActor(Model().."button")..{
	Name = "PressStartP2";
	InitCommand=function(self)
		self:zoom(0)
		self:x(SCREEN_LEFT+160):y(SCREEN_CENTER_Y+109.8)
		self:diffusealpha(0)
	end;
	OnCommand=function(self) self:queuecommand("Set") end;
	AnimateCommand=cmd(zoomy,0.67;linear,0.25;zoomx,0.67;linear,0.25;zoomx,0.72;queuecommand,"Animate");
	OffCommand=cmd(stoptweening;linear,0.25;zoomy,0;diffusealpha,0);
    ArcadePayOpenedMessageCommand=function(self)
        self:playcommand("Off")
    end;
	SetCommand=function(self) SetPressButton(self, PLAYER_2) end;
	CoinsChangedMessageCommand=function(self)
		self:queuecommand("Set");
	end;
	PlayerJoinedMessageCommand=function(self,param)
        if GAMESTATE:GetCoinMode() == "CoinMode_Pay" then self:queuecommand("Set"); return end
		if param.Player == PLAYER_2 then
			self:linear(0.15):zoomy(0)
		end;
	end;
};

-- Additional joins are handled before native input by DDRAdditionalLogin.

-- プレイスタイルの発声(上の説明を参照)
-- IMPORTANT: 状態は**ファイルスコープの local** に置く(アクターに任意のフィールドを
-- 生やすのは当てにできない)。BGAnimation は使い回されるので **`InitCommand` で必ず戻す**。
local voiceLast, voiceArmed = nil, false

t[#t+1] = Def.ActorFrame{
	InitCommand=function(self)
		voiceLast, voiceArmed = nil, false
		self:sleep(VOICE_INTRO_DELAY):queuecommand("VoiceArm")
	end;
	VoiceArmCommand=function(self)
		voiceArmed = true
	end;
	OffCommand=function(self) voiceArmed = false end;
	OnCommand=function(self)
		self:SetUpdateFunction(function()
			if not VOICE_ENABLE or not voiceArmed then return end
			local ok, idx = pcall(function()
				local scr = SCREENMAN:GetTopScreen()
				if not scr or not scr.GetSelectionIndex then return nil end
				return scr:GetSelectionIndex(GAMESTATE:GetMasterPlayerNumber())
			end)
			if not ok then return end
			local name = idx and DDRAdditionalLogin.StyleName(idx) or nil
			if name == nil or name == voiceLast then return end
			voiceLast = name
			SOUND:PlayAnnouncer(VOICE_PREFIX .. name)
		end)
	end;
};

-- メニュータイマーの時間切れ(2026-09-24 ユーザー指定): 決定せずに 00 になったらタイトルへ。
-- エンジンに任せると ScreenSelectMaster が現在の選択で進んでしまうので、0 になる直前に pause して
-- (エンジンは SM_MenuTimer を出さない)Cancel() する。_Screen cancel は遷移の Screen cancel が鳴らす。
-- IMPORTANT: 決定で遷移が始まると MenuTimer::Stop が残りを 0 に書き換える(1 秒以上残っていれば)ので、
--   前のフレームから自然に減って EPS 以下になったときだけ動く。
local TIMEOUT_ENABLE = true
local TIMEOUT_EPS    = 0.1
t[#t+1] = Def.ActorFrame {
	Name = "StyleTimerWatch",
	InitCommand = function(self)
		local last, fired = nil, false
		self:SetUpdateFunction(function(s)
			if not TIMEOUT_ENABLE or fired then return end
			-- The payment panel owns its timer through the final hidden frame.
			if type(DDRPayStyleActive)=="function" and DDRPayStyleActive() then last=nil; return end
			local top = SCREENMAN:GetTopScreen()
			if not top or top:GetName() ~= "ScreenSelectStyle" then return end
			local timer = top:GetChild("Timer")
			if not timer then return end
			local ok, sec = pcall(function() return timer:GetSeconds() end)
			if not ok or type(sec) ~= "number" then return end
			local prev = last
			last = sec
			if sec > TIMEOUT_EPS or not prev or prev <= TIMEOUT_EPS or (prev - sec) > 0.5 then return end
			local trans = false
			pcall(function() trans = top:IsTransitioning() end)
			if trans then return end
			fired = true
			pcall(function() timer:pause() end)
			Trace("[StyleTimer] 時間切れ: タイトルへ戻ります")
			top:Cancel()
		end)
	end,
};

t[#t+1] = DDRPayStylePanel()

return t
