-- ゲームプレイを抜けるとき(Back / LCYL の ■ / ゲストの HOW TO PLAY)。
-- ゲストの HOW TO PLAY(Scripts/07 GuestHowToPlay.lua)だけは本家どおり:
--   ドアが閉じて「ENJOY DDR」→ 選曲画面の入場(ScreenSelectMusic in.lua の _doors open)でドアが開く。
--   中止の音は鳴らさない。最後まで遊んだ回は余韻(GUEST_HOWTOPLAY_END_WAIT)を置いてから閉じる。
-- それ以外は共通の Screen cancel.lua と同じ。
-- IMPORTANT: 遷移は画面の読み込み時に作られ OnCommand もそこで走る。演出は StartTransitioningMessage 起点
local htp = type(GuestHowToPlayArmed) == "function" and GuestHowToPlayArmed()
local prelude = ... == 'natural-preclose'
if not htp then
	return LoadActor(THEME:GetPathB("Screen", "cancel"))
end
local DOOR_AT   = (GUEST_HOWTOPLAY_DOOR_CLOSE_SECONDS or 0.4)-0.1
local NAME_AT   = 0.45   -- ENJOY DDR が出る時刻(ドアが閉じ切った頃。DOOR_AT + 0.1 + 少し)
local NAME_LEN  = 1.64   -- ステージ名の動きの長さ(弾んで保って潰れるまで。StageDisplay.lua の normal)
local AFTER     = 0.2    -- 消えてから選曲画面へ移るまで
local function Wait()
	return (type(GUEST_HTP) == "table" and GUEST_HTP.ended) and (GUEST_HTP.endWait or GUEST_HOWTOPLAY_END_WAIT or 1.0) or 0
end
local M = GetCurrentModel()
local t = Def.ActorFrame{
	Def.Actor{
		StartTransitioningMessageCommand=function(s)
			s:sleep(Wait() + DOOR_AT - 0.3):queuecommand("Snd"):sleep(0.3 + (NAME_AT - DOOR_AT) + NAME_LEN + AFTER)
		end,
		SndCommand=function(s) SOUND:PlayOnce(THEME:GetPathS("","DoorClose")) end,
	},
-- 黒い背景 → ドア → 文字 の順に重ねる(_doors close.lua と同じ)
	LoadActor(THEME:GetPathG("","_doors/background_black"))..{
		InitCommand=function(s) s:FullScreen():diffusealpha(0) end,
		StartTransitioningMessageCommand=function(s) s:sleep(Wait() + DOOR_AT + 0.05):linear(0.1):diffusealpha(1) end,
	},
	-- ドアの中央の背景(_doors close.lua と同じ。2026-09-30: 無くて真っ暗だった)
	Def.Sprite{
		Texture=BackgroundInit(),
		InitCommand=function(s) s:FullScreen():SetAllStateDelays(0.042):diffusealpha(0) end,
		StartTransitioningMessageCommand=function(s) s:sleep(Wait() + DOOR_AT + 0.3):linear(0.1):diffusealpha(1) end,
	},
	Def.Quad{
		InitCommand=function(s) s:FullScreen():diffuse(Color.Black):diffusealpha(0) end,
		StartTransitioningMessageCommand=function(s) s:sleep(Wait() + DOOR_AT + 0.3):linear(0.1):diffusealpha(0.2) end,
	},
	Def.Sprite{
		Texture=THEME:GetPathG("","_doors/lines"),
		InitCommand=function(s) s:FullScreen():blend("BlendMode_Add"):diffusealpha(0) end,
		StartTransitioningMessageCommand=function(s) s:sleep(Wait() + DOOR_AT + 0.3):linear(0.1):diffusealpha(0.14) end,
	},
	LoadActor(THEME:GetPathG("","_doors/squares"))..{
		InitCommand=function(s) s:FullScreen():blend("BlendMode_Add"):diffusealpha(0) end,
		StartTransitioningMessageCommand=function(s) s:sleep(Wait() + DOOR_AT + 0.3):linear(0.1):diffusealpha(0.14) end,
	},
	Def.ActorFrame{
		InitCommand=function(s) s:x(_screen.cx) end,
		LoadActor(THEME:GetPathG("","_doors/"..M.."/door up"))..{
			InitCommand=function(s) s:zoom(0.667):y(SCREEN_TOP+30):diffusealpha(0) end,
			StartTransitioningMessageCommand=function(s) s:sleep(Wait() + DOOR_AT):linear(0.1):y(SCREEN_TOP+63):diffusealpha(1) end,
		},
		LoadActor(THEME:GetPathG("","_doors/"..M.."/door down"))..{
			InitCommand=function(s) s:zoom(0.667):y(SCREEN_BOTTOM-30):diffusealpha(0) end,
			StartTransitioningMessageCommand=function(s) s:sleep(Wait() + DOOR_AT):linear(0.1):y(SCREEN_BOTTOM-63):diffusealpha(1) end,
		},
	},
	-- ENJOY DDR: ステージ情報画面のステージ名(StageDisplay.lua の normal)と同じ動き(2026-09-30 ユーザー指定)。
	-- 親の xy(140,80) / zoom 0.667 もあちらと同じ。ドアが閉じ切ったところ(NAME_AT)から始まる
	Def.ActorFrame{
		InitCommand=function(s) s:xy(140,80):zoom(0.667) end,
		Def.Sprite{
			Texture=THEME:GetPathG("","_shared/message/BLUE"),
			InitCommand=function(s) s:x(SCREEN_CENTER_X):y(SCREEN_CENTER_Y+10):diffusealpha(0) end,
			StartTransitioningMessageCommand=function(self)
				self:sleep(Wait() + NAME_AT):diffusealpha(1):zoom(1)
				:linear(0.1):zoom(1.2):linear(0.1):zoom(1.1):sleep(0.4)
				:linear(0.1):zoom(1):sleep(0.85)
				:linear(0.04):diffusealpha(0):zoomx(0.8*1.2):zoomy(0)
			end,
		},
		Def.Sprite{
			Texture=THEME:GetPathG("","_shared/message/ENJOY"),
			InitCommand=function(s) s:x(SCREEN_CENTER_X):y(SCREEN_CENTER_Y+5):diffusealpha(0) end,
			StartTransitioningMessageCommand=function(self)
				self:sleep(Wait() + NAME_AT):diffusealpha(1):zoom(1)
				:linear(0.1):zoomx(1.1):zoomy(1.2)
				:linear(0.1):zoomx(1.2):zoomy(1.1)
				:linear(0.15):zoomx(1.15):zoomy(1.1):sleep(0.3)
				:linear(0.1):zoomx(1):zoomy(1):sleep(0.8)
				:linear(0.04):diffusealpha(0.2):zoomx(1.8*2):zoomy(0)
			end,
		},
		Def.Sprite{
			Texture=THEME:GetPathG("","_shared/message/ENJOY"),
			InitCommand=function(s) s:x(SCREEN_CENTER_X):y(SCREEN_CENTER_Y):zoom(0.9):blend(Blend.Add):diffusealpha(0) end,
			StartTransitioningMessageCommand=function(self)
				self:sleep(Wait() + NAME_AT):diffusealpha(0.5):zoom(1.5)
				:linear(0.1):zoomx(1.1):zoomy(1.2)
				:linear(0.15):zoomx(1.5):zoomy(1.8)
				:linear(0.15):zoomx(2):zoomy(2.1):diffusealpha(0)
			end,
		},
	},
}

-- Close over the still-running gameplay movie. Starting the native cancel
-- transition earlier stops its music clock and freezes the movie in 0.5.0.
local function configure(node)
    local command=node.StartTransitioningMessageCommand
    if command then
        if prelude then
            node.GuestHowToPlayDoorCloseMessageCommand=command
            node.StartTransitioningMessageCommand=nil
        else
            node.StartTransitioningMessageCommand=function(s)
                if not (GUEST_HTP and GUEST_HTP.preclosing)then command(s)end
            end
        end
    end
    for _,child in ipairs(node)do configure(child)end
end
configure(t)
if prelude then
    t.InitCommand=function(s)s:visible(false):draworder(3000)end
    t.GuestHowToPlayDoorCloseMessageCommand=function(s)s:visible(true)end
else
    t.StartTransitioningMessageCommand=function(s)
        if GUEST_HTP and GUEST_HTP.preclosing then
            s:visible(false):sleep(NAME_AT+NAME_LEN+AFTER-GUEST_HOWTOPLAY_DOOR_CLOSE_SECONDS)
        end
    end
end
return t
