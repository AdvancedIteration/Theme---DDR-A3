-- 選曲の前に HOW TO PLAY(Lesson by DJ)を遊ばせる。ゲストと初プレイのプロファイルで共用。
-- ・CAUTION の次(Branch.HowToPlay)から ScreenGameplay へ直行(ステージ情報画面を通らない)。
-- ・初プレイのプロファイルの表示条件は Branch.HowToPlay 側で判定する(2026-10-25)。
-- ・既存の GuestHowToPlay* / GUEST_HTP の名前は、スキップ・終了演出との互換のため維持する。
-- ・プレー中は「■ボタンでスキップ」(LCYL の救済と同じ表示)。■ で抜ける
-- ・曲の終わりも同じ抜け方(begin_backing_out = ステージを数えない)。1st STAGE にもトータルリザルトにも入らない
-- ・抜けたら選曲画面へ(Branch.BackOutOfStageInformation)
-- 切り分け: GUEST_HOWTOPLAY_ENABLE = false で従来どおり(ゲストは選曲画面へ直行)
GUEST_HOWTOPLAY_ENABLE = true
GUEST_HOWTOPLAY_TITLE  = "Lesson by DJ"
GUEST_HOWTOPLAY_END_AT   = 0.02  -- 最後のノーツから抜けるまで(秒)。0.15 を超えるとエンジンが先に曲を終わらせる
GUEST_HOWTOPLAY_DOOR_CLOSE_SECONDS = 0.4

GUEST_HTP = GUEST_HTP or {}

local function Log(s) Trace("[GuestHowToPlay] " .. s) end

function GuestHowToPlayEndWait(musicSeconds)
	return math.max(0,LESSON_DOOR_AT-musicSeconds)
end

local function restoreLessonSkins()
	for pn,skin in pairs(GUEST_HTP.previousSkins or {}) do
		GAMESTATE:GetPlayerState(pn):GetPlayerOptions("ModsLevel_Preferred"):NoteSkin(skin)
	end
	GUEST_HTP.previousSkins=nil
end

function GuestHowToPlayReset(where)
	restoreLessonSkins()
	if GUEST_HTP.state then Log("状態を戻す(" .. tostring(where) .. ") " .. tostring(GUEST_HTP.state)) end
	GUEST_HTP = {}
end

function GuestHowToPlayArmed()
	return type(GUEST_HTP) == "table" and GUEST_HTP.state == "armed"
end

function FindLessonSong()
	local fallback
	for _, song in ipairs(SONGMAN:GetAllSongs()) do
		if song:GetDisplayFullTitle() == GUEST_HOWTOPLAY_TITLE then
			local path=song:GetMusicPath()
			if path and path~="" and FILEMAN:DoesFileExist(path) then
				if path:lower():match("lesson backing%.ogg$") then return song end
				fallback=fallback or song
			end
		end
	end
	return fallback
end

-- Branch.HowToPlay から呼ぶ。入るなら "ScreenGameplay"、それ以外は nil。
-- reason="profile-first-play" は Branch 側で初プレイと判定した経路だけが渡す。
function GuestHowToPlayStart(reason)
	local profileFirstPlay = reason == "profile-first-play"
	if not profileFirstPlay and not GUEST_HOWTOPLAY_ENABLE then return nil end
	if GUEST_HTP.state == "armed" then return "ScreenGameplay" end   -- 2 度呼ばれても同じ答え
	if GUEST_HTP.state then return nil end
	if not profileFirstPlay and not (type(AllGuestPlayers) == "function" and AllGuestPlayers()) then return nil end
	if GAMESTATE:IsCourseMode() then return nil end
	local st = ""
	pcall(function() st = GAMESTATE:GetCurrentStyle():GetStepsType() end)
	if st ~= "StepsType_Dance_Single" then GUEST_HTP.state = "skip"; Log("SINGLE 以外なので出さない " .. tostring(st)); return nil end
	local song = FindLessonSong()
	if not song then GUEST_HTP.state = "skip"; Log("曲が見つからない"); return nil end
	-- FastLoad may have cached the old 97.5 s ending. Refresh only this
    -- song before taking any Steps handles, never during a running stage.
    if song:GetLastSecond()<LESSON_DOOR_AT and song.ReloadFromSongDir
        and not GUEST_HTP.refreshed then
        GUEST_HTP.refreshed=true
        local ok=pcall(function() song:ReloadFromSongDir() end)
        Log("refresh lesson timing ok="..tostring(ok).." last="..tostring(song:GetLastSecond()))
    end
    local steps = nil
	pcall(function() steps = song:GetOneSteps("StepsType_Dance_Single", "Difficulty_Beginner") end)
	if not steps then pcall(function() steps = song:GetStepsByStepsType("StepsType_Dance_Single")[1] end) end
	if not steps then GUEST_HTP.state = "skip"; Log("譜面が無い"); return nil end
	local ok, err = pcall(function()
		GAMESTATE:SetCurrentSong(song)
		for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do GAMESTATE:SetCurrentSteps(pn, steps) end
	end)
	if not ok then GUEST_HTP.state = "skip"; Log("曲を当てられない " .. tostring(err)); return nil end
	GUEST_HTP.state = "armed"
	GUEST_HTP.stages = {}
	for _,pn in ipairs(GAMESTATE:GetHumanPlayers())do
		local ok,left=pcall(function()return GAMESTATE:GetNumStagesLeft(pn)end)
		if ok and type(left)=='number' then GUEST_HTP.stages[pn]=left end
	end
	GUEST_HTP.reason = profileFirstPlay and "profile-first-play" or "guest"
	-- 2026-09-30 本家の流れ: CAUTION からステージ情報画面を通らずにプレイへ(ドアが開くとすぐ HOW TO PLAY。
	-- ステージ名もアナウンサーも無し)。ステージ情報画面の in.lua がしていたノートスキンの準備もここで共用する
	GUEST_HTP.previousSkins={}
	local skin=LessonDefaultSkin()
	for _,pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
		local opts=GAMESTATE:GetPlayerState(pn):GetPlayerOptions("ModsLevel_Preferred")
		GUEST_HTP.previousSkins[pn]=opts:NoteSkin()
		opts:NoteSkin(skin)
	end
	Log("HOW TO PLAY へ reason=" .. GUEST_HTP.reason .. "(ステージ情報画面を通らない) " .. song:GetSongDir())
	return "ScreenGameplay"
end

-- Branch.BackOutOfStageInformation から。HOW TO PLAY から抜けたら選曲画面へ
function GuestHowToPlayBackOut()
	if GUEST_HTP.backOut then return GUEST_HTP.backOut end
	if not GuestHowToPlayArmed() then return nil end
	-- Tutorial failure can zero native stage tokens before CancelStage refunds one.
	-- Restore the pre-tutorial allowance, without consuming a paid stage.
	for pn,want in pairs(GUEST_HTP.stages or {})do
		if GAMESTATE:IsHumanPlayer(pn)then
			local guard=0
			while GAMESTATE:GetNumStagesLeft(pn)<want and guard<100 do
				GAMESTATE:AddStageToPlayer(pn);guard=guard+1
			end
			Log('restore stages pn='..tostring(pn)..' want='..want..' left='..GAMESTATE:GetNumStagesLeft(pn))
		end
	end
	restoreLessonSkins()
	GUEST_HTP.state = "done"
	GUEST_HTP.tailStart,GUEST_HTP.tailSecond=nil,nil
	-- 一度旧MusicWheelを表示してからジャンルへ再ソートせず、目的の画面を先に確定する。
	GUEST_HTP.backOut = (type(MusicOrLevelScreen) == "function") and MusicOrLevelScreen() or "ScreenSelectMusic"
	Log("HOW TO PLAY を抜けた → 選曲画面(ステージは数えない)")
	return GUEST_HTP.backOut
end
