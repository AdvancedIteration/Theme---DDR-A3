local EventBar = assert(loadfile(THEME:GetPathG('', 'MusicWheelItem/EventBar.lua')))()
-- 3列グリッドの行揃え(食い込み対策)。詳細は Graphics/MusicWheelItem/GridPad.lua
-- 展開中フォルダの最終行が 3 曲に満たないとき、この項目を足りない列数だけ
-- 下へずらして、次の行の位置に揃える。
local GridPadChunk = loadfile(THEME:GetPathG("","MusicWheelItem/GridPad.lua"))
local GridPad = GridPadChunk and GridPadChunk() or {
	Offset = function() return 0, 0 end,
	Note = function() end,
	CustomIndex = function() return nil end,
	Apply = function(actor, params, tag, addX, addY) actor:xy(addX or 0, addY or 0) end,
}

-- 登場の白発光(2026-09-10。本家準拠)。**並び替え(エンジンの SortOn)のときだけ**、
-- バー・文字・ランプへ glow(加算の白)を掛けて FLASH_SECONDS で消す。形どおりに白くなるので
-- 追加画像は要らない。フォルダを閉じたとき(同じソート)は光らない(ユーザー指定)。
local FLASH_SECONDS = (type(DDRWheelAppearance)=="table" and DDRWheelAppearance.BarFade) or 5 / 30   -- Reference: white ends at 8/30s after a 3/30s hold.
local FLASH_HOLD    = (type(DDRWheelAppearance)=="table" and DDRWheelAppearance.BarHold) or 3 / 30   -- フェードが始まる前に白いまま保つ時間(0.20 → 0.10)
local FLASH_ENABLE  = true
-- 縁のにじみ(ハロー)。バーの形をぼかした白(Graphics/MusicWheelItem/flash_bar.png)を加算合成で重ねる。
local HALO_ENABLE   = true
local HALO_ALPHA    = 1.0
local HALO_ZOOM     = 0.91   -- バー本体と同じ zoom(画像自体が一回り大きい)
local function GlowFlash(s)
	s:stoptweening():glow(1,1,1,1):sleep(FLASH_HOLD):linear(FLASH_SECONDS):glow(1,1,1,0)
end
local function HaloSprite()
	if not HALO_ENABLE then return Def.Actor{} end
	return Def.Sprite{
		Texture=THEME:GetPathG("","MusicWheelItem/flash_bar"),
		SetCommand=function(s,p) EventBar.Apply(s,p,"halo") end,
		InitCommand=function(s) s:y(2):zoom(HALO_ZOOM):blend("BlendMode_Add"):diffusealpha(0) end,
		WheelFlashCommand=function(s)
			s:stoptweening():diffusealpha(HALO_ALPHA):sleep(FLASH_HOLD):linear(FLASH_SECONDS):diffusealpha(0)
		end,
	}
end

-- 左右の八角形のクリアランプ。詳細は Graphics/MusicWheelItem/WideLamp.lua(2026-09-10)
local WideLamp = { LampFor = function() return nil end }
do
	local chunk = loadfile(THEME:GetPathG("","MusicWheelItem/WideLamp.lua"))
	local ok, m = pcall(function() return chunk and chunk() end)
	if ok and type(m) == "table" then WideLamp = m else Trace("[WideLamp] 読み込み失敗(ランプは出しません): " .. tostring(m)) end
end

-- ランプの調整値。八角形の内側は gold_normal.png(614x60)の実測で
-- 中心 x=40.5 / 572.5(画像中心 307 から ±266)、y=30、内径 約 30px。
-- 下の normal スプライトは zoom 0.91 / y 2 なので、内側フレーム座標では ±242 / y 2。
-- hex 画像(62x62、実体 約 35px)を 27px 前後にするので zoom 0.8。
-- 内側フレームは zoom 1.8(フォーカス中 2.2)なので、画面 1px ≒ 0.56(0.45)。
-- 2026-09-10 実機: 左を 0.5px 左へ / 右を 1px 右へ → 左 242.3 / 右 242.6。
local LAMP_X_LEFT   = 242.3
local LAMP_X_RIGHT  = 243.2   -- 2026-09-10 さらに 1px 右へ
local LAMP_Y        = 2
-- 2026-10-01: 本家どおり色を八角形の枠の内側に収める(内径 30px に対しランプの実体 約 44px)。
-- 0.8 → 0.59(normal 画像の zoom 0.91 と合わせて 30 x 0.95 / 44)。
local LAMP_ZOOM     = 0.76
-- Dedicated mask copied from the bar aperture, on the same pixel grid as the frame.
local SOLID_LAMP_ZOOM = 0.91
local SOLID_LAMP_X = { [1] = (574 - 307) * 0.91, [-1] = (40 - 307) * 0.91 }
local SOLID_LAMP_COLOR = { Failed = "#8E7733", Risky = "#FF374F", Cleared = "#FFEC00" }
local STROBE_PERIOD = 0.09   -- 難易度選択パネル(TwoPartDiff)と同値
local STROBE_ALPHA  = 0.7    -- 同上(FC 系だけ点滅。Cleared は点灯のみ)
-- ゴースト層(2026-09-10 ユーザー要望)。実体は WideLamp.lua の GhostFrame / GHOST_LAYERS
-- (難易度選択パネル TwoPartDiff と共通)。**FC 系(点滅あり)のランプにだけ付く。**
-- 振れ幅は内側フレーム座標(画面 5px ≒ 2.8)。
local GHOST_ENABLE  = true
-- フォーカス中(バーが大きくなり flash が重なる)も出す。八角形は normal 画像のものが
-- そのまま見えているので位置・大きさは子として一緒に拡大されるだけでよい。
local SHOW_ON_FOCUS = true

-- 左(-1)/ 右(+1)の八角形を担当するプレイヤー。VERSUS は左 = P1 / 右 = P2、1 人なら両側同じ。
local function PlayerForSide(side)
	local players = GAMESTATE:GetHumanPlayers()
	if players == nil or #players == 0 then return nil end
	if #players >= 2 then
		return (side < 0) and PLAYER_1 or PLAYER_2
	end
	return players[1]
end

-- ランプの判定と画像の差し替え(本体・ゴースト共通)。spr が画像を持つ Sprite。
local function RefreshLamp(spr, holder, side, ghost)
	local ok, err = pcall(function()
		if holder.section == nil or holder.section == "" then spr:visible(false) return end
		if holder.focus and not SHOW_ON_FOCUS then spr:visible(false) return end
		local pn = PlayerForSide(side)
		local lamp = nil
		if not holder.courseFolder then lamp = pn and WideLamp.LampFor(holder.section, pn) end
		if lamp == nil then spr:visible(false) return end
		if holder.lamp ~= lamp then
			holder.lamp = lamp
			-- 画像は難易度選択パネルと同じ引き方(_shared/grade hex/Cleared <名前>)
			if SOLID_LAMP_COLOR[lamp] then
				spr:Load(THEME:GetPathG("", "MusicWheelItem/solid_wide_lamp.png"))
			else
				spr:Load(THEME:GetPathG("_shared/grade hex/Cleared", lamp))
			end
			-- 2026-10-01: 本体は明滅させない(点滅はゴースト層の拡大で表す。→ WideLamp.lua)
			spr:stopeffect():diffuse(1,1,1,1)
			if WideLamp.ApplyBodyFade then WideLamp.ApplyBodyFade(spr, lamp) end
		end
		if SOLID_LAMP_COLOR[lamp] then
			spr:zoom(SOLID_LAMP_ZOOM):xy(holder.eventBar and EventBar.LampX(side) or SOLID_LAMP_X[side], LAMP_Y):diffuse(color(SOLID_LAMP_COLOR[lamp]))
		else
			spr:zoom(LAMP_ZOOM):xy(holder.eventBar and EventBar.LampX(side) or ((side < 0) and -LAMP_X_LEFT or LAMP_X_RIGHT), LAMP_Y)
		end
		spr:visible(true)
	end)
	if not ok then Trace("[WideLamp] Refresh で例外: " .. tostring(err)) end
end

-- 本体のランプ
local function LampSprite(side)
	local x = (side < 0) and -LAMP_X_LEFT or LAMP_X_RIGHT
	return Def.Sprite{
		InitCommand=function(s) s:x(x):y(LAMP_Y):zoom(LAMP_ZOOM):visible(false) end,
		SetCommand=function(s, p)
			if p == nil or p.Index == nil then return end
			s.eventBar = EventBar.Want(p)
			s.section = p.Text
			s.courseFolder = p.CourseFolder
			s.focus   = p.HasFocus
			s:playcommand("Refresh")
		end,
		-- 難易度が変わったら判定し直す(画面を抜けた後にも届き得るので pcall で捨てる)
		CurrentStepsP1ChangedMessageCommand=function(s) pcall(function() s:playcommand("Refresh") end) end,
		CurrentStepsP2ChangedMessageCommand=function(s) pcall(function() s:playcommand("Refresh") end) end,
		WideLampRefreshMessageCommand=function(s) pcall(function() s:playcommand("Refresh") end) end,
		RefreshCommand=function(s) RefreshLamp(s, s, side, nil) end,
		WheelFlashCommand=function(s) GlowFlash(s) end,
	}
end

-- ゴースト層(共通の WideLamp.GhostFrame に、この項目の Set / 難易度変更のフックを足す)
local function GhostFrame(side, layer)
	local x = (side < 0) and -LAMP_X_LEFT or LAMP_X_RIGHT
	local function getLamp(f)
		if f.courseFolder then return nil end
		if f.section == nil or f.section == "" then return nil end
		if f.focus and not SHOW_ON_FOCUS then return nil end
		local pn = PlayerForSide(side)
		return pn and WideLamp.LampFor(f.section, pn) or nil
	end
	if type(WideLamp.GhostFrame) ~= "function" then return Def.Actor{} end
	return WideLamp.GhostFrame({ x = x, y = LAMP_Y, zoom = LAMP_ZOOM }, layer, getLamp) .. {
		SetCommand=function(s, p)
			if p == nil or p.Index == nil then return end
			s.eventBar = EventBar.Want(p)
			s.section = p.Text
			s.courseFolder = p.CourseFolder
			s.focus   = p.HasFocus
			s:xy(s.eventBar and EventBar.LampX(side) or x,LAMP_Y)
			s:playcommand("Refresh")
		end,
		CurrentStepsP1ChangedMessageCommand=function(s) pcall(function() s:playcommand("Refresh") end) end,
		CurrentStepsP2ChangedMessageCommand=function(s) pcall(function() s:playcommand("Refresh") end) end,
		WideLampRefreshMessageCommand=function(s) pcall(function() s:playcommand("Refresh") end) end,
	}
end

-- DDR SELECTION のフォルダバナー(2026-09-23)。定義と調整値は Graphics/MusicWheelItem/BannerDef.lua。
-- 閉じているフォルダの下にだけ出す(開くと出さない)。後続の押し下げは GridPad が行う。
local FolderBanner = nil
do
	local chunk = loadfile(THEME:GetPathG("","MusicWheelItem/BannerDef.lua"))
	local ok, m = pcall(function() return chunk and chunk() end)
	if ok and type(m) == "table" then FolderBanner = m else Trace("[FolderBanner] 読み込み失敗(バナーは出しません): " .. tostring(m)) end
end
-- Banner and bar share the parent scale: focus enlarges them together.
local function BannerSprite()
	if FolderBanner == nil then return Def.Actor{} end
	return Def.Sprite{
		Name="EventOpeningBanner",
		InitCommand=function(s) s:valign(0):visible(false) end,
		SetCommand=function(s, p)
			if p == nil or p.Index == nil then return end
			s:stoptweening():valign(0):croptop(0):cropbottom(0):x(0):diffusealpha(1)
			local ok, err = pcall(function()
				local path = FolderBanner.WantFor(p.Text) and FolderBanner.PathFor(p.Text) or nil
				if path == nil then s:visible(false) return end
				if s.loaded ~= path then s.loaded = path s:Load(path) end
				local w = s:GetWidth()
				local z  = (w and w > 0) and (FolderBanner.BANNER_W / w) or 0.5
				s.bannerZoom=z
				s:zoom(z):y(FolderBanner.BANNER_TOP):visible(true)
			end)
			if not ok then Trace("[FolderBanner] Set で例外: " .. tostring(err)) s:visible(false) end
		end,
		EventFolderClosePrepareCommand=function(s,p)
			-- Cancel the moving parent's displacement: the image stays at its final position.
			s.closeCenterY=FolderBanner.BANNER_TOP+s:GetHeight()*(s.bannerZoom or .5)/2
			s:stoptweening():valign(.5):xy(p.DeltaX,s.closeCenterY+p.DeltaY):zoomy(0)
		end,
		EventFolderCloseCommand=function(s,p)
			s:stoptweening():linear(p.Seconds):xy(0,s.closeCenterY or FolderBanner.BANNER_TOP):zoomy(s.bannerZoom or .5)
		end,
		EventFolderCloseCancelCommand=function(s)
			s:stoptweening():valign(0):xy(0,FolderBanner.BANNER_TOP):zoomy(s.bannerZoom or .5)
		end,
		WheelFlashCommand=function(s) GlowFlash(s) end,
	}
end

-- 見出しの表示文字。詳細は Graphics/MusicWheelItem/SectionName.lua
local SectionNameChunk = loadfile(THEME:GetPathG("","MusicWheelItem/SectionName.lua"))
local SectionDisplayName = SectionNameChunk and SectionNameChunk()
	or setmetatable({}, { __call = function(_, g) return tostring(g or "") end })

-- IMPORTANT: 位置と zoom は「外側の枠」ではなく内側の ActorFrame に持たせる。
-- エンジンが NormalPart 本体(外側)の位置を書き戻す可能性があるため、
-- 参考実装(XX--STARLiGHT の Song NormalPart)と同じく 1 枚かぶせる。
-- zoom と xy は同じアクターに置くこと(自分の zoom は自分の xy を拡大しない)。
return Def.ActorFrame {
	Def.ActorFrame {
		-- 登場の白発光。並び替え(SortOn)のときだけ。
		-- playcommand は子全員に届くので、白くしたい子が各自 WheelFlashCommand を持つ。
		SortOnCommand=function(self) if FLASH_ENABLE then self:playcommand("WheelFlash") end end,
		WheelFlashAllMessageCommand=function(self)
			if FLASH_ENABLE then pcall(function() self:playcommand("WheelFlash") end) end
		end,
		SetMessageCommand=function(self,params)
			-- Index を持たない Set が来ることがある。そのまま進めると位置を 0 に戻してしまう。
			if params.Index == nil then
				return
			end
			-- IMPORTANT: zoom の前に必ず stoptweening する(2026-09-09 ②)。
			-- 直前の Apply が張った linear(0.1) がまだ残っていると、zoom() は**その
			-- トゥイーンの行き先**に書かれ、直後の Apply の stoptweening() が行き先ごと
			-- 捨てる。結果、フォーカスが 0.1 秒以内に通り過ぎた項目が拡大したまま残る
			-- (上下同時押しでフォルダを閉じたときに隣のワイドバーが大きいまま、の正体)。
			self:stoptweening();
			self:zoom((params.HasFocus and 2.2 or 1.8) * (EventBar.Want(params) and FolderBanner.EVENT_SCALE or 1));
			GridPad.Apply(self, params, "SectionCollapsed", 0, 0);
		end,
		-- バナーはバーより先に足す(= バーの下に描かれる。本家はバーの下端がバナーに少しかぶる)
		BannerSprite();
		Def.Sprite{
			Texture=THEME:GetPathG("","MusicWheelItem/"..Model().."normal"),
            SetMessageCommand=function(s,p)
                if not p or p.Index==nil then return end
                EventBar.Apply(s,p,'normal')
            end,
			InitCommand=function(s) s:y(2):zoom(0.91) end,
			WheelFlashCommand=function(s) GlowFlash(s) end,
		};
		Def.Sprite{
			Texture=THEME:GetPathG("","MusicWheelItem/"..Model().."flash"),
			InitCommand=function(s) s:y(2) end,
			SetMessageCommand=function(s,params)
				EventBar.Apply(s,params,'flash')
				s:diffusealpha(params.HasFocus and 1 or 0):diffuseramp():effectcolor1(color("1,1,1,0.2")):effectcolor2(color("1,1,1,1")):effectperiod(0.5)
			end;
		};
		LampSprite(-1);
		LampSprite(1);
		(GHOST_ENABLE and WideLamp.GHOST_LAYERS) and GhostFrame(-1, WideLamp.GHOST_LAYERS[1]) or Def.Actor{};
		(GHOST_ENABLE and WideLamp.GHOST_LAYERS) and GhostFrame(1, WideLamp.GHOST_LAYERS[1]) or Def.Actor{};
		(GHOST_ENABLE and WideLamp.GHOST_LAYERS and WideLamp.GHOST_LAYERS[2]) and GhostFrame(-1, WideLamp.GHOST_LAYERS[2]) or Def.Actor{};
		(GHOST_ENABLE and WideLamp.GHOST_LAYERS and WideLamp.GHOST_LAYERS[2]) and GhostFrame(1, WideLamp.GHOST_LAYERS[2]) or Def.Actor{};
		LoadFont("_dfghsgothic-w9 20px")..{
			InitCommand=function(s) s:maxwidth(320) end,
			WheelFlashCommand=function(s) GlowFlash(s) end,
			SetCommand=function(self,params)
				-- IMPORTANT: stoptweening ではなく finishtweening(2026-09-23)。
				-- 並び替え直後の WheelFlash(glow 1 → 0.3 秒で 0)の途中に Set が来ると、
				-- stoptweening が glow を 1 のまま置き去りにして**文字が白いまま固定**される
				-- (DDR SELECTION の金グラデが「1 プレイ後にしか出ない」正体)。
				self:finishtweening();
				self:settext(SectionDisplayName(params.Text, params)):zoom(EventBar.TextZoom(params)):y(EventBar.TextY(params));
				-- 見出しの色(DDR SELECTION は金グラデ)。判定と色は SectionName.lua に集約。
				if SectionDisplayName.ApplyColor then SectionDisplayName.ApplyColor(self, params) end

			end;
		  };
		Def.Sprite{ Texture=THEME:GetPathG("","_shared/"..Model().."cursor"),
			InitCommand=function(s) s:x(-287):zoom(0.85) end, 
			SetCommand=function(s,p) s:bounce():effectmagnitude(12,0,0):effectperiod(0.8)
				if p.Index ~= nil then
					s:x(EventBar.CursorX(p,-1)):y(EventBar.CursorY(p)):visible(p.HasFocus):diffusealpha(1);
				end
			end,
			StartSelectingStepsMessageCommand=function(s) s:diffusealpha(0) end,
		};
		Def.Sprite{ Texture=THEME:GetPathG("","_shared/"..Model().."cursor"),
			InitCommand=function(s) s:x(287):zoom(0.85):rotationy(180) end, 
			SetCommand=function(s,p) s:bounce():effectmagnitude(-12,0,0):effectperiod(0.8)
				if p.Index ~= nil then
					s:x(EventBar.CursorX(p,1)):y(EventBar.CursorY(p)):visible(p.HasFocus):diffusealpha(1);
				end
			end,
			StartSelectingStepsMessageCommand=function(s) s:diffusealpha(0) end,
		};
		HaloSprite();
	};
};
