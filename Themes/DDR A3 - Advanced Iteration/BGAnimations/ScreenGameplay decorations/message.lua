-- =============================================================
-- Ready / Here We Go 表示
-- 置き場所: BGAnimations\ScreenGameplay decorations\message.lua
--
-- 【コース/段位で2曲目以降が表示されなかった原因と対策】
-- Ready グループ・Go グループ(下の 2 つの Def.ActorFrame)は、
-- 終了時に自分自身を diffusealpha(0):zoomy(0) で消す処理しか持たず、
-- 元に戻す処理がどこにも無かった。
-- 中の Sprite は毎回 Ready/GoIn で alpha・zoom を設定し直すが、
-- 親フレームが alpha 0・zoomy 0 のまま残るため(ActorFrame の alpha は
-- 子へ乗算伝播する)、2 回目以降は完全に不可視になる。
-- → CurrentSongChanged で両グループを ResetGroup() でリセットして解決。
--
-- 【Ready と Here We Go が同時に出た件と対策】
-- 上記のグループリセットだけだと、Go グループの Sprite が前の曲の
-- GoIn 終了状態(alpha 1 / zoom 0.667)のまま残っているため、
-- 親フレームを alpha 1 に戻した瞬間に GO が即座に見えてしまう。
-- (1 曲目は InitCommand の diffusealpha(0) が効いているので起きない)
-- → 各 Sprite にも CurrentSongChanged で ResetSprite() を入れ、
--    alpha 0 / zoom 0 の「まだ出ていない状態」に戻してから
--    Ready / GoIn を待たせる。
--
-- 【下限クランプについて】
-- BeginReadyDelay()・SongMeasureSec() は GetSong() が nil の時 0 を返す。
-- コース中は基本的に GetLoadingCourseSongIndex 経由で曲が取れるため 0 には
-- ならないが、取り逃した場合に SetUpdateRate(2/0)=∞ + sleep(0) で
-- アニメが一瞬で終わる事故を防ぐため保険として下限を残す。
-- 通常プレイ(値が正)では元の値をそのまま返すため挙動は変わらない。
-- =============================================================

-- コース中に Ready を出し始めるまでの最低待ち時間(秒)。
-- ドアが開ききる前に Ready が始まると見えないため確保する。要調整。
local COURSE_READY_MIN_DELAY = 0.6

local function MsgMeasureSec()
	local ms = SongMeasureSec()
	if not ms or ms <= 0.05 then ms = 0.6 end
	return ms
end

local function MsgReadyDelay()
	local rd = BeginReadyDelay() or 0
	if GAMESTATE:IsCourseMode() and rd < COURSE_READY_MIN_DELAY then
		rd = COURSE_READY_MIN_DELAY
	end
	return rd
end

-- グループフレームを初期状態へ戻す(コース 2 曲目以降の再表示に必須)
local function ResetGroup(s)
	s:finishtweening():visible(true):diffusealpha(1):zoom(1)
end

-- 各 Sprite を「まだ出ていない」状態へ戻す
-- (これが無いと前曲の終了状態が残り、GO が READY と同時に出る)
local function ResetSprite(s)
	s:finishtweening():diffusealpha(0):zoom(0)
end

-- =============================================================
-- DDR SELECTION の版スキン(2026-09-17 ユーザー指定: READY / HERE WE GO の画像と演出も版のものに)。
-- 画像は _shared/message/DDRSelection/<skin>/READY, GO。あれば A3 の Ready / Go グループを出さず、下の SkinGroup を出す。
-- 時刻(Ready / GoIn / GoOut)は A3 と同じ(ここの待ち行列が決める)。動きだけ版の原典:
--   X2  : 縦に潰れた状態から accelerate 0.133 で 0.807 → decelerate 0.066 で 1.192 → 0.033 で 1 / 消えるときは 0.132 で縦 0・横 1.14
--   1st : 出て、消える(原典はフェード無しの表示 → 非表示)
-- IMPORTANT: 内側の SetUpdateRate(2/measure) の外に置く(版の tween は実時間で決めてある)。
-- =============================================================
local SKIN_MSG = (type(DDRSelectionSkin) == "function") and DDRSelectionSkin() or nil
local SKIN_READY, SKIN_GO = nil, nil
if SKIN_MSG and type(DDRSelectionMessageImage) == "function" then
	local ok, r = pcall(DDRSelectionMessageImage, "READY")
	local ok2, g = pcall(DDRSelectionMessageImage, "GO")
	if ok and ok2 and r and g then SKIN_READY, SKIN_GO = r, g end
end
local SKIN_MSG_ZOOM = { X2 = 0.667, ["1st"] = 1.0, SuperNOVA2 = 1.0, Extreme = 1.0, ["2014"] = 0.667 }   -- X2 / 2014 は 1280 基準の等倍画像
local SKIN_MSG_Y = { Extreme = -12 }   -- 原典の y(cy からの px。Extreme は cy-12)   -- 版ごとの画像の zoom(X2 は 1280 基準 doubleres / 1st・SuperNOVA2 は 640 基準を等倍)
local SKIN_MSG_ON = SKIN_READY ~= nil
if SKIN_MSG_ON then Trace("[DDRSelection] READY/GO の画像 skin=" .. SKIN_MSG) end

local function SkinIn(s, z)
	if SKIN_MSG == "SuperNOVA2" then
		-- 原典: 横 4 倍・縦 0 から accelerate 0.132 で等倍へ
		s:finishtweening():diffusealpha(0):zoomx(4 * z):zoomy(0):accelerate(0.132):zoomx(z):zoomy(z):diffusealpha(1)
		return
	end
	if SKIN_MSG == "X2" or SKIN_MSG == "2014" then
		s:finishtweening():diffusealpha(1):zoomy(0):zoomx(1.34 * z)
		 :accelerate(0.133):zoomy(0.807 * z):zoomx(z)
		 :decelerate(0.066):zoomy(1.192 * z)
		 :sleep(0.016):accelerate(0.033):zoomy(z)
	else
		s:finishtweening():diffusealpha(1):zoom(z)
	end
end
local function SkinOut(s, z)
	if SKIN_MSG == "SuperNOVA2" then
		s:finishtweening():accelerate(0.132):zoomx(4 * z):zoomy(0):diffusealpha(0)
		return
	end
	if SKIN_MSG == "X2" or SKIN_MSG == "2014" then
		s:finishtweening():decelerate(0.132):zoomy(0):zoomx(1.14 * z):diffusealpha(0)
	else
		s:finishtweening():linear(0.067):diffusealpha(0)
	end
end
local function SkinGroup()
	local z = SKIN_MSG_ZOOM[SKIN_MSG] or 0.667
	return Def.ActorFrame{
		Condition=SKIN_MSG_ON,
		Def.Sprite{
			Texture=SKIN_READY,
			InitCommand=function(s) s:diffusealpha(0):y(SKIN_MSG_Y[SKIN_MSG] or 0) end,
			CurrentSongChangedMessageCommand=function(s) s:finishtweening():diffusealpha(0) end,
			ReadyCommand=function(s) SkinIn(s, z) end,
			GoInCommand=function(s) SkinOut(s, z) end,
		};
		Def.Sprite{
			Texture=SKIN_GO,
			InitCommand=function(s) s:diffusealpha(0):y(SKIN_MSG_Y[SKIN_MSG] or 0) end,
			CurrentSongChangedMessageCommand=function(s) s:finishtweening():diffusealpha(0) end,
			GoInCommand=function(s) SkinIn(s, z) end,
			GoOutCommand=function(s) SkinOut(s, z) end,
		};
	}
end

return Def.ActorFrame {
	Condition=not GAMESTATE:IsDemonstration(),
	Def.ActorFrame{
		-- IMPORTANT: 訪問ごとのリセットは InitCommand(BGAnimation の定義は使い回される)
		InitCommand=function(s) s:Center() end,
		CurrentSongChangedMessageCommand=function(s)
			s.danceIntro = nil
			s:finishtweening():diffusealpha(0):sleep(MsgReadyDelay()):diffusealpha(1):queuecommand('Ready')
		end,
		SongDanceIntroMessageCommand=function(s, intro)
			s.danceIntro = intro
			s:stoptweening():diffusealpha(1):queuecommand('Ready')
		end,
		ReadyCommand=function(s) s:sleep(s.danceIntro and s.danceIntro.go or MsgMeasureSec()):queuecommand('GoIn') end,
		GoInCommand=function(s) s:sleep(s.danceIntro and s.danceIntro.hold or MsgMeasureSec()):queuecommand('GoOut') end,
	
		SkinGroup(),
		Def.ActorFrame {
			Condition=not SKIN_MSG_ON,
			CurrentSongChangedMessageCommand=function(s) s:SetUpdateRate(1) end,
			ReadyCommand=function(s) s:SetUpdateRate(s:GetParent().danceIntro and 1 or 2/MsgMeasureSec()) end,
			--Ready
			Def.ActorFrame {
				CurrentSongChangedMessageCommand=function(s) ResetGroup(s) end,
				GoInCommand=function(s) s:linear(0.1):diffusealpha(0):zoomy(0) end,
				Def.Sprite {
					Texture=THEME:GetPathG("","_shared/message/BLUE"),
					InitCommand=function(s) s:blend(('BlendMode_Add')) end,
					CurrentSongChangedMessageCommand=function(s) ResetSprite(s) end,
					ReadyCommand=function(s)
						s:finishtweening()
						s:diffusealpha(0):zoom(0)
						s:linear(0.1):diffusealpha(1):zoom(0.867)
						s:linear(0.1):diffusealpha(1):zoom(0.667)
					end,
				},
				Def.Sprite {
					Texture=THEME:GetPathG("","_shared/message/READY"),
					CurrentSongChangedMessageCommand=function(s) ResetSprite(s) end,
					ReadyCommand=function(s)
						s:finishtweening()
						s:diffusealpha(1):zoom(0)
						s:linear(0.1):zoom(0.418)
						s:linear(0.1):diffusealpha(1):zoomx(0.62):zoomy(0.64)
						s:linear(0.1):diffusealpha(1):zoomx(0.69):zoomy(0.71)
						s:linear(0.1):zoom(0.667)
					end,
				},
				Def.Sprite {
					Texture=THEME:GetPathG("","_shared/message/READY"),
					InitCommand=function(s) s:blend(('BlendMode_Add')) end,
					CurrentSongChangedMessageCommand=function(s) ResetSprite(s) end,
					ReadyCommand=function(s) 
						s:finishtweening()
						s:diffusealpha(0):zoom(0)
						s:linear(0.1):zoom(1.2)
						s:linear(0.1):diffusealpha(0.5):zoomx(0.62):zoomy(0.64)
						s:linear(0.1):diffusealpha(0.5):zoomx(0.72):zoomy(0.74)
						s:linear(0.1):diffusealpha(0):zoom(0.92)
					end,
				},
			},
			--Go
			Def.ActorFrame {
				CurrentSongChangedMessageCommand=function(s) ResetGroup(s) end,
				GoOutCommand=function(s) s:linear(0.1):diffusealpha(0):zoomy(0) end,
				Def.Sprite {
					Texture=THEME:GetPathG("","_shared/message/YELLOW"),
					InitCommand=function(s) s:diffusealpha(0):blend(('BlendMode_Add')) end,
					CurrentSongChangedMessageCommand=function(s) ResetSprite(s) end,
					GoInCommand=function(s)
						s:finishtweening()
						s:diffusealpha(0):zoom(0)
						s:linear(0.1):diffusealpha(1):zoom(0.867)
						s:linear(0.1):diffusealpha(1):zoom(0.667)
					end,
				},
				Def.Sprite {
					Texture=THEME:GetPathG("","_shared/message/GO"),
					InitCommand=function(s) s:diffusealpha(0) end,
					CurrentSongChangedMessageCommand=function(s) ResetSprite(s) end,
					GoInCommand=function(s)
						s:finishtweening()
						s:diffusealpha(1):zoom(0)
						s:linear(0.1):zoom(0.418)
						s:linear(0.1):diffusealpha(1):zoomx(0.62):zoomy(0.64)
						s:linear(0.1):diffusealpha(1):zoomx(0.69):zoomy(0.71)
						s:linear(0.1):zoom(0.667)
					end,
				},
				Def.Sprite {
					Texture=THEME:GetPathG("","_shared/message/GO"),
					InitCommand=function(s) s:diffusealpha(0):blend(('BlendMode_Add')) end,
					CurrentSongChangedMessageCommand=function(s) ResetSprite(s) end,
					GoInCommand=function(s) 
						s:finishtweening()
						s:diffusealpha(0):zoom(0)
						s:linear(0.1):zoom(1.2)
						s:linear(0.1):diffusealpha(0.5):zoomx(0.62):zoomy(0.64)
						s:linear(0.1):diffusealpha(0.5):zoomx(0.72):zoomy(0.74)
						s:linear(0.1):diffusealpha(0):zoom(0.92)
					end,
				},
			},
		},
	};
};