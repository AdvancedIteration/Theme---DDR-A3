-- Card entry can bypass ScreenTitleMenu and its ResetGameState.
-- Do this after the native demonstration has released its Players, before
-- any real profile joins. The pending reader queue belongs to the theme.
if GAMESTATE:IsDemonstration() then
    local joined={}
    for _,pn in ipairs({PLAYER_1,PLAYER_2}) do
        if GAMESTATE:IsSideJoined(pn) then joined[#joined+1]=pn end
    end
    GAMESTATE:Reset()
    GAMESTATE:ApplyGameCommand("applydefaultoptions")
    GAMESTATE:ApplyGameCommand("playmode,regular")
    for _,pn in ipairs(joined) do
        if GAMESTATE:GetCoinMode()=="CoinMode_Pay" then DDRPayJoin(pn)
        else GAMESTATE:JoinPlayer(pn) end
    end
    Trace("[Login] demo cleared="..tostring(not GAMESTATE:IsDemonstration())
        .." reader="..tostring(CARD_PENDING and CARD_PENDING.readerSide))
end

local t = Def.ActorFrame{
LoadActor(THEME:GetPathB("","ModDate.lua"));
}




local xspacing = 40

-- 並びとカーソルの初期位置は**本体の言語**(Preferences.ini の Language)で決める(2026-09-24 ユーザー指定)。
--   日本語 … 英語 / 日本語(中央)/ 韓国語
--   韓国語 … 英語 / 韓国語(中央)/ 日本語
--   その他 … 日本語 / 英語(中央)/ 韓国語
-- 中央(2 番目)が母国語で、最初にカーソルが当たる。
local LANG_ORDER = {
    ja = { "en", "jp", "kor" },
    ko = { "en", "kor", "jp" },
}
local LANG_ORDER_OTHER = { "jp", "en", "kor" }
local CUR_DEFAULT = 2

local engLang = "ja"
pcall(function() engLang = THEME:GetCurLanguage() end)
local LangItems = LANG_ORDER[engLang] or LANG_ORDER_OTHER
local curIndex = CUR_DEFAULT

-- 画面上の文言画像(上 = lang_*、下 = <Model>english 等)
local TOP_IMAGE    = { en = "lang_en", jp = "lang_ja", kor = "lang_kor" }
local BOTTOM_IMAGE = { en = "english", jp = "japanese", kor = "korean" }

-- 言語選択の間に Start を押した側を参加させる(タイトルで決定しなかった側もログインできるように)。
-- アーケードの有料モードはクレジットが絡むので行わない。
local JOIN_ON_START = true
local function JoinIfNeeded(pn)
    if not JOIN_ON_START or not pn then return end
    local ok = pcall(function()
        if GAMESTATE:IsSideJoined(pn) then return end
        if GAMESTATE:GetCoinMode() == "CoinMode_Pay" then
            if DDRPayJoin(pn) then CardStartJoinSound(pn) end
            return
        end
        GAMESTATE:JoinPlayer(pn)
        if GAMESTATE:IsSideJoined(pn) then CardStartJoinSound(pn) end
    end)
    if not ok then Trace("[SelectLanguage] 参加に失敗しました") end
end

local function MakeRowItem(LangItems, idx)
    return Def.ActorFrame{
        Name="Item"..idx;
        BeginCommand=function(s) s:playcommand(idx == curIndex and "GainFocus" or "LoseFocus") end,
        MoveScrollerMessageCommand=function(s,p)
            SCREENMAN:SystemMessage(curIndex)
            if curIndex == idx then
				s:playcommand("GainFocus")
			else
				s:playcommand("LoseFocus")
            end
        end,
        Def.ActorFrame{
            Def.Sprite{
                Texture="back",
            };
            Def.Sprite{
                Texture="color",
                InitCommand=function(s) s:blend(Blend.Add) end,
                GainFocusCommand=function(s) s:finishtweening():diffusealpha(1):diffuseshift():effectcolor1(Alpha(Color.White,0.75))
                    :effectcolor2(Alpha(Color.White,0.5)):effectperiod(0.3)
                end,
                LoseFocusCommand=function(s) s:finishtweening():stopeffect():diffusealpha(0.5) end,
            };
            Def.Sprite{
                Texture="line",
                InitCommand=function(s) s:visible(false):zoomx(0.97):zoomy(0.9) end,
                GainFocusCommand=function(s) s:visible(true):queuecommand("Animate") end,
                AnimateCommand=function(s) s:finishtweening():linear(0.15):zoom(1):linear(0.15):zoomx(0.97):zoomy(0.9)
                    :linear(0.15):zoom(1):linear(0.15):zoomx(0.97):zoomy(0.9):sleep(2):queuecommand("Animate") end,
                LoseFocusCommand=function(s) s:stopeffect():visible(false) end,
            };
        };
        Def.Sprite{
            Texture=LangItems,
        };  
    };
end

local ItemList = {};
for i=1,#LangItems do
    ItemList[#ItemList+1] = MakeRowItem(LangItems[i],i)
end

-- 無操作のタイムアウト(秒)。過ぎたら本家と同じく現在の言語のまま次へ進む(2026-09-12。Legacy 由来)。
-- EVENT MODE では進まない。0 以下で無効
local LANGUAGE_TIMEOUT_SECONDS = 20
local leaving = false   -- Start / Back / タイムアウトのどれかで既に遷移を始めたら true(二重遷移防止)

local function input(event, param)
    if type(CardRouteTrace) == "function" then CardRouteTrace("language-input", event, "leaving=" .. tostring(leaving)) end
    if not event.PlayerNumber or not event.button then
        return false
    end

    if event.type ~= "InputEventType_Release" then
        local previousIndex = curIndex
        if  event.GameButton == "Start" then
            if leaving then
                if type(CardRouteTrace) == "function" then CardRouteTrace("language-start-ignored-leaving", event) end
                return false
            end
            leaving = true
            JoinIfNeeded(event.PlayerNumber)
            if type(CardRouteTrace) == "function" then CardRouteTrace("language-start-confirm", event) end
            SetUserPref("OptionRowLanguage",LangItems[curIndex])
            DDRSideSound.Play("Common","start",event.PlayerNumber)
            Language()
            SCREENMAN:GetTopScreen():StartTransitioningScreen("SM_GoToNextScreen")
        elseif event.GameButton == "Back" then
            if leaving then return false end
            leaving = true
            CARD_LANGUAGE_CANCELLED = true
            SOUND:StopMusic()
            SCREENMAN:GetTopScreen():StartTransitioningScreen("SM_GoToPrevScreen")
        elseif event.GameButton == "MenuRight" or event.GameButton == "MenuUp" then
            if not leaving and curIndex < #LangItems then
                curIndex = curIndex+1
                DDRSideSound.Play("ScreenTitleMenu","change",event.PlayerNumber)
            end
        elseif event.GameButton == "MenuLeft" or event.GameButton == "MenuDown" then
            if not leaving and curIndex > 1 then
                curIndex = curIndex-1
                DDRSideSound.Play("ScreenTitleMenu","change",event.PlayerNumber)
            end
        end
        if curIndex ~= previousIndex then MESSAGEMAN:Broadcast("MoveScroller") end
    end
    return false
end

-- タイムアウトの見張り。InitCommand で毎訪問リセット(BGAnimation の定義は使い回されるため)
t[#t+1] = Def.Actor{
    InitCommand=function(s)
        leaving = false
        CARD_LANGUAGE_CANCELLED = false
        curIndex = CUR_DEFAULT   -- BGAnimation は使い回されるので毎訪問戻す
        s:stoptweening()
        if LANGUAGE_TIMEOUT_SECONDS > 0 then s:sleep(LANGUAGE_TIMEOUT_SECONDS):queuecommand("Timeout") end
    end,
    TimeoutCommand=function(s)
        if leaving or GAMESTATE:IsEventMode() then return end
        leaving = true
        DDRSideSound.Play("Common","start")
        SCREENMAN:GetTopScreen():StartTransitioningScreen("SM_GoToNextScreen")
    end,
}

t[#t+1] = Def.ActorFrame{
    InitCommand=function(s) s:Center():queuecommand("Capture") end,
    CaptureCommand=function(s)
		SCREENMAN:GetTopScreen():AddInputCallback(input)
    end,
    Def.ActorFrame{
        OffCommand=function(s) s:linear(0.2):zoomy(0) end,
        Def.Sprite{
            Texture=Model().."base",
			InitCommand=function(s) s:zoom(0.667):x(0.7) end,
			OnCommand=function(s) s:zoomy(0):linear(0.2):zoomy(0.667) end,
        };
        Def.ActorScroller{
            InitCommand=function(s) s:zoom(0.67):y(-36) end,
            OffCommand=function(s) s:visible(false) end,
            SecondsPerItem=0;
            NumItemsToDraw=10;
            TransformFunction=function(s,ofc,itemIndex,numItems)
                s:x((ofc*280)-280);
            end,
            children=ItemList;
        };
    };
    Def.ActorFrame{
        Name="Top",
        InitCommand=function(s) s:x(1):y(-102):zoomx(0.67):zoomy(0) end,
        OnCommand=function(s) s:linear(0.2):zoomy(0.67) end,
        OffCommand=function(s) s:linear(0.2):zoomy(0) end,
        Def.Sprite{
            -- upper 画像は 452x97 に差し替えたので、この画面は改修前の 452x60(sortupper)を使う
            Texture=THEME:GetPathG("","ScreenSelectProfile/"..Model().."sortupper"),
        };
        Def.Sprite{
            BeginCommand=function(s) s:playcommand("MoveScroller") end,
            MoveScrollerMessageCommand=function(s)
                s:Load(THEME:GetPathB("ScreenSelectLanguage","decorations/"..TOP_IMAGE[LangItems[curIndex]]))
            end
        };
    };
    Def.ActorFrame{
        Name="Bottom",
        InitCommand=function(s) s:x(1):y(116):zoomx(0.67):zoomy(0) end,
        OnCommand=function(s) s:linear(0.2):zoomy(0.67) end,
        OffCommand=function(s) s:linear(0.2):zoomy(0) end,
        Def.Sprite{
            Texture=THEME:GetPathG("","ScreenSelectProfile/"..Model().."bottom"),
        };
        Def.Sprite{
            BeginCommand=function(s) s:playcommand("MoveScroller") end,
            MoveScrollerMessageCommand=function(s)
                s:Load(THEME:GetPathB("ScreenSelectLanguage","decorations/"..Model()..BOTTOM_IMAGE[LangItems[curIndex]]))
            end
        };
    };
}

t[#t+1] = Def.Actor{
    BeginCommand=function(self) self:queuecommand("ChoicesReady") end,
    ChoicesReadyCommand=function() MESSAGEMAN:Broadcast("CardLanguageChoicesReady") end,
}
return t;
