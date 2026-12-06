local player = Var "Player"

-- ============================================================
-- LIFE4 / RISKY のバッテリー表示。
--
-- IMPORTANT: **表示を LifeChanged だけで駆動してはいけない**(2026-09-14 に直した)。
-- ScreenGameplay はコース 1 本で 1 つの画面なので `BeginCommand` は最初の曲でしか走らず、
-- 2 曲目以降は**最初の 1 歩を踏むまで前の曲の残ライフのまま**に見えていた
-- (エンジンは曲間でライフを 1 つ回復しているのに、絵だけ古い)。
-- 曲替わり(`CurrentSongChanged`)でも同じ更新を流すこと。
--
-- IMPORTANT: **コース用の「難易度で 4 / 8 を見分ける」分岐は削除した。Legacy 由来の誤り。**
-- コースの LIFE4 は TotalLives = 4 なので、HARD 以外では `LivesLeft >= 8` が絶対に成立せず、
-- **1 歩踏んだ瞬間に流動アニメーション(full)が消えて静止画(normal)に変わる**という
-- 症状になっていた(2026-09-14 ユーザー報告)。単曲側と同じ
-- 「満タンのときだけ full」に統一してある。
--
-- DDR SELECTION(段階 8。2026-09-17): 版スキンのときは版のバッテリー(→ docs/ddr-selection.md「段階 8」)。
--   inori(X2 / 2014)/ extreme / sn2 の 3 方式。1st は原典に無く、オプションで NORMAL だけになる。
-- IMPORTANT: **減る音 / 増える音はここ(SoundActor)が鳴らす。** エンジンの `Sounds/LifeMeterBattery lose` は
--   redir で無音にしてある(版ごとに鳴らし分けるため)。A3 の音は `Sounds/_batterylose a3.ogg`。
-- IMPORTANT: このアクターは P2 では metrics `LifeP2OnCommand=zoomx,-1` で鏡像になる。**座標は P1 基準で書く。**
-- ============================================================


-- いまの残ライフ。取れなければ nil(バーゲージのときは GetLivesLeft を持たない)
local function LivesNow()
	local screen = SCREENMAN:GetTopScreen()
	if not screen then return nil end
	local ok, lm = pcall(function() return screen:GetLifeMeter(player) end)
	if not ok or not lm or not lm.GetLivesLeft then return nil end
	local ok2, n = pcall(function() return lm:GetLivesLeft() end)
	if not ok2 then return nil end
	return n
end

local function TotalLives()
	local screen = SCREENMAN:GetTopScreen()
	if not screen then return nil end
	local ok, lm = pcall(function() return screen:GetLifeMeter(player) end)
	if not ok or not lm or not lm.GetTotalLives then return nil end
	local ok2, n = pcall(function() return lm:GetTotalLives() end)
	if not ok2 then return nil end
	return n
end

-- ---- 減る音 / 増える音(全方式共通) ----------------------------------------
-- 版の音 Sounds/DDRSelection <skin> BatteryLose / BatteryGain(無ければ鳴らさない)。版スキンでなければ A3 の lose。
local LAST = {}   -- LAST[player] = 直前の残ライフ(定義は使い回されるので InitCommand で戻す)
local function SoundActor()
	local lose, gain = nil, nil
	if type(DDRSelectionSkin) == "function" and DDRSelectionSkin() then
		if type(DDRSelectionSoundPath) == "function" then
			lose = DDRSelectionSoundPath("BatteryLose")
			gain = DDRSelectionSoundPath("BatteryGain")
		end
	end
	-- 版の音が無い版(1st)は A3 の音に落とす(2026-09-21 ユーザー「音は既存のもので OK」)
	if lose == nil or lose == "" then
		pcall(function()
			local p = THEME:GetPathS("", "_batterylose a3", true)
			if p ~= "" then lose = p end
		end)
	end
	return Def.Actor{
		InitCommand=function(s) LAST[player] = nil end,
		BeginCommand=function(s) LAST[player] = LivesNow() end,
		CurrentSongChangedMessageCommand=function(s) s:sleep(0.05):queuecommand("Resync") end,
		ResyncCommand=function(s) LAST[player] = LivesNow() end,
		LifeChangedMessageCommand=function(s, params)
			if not params or params.Player ~= player then return end
			local n = params.LivesLeft
			if n == nil then return end
			local last = LAST[player]
			LAST[player] = n
			local lost = params.LostLife or (last ~= nil and n < last)
			if lost then
				if lose then SOUND:PlayOnce(lose) end
			elseif last ~= nil and n > last then
				if gain then SOUND:PlayOnce(gain) end
			end
		end,
	}
end

-- ============================================================
-- 版のバッテリー
-- ============================================================
local SKIN = (type(DDRSelectionSkin) == "function") and DDRSelectionSkin() or nil
local STYLE = (type(DDRSelectionBatteryStyle) == "function") and DDRSelectionBatteryStyle() or nil
local SKIN_DIR = SKIN and ("ScreenGameplay decorations/lifeframe/DDRSelection/" .. SKIN .. "/") or nil

local function OptB(name)
	local p = ""
	pcall(function() p = THEME:GetPathB("", SKIN_DIR .. name, true) end)
	return p
end

-- inori(X2 / 2014。原典 Graphics/LifeMeterBattery lives/default.lua):
--   ストリーム(hot。1 つでも減ったら normal)を SCREEN_WIDTH/2.53 x 13(1280 基準)、skewx -0.9、texcoordvelocity 0.8。
--   灰色の覆い(halign 1、x SCREEN_WIDTH/5)が 1 ライフ = SCREEN_WIDTH/10.12 ずつ伸びる。減った瞬間に赤(#5d1115 / #f50d0d)、0.33 秒で灰に戻る。
--   原典は増える方を扱わない(覆いは減ったときしか動かない)= そのまま。残ライフの数字は出さない(原典 metrics で visible,false)
local function InoriFrame()
	local hot, normal = OptB("hot (stretch)"), OptB("normal (stretch)")
	if hot == "" or normal == "" then return nil end
	local W = SCREEN_WIDTH / 2.53
	local H = 13 * SCREEN_WIDTH / 1280
	local STEP = SCREEN_WIDTH / 10.12
	local function MaskW(lives) return STEP * (4 - math.min(4, lives)) end
	return Def.ActorFrame{
		LoadActor(hot)..{
			InitCommand=function(s) s:texcoordvelocity(0.8, 0):setsize(W, H):skewx(-0.9) end,
			LifeChangedMessageCommand=function(s, params)
				if not params or params.Player ~= player then return end
				if params.LostLife or (params.LivesLeft or 4) <= 3 then
					s:Load(normal):setsize(W, H)
				end
			end,
		};
		Def.Quad{
			InitCommand=function(s)
				s:diffusetopedge(color("#707171")):diffusebottomedge(color("#404040"))
				 :halign(1):skewx(-0.9):x(SCREEN_WIDTH / 5):setsize(0, H)
			end,
			BeginCommand=function(s)
				local total = TotalLives() or 4
				s:setsize(MaskW(total), H)
			end,
			LifeChangedMessageCommand=function(s, params)
				if not params or params.Player ~= player then return end
				if not params.LostLife then return end
				s:finishtweening():linear(0)
				 :diffusetopedge(color("#5d1115")):diffusebottomedge(color("#f50d0d"))
				 :setsize(MaskW(params.LivesLeft or 0), H)
				 :linear(0.33)
				 :diffusetopedge(color("#707171")):diffusebottomedge(color("#404040"))
			end,
		};
	}
end

-- extreme(原典 Graphics/LifeMeterBattery lives/default.lua + metrics BatteryP1X=-90 / diffuse PlayerColor):
--   _lives 1x4(68x24 x 4 コマ。コマ 0 = 空 / 3 = 斜線 3 本)。setstate(残ライフ - 1)。残 0 なら消す。動きも点滅も原典に無い
-- IMPORTANT(2026-09-22): 本家 DDR SELECTION の電池(4 区画の箱)に作り直した。絵は lifeframe/default.lua の
--   ExtBatteryFrame が描く(全幅の共有フレームの上に重ねる必要があるため)。ここは**空を返して音だけ鳴らす**(1st と同じ)。
--   旧 _lives 1x4 / ONI 用フレームは 退避/DDR A3 unused ExtremeBattery/ へ移した。
local function ExtremeFrame()
	do return Def.ActorFrame{} end
	local sheet = OptB("battery lives")
	if sheet == "" then return nil end
	return Def.ActorFrame{
		LoadActor(sheet)..{
			InitCommand=function(s) s:pause():x(-90):diffuse(PlayerColor(player)) end,
			BeginCommand=function(s) s:playcommand("Set") end,
			CurrentSongChangedMessageCommand=function(s) s:sleep(0.05):queuecommand("Set") end,
			SetCommand=function(s)
				local n = LivesNow() or TotalLives()
				if n == nil then return end
				if n <= 0 then s:visible(false) return end
				s:setstate(math.min(math.max(n - 1, 0), 3)):visible(true)
			end,
			LifeChangedMessageCommand=function(s, params)
				if not params or params.Player ~= player or params.LivesLeft == nil then return end
				if params.LivesLeft <= 0 then s:visible(false) return end
				s:setstate(math.min(math.max(params.LivesLeft - 1, 0), 3)):visible(true)
			end,
		};
	}
end

-- sn2(原典 Graphics/LifeMeterBattery lives 1x4.png。SM3.9 の LifeMeterBattery = 残ライフ - 1 のコマ。BatteryP1X は _fallback の -92):
--   436x12 の斜めバー x 4 段(残 1 = 赤 55px … 残 4 = 虹 235px)。640 基準なので x だけ 1.333 倍。動きは原典に無い
-- 2026-09-22(ユーザー指摘): 左右が窓に少し足りなかった → 窓(ゲージの over.png の窓。画面 38..359、中心 198.5)に合わせて置き直した。
--   満タン(コマ 3)の絵は画像 x 192..435(244px)。それを SN2_BAT_W の幅で窓の中心に置く(はみ出しは枠の下に隠れる)。
--   縦も窓(画面 y 20.3..30.3)より 1.3px 上にずれていたので下げ、少し太らせる。
--   P1 の座標で書く(P2 は metrics の LifeP2OnCommand=zoomx,-1 で鏡像 = 同じ値で左右対称になる)。
local SN2_BAT_WIN_CX = 198.5    -- 窓の中心(P1。画面 px)
local SN2_BAT_W      = 326      -- 満タンの絵の幅(画面 px。窓 320 + 両端 3px)
local SN2_BAT_IMG_L, SN2_BAT_IMG_R, SN2_BAT_IMG_W = 192, 436, 436   -- 満タンの絵の左右(画像 px)と画像の幅
local SN2_BAT_DY     = 1.3      -- 縦のずらし(画面 px。+ で下)
local SN2_BAT_ZOOMY  = 1.25
local function SN2Frame()
	local sheet = OptB("battery lives")
	if sheet == "" then return nil end
	local zx = SN2_BAT_W / (SN2_BAT_IMG_R - SN2_BAT_IMG_L)
	-- 電池の親(エンジンの LifeMeterBattery)の画面 x = metrics の LifeP1X / LifeP2X と同じ式。
	-- P2 は親が zoomx -1(鏡像)なので、窓の中心(画面の右側)との差を反転して使う。
	-- IMPORTANT: DDRSELECTION_LIFE_DX は左右で違う量のことがある(SuperNOVA2 = 11 / 8.4)ので P2 は P2 の値で計算する
	local p2 = (player == PLAYER_2)
	local E = p2 and (SCREEN_CENTER_X + 240 - 0.6) or (SCREEN_CENTER_X - 240 + 0.6)
	pcall(function() E = p2 and (ScreenGameplay_P2X() - 0.6) or (ScreenGameplay_P1X() + 0.6) end)
	if type(DDRSelectionLifeDX) == "function" then
		local ok, v = pcall(DDRSelectionLifeDX, p2 and PLAYER_2 or PLAYER_1)
		if ok and type(v) == "number" then E = E + v end
	end
	local barC = ((SN2_BAT_IMG_L + SN2_BAT_IMG_R) / 2 - SN2_BAT_IMG_W / 2) * zx   -- 画像の中心から見た満タンの絵の中心
	local rel = p2 and (E - (SCREEN_WIDTH - SN2_BAT_WIN_CX)) or (SN2_BAT_WIN_CX - E)
	local X = rel - barC
	return Def.ActorFrame{
		LoadActor(sheet)..{
			InitCommand=function(s) s:pause():x(X):y(SN2_BAT_DY):zoomx(zx):zoomy(SN2_BAT_ZOOMY) end,
			BeginCommand=function(s) s:playcommand("Set") end,
			CurrentSongChangedMessageCommand=function(s) s:sleep(0.05):queuecommand("Set") end,
			SetCommand=function(s)
				local n = LivesNow() or TotalLives()
				if n == nil then return end
				if n <= 0 then s:visible(false) return end
				s:setstate(math.min(math.max(n - 1, 0), 3)):visible(true)
			end,
			LifeChangedMessageCommand=function(s, params)
				if not params or params.Player ~= player or params.LivesLeft == nil then return end
				if params.LivesLeft <= 0 then s:visible(false) return end
				s:setstate(math.min(math.max(params.LivesLeft - 1, 0), 3)):visible(true)
			end,
		};
	}
end

if STYLE and SKIN_DIR then
	local f = nil
	if STYLE == "inori" then f = InoriFrame()
	elseif STYLE == "extreme" then f = ExtremeFrame()
	elseif STYLE == "sn2" then f = SN2Frame()
	-- 1st: 絵は lifeframe 側(SCREEN_CENTER_X 基準で通常ゲージと同じ枠にそろえられる)。
	--       ここは**空を返して A3 の電池の絵を出さない**ようにするだけ(音は SoundActor)。
	elseif STYLE == "1st" then f = Def.ActorFrame{}
	-- x2cells(X2。2026-09-22): 絵は lifeframe 側の X2BatteryFrame(枠と同じ座標で区画を描く)。ここは音だけ
	elseif STYLE == "x2cells" then f = Def.ActorFrame{}
	end
	if f then
		Trace("[DDRSelection] バッテリー skin=" .. tostring(SKIN) .. " style=" .. STYLE)
		f[#f+1] = SoundActor()
		return f
	end
	Trace("[DDRSelection] バッテリーの素材が揃っていないので従来のまま skin=" .. tostring(SKIN))
end

-- ============================================================
-- A3(従来)
-- ============================================================
return Def.ActorFrame{
	SoundActor();
	-- RISKY
	LoadActor(THEME:GetPathB("ScreenGameplay","decorations/lifeframe/stream/life4_danger_base"))..{
		InitCommand=function(self)
			self:zoomto(296,20)
		end;
	};

	LoadActor(THEME:GetPathB("ScreenGameplay","decorations/lifeframe/stream/life4_danger_flash"))..{
		InitCommand=function(self)
			self:zoomto(296,20)
			self:blend('BlendMode_Add')
			self:diffusealpha(0.6)
			self:diffuseblink()
			self:effectcolor1(color("#ffffff"))
			self:effectcolor2(color("#000000"))
			self:effectperiod(1/60)
		end;
	};
	-- LIFE 2-3。**流動する**(通常ゲージと同じ)。
	-- IMPORTANT: ここを `texcoordvelocity(0,0)` にしないこと。**Legacy がそうなっていて静止画に見えた**
	-- (2026-09-14 ユーザー指摘)。Another は `-0.6` で流動しており、そちらが正しい。
	LoadActor(THEME:GetPathB("ScreenGameplay","decorations/lifeframe/stream/normal"))..{
		InitCommand=function(self)
			self:texcoordvelocity(-0.6,0)
			self:zoomto(296,20)
			self:visible(false)
			self:playcommand("LifeRefresh")
		end;
		LifeChangedMessageCommand=function(self,params)
			if params.Player == player then
				self:playcommand("LifeRefresh", { LivesLeft = params.LivesLeft })
			end
		end;
		CurrentSongChangedMessageCommand=function(self)
			self:playcommand("LifeRefresh")
			self:stoptweening():sleep(0.05):queuecommand("LifeRefresh")
		end;
		LifeRefreshCommand=function(self,params)
			local n = (params and params.LivesLeft) or LivesNow()
			if n == nil then return end
			self:visible(n >= 2)
		end;
	};
	-- LIFE4(流動)。満タンのときだけ出す
	LoadActor(THEME:GetPathB("ScreenGameplay","decorations/lifeframe/stream/full"))..{
		InitCommand=function(self)
			self:texcoordvelocity(-0.6,0)
			self:zoomto(296,20)
			self:draworder(99)
		end;
		BeginCommand=function(self)
			self:playcommand("LifeRefresh")
		end;
		LifeChangedMessageCommand=function(self,params)
			if params.Player == player then
				self:playcommand("LifeRefresh", { LivesLeft = params.LivesLeft })
			end
		end;
		CurrentSongChangedMessageCommand=function(self)
			self:playcommand("LifeRefresh")
			self:sleep(0.05):queuecommand("LifeRefresh")
		end;
		LifeRefreshCommand=function(self,params)
			local total = TotalLives()
			if total == nil then return end
			if total <= 1 then
				self:visible(false)
				return
			end
			local n = (params and params.LivesLeft) or LivesNow()
			if n == nil then return end
			self:visible(n >= total)
		end;
	};
	-- LifeMetterBar under(減ったぶんを覆うマスク)
	LoadActor(THEME:GetPathB("ScreenGameplay","decorations/lifeframe/stream/life4_base"))..{
		InitCommand=function(self)
			self:horizalign(right)
			self:x(149)
		end;
		BeginCommand=function(self)
			self:playcommand("LifeRefresh")
		end;
		LifeChangedMessageCommand=function(self,params)
			if params.Player ~= player then return end
			self:playcommand("LifeRefresh", { LivesLeft = params.LivesLeft })
		end;
		CurrentSongChangedMessageCommand=function(self)
			self:playcommand("LifeRefresh")
			self:sleep(0.05):queuecommand("LifeRefresh")
		end;
		LifeRefreshCommand=function(self,params)
			local n = (params and params.LivesLeft) or LivesNow()
			if n == nil then return end
			self:finishtweening()
			if n >= 4 then
				self:zoomto(0,20)
			elseif n == 3 then
				self:zoomto(77,20)
			elseif n == 2 then
				self:zoomto(152,20)
			elseif n == 1 then
				self:zoomto(228,20)
			else
				self:zoomto(296,20)
			end
		end;
	};
};
