local AnimPlayed = true
local function InfoJacketStatic(path)
    if type(path)~="string" then return false end
    local ext=path:lower():match("%.([%w]+)$")
    return ext=="png" or ext=="jpg" or ext=="jpeg" or ext=="bmp"
end
local function InfoJacketLoad(sprite,path)
    if sprite._infoJacketPath==path and InfoJacketStatic(path)
        and sprite:GetTexture() and sprite:GetNumStates()==1 then return end
    -- Memoize only a successful, single-frame static load on this Sprite.
    sprite._infoJacketPath=nil
    sprite:Load(path)
    if sprite:GetTexture() and InfoJacketStatic(path) and sprite:GetNumStates()==1 then
        sprite._infoJacketPath=path
    end
end

-- ランダム BPM の曲で数字を回す間隔(秒)。小さいほど速く回る
local BPM_RANDOM_INTERVAL = 1/20
local BPM_METER_DEFAULT = 150 -- 表示／実BPMとも取得できない場合のみ。

return Def.ActorFrame{
	-- 2026-09-23: 表示中かどうか(AnimPlayed)は**その場で**書き換える。
	--   旧版は Hide の点滅(約 0.3 秒)の最後に queuecommand で false にしていたため、
	--   点滅の途中でホイールが動いて次の CurrentSongChanged が来ると「まだ表示中」と判断して
	--   不透明度 1 から点滅をやり直し、フォルダを送り続ける間ずっと残像のように残った(ユーザー報告)。
	InitCommand=function(s) AnimPlayed = true s:xy(_screen.cx,_screen.cy-274) end,
	CurrentSongChangedMessageCommand=function(s)
        if DDR_SELECT_STYLE_REFRESH and not GAMESTATE:GetCurrentSong() then return end
		if GAMESTATE:GetCurrentSong() then
			if AnimPlayed == false then
				AnimPlayed = true
				s:stoptweening():queuecommand("Set"):queuecommand("Show")
			else
				s:queuecommand("Set")
			end
		else
			if AnimPlayed == true then
				AnimPlayed = false
				s:stoptweening():queuecommand("Hide")
			end
		end
	end,
	ShowCommand=function(s)
		s:diffusealpha(0):linear(0.05):diffusealpha(0.75)
		s:linear(0.1):diffusealpha(0.25):linear(0.1):diffusealpha(1)
	end,
	HideCommand=function(s)
		s:diffusealpha(1):sleep(0.05):diffusealpha(0):sleep(0.05):diffusealpha(0.5)
		s:sleep(0.05):diffusealpha(0):sleep(0.05):diffusealpha(0.25):sleep(0.05)
		s:linear(0.05):diffusealpha(0)
	end,
	Def.ActorFrame{
		Name="SongArtist Bar";
		InitCommand=cmd(xy,-90,-7);
			LoadActor(Model().."info")..{ InitCommand=function(s) s:x(12):y(23) end, };
			LoadFont("_arial black 28px")..{
			Name="Title";
			InitCommand=cmd(x,-235;zoom,0.8;halign,0;maxwidth,560;diffuse,color("White"));
			SetCommand=function(s)
				local song = GAMESTATE:GetCurrentSong()
				if song then
					s:settext(GetSongName(song))
				end
			end
		};
		LoadFont("_arial black 28px")..{
		Name="Artist";
			InitCommand=cmd(xy,-235,29;halign,0;maxwidth,540;zoomx,0.78;zoomy,0.65);
			SetCommand=function(s)
				local song = GAMESTATE:GetCurrentSong()
				if song then
					s:settext(GetArtistName(song))
				end
			end
		};
	};
	Def.ActorFrame{
		Name="BPMBar";
		InitCommand=cmd(xy,-20,44);
			LoadActor("BPM")..{ InitCommand=function(s) s:xy(90,10) end, };
			Def.ActorFrame{
				Name = "PreviewBPMMeter";
				InitCommand=function(s)
					s:xy(58,16)
					-- UpdateFunctionはActorFrame専用。Sprite自身には登録できない。
					s:SetUpdateFunction(function(frame)
						local actor = frame.meterChild or frame:GetChild("Meter")
						frame.meterChild = actor
						if not actor then return end
						if not LEVEL_SORT_ACTIVE then
							if actor.previewControlled then
								actor.previewControlled = false
								actor.previewState = nil
								actor.previewClock = nil
								actor:effectclock("beatnooffset"):play()
							end
							return
						end
						if not actor.previewControlled then actor:effectclock("timer"):pause(); actor.previewControlled = true end
						local clock = SELECT_PREVIEW_CLOCK
						local song = GAMESTATE:GetCurrentSong()
						if not clock or not song or song:GetSongDir() ~= clock.songDir then
							actor.previewClock = nil
							if actor.previewState ~= 0 then actor:setstate(0) actor.previewState=0 end
							return
						end
						if actor.previewClock ~= clock then
							actor.previewClock = clock
							local function Maximum(values)
								local best = nil
								if type(values) == "table" then
									for _, v in ipairs(values) do
										v = tonumber(v)
										if v and v > 0 and v < math.huge then best = math.max(best or v, v) end
									end
								end
								return best
							end
							local ok, values = pcall(function() return song:GetDisplayBpms() end)
							local bpm = ok and Maximum(values) or nil
							if not bpm then
								ok, values = pcall(function() return song:GetTimingData():GetActualBPM() end)
								bpm = ok and Maximum(values) or nil
							end
							actor.previewBpm = bpm or BPM_METER_DEFAULT
						end
						-- 試聴位置の実BPMではなく、表示BPMの最大値で一定速度に統一。
						-- ループ境界でも速度／位相をリセットしない。
						local elapsed = math.max(0, GetTimeSinceStart() - clock.startedAt)
						local beat = elapsed * actor.previewBpm / 60
						local state=math.floor(beat) % math.max(1, actor:GetNumStates())
						if actor.previewState ~= state then actor:setstate(state) actor.previewState=state end
					end)
				end,
				OffCommand=function(s) s:SetUpdateFunction(nil) end,
				Def.Sprite{
					Name="Meter";
					Texture="_meter 2x2.png";
					InitCommand=function(s) s:effectclock("beatnooffset"):SetAllStateDelays(1) end,
				},
			};
			-- BPM の文字。ランダム / シークレット BPM の曲(#DISPLAYBPM:*)は本家と同じく
			-- 数字をパラパラと回す(2026-09-12。Legacy 由来。毎フレーム処理は親 ActorFrame の
			-- SetUpdateFunction で行い、BPM_RANDOM_INTERVAL 秒ごとに 3 桁を乱数で描き直す)。
			Def.ActorFrame{
				InitCommand=function(self)
					self.randomBpm = false
					self.acc = 0
					self:SetUpdateFunction(function(s, dt)
						if not s.randomBpm then return end
						s.acc = s.acc + (dt or 0)
						if s.acc < BPM_RANDOM_INTERVAL then return end
						s.acc = 0
						local txt = s:GetChild("BpmText")
						if txt then
							txt:settext(string.format("%d%d%d", math.random(0, 9), math.random(0, 9), math.random(0, 9)))
						end
					end)
				end,
				SetCommand=function(self)
					local song = GAMESTATE:GetCurrentSong()
					local okr, rnd = pcall(function() return song and song:IsDisplayBpmRandom() end)
					self.randomBpm = (okr and rnd) and true or false
					self.acc = BPM_RANDOM_INTERVAL   -- 乗った瞬間に 1 回描く
				end,
				LoadFont("Bpm")..{
				Name="BpmText";
				InitCommand=cmd(zoom,1.4;xy,148,1);
				SetCommand=function(self)
					local song = GAMESTATE:GetCurrentSong();
					if song then
						local bpmtext;
						local okr, rnd = pcall(function() return song:IsDisplayBpmRandom() end)
						if okr and rnd then
							bpmtext = "???";
						else
							bpmtext = song:GetDisplayBpms();
							if bpmtext[1] == bpmtext[2] then
								bpmtext = round(bpmtext[1],0);
							else
								bpmtext = string.format("%d\nx%3d",round(bpmtext[1],0),round(bpmtext[2],0));
							end
						end
						self:horizalign(right);
						self:vertalign(top);
						self:settext(bpmtext);
						self:visible(true);
					else
						self:visible(false);
					end
				end;
				};
			};
	};
	Def.ActorFrame{
		Name="Jacket";
		LoadActor(Model().."jacket")..{ InitCommand=function(s) s:x(245):y(15) end, };
		Def.Quad{ 
			InitCommand=function(s) s:diffuse(Color.Black):diffusealpha(0.4):xy(244,17):setsize(152,152) end,
		};
		Def.Sprite{
			InitCommand=function(s) s:x(244):y(17) end,
			SetCommand=function(s)
				local song = GAMESTATE:GetCurrentSong()
				if song then
					if (GAMESTATE:IsExtraStage()) and song:GetDisplayFullTitle() == "ENDYMION" then
						InfoJacketLoad(s,THEME:GetPathG("","ENDYMION"))
					else
						InfoJacketLoad(s,GetJacketPath(song))
					end
				end
				s:setsize(150,150)
			end
		};
	};
};
