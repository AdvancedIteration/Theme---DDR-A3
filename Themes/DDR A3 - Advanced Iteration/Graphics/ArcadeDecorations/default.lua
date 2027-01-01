-- タイトル系の画面の表示(■ボタン / START / PASELI / e-amusement)は、ゲーム開始時に選んだ言語ではなく
-- 本体の言語(Save/Preferences.ini の Language)で出す(2026-09-30 ユーザー指定)。ja = 日本語 / ko = 韓国語 / それ以外 = 英語
local function DecoLang()
	local l = ""
	pcall(function() l = THEME:GetCurLanguage() or "" end)
	if l == "ja" then return "jp_" end
	if l == "ko" then return "kor_" end
	return "en_"
end

local lesson = ... == "lesson"
local t = Def.ActorFrame {};

-- タイトル系の下枠は共通。HOW TO PLAY は右下のスコアの上にPASELIを置く。
local FRAME_W, FRAME_H = 395, 59.5
local FRAME_Y  = _screen.cy + 200.7
local TEXT_Y   = _screen.cy + 199.7
local TEXT_ZOOM = 0.6 * 1.03

-- START / COIN の明滅色。**モデル別**(2026-09-14 に Legacy から移植)。
-- IMPORTANT: 現行は gold の色を直書きしていたので **WHITE モデルでも黄色**だった。
-- B-6(ネット連動)は見送ったが、これはネット判定と無関係なので単体で入れた。
local function EffectColor()
	if Model() == "blue_" then
		return "#b4ff01"
	end
	return "#ffea00"
end

t[#t+1] = Def.Sprite{
	Texture="icon",
	InitCommand=function(s) s:zoom(0.655):x(SCREEN_RIGHT-29.3):y(SCREEN_TOP+115) end,
};

t[#t+1] = Def.Sprite{
	Texture=DecoLang().."paseli",
	InitCommand=function(s)
		local homeTitle = IsTitleMenu() and GAMESTATE:GetCoinMode() == "CoinMode_Home"
		s:zoom(0.667):xy(_screen.cx+355,_screen.cy+(lesson and 154 or homeTitle and 135 or 201))
	end,
};
	
-- B-7(2026-09-14): **タイトルではこのフレームを出さない**(ユーザー指定)。
-- 横並びのボタン(Graphics/ScreenTitleMenu scroll/)と重なるため。Legacy も同じ手
-- (`diffusealpha(IsTitleMenu() and 0 or 1)`)。他の画面では従来どおり出す。
t[#t+1] = LoadActor(Model().."base")..{
	InitCommand=function(s)
		s:xy(_screen.cx,FRAME_Y):setsize(FRAME_W,FRAME_H)
		s:diffusealpha(IsTitleMenu() and 0 or 1)
	end,
};
	
-- ALT : 「■ボタンを押してください」と「e-amusement pass をかざしてください」を
-- 2.5 秒ごとに交互に出す(Legacy 準拠。2026-09-18 ユーザー指定)。
-- 出るのは **ボタンの並ばないタイトル**(デモ / HOW TO PLAY / KONAMI ロゴの一連で出る
-- ScreenLogo と ScreenTitleJoin)だけ。ScreenTitleMenu では元から出していない。
--
-- IMPORTANT: **`visible` で切り替えてはいけない**(2026-09-18 に実機で踏んだ)。
-- `visible` は待ち行列に積まれず**その場で効く**ので、
-- `visible(true):sleep(2.5):visible(false)` は 2 つとも即座に走って
-- 「最後の 1 つで固定」になる(START が出ず e-amusement 側が出っぱなしになった)。
-- 待ち行列に積まれるのは `diffusealpha` のようなトゥイーンの対象だけ。
-- IMPORTANT: ただし**子に `diffusealpha` を掛けても効かない**。
-- `diffuseshift` が毎フレーム effectcolor(アルファ込み)で上書きするため。
-- **アルファは親の ActorFrame に掛ける**(親の alpha は子に乗算伝播する → CLAUDE.md)。
-- IMPORTANT: Legacy はネット接続時だけ交互にしていたが、`IsNetConnected()` は
-- この環境では常に false なので **条件は外してある**(→ docs/legacy-diff.md B-6 ③)。
local ALT_SECONDS = 2.5

if not IsTitleMenu() then
	-- ---- 「■ボタンを押してください」側 ----
	local startGroup = Def.ActorFrame{
		InitCommand=function(s) s:queuecommand("Blink") end,
		BlinkCommand=function(s)
			s:diffusealpha(1):sleep(ALT_SECONDS):diffusealpha(0):sleep(ALT_SECONDS):queuecommand("Blink")
		end,
	};

	startGroup[#startGroup+1] = Def.Sprite{
		InitCommand=function(s) s:zoom(TEXT_ZOOM):xy(_screen.cx,TEXT_Y):queuecommand("Set") end,
		CoinInsertedMessageCommand=function(s) s:queuecommand("Set") end,
		SetCommand=function(s)
            s:visible(true)
			if GAMESTATE:GetCoinMode() == 'CoinMode_Free' then
				s:Load(THEME:GetPathG("","ArcadeDecorations/"..Model()..DecoLang().."start"))
				s:diffuseshift():effectcolor1(color("##ffffff")):effectcolor2(color(EffectColor())):effectperiod(2.5)
			elseif GAMESTATE:GetCoinMode() == "CoinMode_Home" then
				s:Load(THEME:GetPathG("","ArcadeDecorations/"..Model()..DecoLang().."start"))
				s:diffuseshift():effectcolor1(color("##ffffff")):effectcolor2(color(EffectColor())):effectperiod(2.5)
			else
				if GAMESTATE:EnoughCreditsToJoin() == true then
					s:Load(THEME:GetPathG("","ArcadeDecorations/"..Model()..DecoLang().."start"))
					s:diffuseshift():effectcolor1(color("##ffffff")):effectcolor2(color(EffectColor())):effectperiod(2.5)
				else
					s:visible(false)
					s:diffuseshift():effectcolor1(color("##ffffff")):effectcolor2(color(EffectColor())):effectperiod(2.5)
				end
			end
		end
	};

	if GetCurrentModel() == "Gold" then
		startGroup[#startGroup+1] = Def.Sprite{
			InitCommand=function(s) s:zoom(TEXT_ZOOM):xy(_screen.cx,TEXT_Y):queuecommand("Set") end,
			CoinInsertedMessageCommand=function(s) s:queuecommand("Set") end,
			SetCommand=function(s)
            s:visible(true)
				if GAMESTATE:GetCoinMode() == 'CoinMode_Free' then
					s:Load(THEME:GetPathG("","ArcadeDecorations/"..DecoLang().."button"))
				elseif GAMESTATE:GetCoinMode() == "CoinMode_Home" then
					s:Load(THEME:GetPathG("","ArcadeDecorations/"..DecoLang().."button"))
				else
					if GAMESTATE:EnoughCreditsToJoin() == true then
						s:Load(THEME:GetPathG("","ArcadeDecorations/"..DecoLang().."button"))
					end
				end
			end
		};
	end

    startGroup[#startGroup+1]=Def.BitmapText {
        Font=DecoLang()=="kor_" and "ArcadePay Korean text" or "ArcadePay Unified text",
        InitCommand=function(s) s:xy(_screen.cx,TEXT_Y):zoom(0.60):maxwidth(620):queuecommand("Set") end,
        CoinInsertedMessageCommand=function(s) s:queuecommand("Set") end,
        SetCommand=function(s)
            local words={jp_="コインを入れてください",kor_="코인을 넣어 주세요",en_="Insert Coin(s)."}
            s:settext(words[DecoLang()] or words.en_):visible(GAMESTATE:GetCoinMode()=="CoinMode_Pay" and not GAMESTATE:EnoughCreditsToJoin())
            s:diffuseshift():effectcolor1({1,1,1,1}):effectcolor2(color(EffectColor())):effectperiod(2.5)
        end,
    }
	t[#t+1] = startGroup

	-- ---- 「e-amusement pass をかざしてください」側(逆の位相)----
	-- 素材は Legacy から複製した <言語>_eamuse.png。zoomx は Legacy と同値。
	t[#t+1] = Def.ActorFrame{
		InitCommand=function(s) s:diffusealpha(0):queuecommand("Blink") end,
		BlinkCommand=function(s)
			s:diffusealpha(0):sleep(ALT_SECONDS):diffusealpha(1):sleep(ALT_SECONDS):queuecommand("Blink")
		end,
		(DecoLang()=="jp_" and LoadFont("Japanese/_dfghsgothic-w9 20px")..{
			InitCommand=function(s)
				s:xy(_screen.cx,TEXT_Y):zoom(0.667):maxwidth(540)
				s:settext("e-amusement pass を読み取り部分にあててください")
				s:diffuseshift():effectcolor1(color("##ffffff")):effectcolor2(color(EffectColor())):effectperiod(2.5)
			end,
		} or Def.Sprite{
			InitCommand=function(s)
				s:zoom(TEXT_ZOOM):zoomx(0.58 * 1.03):xy(_screen.cx,TEXT_Y)
				s:Load(THEME:GetPathG("","ArcadeDecorations/"..DecoLang().."eamuse"))
				s:diffuseshift():effectcolor1(color("##ffffff")):effectcolor2(color(EffectColor())):effectperiod(2.5)
			end,
		});
	};
end

return t;
