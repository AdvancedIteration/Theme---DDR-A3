local pn = ({...})[1]
local ScreenFilter = FilterReadPref(pn);

-- 譜面の最後のステップを過ぎたらフィルターを消す(2026-10-08。フルコンボ演出と同じ「譜面」基準。曲の終わりではない)。
-- 消えたら ScreenFilterGone { Player } を送り、DANGER の赤いレーン(DangerFilter)がフィルターと入れ替わりで出る。
local FILTER_HIDE_AT_LAST_STEP = true   -- false で従来(曲の終わりまで出す)
local FILTER_OUT_SEC     = 0.25          -- 消える時間(赤いレーンもこの時間で出る)
local FILTER_MEASURE_AT  = 0.5           -- 曲が変わってから譜面を測るまで(コースは曲ごとに測り直す)
local FILTER_RETRY       = 0.1           -- 測れなかったときの再試行の間隔
local FILTER_RETRY_MAX   = 50
local FILTER_TRACE       = false
-- 判定対象のノーツ(FullCombo/default.lua の FC_JUDGED_NOTES と同じ)
local JUDGED = {
	["TapNoteType_Tap"] = true, ["TapNoteType_Lift"] = true, ["TapNoteType_Mine"] = true,
	["TapNoteType_HoldTail"] = true, ["TapNoteSubType_Hold"] = true, ["TapNoteSubType_Roll"] = true,
}
SCREEN_FILTER_GONE = SCREEN_FILTER_GONE or {}
local function FT(msg) if FILTER_TRACE then Trace("[ScreenFilter] " .. ToEnumShortString(pn) .. " " .. msg) end end

-- この譜面の最後のノーツが終わる拍(フリーズは終端)。取れなければ nil
local function LastNoteBeat()
	local screen = SCREENMAN:GetTopScreen()
	local player = screen and screen:GetChild("Player" .. ToEnumShortString(pn))
	local ok, nd = pcall(DDRCompatPlayerNoteData, pn)
	if not ok or type(nd) ~= "table" then return nil end
	local last = nil
	for _, v in pairs(nd) do
		if type(v) == "table" and type(v[1]) == "number" and JUDGED[v[3]] then
			local e = v[1] + (v.length or 0)
			if last == nil or e > last then last = e end
		end
	end
	return last
end

local lastBeat, tries = nil, 0   -- 見張りの状態(アクターにフィールドを生やさない)

local function SongBeat()
	local ok, b = pcall(function() return GAMESTATE:GetPlayerState(pn):GetSongPosition():GetSongBeat() end)
	return (ok and type(b) == "number") and b or nil
end

local Filter
if GAMESTATE:GetCurrentStyle():GetStepsType() == 'StepsType_Dance_Double' then
	Filter = THEME:GetPathB("ScreenGameplay","decorations/ScreenFilter/double")
else
	Filter = THEME:GetPathB("ScreenGameplay","decorations/ScreenFilter/single")
end

local Position
if PREFSMAN:GetPreference('Center1Player') and GAMESTATE:GetNumPlayersEnabled() == 1 and GAMESTATE:GetNumSidesJoined() == 1 then 
	Position = _screen.cx
elseif GAMESTATE:GetCurrentStyle():GetStepsType() == 'StepsType_Dance_Double' then
	Position = _screen.cx
else
	Position = pn == PLAYER_1 and ScreenGameplay_P1X() or ScreenGameplay_P2X()
end

local Darkness
	if ScreenFilter == "Off"	 	then Darkness = 0
elseif ScreenFilter == "Dark"	 	then Darkness = 0.35
elseif ScreenFilter == "Darker"	 	then Darkness = 0.65
elseif ScreenFilter == "Darkest"	then Darkness = 0.95					
else 									 Darkness = 0.65					
end

if GAMESTATE:IsDemonstration() or GuestHowToPlayArmed() then Darkness = LessonFilterAlpha() end

return Def.ActorFrame {
	-- IMPORTANT: ここは以前 diffusealpha(GuideLines() and Darkness or 0) だった。
	-- Legacy がこのファイルでガイドラインの env を操作していた名残の相乗りで、
	-- **画面の暗さとガイドラインに関係は無い**(2026-09-04 に依存を外した)。
	--
	-- 「二重定義で無効だった」のは OptionRowGuideLines()(オプション行)の方であって
	-- GuideLines()(Scripts/04 Other.lua)ではない。GuideLines() は
	-- Save/UserPrefs/DDR A3/OptionRowGuideLines.cfg が 'false' のときだけ false、
	-- **無ければ true** を返す。この環境は 'false' なので従来から 0 で動いており、
	-- 0 に固定しても見た目は変わらない。逆に cfg の無い環境では従来 Darkness だった。
	-- フィルターは曲が始まってから CurrentSongChanged で Darkness まで上がる作りなので、
	-- 「曲頭から暗い」より「曲と一緒に出る」を意図として採る。
	InitCommand=function(s) s:xy(Position,_screen.cy):diffusealpha(0) end,
	CurrentSongChangedMessageCommand=function(s)
		if IsLessonByDJ() then
			s:stoptweening():diffusealpha(0)
			s:SetUpdateFunction(function(self)
				if LessonFieldReady(LessonClock()) then
					self:diffusealpha(Darkness):SetUpdateFunction(nil)
				end
			end)
		else
			s:sleep(BeginReadyDelay()+SongMeasureSec()):diffusealpha(Darkness)
		end
	end,
	SongDanceIntroMessageCommand=function(s, intro)
		s:stoptweening():sleep(intro.go):diffusealpha(Darkness)
	end,
	ChangeCourseSongInMessageCommand=function(s) s:playcommand('FilterOff') end,
	OffCommand=function(s) 
		if (GAMESTATE:GetSongBeat() >= GAMESTATE:GetCurrentSong():GetLastBeat()) then 
			s:diffusealpha(0)   -- 上記と同じ理由。曲を弾き終えたらフィルターを消す
		end
	end,
	Def.Sprite { 
		InitCommand=function(s) s:zoom(0.67):Load(Filter) end, 
	};
	-- 見張り: 譜面の最後のステップを過ぎたら親(フィルター)を消す。SetUpdateFunction は ActorFrame に載せる
	Def.ActorFrame{
		InitCommand=function(s)
			SCREEN_FILTER_GONE[pn] = false
			lastBeat, tries = nil, 0
			s:SetUpdateFunction(function(self)
				if not FILTER_HIDE_AT_LAST_STEP then return end
				local st = lastBeat
				if st == nil or SCREEN_FILTER_GONE[pn] then return end
				local b = SongBeat()
				if b and b >= st then
					SCREEN_FILTER_GONE[pn] = true
					self:GetParent():stoptweening():linear(FILTER_OUT_SEC):diffusealpha(0)
					FT(string.format("最後のステップ beat=%.3f を過ぎたのでフィルターを消します", st))
					MESSAGEMAN:Broadcast("ScreenFilterGone", { Player = pn })
				end
			end)
		end,
		CurrentSongChangedMessageCommand=function(s)
			SCREEN_FILTER_GONE[pn] = false
			lastBeat = nil
			tries = 0
			s:stoptweening():sleep(FILTER_MEASURE_AT):queuecommand("Measure")
		end,
		MeasureCommand=function(s)
			local b = LastNoteBeat()
			if b then
				lastBeat = b
				FT(string.format("最後のステップ beat=%.3f", b))
			elseif tries < FILTER_RETRY_MAX then
				tries = tries + 1
				s:sleep(FILTER_RETRY):queuecommand("Measure")
			else
				FT("譜面が測れないので従来どおり曲の終わりまで出します")
			end
		end,
	};
};