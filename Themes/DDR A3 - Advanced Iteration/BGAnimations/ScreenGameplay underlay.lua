local SBG = GAMESTATE:GetSongOptionsObject("ModsLevel_Preferred")

if not IsLessonByDJ() and GetUserPref("OptionRowGameplayBackground")=='DanceStages' then
	if VideoStage() or (type(A3PreferAssignedStage)=="function" and A3PreferAssignedStage(GAMESTATE:GetCurrentSong())) then
		PREFSMAN:SetPreference('SongBackgrounds', false)
	else
		PREFSMAN:SetPreference('SongBackgrounds', true)
	end
	SBG:RandomBGOnly(false)
else
	PREFSMAN:SetPreference('SongBackgrounds', true)
	SBG:RandomBGOnly(false)
end

-- DDR SELECTION(2026-09-21): 専用の背景動画がある曲は**曲自身の背景動画(エンジンの BGA)を切る**。
-- こうしないと ScreenGameplay background の動画と二重に再生されて重くなる。
-- IMPORTANT: この pref はマシン共通だが、上の分岐が毎回書き直すので次の曲で元に戻る。
if (type(DDRSelectionBackgroundMovie) == "function" and DDRSelectionBackgroundMovie())
	or IsLessonByDJ() then
	PREFSMAN:SetPreference('SongBackgrounds', false)
	SBG:RandomBGOnly(false)
end

-- 曲の全画面 BGA をテーマが代わりに再生する(2026-10-09。ループさせず最後のコマで止める)。
-- 判定は Scripts/07 DanceStages.lua の SongBGATakeover。対象ならエンジンの BGA を切り、_GameplayMovie が描く。
GAMEPLAY_SONG_BGA = nil
if not (type(DDRSelectionBackgroundMovie) == "function" and DDRSelectionBackgroundMovie())
	and not IsLessonByDJ()
	and type(SongBGATakeover) == "function" then
	local okT, t = pcall(SongBGATakeover, GAMESTATE:GetCurrentSong())
	if okT and t then
		GAMEPLAY_SONG_BGA = t
		PREFSMAN:SetPreference('SongBackgrounds', false)
	elseif not okT then
		Trace("[SongBGA] 判定に失敗しました " .. tostring(t))
	end
end

-- 切り分け(2026-09-27): 背景が最初から真っ暗になる件(Extra の Memeshikute で発生。エンジンの BGA が一度も読み込まれていない)
if not IsLessonByDJ() then
	local song = GAMESTATE:GetCurrentSong()
	local okV, vs = pcall(VideoStage)
	local okD, ds = pcall(DSLoader)
	local okB, bg = pcall(function() return PREFSMAN:GetPreference('SongBackgrounds') end)
	local okH, hb = pcall(function() return song and song:HasBGChanges() end)
end

-- DDR SELECTION(段階 8。2026-09-17): 版の DANGER のうち「矢印の下・背景動画の上」に置くもの
-- (Extreme の全画面動画 / X2・2014 のレーン幅の赤い覆い)。中身は decorations/ScreenGameplay Danger/_under danger.lua
-- 全画面の BGA(曲フォルダの動画)が出る曲は、動画が始まる拍(ふつう beat 0)まで黒で覆う(2026-09-30 ユーザー指定)。
-- それまではエンジンが曲の背景画像(#BACKGROUND)を出しているが、それも見せない。
-- このレイヤーは曲の背景(エンジン。draworder -200)より上・矢印より下。
-- 判定は Scripts/07 DanceStages.lua の SongFullscreenBGAStartBeat。コースは対象外(曲ごとに作り直さないため)。
local BGA_COVER_ENABLE = true
local coverBeat = nil
if not IsLessonByDJ() and BGA_COVER_ENABLE and GAMEPLAY_SONG_BGA == nil and not GAMESTATE:IsCourseMode() and type(SongFullscreenBGAStartBeat) == "function" then
	local ok, b = pcall(SongFullscreenBGAStartBeat, GAMESTATE:GetCurrentSong())
	if ok then coverBeat = b end
end

return Def.ActorFrame {
    Def.Actor{OnCommand=function()
        if IsFullOptionEnabled() and not (type(IsDanCourse)=="function" and IsDanCourse()) then return end
        for _,pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
            local po=GAMESTATE:GetPlayerState(pn):GetPlayerOptions("ModsLevel_Song")
            if po:CMod() then po:XMod(1) end
        end
    end},
	IsLessonByDJ() and LessonScene(LessonClock) or LoadActor(THEME:GetPathB("", "_GameplayMovie"));
	-- IMPORTANT: SetUpdateFunction は ActorFrame のメソッド(Quad には無い)
	Def.ActorFrame{
		Condition = (coverBeat ~= nil),
		Def.Quad{ InitCommand=function(s) s:FullScreen():diffuse(Color.Black) end },
		InitCommand=function(s)
			local done = false
			s:SetUpdateFunction(function(self)
				if done then return end
				local beat = -9999
				pcall(function() beat = GAMESTATE:GetSongPosition():GetSongBeat() end)
				if beat >= (coverBeat or 0) then
					done = true
					self:visible(false)
				end
			end)
		end,
	};
	-- 明示された開始前画像。動画用の黒幕より上に置き、指定拍で既存BGAへ渡す。
	not IsLessonByDJ() and LoadActor(THEME:GetPathB("", "_GameplayInitialBackground")) or Def.Actor{};
	LoadActor(THEME:GetPathB("", "ScreenGameplay decorations/ScreenGameplay Danger/_under danger"));
};
