-- ステージ名のメッセージ(1st / FINAL / EXTRA STAGE / ENCORE EXTRA STAGE ...)。
--
-- 2026-09-12: Extra / Encore の演出を 2 通り追加した(検証/Enore.mp4 の本家映像を参考)。
--   ① フレアゲージで Extra / Encore に来たとき … 「ATTACK! FLARE GAUGE "N"!!」(ATTACK<レベル>.png)
--      + 茶の帯(BROWN)+ 専用音(Sounds/FlareExtra.ogg。decorations/default.lua が鳴らす)+ 火の粉(全画面テクスチャ)
--   ② フレアでない Encore Extra … 画像(Extra2)と音(StageSound)は従来のまま、動きだけ ① と同じ
--   動き: 画面の横幅いっぱいの大きさで現れて一度止まり、所定の大きさ(従来の最終値 zoom 1)へ縮んで
--   しばらく保ち、ジャケットが出た後に消える。従来の演出(それ以外のステージ)は一切変えていない。
-- IMPORTANT: 判定は「これから遊ぶ段」なので ManualExtraStageLevel をそのまま見る(→ docs/extra-stage.md)。
--            FlareMode はオプション画面で確定したグローバル(nil = フレアでない)。
-- IMPORTANT: この画面の長さは「子アクターのアニメが終わるまで」(_fallback の WaitForChildrenBeforeTweeningOut)。
--            ここの sleep を伸ばすと画面も伸びる。

-- ---- 調整値(新モード) ----
local ATTACK_WIDE_ZOOM   = 1.42   -- 横幅いっぱいで止まるときの大きさ(902px x 0.667 x 1.42 = 画面幅 853)
local ATTACK_WIDE_IN     = 0.12   -- 現れる(フェードイン + わずかに縮む)時間
local ATTACK_WIDE_FROM   = 1.70   -- 現れ始めの大きさ(ここから ATTACK_WIDE_ZOOM へ)
local ATTACK_WIDE_HOLD   = 0.60   -- 横幅いっぱいで止まっている時間(0.40 → 0.60。2026-09-12 ユーザー)
local ATTACK_SHRINK      = 0.15   -- 所定の大きさ(1.0)へ縮む時間
local ATTACK_STAY        = 2.05   -- 短縮前の所定位置での静止時間
local RED_DOOR_EARLY_OUT = 0.90   -- 赤ドアの長いメッセージを計0.90秒短縮。横幅での停止0.60秒は維持
local ATTACK_OUT         = 0.08   -- 消える時間(2026-09-12 ユーザー要望で 0.20 → 0.08)
local ATTACK_BG_ZOOM     = 1.30   -- 帯の「横幅いっぱい」時の大きさ(1278px x 0.667 = 852 なので 1.0 でも画面幅。少し大きく)
-- 火の粉はジャケットの後ろに描く必要があるので decorations/default.lua(根)にある。→ EMBER_* はそちら

-- DDR SELECTION の導入ムービー(2026-09-20)。ステージ名の演出も動画のぶんだけ後ろへずらす
local INTRO = 0
if type(DDRSelectionIntroDelay) == "function" then
	local ok, d = pcall(DDRSelectionIntroDelay)
	if ok and type(d) == "number" then INTRO = d end
end

local sStage = type(DDRStageNextRole)=="function" and DDRStageNextRole(true) or GAMESTATE:GetCurrentStage();

local tRemap = {
	Stage_1st		= 1,
	Stage_2nd		= 2,
	Stage_3rd		= 3,
	Stage_4th		= 4,
	Stage_5th		= 5,
	Stage_6th		= 6,
};

if tRemap[sStage] == PREFSMAN:GetPreference("SongsPerPlay") then
	sStage = "Stage_Final";
else
	sStage = sStage;
end;

-- DIY版Extra/Encore Extraステージ中は、上記の判定を強制的に上書きする
if ManualExtraStageLevel == 1 then
	sStage = "Stage_Extra1";
elseif ManualExtraStageLevel == 2 then
	sStage = "Stage_Extra2";
end;

-- COURSE_MODE : コース中は GetCurrentStage() が "Stage_Nonstop" を返すが、
-- _shared/message/Nonstop という画像は存在しない(Anotherにも無い)。
-- Another と同じく 1st の画像を使う。
if GAMESTATE:IsCourseMode() then
	sStage = "Stage_1st";
end;

-- ---- 新モードの判定(decorations/default.lua の StageInfoMessageMode() と同じ規則) ----
local mode = "normal"          -- "normal" / "flare" / "encore"
local msgImage = ToEnumShortString(sStage)
local bgImage  = "BLUE"
if not GAMESTATE:IsCourseMode() then
	local lv = tonumber(ManualExtraStageLevel) or 0
	if lv >= 1 and FlareMode ~= nil then
		mode = "flare"
		msgImage = "ATTACK" .. tostring(FlareMode)
		bgImage  = "BROWN"
	elseif lv == 2 then
		mode = "encore"
	end
	-- DDR SELECTION の版スキン中は A3 の Extra / Encore の演出を出さない(default.lua の StageInfoMessageMode と同じ規則)
	if lv >= 1 and type(DDRSelectionSkin) == "function" and DDRSelectionSkin() then
		mode = "normal"; msgImage = ToEnumShortString(sStage); bgImage = "BLUE"
	end
end
-- 画像が無ければ従来の演出に落とす(起動を止めない)
if mode == "flare" and THEME:GetPathG("", "_shared/message/" .. msgImage, true) == "" then
	Trace("[StageMsg] ATTACK 画像が見つかりません: " .. msgImage .. " → 従来の演出")
	mode = "encore"; msgImage = ToEnumShortString(sStage); bgImage = "BLUE"
end
Trace(string.format("[StageMsg] mode=%s image=%s bg=%s level=%s flare=%s",
	mode, msgImage, bgImage, tostring(ManualExtraStageLevel), tostring(FlareMode)))

----------------------------------------------------------------------------
-- DDR SELECTION の版スキン(→ docs/ddr-selection.md「段階 2a」)。ステージ名を版の画像(横長の帯)に差し替え、
-- 動きは元テーマ(X2: 左右から 0.2 秒で滑り込み、加算合成の複製が 1.3 → 1 に縮んで消える)に寄せる。
-- 帯(BLUE)は出さない。Extra / Encore の新モード(flare / encore)のときは従来の判定を優先する。
local SEL_SLIDE   = 0.2    -- 左右から滑り込む時間
local SEL_SLIDE_X = 600    -- 滑り込みの距離
local SEL_STAY    = 0.95   -- 所定位置で保つ時間(従来の演出と同じ頃に消える)
local SEL_OUT     = 0.1
local selImage = nil
if mode == "normal" and type(DDRSelectionStageImage) == "function" then
	local ok, p = pcall(DDRSelectionStageImage, ToEnumShortString(sStage))
	if ok and type(p) == "string" and p ~= "" then selImage = p end
end
-- 1st(IR)はステージ名の帯を持たず、ドアの下に NOW LOADING が白黒に点滅する(原典 ScreenStageInformation background.lua:
-- Center addy 171 / diffuseshift 白↔黒)。
-- 2026-09-21 ユーザー指定で 2 つ変えた:
--   ① NOW LOADING は**ドアが閉じ切ってから**出す(導入ムービーの直後だと早すぎた)
--   ② ステージ名を原典と同じ **_stg フォント**(STAGE 1 / FINAL STAGE / EXTRA STAGE)で出す。
--      原典は選曲画面の入場(ScreenSelectMusic in.lua)で出していたが、本家 DDR SELECTION は
--      「選曲後にスキンが適用される仕様上、他のバージョンと同じく**曲ロード画面での表示**」
--      (bemaniwiki「DanceDanceRevolution A/DDR SELECTION」)なのでこの画面で出す。
--      発声はしない(→ Scripts/07 DDRSelection.lua の DDRSELECTION_NO_STAGE_ANNOUNCE)。
local LOAD_Y    = 256    -- SCREEN_CENTER_Y からの距離(この親は zoom 0.667 なので 画面 y ≒ 80 + (240+256)*0.667 = 411 = 原典の 240+171)
local LOAD_ZOOM = 1.5    -- 原典 274x30 を画面上でそのままの大きさに(親の 0.667 を打ち消す)
local LOAD_BLINK = 0.5   -- 点滅の周期(秒)
-- ドアが閉じ切る時刻(INTRO からの秒数)。ScreenStageInformation decorations/Doors/1st.lua の
-- DOOR_WAIT(0.6)+ DOOR_SLIDE(0.157)。**あちらの数値を動かしたらここも合わせる。**
local SEL_DOOR_CLOSED = { ["1st"] = 0.6 + 0.157 }
-- ステージ名(_stg フォント)。親は xy(140,80) / zoom 0.667 なので 画面 y = 80 + STG_Y * 0.667
local STG_FONT = { ["1st"] = "DDRSelection 1st stage" }
local STG_Y    = 226.4   -- 画面 y = 231 = 原典の SCREEN_CENTER_Y - 9
local STG_ZOOM = 1.5     -- 親の 0.667 を打ち消して原典と同じ大きさ
local STG_WAIT = 0.033   -- 原典 sleep .033
local STG_IN   = 0.134   -- 原典 linear .134(黒 -> 白 = フォントの色が出る)
-- 2026-09-21 ユーザー指定「消えるのが早い。ドアが開く直前に消えるように」:
-- IMPORTANT: **OffCommand で消してはいけない**(一度そう書いて「1 度も出ない」になった)。
--   この画面は WaitForChildrenBeforeTweeningOut だが、エンジンは
--   「TweenOffScreen()(= Off コマンドを配る)-> 子の残り tween を待つ」の順に動く。
--   つまり **Off は画面が終わるときではなく、待ちに入る瞬間(ずっと手前)に飛んでくる**。
--   そこで stoptweening() すると、まだ待ち行列にある「出現」ごと捨てられて何も出ない。
-- そのため**待ち行列の最後で自分で消す**。この鎖がこの画面でいちばん長いので、
-- 消え終わる = 画面が終わる = 次の画面でドアが開く直前、になる。
-- IMPORTANT: STG_STAY を伸ばすと**画面そのものが伸びる**(ドアが開くのが遅くなる)。
--   他の子の最長は decorations の INTRO + 2.75 あたりなので、そこを少しだけ超える値にしてある。
local STG_STAY = 1.9     -- 白で出たまま保つ秒数
local STG_OUT  = 0.1     -- 消えるときの時間
-- 2026-09-21 ユーザー指定(2 回目)「フェードではなく、文字の下を固定してそこから伸縮する動き」:
-- **`valign(1)`(下ぞろえ)にして `zoomy` を 0 <-> STG_ZOOM で動かす**。
-- 下辺が動かないので「下から生えて、下へ縮んで消える」= 上方向挿入とその逆になる。
-- IMPORTANT: 下ぞろえにすると原点が文字の**下辺**になるので、見た目の位置を保つには
--   y を「文字の高さの半分」だけ下げる(= 元の中心ぞろえと同じ場所に見える)。
-- IMPORTANT: アルファのフェードはしない(原典の黒 -> 白も使わない。白のまま伸縮する)。
-- ステージ名の文字。_stg が持つのは A E I F N L X T R S G と空白・数字だけなので、原典と同じ語だけを使う
local function SelStageText()
	local short = ToEnumShortString(sStage)
	if short == "Extra1" or short == "Extra2" then return "EXTRA STAGE" end
	if short == "Final" then return "FINAL STAGE" end
	local n = tonumber(string.match(short or "", "^(%d)")) 
	if not n then
		local ok, i = pcall(function() return GAMESTATE:GetCurrentStageIndex() end)
		n = (ok and type(i) == "number") and (i + 1) or 1
	end
	if n < 1 then n = 1 end
	return "STAGE " .. n
end
if not selImage and mode == "normal" and type(DDRSelectionLoadingImage) == "function" then
	local ok, p = pcall(DDRSelectionLoadingImage)
	if ok and type(p) == "string" and p ~= "" then
		local skin = (type(DDRSelectionSkin) == "function") and DDRSelectionSkin() or nil
		local delay = INTRO + ((skin and SEL_DOOR_CLOSED[skin]) or 0)
		local fontName = skin and STG_FONT[skin] or nil
		local fontPath = ""
		if fontName then pcall(function() fontPath = THEME:GetPathF("", fontName, true) end) end
		local text = SelStageText()
		Trace(string.format("[StageMsg] DDR SELECTION の NOW LOADING %s(ドア閉じ後 %.3f 秒)ステージ名=%s font=%s",
			p, delay, text, (fontPath ~= "" and fontName or "なし")))
		local t = Def.ActorFrame {
			-- IMPORTANT: 子は diffuseshift で毎フレーム色を上書きするので、出現の遅延は**親の alpha**で行う
			InitCommand=function(s) s:diffusealpha(delay > 0 and 0 or 1) end,
			OnCommand=function(s) if delay > 0 then s:sleep(delay):diffusealpha(1) end end,
			Def.Sprite{
				Texture=p,
				InitCommand=function(s)
					s:x(SCREEN_CENTER_X):y(SCREEN_CENTER_Y + LOAD_Y):zoom(LOAD_ZOOM)
					s:diffuseshift():effectcolor1(color("1,1,1,1")):effectcolor2(color("0,0,0,1")):effectperiod(LOAD_BLINK)
				end,
			};
		}
		if fontPath ~= "" then
			-- ステージ名は親の alpha とは別に自分で黒 -> 白のフェードを持つ(原典と同じ)。
			-- 親が見えるのと同じ時刻から始めるため、自分でも delay を待つ。
			t[#t+1] = LoadFont(fontName)..{
				InitCommand=function(s)
					s:x(SCREEN_CENTER_X):zoom(STG_ZOOM):settext(text)
					s:diffuse(color("#FFFFFF"))
					s:valign(1)   -- 下ぞろえ = 下辺を固定する
					local h = 0
					pcall(function() h = s:GetZoomedHeight() end)
					if type(h) ~= "number" then h = 0 end
					s:y(STG_Y + h / 2)
					s:zoomy(0)
				end,
				OnCommand=function(s)
					s:sleep(delay + STG_WAIT):linear(STG_IN):zoomy(STG_ZOOM)
					s:sleep(STG_STAY):linear(STG_OUT):zoomy(0)
				end,
			}
		end
		return t
	end
end
local selMotion = { motion = "slide", zoom = 1 }
if selImage and type(DDRSelectionStageMotion) == "function" then
	local ok, m = pcall(DDRSelectionStageMotion)
	if ok and type(m) == "table" then selMotion = m end
end
if selImage and selMotion.motion == "none" then
	Trace("[StageMsg] DDR SELECTION のステージ名は Doors 側で描く(none)")
	return Def.ActorFrame {}
end
-- Inori 版(X2 / 2014)の 3 枚重ね。座標はこの子(親が xy 140,80 / zoom 0.667)の単位 = 1280 基準。出たら消さない(ゲームプレイ側の Doors が消す)
if selImage and (selMotion.motion == "x2" or selMotion.motion == "2014") then
	local D = (selMotion.delay or 3.8) + INTRO
	Trace(string.format("[StageMsg] DDR SELECTION のステージ名(%s, delay %.2f) %s", selMotion.motion, D, selImage))
	local cx, cy = SCREEN_CENTER_X, SCREEN_CENTER_Y + 5
	if selMotion.motion == "x2" then
		return Def.ActorFrame {
			Def.Sprite{ Texture=selImage, InitCommand=function(s) s:xy(cx, cy):diffusealpha(0) end,
				OnCommand=function(s) s:sleep(D):diffuse(color("0.2,0.2,0.2,1")):zoom(1):addx(-600):linear(0.2):addx(600):linear(0.1):linear(0.3):zoom(0.97) end };
			Def.Sprite{ Texture=selImage, InitCommand=function(s) s:xy(cx, cy):diffusealpha(0) end,
				OnCommand=function(s) s:sleep(D):diffusealpha(1):zoom(1):addx(600):linear(0.2):addx(-600):linear(0.1):linear(0.3):zoom(0.97) end };
			Def.Sprite{ Texture=selImage, InitCommand=function(s) s:xy(cx, cy):diffusealpha(0):blend(Blend.Add) end,
				OnCommand=function(s) s:sleep(D):zoom(1):addx(600):linear(0.2):addx(-600):linear(0.1):diffusealpha(1):linear(0.5):zoom(0.97):diffusealpha(0) end };
		}
	end
	return Def.ActorFrame {
		Def.Sprite{ Texture=selImage, InitCommand=function(s) s:xy(cx, cy):diffusealpha(0) end,
			OnCommand=function(s) s:sleep(D):addx(-600):diffusealpha(1):linear(0.2):addx(600):sleep(0.01):zoom(1.3):linear(0.1):zoom(1) end };
		Def.Sprite{ Texture=selImage, InitCommand=function(s) s:xy(cx, cy):diffusealpha(0) end,
			OnCommand=function(s) s:sleep(D):addx(600):diffusealpha(1):linear(0.2):addx(-600):sleep(0.01):zoom(1.3):linear(0.1):zoom(1) end };
		Def.Sprite{ Texture=selImage, InitCommand=function(s) s:xy(cx, cy):diffusealpha(0):blend(Blend.Add):zoom(1.3) end,
			OnCommand=function(s) s:sleep(D):linear(0.25):diffusealpha(1):sleep(0.01):zoom(1.3):linear(0.13):zoom(1):linear(0.1):diffusealpha(0) end };
	}
end
if selImage and selMotion.motion == "fade" then
	-- SuperNOVA2 原典(Stage_In): 中央で 0.132 秒待って 0.264 秒でフェードイン。消え方は X2 と同じ
	Trace("[StageMsg] DDR SELECTION のステージ名(fade) " .. selImage)
	return Def.ActorFrame {
		Def.Sprite{
			Texture=selImage,
			InitCommand=function(s) s:x(SCREEN_CENTER_X):y(SCREEN_CENTER_Y+5):zoom(selMotion.zoom):diffusealpha(0) end,
			OnCommand=function(s)
				-- 消さない: 原典(ScreenGameplay in)ではドアが開く瞬間まで残る。ゲームプレイ側の Doors/SuperNOVA2.lua が同じ画像を出して消す
				-- 待ちは DDRSELECTION_STAGE_MOTION.SuperNOVA2.delay(原典 0.132。2026-09-22 に +0.3。発声も同じ時刻)
				s:sleep(INTRO + (selMotion.delay or 0.132)):linear(0.264):diffusealpha(1)
			end,
		};
	}
end
if selImage then
	Trace("[StageMsg] DDR SELECTION のステージ名 " .. selImage)
	return Def.ActorFrame {
		Def.Sprite{
			Texture=selImage,
			InitCommand=function(s) s:x(SCREEN_CENTER_X - SEL_SLIDE_X):y(SCREEN_CENTER_Y+5):diffusealpha(0) end,
			OnCommand=function(s)
				s:sleep(INTRO + 0.02):diffusealpha(1):linear(SEL_SLIDE):x(SCREEN_CENTER_X)
				 :sleep(SEL_STAY):linear(SEL_OUT):diffusealpha(0)
			end,
		};
		Def.Sprite{
			Texture=selImage,
			InitCommand=function(s) s:x(SCREEN_CENTER_X + SEL_SLIDE_X):y(SCREEN_CENTER_Y+5):diffusealpha(0) end,
			OnCommand=function(s)
				s:sleep(INTRO + 0.02):diffusealpha(1):linear(SEL_SLIDE):x(SCREEN_CENTER_X)
				 :sleep(SEL_STAY):linear(SEL_OUT):diffusealpha(0)
			end,
		};
		Def.Sprite{
			Texture=selImage,
			InitCommand=function(s) s:x(SCREEN_CENTER_X):y(SCREEN_CENTER_Y+5):blend(Blend.Add):zoom(1.3):diffusealpha(0) end,
			OnCommand=function(s)
				s:sleep(INTRO + SEL_SLIDE):diffusealpha(1):linear(0.13):zoom(1):linear(0.1):diffusealpha(0)
			end,
		};
	}
end

----------------------------------------------------------------------------
-- 従来の演出
-- 適正レベル測定の曲(LET'S CHECK YOUR LEVEL! / Steps to the Star)は、ステージ番号の代わりに ENJOY(本家どおり)。
-- → Scripts/07 LCYL.lua。ステージ番号の発声も止める(Announcer.lua)。
local normalImage = ToEnumShortString(sStage)
if mode == "normal" and not GAMESTATE:IsCourseMode() and type(IsLCYLSong) == "function" then
	local ok, lcyl = pcall(IsLCYLSong, GAMESTATE:GetCurrentSong())
	if ok and lcyl and THEME:GetPathG("", "_shared/message/ENJOY", true) ~= "" then
		normalImage = "ENJOY"
		Trace("[StageMsg] 適正レベル測定の曲なので ENJOY")
	end
end
-- ゲストだけの HOW TO PLAY(Scripts/07 GuestHowToPlay.lua)も ENJOY DDR(2026-09-30 ユーザー指定)
if mode == "normal" and type(GuestHowToPlayArmed) == "function" and GuestHowToPlayArmed()
	and THEME:GetPathG("", "_shared/message/ENJOY", true) ~= "" then
	normalImage = "ENJOY"
	Trace("[StageMsg] ゲストの HOW TO PLAY なので ENJOY")
end
if mode == "normal" then
return Def.ActorFrame {
	--InitCommand=function(s) s:zoom(0.667)
	Def.Sprite{
		Texture=THEME:GetPathG("","_shared/message/BLUE"),
		InitCommand=function(s) s:x(SCREEN_CENTER_X):y(SCREEN_CENTER_Y+10):zoom(1) end,
		OnCommand=function(self)
			self:sleep(INTRO);
			self:diffusealpha(1);
			self:zoomx(1);
			self:zoomy(1);
			self:linear(0.1);
			self:diffusealpha(1);
			self:zoomx(1.2);
			self:zoomy(1.2);
			self:linear(0.1);
			self:diffusealpha(1);
			self:zoomx(1.1);
			self:zoomy(1.1);
			self:sleep(0.3);
			self:sleep(0.1);
			self:linear(0.1);
			self:zoomx(1);
			self:zoomy(1);
			self:sleep(0.85);
			self:linear(0.04);
			self:diffusealpha(0);
			self:zoomx(0.8*1.2);
			self:zoomy(0);
		end;
	};
	Def.Sprite{
	InitCommand=cmd(x,SCREEN_CENTER_X;y,SCREEN_CENTER_Y+5;zoom,1);
	OnCommand=function(self)
	self:Load(THEME:GetPathG("","_shared/message/"..normalImage ));
	self:sleep(INTRO):diffusealpha(1):linear(0.1):diffusealpha(1)
	:zoomx(1.1):zoomy(1.2):linear(0.1)
	:zoomx(1.2):zoomy(1.1):linear(0.15)
	:zoomx(1.15):zoomy(1.1):sleep(0.3):linear(0.1)
	:zoomx(1):zoomy(1)
	:sleep(0.8):linear(0.04):diffusealpha(0.2):zoomx(1.8*2):zoomy(0);
	end;
	};
	Def.Sprite{
	InitCommand=cmd(x,SCREEN_CENTER_X-0;y,SCREEN_CENTER_Y;zoom,0.9;blend,Blend.Add);
	OnCommand=function(self)
	self:Load(THEME:GetPathG("","_shared/message/"..normalImage ));
	self:sleep(INTRO):diffusealpha(0.5):zoom(1.5):linear(0.1):diffusealpha(0.5)
	:zoomx(1.1):zoomy(1.2):linear(0.15)
	:zoomx(1.5):zoomy(1.8):linear(0.15)
	:zoomx(2):zoomy(2.1):diffusealpha(0);
	end;
	};
};
end

----------------------------------------------------------------------------
-- 新モード(flare / encore)
-- Doors/default.lua と同じ条件。DDR SELECTION の固有演出は上の分岐で返却済み。
local redDoor
if type(IsExtraDoorRed) == "function" then
	redDoor = IsExtraDoorRed()
else
	redDoor = (tonumber(ManualExtraStageLevel) or 0) >= 2
end
local messageStay = ATTACK_STAY - (redDoor and RED_DOOR_EARLY_OUT or 0)
Trace(string.format("[StageMsg] redDoor=%s messageOut=%.2f stay=%.2f",
	tostring(redDoor), INTRO + ATTACK_WIDE_IN + ATTACK_WIDE_HOLD + ATTACK_SHRINK + messageStay + ATTACK_OUT, messageStay))
return Def.ActorFrame {
	-- 帯(BROWN / BLUE)。横幅いっぱいで止まり、文字と同じタイミングで縮む
	Def.Sprite{
		Texture=THEME:GetPathG("","_shared/message/" .. bgImage),
		InitCommand=function(s) s:x(SCREEN_CENTER_X):y(SCREEN_CENTER_Y+10):zoom(ATTACK_BG_ZOOM):diffusealpha(0) end,
		OnCommand=function(self)
			self:sleep(INTRO):linear(ATTACK_WIDE_IN):diffusealpha(1)
			:sleep(ATTACK_WIDE_HOLD)
			:linear(ATTACK_SHRINK):zoom(1)
			:sleep(messageStay)
			:linear(ATTACK_OUT):diffusealpha(0):zoomy(0)
		end;
	};
	-- 文字
	Def.Sprite{
		InitCommand=function(s) s:x(SCREEN_CENTER_X):y(SCREEN_CENTER_Y+5):zoom(ATTACK_WIDE_FROM):diffusealpha(0) end,
		OnCommand=function(self)
			self:Load(THEME:GetPathG("","_shared/message/" .. msgImage))
			self:sleep(INTRO):linear(ATTACK_WIDE_IN):diffusealpha(1):zoom(ATTACK_WIDE_ZOOM)
			:sleep(ATTACK_WIDE_HOLD)
			:linear(ATTACK_SHRINK):zoom(1)
			:sleep(messageStay)
			:linear(ATTACK_OUT):diffusealpha(0):zoomx(1.3)
		end;
	};
	-- 文字の残像(加算)。横幅いっぱいの瞬間に一度だけ走る
	Def.Sprite{
		InitCommand=function(s) s:x(SCREEN_CENTER_X):y(SCREEN_CENTER_Y+5):zoom(ATTACK_WIDE_FROM):blend(Blend.Add):diffusealpha(0) end,
		OnCommand=function(self)
			self:Load(THEME:GetPathG("","_shared/message/" .. msgImage))
			self:sleep(INTRO):diffusealpha(0.5):linear(ATTACK_WIDE_IN + 0.15):zoom(ATTACK_WIDE_ZOOM * 1.25):diffusealpha(0)
		end;
	};
};
