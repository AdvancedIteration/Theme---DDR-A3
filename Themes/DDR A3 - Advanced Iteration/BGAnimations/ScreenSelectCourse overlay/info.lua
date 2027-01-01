-- BPM メーター(4 コマ)の既定 BPM。Trail から取れないとき(秘匿コース等)に使う。
local METER_BPM_DEFAULT = 150

-- Four-level courses can emit many temporary course/trail notifications
-- while a folder opens. Read the final selection once per actor.
local function QueueInfo(s)
    if s.courseInfoPending then return end
    s.courseInfoPending = true
    s:queuecommand("Set")
end

return Def.ActorFrame{
	InitCommand=cmd(xy,_screen.cx,_screen.cy-274);
	CurrentSongChangedMessageCommand=function(s) s:queuecommand("Set") end,
	Def.ActorFrame{
		InitCommand=cmd(xy,-90,-7);
		LoadActor(THEME:GetPathB("ScreenSelectMusic","Overlay/Info/"..Model().."info"))..{ 
			InitCommand=function(s) s:x(12):y(23) end, 
		};
		LoadFont("_swis721 blk bt 28px")..{
            Name = "CourseTitle",
            OnCommand=function(s) QueueInfo(s) end,
            CurrentCourseChangedMessageCommand=function(s) QueueInfo(s) end,
            ChangedLanguageDisplayMessageCommand=function(s) QueueInfo(s) end,
			InitCommand=cmd(xy,-235,-1;zoom,0.8;halign,0;maxwidth,560;diffuse,color("White"));
			SetCommand=function(s)
                s.courseInfoPending = nil
				local course = GAMESTATE:GetCurrentCourse()
                s:settext(course and CourseDisplayName(course) or "")
			end,
		};
	};
	Def.ActorFrame{
		InitCommand=cmd(xy,-20,44);
		LoadActor(THEME:GetPathB("ScreenSelectMusic","Overlay/Info/BPM"))..{ InitCommand=function(s) s:xy(91,9):zoom(0.87) end, };
		-- BPM メーター(4 コマ)。選曲は専用試聴時計＋TimingDataで1コマ1拍。
		-- コース系画面は試聴曲を再生しておらず
		-- 拍が進まないため止まって見えた(実機 2026-09-04)。ここでは実時間(timer)で回し、
		-- 1 コマ = 60 / BPM 秒にして同じ見え方にする。BPM はコース 1 曲目の表示 BPM
		-- (範囲表示なら上限。主 BPM になっていることが多い)。
		Def.Sprite{
			Name="CourseBPMMeter";
			Texture=THEME:GetPathB("ScreenSelectMusic","Overlay/Info/_meter 2x2.png");
			InitCommand=function(s) s:xy(58,16):effectclock("timer"):SetAllStateDelays(60 / METER_BPM_DEFAULT):play() end,
			OnCommand=function(s) s:playcommand("Set") end,
			SetCommand=function(s)
                s.courseInfoPending = nil
				local bpm = METER_BPM_DEFAULT
				pcall(function()
					local trail = GAMESTATE:GetCurrentTrail(GAMESTATE:GetMasterPlayerNumber())
					if trail and not trail:IsSecret() and #trail:GetTrailEntries() > 0 then
						local bpms = trail:GetTrailEntry(0):GetSong():GetDisplayBpms()
						local v = tonumber(bpms[#bpms])
						if v and v > 0 and v < math.huge then bpm = v end
					end
				end)
				s:SetAllStateDelays(60 / bpm):play()
			end,
			CurrentCourseChangedMessageCommand=function(s) QueueInfo(s) end,
			CurrentTrailP1ChangedMessageCommand=function(s)
				if GAMESTATE:GetMasterPlayerNumber() == PLAYER_1 then QueueInfo(s) end
			end,
			CurrentTrailP2ChangedMessageCommand=function(s)
				if GAMESTATE:GetMasterPlayerNumber() == PLAYER_2 then QueueInfo(s) end
			end,
		};
		Def.BitmapText{
			Font="Bpm";
			InitCommand=cmd(zoom,1.4;xy,148,1);
			SetCommand = function(self)
                self.courseInfoPending = nil
				local curTrail = GAMESTATE:GetCurrentTrail(GAMESTATE:GetMasterPlayerNumber())
				if not curTrail or #curTrail:GetTrailEntries() == 0 then self:settext(""); return end
				if curTrail:IsSecret() then
					self:settext("???")
				else
					local bpmlow = {}
					local bpmhigh = {}
					for i=1,#curTrail:GetTrailEntries() do
						local ce = curTrail:GetTrailEntry(i-1):GetSong():GetDisplayBpms()
						table.insert(bpmlow,ce[1])
						table.insert(bpmhigh,ce[#ce])
					end
					self:settextf("%03d\nx%03d",math.floor(math.min(unpack(bpmlow))+0.5),math.floor(math.max(unpack(bpmhigh)))+0.5)
					self:horizalign(right):vertalign(top)
				end
			end,
			CurrentCourseChangedMessageCommand = function(s) QueueInfo(s) end,
			ChangedLanguageDisplayMessageCommand = function(s) QueueInfo(s) end,
		};
	};
};
