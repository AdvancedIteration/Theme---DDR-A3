--Code from home theme (StepMania 5.1new)
-- どのプレイヤーの Trail を描くか。LoadActor(path, pn) で渡す(_CourseWheel.lua)。
-- 渡されなければ従来どおりマスタープレイヤー。エンジンは項目ごとに参加プレイヤーぶんの
-- SetSong を送ってくる(params.PlayerNumber 付き)ので、自分のぶんだけ受ける。
local pn = ...
local function ListPlayer()
	return pn or GAMESTATE:GetMasterPlayerNumber()
end

local ROW_PX, VISIBLE_ROWS = 33, 4
local START_HOLD, END_HOLD, SEC_PER_ROW = 2.5, 3, 1.2
-- Displayの文字中心は-36。既存の枠の黒い内側に収まる上下端（zoom前）。
local WINDOW_TOP, WINDOW_BOTTOM = -48, 76
local MASK_SIZE = 1000
local FIRST_CENTER = (VISIBLE_ROWS - 1) / 2
local transform = function(self,offsetFromCenter,itemIndex,numItems)
	-- ActorScrollerはitemIndex=-1／numItemsで上下のマスクQuadにも同じtransformを呼ぶ。
	if itemIndex == -1 or itemIndex == numItems then
		self:xy(0, itemIndex == -1 and WINDOW_TOP - MASK_SIZE/2 or WINDOW_BOTTOM + MASK_SIZE/2)
			:diffusealpha(1):MaskSource(itemIndex ~= -1)
		return
	end
	self:y((offsetFromCenter + FIRST_CENTER) * ROW_PX):diffusealpha(1)
end

-- 出現は並び替えと同じ「潰れた状態から Y が開く」動きにする
-- (metrics.ini [MusicWheel] MusicWheelItemSortOnCommand と同じ考え方)。
-- IMPORTANT: zoomy(1) まで開くと InitCommand の zoom(0.667) を上書きして
-- 縦だけ伸びてしまう。開き切る値は基準の zoom と同じにすること。
local BASE_ZOOM = 0.667
local OPEN_SECONDS = 0.15
local SLIDE_X = -24   -- 開くときに横から寄る量(相対で動かすので置き場所を選ばない)

-- 自動スクロールの状態はプレイヤーごとのLoadActor内に保持する。
local count, scrollPos, elapsed = 0, 0, 0
local scrollPhase = "head"
local function ResetScroll(self)
	self:SetCurrentAndDestinationItem(FIRST_CENTER)
	scrollPos, elapsed, scrollPhase = 0, 0, "head"
	self:SetUpdateFunction(nil)
	if count <= VISIBLE_ROWS then return end
	self:SetUpdateFunction(function(s, dt)
		-- 頭2.5秒 → ゆっくり末尾 → 末尾3秒 → 瞬時に頭へ戻して繰り返す。
		local remaining = math.max(dt or 0, 0)
		while remaining > 0 do
			local duration = scrollPhase == "head" and START_HOLD
				or scrollPhase == "tail" and END_HOLD
				or (count - VISIBLE_ROWS) * SEC_PER_ROW
			local step = math.min(remaining, math.max(duration - elapsed, 0))
			elapsed, remaining = elapsed + step, remaining - step
			if scrollPhase == "scroll" then scrollPos = math.min(count - VISIBLE_ROWS, elapsed / SEC_PER_ROW) end
			if elapsed >= duration then
				elapsed = 0
				if scrollPhase == "head" then scrollPhase = "scroll"
				elseif scrollPhase == "scroll" then scrollPhase = "tail"
				else scrollPhase, scrollPos = "head", 0 end
			else break end
		end
		s:SetCurrentAndDestinationItem(FIRST_CENTER + scrollPos)
	end)
end

--Code from Midflight Digital
return Def.CourseContentsList {
	InitCommand=function(s) s:y(_screen.cy+10):zoom(BASE_ZOOM) end,
	
	MaxSongs = 50;
	NumItemsToDraw = 6;
	ShowCommand=function(s)
		s:stoptweening():diffusealpha(1):zoomy(0):addx(SLIDE_X)
		s:linear(OPEN_SECONDS):zoomy(BASE_ZOOM):addx(-SLIDE_X)
	end,
	HideCommand=function(s) s:SetUpdateFunction(nil); s:stoptweening():linear(OPEN_SECONDS):zoomy(0):diffusealpha(0) end,
	SetCommand=function(self)
		self:pause()
		self:finishtweening()
		self:SetUpdateFunction(nil)
		if not GAMESTATE:GetCurrentCourse() or not GAMESTATE:GetCurrentTrail(ListPlayer()) then
			count = 0; self:visible(false); return
		end
		self:visible(true)
		self:SetFromGameState();
		count = self:GetNumItems() -- 推定曲数ではなく、実際に生成されたTrailの曲目数。
		self:SetSecondsPerItem(0)
		self:SetFastCatchup(false)
		self:SetLoop(false):SetWrap(false)
		self:SetPauseCountdownSeconds(0);
		self:SetSecondsPauseBetweenItems(0);
		self:SetMask(MASK_SIZE, MASK_SIZE)
		self:SetTransformFromFunction(transform)
		ResetScroll(self)
	end;
	ResetScrollCommand=function(s) ResetScroll(s) end,
	PauseScrollCommand=function(s) s:SetUpdateFunction(nil) end,
	OffCommand=function(s) s:SetUpdateFunction(nil) end,
	CurrentTrailP1ChangedMessageCommand=function(s) if ListPlayer() == PLAYER_1 then s:playcommand("Set") end end,
	CurrentTrailP2ChangedMessageCommand=function(s) if ListPlayer() == PLAYER_2 then s:playcommand("Set") end end,

	Display = Def.ActorFrame {
		InitCommand=function(s) s:setsize(1,ROW_PX):MaskDest() end,
		Def.ActorFrame{
			InitCommand=function(s) s:xy(-210,-36) end,
			LoadFont("_wheelnames 28px") .. {
				InitCommand=function(s) s:maxwidth(220):halign(0) end,
				SetSongCommand=function(self, params)
					if params.Secret ==true then
						self:settext("??????");
					else
						if params.Song then
							self:settext(params.Song:GetDisplayFullTitle());
						end;
					end;
				end;
			};
			Def.ActorFrame{
				InitCommand=function(s) s:x(245) end,
				Def.Quad{
					InitCommand=function(s) s:setsize(23,23) end,
					SetSongCommand=function(self, params)
						if params.PlayerNumber ~= ListPlayer() then return end
						self:diffuse( CustomDifficultyToColor(params.Difficulty) );
					end,
				};
				LoadFont("_impact 32px") .. {
					SetSongCommand=function(self, params)
						if params.PlayerNumber ~= ListPlayer() then return end
						local meter = type(CourseContentsDisplayMeter) == "function"
							and CourseContentsDisplayMeter(params) or params.Meter
						self:settext( meter ):strokecolor(Color.Black):zoom(0.7)
					end;
				};
			};
		};
	};
	
};
