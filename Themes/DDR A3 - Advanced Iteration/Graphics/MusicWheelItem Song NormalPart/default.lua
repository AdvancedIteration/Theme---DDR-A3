local grade = Def.ActorFrame{}
local flareGroup = Def.ActorFrame{ Name="FlareBadges" }
local FLARE_BADGE_ZOOM = 0.1 -- 320x360 high-resolution badge; quarter of the former 0.4 scale.
local cursor = Def.ActorFrame{};
local diff = Def.ActorFrame{ Name="DifficultyBadges" };
local shock = Def.ActorFrame{ Name="ExtraBadges" };   -- ショックアローバッジ(2026-09-12。shock.lua)
local top

-- LONG 曲バッジ(2026-09-12。Legacy 由来。song:IsLong() の曲に _shared/<model>long を出す)
-- DDR SELECTION の帯(ジャケット上部のバージョン名)と NEW バッジの抑止。定義は Graphics/MusicWheelItem/BannerDef.lua
local BannerDef = nil
do
	local chunk = loadfile(THEME:GetPathG("","MusicWheelItem/BannerDef.lua"))
	local ok, m = pcall(function() return chunk and chunk() end)
	if ok and type(m) == "table" then BannerDef = m else Trace("[FolderBanner] 読み込み失敗(帯は出しません): " .. tostring(m)) end
end
local LONG_BADGE_ENABLE = true
local LONG_BADGE_X = 44      -- ジャケットの右下(左下はフレアバッジが使う)
local LONG_BADGE_Y = 36
local LONG_BADGE_ZOOM = 0.3
local MARATHON_BADGE_SCALE = 0.25 -- common 600x640 asset, four times the LONG canvas
-- ショックアローバッジの位置(難易度バッジの直下。Legacy と同じ)
local SHOCK_BADGE_DY = 30

-- Shared measured appearance; old screens without the helper remain usable.
local Appearance = type(DDRWheelAppearance)=="table" and DDRWheelAppearance or nil
local FLASH_ENABLE = true

-- グリッド配置の調整値
local GRID_COL_X = 304   -- 列の横間隔
local GRID_ROW_Y = 105   -- 行の縦位置 兼 列ごとの縦送りの打ち消し量。
                         -- metrics.ini [MusicWheel] ItemTransformFunction の
                         -- y 係数と必ず一致させること(ズレると行が傾く)。

-- 3列グリッドの行揃え(食い込み対策)。詳細は Graphics\MusicWheelItem\GridPad.lua
local GridPadChunk = loadfile(THEME:GetPathG("","MusicWheelItem/GridPad.lua"))
local GridPad = GridPadChunk and GridPadChunk() or {
	Offset = function() return 0, 0 end,
	Note = function() end,
	CustomIndex = function() return nil end,
	Apply = function(actor, params, tag, addX, addY) actor:xy(addX or 0, addY or 0) end,
}

local function quadButton(z)
	local t = Def.Quad{
		InitCommand= function(self) 
			self:z(z)
		end;
		MouseLeftClickMessageCommand = function(self)
			-- Broadcasts also reach hidden cards. STARLiGHT's optional mouse helpers
			-- are not bundled with this theme; never call missing globals.
			if not self:GetVisible() or type(isOver) ~= "function" or type(addPressedActors) ~= "function" then return end
			if isOver(self) then
				addPressedActors(self)
			end
		end;
		TopPressedCommand = function(self)
		end;
	}

	return t
end

-- 最前面がポップアップ等で MusicWheel を引けないときは、最後に得た値を使う
-- (ポップアップの間は展開中のフォルダが変わらない)。以前は nil エラーになり、
-- ↔ ポップアップの裏でホイールが回ると毎秒 300 件のログになっていた(実機 2026-09-03。
-- 回り続ける方は ScreenSelectMusic decorations/InputHandler.lua の PopupOpened で止めている)。
local lastExpandedIndex = nil
local function GetExpandedSectionIndex()
	local top = SCREENMAN:GetTopScreen()
	local ok, hasWheel = pcall(function() return top ~= nil and type(top.GetMusicWheel) == "function" end)
	if not ok or not hasWheel then return lastExpandedIndex end
	local mWheel = top:GetMusicWheel()
	local curSections = mWheel:GetCurrentSections()
	lastExpandedIndex = nil
	for i=1, #curSections do
		if curSections[i] == GAMESTATE:GetExpandedSectionName() then
			lastExpandedIndex = i-1
			break
		end
	end
	return lastExpandedIndex
end

function IndexStage(param)
	if GAMESTATE:IsExtraStage() or GAMESTATE:IsExtraStage2() then
		return param.Index ~= nil
	else
		return GetExpandedSectionIndex()
	end
end

function IndexStage2(param)
	if GAMESTATE:IsExtraStage() or GAMESTATE:IsExtraStage2() then
		return param.Index
	else
		return param.Index-GetExpandedSectionIndex()-1
	end
end


-- 列(0=左 / 1=中 / 2=右)ごとの位置。
-- 縦は「1 列進むごとにエンジンの縦送りをちょうど打ち消す」形にして 1 行に揃える。
-- dx / dy は GridPad が返す行揃えの補正(食い込み対策・隙間・中央補正)。
local function SetXYPosition(self, param)
	if IndexStage(param) then
		local column = IndexStage2(param) % 3
		GridPad.Apply(self, param, "Song", (column - 1) * GRID_COL_X, (1 - column) * GRID_ROW_Y)
	end
end

for i=1,2 do
	cursor[#cursor+1] = Def.Sprite{
		Texture=THEME:GetPathG("","_shared/"..Model().."cursor"),
		InitCommand=function(s) s:x(i==1 and -114 or 114):zoom(0.85):rotationy(i==2 and 180 or 0) end,
		SetMessageCommand=function(s,p)
			if p.Index then
				s:visible(p.HasFocus)
				if p.HasFocus then
					s:bounce():effectmagnitude(i==1 and 12 or -12,0,0):effectperiod(1)
				else
					s:stopeffect()
				end
			end
		end
	};
end

local function RevealBadge(name,x,y,child)
	return Def.ActorFrame{
		Name=name,
		InitCommand=function(s) s:xy(x,y) end,
		WheelDetailsScaleCommand=function(s,p)
			s:zoomy(math.max(0,math.min(1,tonumber(p and p.growth) or 1)))
		end,
		child,
	}
end

for i,pn in pairs(GAMESTATE:GetEnabledPlayers()) do 
	grade[#grade+1] = loadfile(THEME:GetPathG("MusicWheelItem","Song NormalPart/grade.lua"))(pn)..{
		InitCommand=function(s) s:xy(-5,3.4):zoomy(1.13) end,
	};
	flareGroup[#flareGroup+1] = RevealBadge("FlareReveal"..tostring(pn),pn==PLAYER_1 and -84 or 80,38,
		loadfile(THEME:GetPathG("MusicWheelItem","Song NormalPart/flare_badge.lua"))(pn)..{
			InitCommand=function(s) s:zoom(FLARE_BADGE_ZOOM) end,
		})
	diff[#diff+1] = RevealBadge("DifficultyReveal"..tostring(pn),pn==PLAYER_1 and -74 or 74,-36,
		loadfile(THEME:GetPathG("MusicWheelItem","Song NormalPart/diff.lua"))(pn))
	local shockChunk = loadfile(THEME:GetPathG("MusicWheelItem","Song NormalPart/shock.lua"))
	if shockChunk then
        shock[#shock+1] = RevealBadge("ShockReveal"..tostring(pn),pn==PLAYER_1 and -74 or 74,-36+SHOCK_BADGE_DY,
            shockChunk(pn))
	end
end;


	-- LONG バッジ
	shock[#shock+1] = LONG_BADGE_ENABLE and RevealBadge("LongReveal",LONG_BADGE_X,LONG_BADGE_Y,Def.Sprite{
		Texture=THEME:GetPathG("","_shared/"..Model().."long"),
		InitCommand=function(s) s:visible(false):zoom(LONG_BADGE_ZOOM) end,
		SetMessageCommand=function(s,p)
			local song = p.Song
			local info = type(DDRStageSongInfo)=="function" and DDRStageSongInfo(song)
			s:visible(info and info.kind=="LONG" or false)
		end,
	}) or Def.Actor{};
	-- Approved B (red-purple) is the same bitmap on both model palettes and engines.
	shock[#shock+1] = LONG_BADGE_ENABLE and RevealBadge("MarathonReveal",LONG_BADGE_X,LONG_BADGE_Y,Def.Sprite{
		Name="MarathonBadge",
		Texture=THEME:GetPathG("", "_shared/marathon.png"),
		InitCommand=function(s)
			s:visible(false):zoom(LONG_BADGE_ZOOM * MARATHON_BADGE_SCALE)
		end,
		SetMessageCommand=function(s,p)
			local info=type(DDRStageSongInfo)=="function" and DDRStageSongInfo(p and p.Song)
			s:visible(info and info.kind=="MARATHON" or false)
		end,
	}) or Def.Actor{};

local card = Def.ActorFrame{
    InitCommand=function(self) self.entryPrepared=false end,
	OnCommand = function(self)
		top = SCREENMAN:GetTopScreen()
	end;
		-- 登場の白発光。並び替え(SortOn)とフォルダを開いたとき(WheelFolderOpened)。
	-- WheelFlashAll は「同じソートのまま画面に入り直した」ときにテーマが送る(InputHandler)。
	SortOnCommand=function(self) if FLASH_ENABLE then self:playcommand("WheelFlash") end end,
	WheelFlashAllMessageCommand=function(self)
		if FLASH_ENABLE then pcall(function() self:playcommand("WheelFlash") end) end
	end,
	WheelFolderOpenedMessageCommand=function(self)
		if not FLASH_ENABLE then return end
		pcall(function()
			self:playcommand("WheelFlash", { open = true })
		end)
	end,
	SetMessageCommand=function(self,params)
		local index = params.Index
		
		if index ~= nil then
			-- IMPORTANT: zoom の前に必ず stoptweening する(2026-09-09 ②)。
			-- 直前の Apply の linear(0.1) が残っていると zoom() がその行き先に書かれ、
			-- 次の Apply の stoptweening() で捨てられて拡大したまま残る。
			self:stoptweening();
			self:zoom(params.HasFocus and 2 or 1.7);
			self:name(tostring(params.Index))
			-- 位置は最後。Apply が張るトゥイーンに zoom を巻き込まないため。
			SetXYPosition(self, params)
		end
	end;
	quadButton(1)..{
		InitCommand=function(s) s:visible(false) end,
		TopPressedCommand=function(self)
			local parent = self:GetParent()
			if parent:GetName() == "WheelContent" then parent = parent:GetParent() end
			local newIndex = tonumber(parent:GetName())
			local wheel = SCREENMAN:GetTopScreen():GetChild("MusicWheel")
			local size = wheel:GetNumItems()
			local move = newIndex-wheel:GetCurrentIndex()

		if math.abs(move)>math.floor(size/2) then
			if newIndex > wheel:GetCurrentIndex() then
				move = (move)%size-size
			else
				move = (move)%size
			end
		end

		wheel:Move(move)
		wheel:Move(0)

		-- TODO: play sounds.
		if move == 0 and wheel:GetSelectedType() == 'WheelItemDataType_Section' then
			if wheel:GetSelectedSection() == curFolder then
				wheel:SetOpenSection("")
				curFolder = ""
			else
				wheel:SetOpenSection(wheel:GetSelectedSection())
				curFolder = wheel:GetSelectedSection()
			end
		end
	end,
	};
	Def.Sprite{
		Texture=Model().."card",
		InitCommand=function(s) s:zoom(0.94) end,
	};
	Def.Sprite{
		InitCommand=function(s) s:zoom(0.94) end,
		SetCommand=function(s,p)
			local song = p.Song;
			if song then
				local songtit = song:GetDisplayMainTitle();
				if GoldenLeagueSong[songtit] ~= nil then
					local GoldenLeagueSong = GoldenLeagueSong[songtit];
					s:Load(THEME:GetPathG("","MusicWheelItem Song NormalPart/"..GoldenLeagueSong));
				else
					s:Load(THEME:GetPathG("","_blank"));
				end
			end
		end,
	};
	Def.ActorFrame{
		Name="Highlights",
		InitCommand=function(s) s:x(-4) end,
		SetMessageCommand=function(self, params)
			if params.Index ~= nil then
				self:visible( params.HasFocus );
			end
		end;
		Def.Sprite{
			Texture=Model().."high",
			InitCommand=function(s) s:zoom(0.94):x(5)
				s:diffuseramp():effectcolor1(color("1,1,1,0.2")):effectcolor2(color("1,1,1,1")):effectperiod(0.5)
			end,
		};
		Def.ActorFrame{
			Name="cardcursor",
			InitCommand=function(s) s:diffuseramp():effectcolor1(color("1,1,1,0")):effectcolor2(color("1,1,1,1")):effectperiod(0.5) end,
			Def.Sprite{
				Texture=Model().."line",
				InitCommand=function(s) s:zoom(0.94):x(5)
					s:thump(1):effectmagnitude(1.1,1,0):effectperiod(0.5) 
				end,
			};
		};
	};
	Def.Sprite{
		Name="NewBadge",
		Texture=Model().."New",
        WheelFlashCommand=function(s,p) if Appearance then Appearance.Badge(s,p) end end,
        WheelRevealClearCommand=function(s) if Appearance then Appearance.ResetBadge(s) end end,
		InitCommand=function(s) s:visible(false):xy(90,-67):halign(1,1):zoom(0.5) end,
		SetMessageCommand=function(s,p)
            if Appearance then Appearance.ResetBadge(s) end
			local song = p.Song
			if song then
				-- DDR SELECTION のフォルダでは NEW バッジを出さない(2026-09-23 ユーザー指定。帯と重なる)
				local sel = (BannerDef ~= nil) and BannerDef.IsSelectionSort() or false
				s:visible((not sel) and PROFILEMAN:IsSongNew(song))
			end
		end,
	};
	Def.ActorFrame{
		Def.Sprite{
			Name="Banner",
			JacketReleaseCommand=function(s)
				if s._releaseJacket then s._releaseJacket(s) end
			end,
			InitCommand=function(s) s:xy(-2.5,-1.5) end,
			SetMessageCommand=function(s,p)
				local song = p.Song;
				if song then
					local path = GetJacketPath(song)
					if s.loadedJacketPath ~= path then
						if type(DDRSelectJacketLoad) == "function" then
							local ok, hit = pcall(DDRSelectJacketLoad, s, path)
							if not ok then
								Trace("[SelectJacketCache] failed " .. tostring(hit))
								if s._releaseJacket then s._releaseJacket(s) end
								s._jacketDirect=true
								s:Load(path)
							end
						else
							if s._releaseJacket then s._releaseJacket(s) end
							s:Load(path); s._jacketDirect=true
						end
						s.loadedJacketPath = path
					end
				end
				s:setsize(103,103)
			end,
		};
		
	};
	-- ジャケット上部のピンク帯(バージョン名)。DDR SELECTION のソートでだけ。定義は BannerDef.lua
	-- IMPORTANT: ジャケット(Banner)より後に足す(= 上に描く)。前に置くと帯の下にはみ出したロゴが
	--   ジャケットに隠れる(2026-09-23 実機)。曲名・ランプ・難易度バッジ・白発光よりは下
	Def.Sprite{
		Name="VersionBand",
        WheelFlashCommand=function(s,p) if Appearance then Appearance.Badge(s,p) end end,
        WheelRevealClearCommand=function(s) if Appearance then Appearance.ResetBadge(s) end end,
		InitCommand=function(s) s:visible(false):valign(0); s.appearanceVersionBand=true end,
		SetMessageCommand=function(s,p)
			if p.Index == nil then return end
            if Appearance then Appearance.ResetBadge(s) end
			local ok, err = pcall(function()
				local path = (BannerDef ~= nil and p.Song) and BannerDef.BandPathFor(p.Song) or nil
				if path == nil then s:visible(false) return end
				if s.loaded ~= path then s.loaded = path s:Load(path) end
				local w = s:GetWidth()
				local z = (w and w > 0) and (BannerDef.BAND_W / w) or 0.4
				s:zoom(z):xy(0,BannerDef.BAND_TOP):visible(true)
                -- Refresh the home even if a previous non-selection card hid
                -- this same actor while its remembered home was still (0,0).
                s.appearanceBadgeX,s.appearanceBadgeY=0,BannerDef.BAND_TOP
			end)
			if not ok then Trace("[FolderBanner] 帯の Set で例外: " .. tostring(err)) s:visible(false) end
		end,
	};
	Def.ActorFrame{
		InitCommand=function(s) s:x(1):y(67) end,
		Def.BitmapText{
			Font="_helveticaneuelt w1g 75 bd 24px",
			InitCommand=function(s) s:zoom(0.6):maxwidth(260) end,
			SetMessageCommand=function(s,p)
				local song = p.Song
				if song then
					s:settext(song:GetDisplayMainTitle()):diffuse(SongAttributes.GetMenuColor(song)):strokecolor(color("0.15,0.15,0.0,0.9"))
					-- ENCORE : GALAXY の Encore の対象曲(鳳)だけ曲名を赤字に(→ Scripts/07 Galaxy.lua)
					if type(GalaxyIsEncoreTargetSong) == "function" and GalaxyIsEncoreTargetSong(song) then
						s:diffuse(color(ENCORE_TITLE_COLOR or "#FF2A2A"))
					end
				end
			end;
		};
	};
	Def.ActorFrame{
		Name="Clear Bases",
		Def.Sprite{
			Texture=THEME:GetPathG("MusicWheelItem Song","NormalPart/cleared"),
			InitCommand=function(s) s:xy(54.9,3) end,
		};
		Def.Sprite{
			Texture=THEME:GetPathG("MusicWheelItem Song","NormalPart/cleared"),
			InitCommand=function(s) s:xy(-60,3):zoomx(-1) end,
		};
		grade;
	};
	flareGroup;
	diff;
	shock;

	cursor;
    -- The reference begins with a filled square, not a white card outline.
    Def.Sprite{
        Name="WheelFlash",
        Texture=THEME:GetPathG("","_doors/jacket flash.png"),
        InitCommand=function(s) s:xy(-2.5,-1.5):zoom(Appearance and Appearance.WhiteZoom or 0.96):diffusealpha(0) end,
        WheelRevealHoldCommand=function(s) s:stoptweening():diffusealpha(1) end,
        WheelRevealClearCommand=function(s) s:stoptweening():diffusealpha(0) end,
        WheelFlashCommand=function(s,p)
            if Appearance then Appearance.White(s,p) else s:stoptweening():diffusealpha(0) end
        end,
    };

}

-- 同じカードのフォーカス移動では外観の選択状態だけを変える。
-- Set/SetMessageを再送しないため画像・曲名・成績・各バッジを再設定しない。
-- レイアウト／倍率／点滅の仕様は従来のSetMessageハンドラをそのまま使う。
card.WheelFocusCommand = card.SetMessageCommand
for _, arrow in ipairs(cursor) do arrow.WheelFocusCommand = arrow.SetMessageCommand end
for _, child in ipairs(card) do
	if child.Name == "Highlights" then child.WheelFocusCommand = child.SetMessageCommand end
end

-- Keep the existing contents and their ordering together so an opening folder can
-- paint only its white silhouette without loading any new jacket or score badge.
local content = Def.ActorFrame{ Name = "WheelContent" }
for i = #card, 2, -1 do
	local child = card[i]
	if child.Name ~= "WheelFlash" and child.Name ~= "WheelHalo" then
		table.insert(content, 1, table.remove(card, i))
	end
end
table.insert(card, 2, content)
-- The initial pulse is a sibling; the following haze belongs to the growing
-- contents. Each layer becomes invisible as soon as growth is complete.
content[#content+1]=Def.Quad{
    Name="JacketHaze",
    InitCommand=function(s) s:xy(-2.5,-1.5):zoomto(103,103):diffuse(1,1,1,0):visible(false) end,
}
content[#content+1]=Def.Sprite{
    Name="FrameHaze", Texture=Model().."card",
    InitCommand=function(s) s:zoom(0.94):diffusealpha(0):glow(1,1,1,0):visible(false) end,
}
content[#content+1]=Def.Sprite{
    Name="GrowingHaze", Texture=THEME:GetPathG("","MusicWheelItem/flash_card.png"),
    InitCommand=function(s) s:zoom(0.94):blend("BlendMode_Add"):diffusealpha(0):visible(false) end,
}
local setAppearance=card.SetMessageCommand
card.SetMessageCommand=function(self,p)
    if p and p.Index~=nil and not self.revealPrepared and not self.entryPrepared and Appearance then Appearance.ResetContent(self:GetChild("WheelContent")) end
    setAppearance(self,p)
end
card.WheelFlashCommand=function(self,p)
    if self.entryPrepared==true then self.entryPrepared=false;self:GetChild("WheelContent"):visible(true) end
    if Appearance then Appearance.Content(self:GetChild("WheelContent"),p,self:GetChild("WheelFlash")) end
end
card.WheelRevealPrepareCommand = function(self, p)
	self:playcommand("WheelFocus", p)
    if Appearance then Appearance.ResetContent(self:GetChild("WheelContent")) end
    self.revealPrepared=true
    self.revealHeldAt=GetTimeSinceStart()
	self:GetChild("WheelContent"):stoptweening():visible(false)
	self:playcommand("WheelRevealHold")
end
card.WheelRevealFinishCommand = function(self)
    -- The loading phase has already painted the white square. Do not hold it again.
    local held=Appearance and Appearance.WhiteHold or 0
    self.revealPrepared,self.revealHeldAt=nil,nil
    self:GetChild("WheelContent"):visible(true)
    self:playcommand("WheelFlash",{whiteHeld=held})
end
card.WheelRevealCancelCommand = function(self)
    self.entryPrepared=false
    self.revealPrepared,self.revealHeldAt=nil,nil
    if Appearance then Appearance.ResetContent(self:GetChild("WheelContent")) end
	self:GetChild("WheelContent"):visible(true)
	self:playcommand("WheelRevealClear")
end
-- Entry uses the folder-opening card timeline without touching wheel bars/buttons.
card.WheelJacketsEntryPrepareMessageCommand=function(self)
    if Appearance then Appearance.ResetContent(self:GetChild("WheelContent")) end
    self.entryPrepared=true
    self:GetChild("WheelContent"):stoptweening():visible(false)
    self:playcommand("WheelRevealHold")
end
card.WheelJacketsEntryFinishMessageCommand=function(self)
    if self.entryPrepared~=true then return end
    self.entryPrepared=false
    self:playcommand("WheelRevealFinish")
end
card.WheelJacketsEntryCancelMessageCommand=function(self)
    if self.entryPrepared==true then self:playcommand("WheelRevealCancel") end
end

return card
