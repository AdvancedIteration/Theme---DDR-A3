local FolderBanner = assert(loadfile(THEME:GetPathG('', 'MusicWheelItem/BannerDef.lua')))()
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

-- 見出しの表示文字。詳細は Graphics/MusicWheelItem/SectionName.lua
local SectionNameChunk = loadfile(THEME:GetPathG("","MusicWheelItem/SectionName.lua"))
local SectionDisplayName = SectionNameChunk and SectionNameChunk()
	or setmetatable({}, { __call = function(_, g) return tostring(g or "") end })

-- IMPORTANT: 位置と zoom は「外側の枠」ではなく内側の ActorFrame に持たせる。
-- エンジンが NormalPart 本体(外側)の位置を書き戻す可能性があるため、
-- 参考実装(XX--STARLiGHT の Song NormalPart)と同じく 1 枚かぶせる。
-- zoom と xy は同じアクターに置くこと(自分の zoom は自分の xy を拡大しない)。
-- 登場の白発光(2026-09-10)。並び替え(SortOn)のときだけ(開いた直後は本家も光らない)。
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

return Def.ActorFrame {
	Def.ActorFrame {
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
			GridPad.Apply(self, params, "SectionExpanded", 0, 0);
		end,
		-- Retain the advertisement image briefly while the folder opens.
		Def.Sprite{
			Name="EventClosingBanner",
			InitCommand=function(s) s:valign(0):visible(false) end,
			SetCommand=function(s,p)
				if not p or p.Index==nil then return end
				s:stoptweening():visible(false):diffusealpha(0)
				s.bannerPath = EventBar.Want(p) and FolderBanner.PathFor(p.Text) or nil
				if not s.bannerPath then return end
				if s.loaded~=s.bannerPath then s:Load(s.bannerPath);s.loaded=s.bannerPath end
				local w=s:GetWidth()
				s:zoom(w>0 and FolderBanner.BANNER_W/w or .5):y(FolderBanner.BANNER_TOP)
			end,
			EventFolderOpenPrepareCommand=function(s)
				s:stoptweening():visible(s.bannerPath~=nil):diffusealpha(1)
			end,
			EventFolderOpenCommand=function(s,p)
				s:stoptweening():linear(math.min(.10,p.Seconds)):diffusealpha(0):queuecommand("EventBannerHide")
			end,
			EventBannerHideCommand=function(s) s:visible(false) end,
			EventFolderOpenCancelCommand=function(s) s:stoptweening():visible(false):diffusealpha(0) end,
		};
		Def.Sprite{
			Texture=THEME:GetPathG("","MusicWheelItem/"..Model().."selected"),
            SetMessageCommand=function(s,p)
                if not p or p.Index==nil then return end
                EventBar.Apply(s,p,'selected')
            end,
			InitCommand=function(s) s:y(2):zoom(0.91) end,
			WheelFlashCommand=function(s) GlowFlash(s) end,
		};
		-- Keep the selected gold header while its cyan open state fades in.
		Def.Sprite{
			Texture=THEME:GetPathG("","MusicWheelItem/"..Model().."normal"),
			InitCommand=function(s) s:y(2):zoom(0.91):diffusealpha(0) end,
			SetMessageCommand=function(s,p)
				if not p or p.Index==nil then return end
				EventBar.Apply(s,p,'normal')
				s:stoptweening():diffusealpha(0)
			end,
			EventFolderOpenCancelCommand=function(s) s:stoptweening():diffusealpha(0) end,
			EventFolderOpenPrepareCommand=function(s) s:stoptweening():diffusealpha(1) end,
			EventFolderOpenCommand=function(s,p)
				s:stoptweening():diffusealpha(1):linear(p.Seconds):diffusealpha(0)
			end,
		};
		Def.Sprite{
			Texture=THEME:GetPathG("","MusicWheelItem/"..Model().."flash"),
			InitCommand=function(s) s:y(2) end,
			SetMessageCommand=function(s,params)
				EventBar.Apply(s,params,'flash')
				s:diffusealpha(params.HasFocus and 1 or 0):diffuseramp():effectcolor1(color("1,1,1,0.2")):effectcolor2(color("1,1,1,1")):effectperiod(0.5)
			end;
		};
		LoadFont("_dfghsgothic-w9 20px")..{
			InitCommand=function(s) s:maxwidth(320):diffuse(Color.Black) end,
			EventFolderOpenCancelCommand=function(s) s:finishtweening():diffuse(Color.Black) end,
			EventFolderOpenPrepareCommand=function(s) s:finishtweening():diffuse(1,1,1,1) end,
			EventFolderOpenCommand=function(s,p)
				s:finishtweening():diffuse(1,1,1,1):linear(p.Seconds):diffuse(Color.Black)
			end,
			SetCommand=function(self,params)
				-- IMPORTANT: stoptweening ではなく finishtweening(2026-09-23)。
				-- 並び替え直後の WheelFlash(glow 1 → 0.3 秒で 0)の途中に Set が来ると、
				-- stoptweening が glow を 1 のまま置き去りにして**文字が白いまま固定**される
				-- (DDR SELECTION の金グラデが「1 プレイ後にしか出ない」正体)。
				self:finishtweening();
				self:settext(SectionDisplayName(params.Text, params)):zoom(EventBar.TextZoom(params)):y(EventBar.TextY(params));
				-- 見出しの色。判定と色は SectionName.lua に集約。
				-- 開いているフォルダ(SectionExpanded)は色付きの帯の上なので、どのソートでも黒。
				if SectionDisplayName.ApplyColor then SectionDisplayName.ApplyColor(self, params, true) end

			end;
		  };
		Def.Sprite{ Texture=THEME:GetPathG("","_shared/"..Model().."cursor"),
			InitCommand=function(s) s:x(-287):zoom(0.85) end, 
			SetCommand=function(s,p) s:bounce():effectmagnitude(12,0,0):effectperiod(0.8)
				if p.Index ~= nil then
					s:x(EventBar.CursorX(p,-1)):visible(p.HasFocus):diffusealpha(1);
				end
			end,
			StartSelectingStepsMessageCommand=function(s) s:diffusealpha(0) end,
		};
		Def.Sprite{ Texture=THEME:GetPathG("","_shared/"..Model().."cursor"),
			InitCommand=function(s) s:x(287):zoom(0.85):rotationy(180) end, 
			SetCommand=function(s,p) s:bounce():effectmagnitude(-12,0,0):effectperiod(0.8)
				if p.Index ~= nil then
					s:x(EventBar.CursorX(p,1)):visible(p.HasFocus):diffusealpha(1);
				end
			end,
			StartSelectingStepsMessageCommand=function(s) s:diffusealpha(0) end,
		};
		HaloSprite();
	};
};
