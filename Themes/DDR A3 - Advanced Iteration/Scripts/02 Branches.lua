-- B-12: 初プレイのプロファイルにプレイ可能な HOW TO PLAY を出すか。ゲストの設定は別。
TUTORIAL_ENABLE = true

--[[
[en] The Branch table replaces the various functions used for branching in the
StepMania 4 default theme.
Lines with a single string (e.g. TitleMenu = "ScreenTitleMenu") are referenced
in the metrics as Branch.keyname.
If the line is a function, you'll have to use Branch.keyname() instead.
--]]

-- 参加しているプレイヤーの誰かがバッテリー(Lives)系のゲージを使っているか。
-- IMPORTANT: **未参加のプレイヤーに GetProfile():GetGUID() を呼んではいけない。**
-- その場限りの GUID が返り、ReadOrCreateGameplayMeterTypeForPlayer が
-- Save/GameplayMeterType/<GUID>.txt を新規作成する。以前は P1/P2 を無条件に見ていたため
-- **115 ファイル中 111 が使い捨てのゴミ**だった(2026-09-07 実測)。
-- Lua にファイル削除 API が無いので溜まる一方になる。
function AnyHumanPlayerUsesLivesMeter()
	for pn in ivalues(GAMESTATE:GetHumanPlayers()) do
		local meter = ReadOrCreateGameplayMeterTypeForPlayer(PROFILEMAN:GetProfile(pn):GetGUID(), "")
		if meter and string.find(meter, 'Lives') then return true end
	end
	return false
end

-- ============================================================
-- プロファイルを使っている回は、失敗しても FINAL STAGE まで遊べる(2026-09-25 ユーザー指定。LCYL に限らない)。
-- ゲストだけの回は従来どおり(失敗でゲーム終了。ゲストの 1st STAGE の失敗は LCYL の救済が先に拾う)。
-- 失敗するとエンジンが残りステージを 0 にするので、「SongsPerPlay - 遊んだステージ数」まで足し直す。
-- 戻り値: 続けるなら true(残りを足した後)。IMPORTANT: 同じリザルトで何度呼んでも足しすぎない(目標まで足すだけ)。
-- ============================================================
FAIL_CONTINUE_ENABLE = true

function AnyProfilePlayer()
	for pn in ivalues(GAMESTATE:GetHumanPlayers()) do
		local ok, persistent = pcall(function() return PROFILEMAN:IsPersistentProfile(pn) end)
		if ok and persistent then return true end
	end
	return false
end

function FailContinueStagesWanted()
	if type(DDRStageNormalRemaining)=="function" then return DDRStageNormalRemaining() end
	local per, played = 0, 0
	pcall(function() per = tonumber(PREFSMAN:GetPreference("SongsPerPlay")) or 0 end)
	pcall(function() played = STATSMAN:GetStagesPlayed() end)
	return per - played
end

function FailContinueToFinal(why)
	if not FAIL_CONTINUE_ENABLE then return false end
	if GAMESTATE:IsEventMode() or GAMESTATE:IsCourseMode() then return false end
	if (tonumber(ManualExtraStageLevel) or 0) >= 1 then return false end
	if not AnyProfilePlayer() then return false end
	local want = FailContinueStagesWanted()
	if want < 1 then return false end   -- FINAL だった
	local added = 0
	for pn in ivalues(GAMESTATE:GetHumanPlayers()) do
		local guard = 0
		while guard < 10 and GAMESTATE:GetNumStagesLeft(pn) < want do
			GAMESTATE:AddStageToPlayer(pn)
			added = added + 1
			guard = guard + 1
		end
	end
	Trace("[FailContinue] " .. tostring(why) .. ": 残り " .. want .. " ステージまで続ける(足した数 " .. added .. ")")
	return true
end

-- used for various SMOnline-enabled screens:
function SMOnlineScreen()
	for pn in ivalues(GAMESTATE:GetHumanPlayers()) do
		if not IsSMOnlineLoggedIn(pn) then
			return "ScreenSMOnlineLogin"
		end
	end
	return "ScreenNetRoom"
end

function SelectMusicOrCourse()
	if IsNetSMOnline() then
		return "ScreenNetSelectMusic"
	elseif GAMESTATE:IsCourseMode() then
		-- DAN_MODE : 段位も PlayMode_Nonstop なのでコース扱いになる。
		-- 区別しないと、段位からプレイに入ったあとキャンセルしたときに
		-- 通常コースの一覧へ戻ってしまう。
		if type(IsDanCourse) == "function" and IsDanCourse() then
			if type(CourseOrSharedScreen) == "function" then return CourseOrSharedScreen("Dan") end
			return "ScreenSelectDan"
		end
		if type(CourseOrSharedScreen) == "function" then return CourseOrSharedScreen("Course") end
		return "ScreenSelectCourse"
	else
		-- LEVEL_SORT_ALL : 前回が「レベルから選ぶ」で新ソートが有効なら新ソートの画面へ(→ Scripts/07 LevelSortAll.lua)
		if type(MusicOrLevelScreen) == "function" then return MusicOrLevelScreen() end
		return "ScreenSelectMusic"
	end
end

-- functions used for Routine mode
function IsRoutine()
	return GAMESTATE:GetCurrentStyle() and GAMESTATE:GetCurrentStyle():GetStyleType() == "StyleType_TwoPlayersSharedSides"
end


Branch = {
	Init = function() return "ScreenInit" end,
	AfterInit = function()
		if GAMESTATE:GetCoinMode() == 'CoinMode_Home' then
			return Branch.TitleMenu()
		else
			return "ScreenLogo"
		end
	end,
	NoiseTrigger = function()
		local hour = Hour()
		return hour > 3 and hour < 6 and "ScreenNoise" or "ScreenInit"
	end,
	OldSM = function()
		if _VERSION ~= "Lua 5.3" and tonumber(VersionDate()) < 20190328 then
			return "ScreenOldSM"
		else
			return "ScreenWarning"
		end
	end,
	TitleMenu = function()
		-- home mode is the most assumed use of sm-ssc.
		if GAMESTATE:GetCoinMode() == "CoinMode_Home" then
			return "ScreenTitleMenu"
		end
		-- arcade junk:
		if GAMESTATE:GetCoinsNeededToJoin() > GAMESTATE:GetCoins() then
			-- if no credits are inserted, don't show the Join screen. SM4 has
			-- this as the initial screen, but that means we'd be stuck in a
			-- loop with ScreenInit. No good.
			return "ScreenTitleJoin"
		else
			return "ScreenTitleJoin"
		end
	end,
	StartGame = function()
		-- Check to see if there are 0 songs installed. Also make sure to check
		-- that the additional song count is also 0, because there is
		-- a possibility someone will use their existing StepMania simfile
		-- collection with sm-ssc via AdditionalFolders/AdditionalSongFolders.
		if SONGMAN:GetNumSongs() == 0 and SONGMAN:GetNumAdditionalSongs() == 0 then
			return "ScreenHowToInstallSongs"
		end
		return "ScreenSelectLanguage"
	end,
	Profile = function()
		-- LOGIN also provides guest selection and first-time registration.
		-- A fresh portable install has zero profiles; it must still enter LOGIN.
		Trace("[LoginRoute] profiles=" .. tostring(PROFILEMAN:GetNumLocalProfiles())
			.. " pending=" .. tostring(CARD_PENDING ~= nil) .. " -> ScreenSelectProfile")
		return "ScreenSelectProfile"
	end,
	ServiceOptions = function()
		if GAMESTATE:GetCoinMode() == 'CoinMode_Home' then
			return "ScreenOptionsHome"
		else
			return "ScreenOptionsService"
		end
	end,	
	Net = function()
		if IsNetSMOnline() then
			return SMOnlineScreen()
		else
			return "ScreenCaution"
		end
	end,
	AfterSMOLogin = SMOnlineScreen(),
	BackOutOfPlayerOptions = function()
		return SelectMusicOrCourse()
	end,
	OptionsEdit = function()
		-- Similar to above, don't let anyone in here with 0 songs.
		if SONGMAN:GetNumSongs() == 0 and SONGMAN:GetNumAdditionalSongs() == 0 then
			return "ScreenHowToInstallSongs"
		end
		return "ScreenOptionsEdit"
	end,
	AfterSelectStyle = function()
		if IsNetConnected() then
			ReportStyle()
			GAMESTATE:ApplyGameCommand("playmode,regular")
		end
		if IsNetSMOnline() then
			return SMOnlineScreen()
		end
		if IsNetConnected() then
			return "ScreenNetRoom"
		end
		return "ScreenProfileLoad"

		--return CHARMAN:GetAllCharacters() ~= nil and "ScreenSelectCharacter" or "ScreenGameInformation"
	end,
	
	AfterCaution = function()
		if GAMESTATE:IsCourseMode() then
			if type(CourseOrSharedScreen) == "function" then return CourseOrSharedScreen("Course") end
			return "ScreenSelectCourse"
		else
			if type(MusicOrLevelScreen) == "function" then return MusicOrLevelScreen() end
			return "ScreenSelectMusic"
		end
	end,
	AfterSelectProfile = function()
			return "ScreenCaution"
	end,
	AfterProfileLoad = function()
		return "ScreenSelectPlayMode"
	end,
	AfterProfileSave = function()
		-- Might be a little too broken? -- Midiman
		if GAMESTATE:IsCourseMode() then
			if GAMESTATE:IsEventMode() then
				return SelectMusicOrCourse()
			else
				-- IMPORTANT: ここは "ScreenGameOver" にしてはいけない。
				-- ログアウト画面(ScreenDataSaveSummary)を飛ばして THANK YOU へ抜けてしまう
				-- (2026-09-07 のユーザー報告。実機ログの遷移は
				--  ScreenEvaluation → ScreenProfileSave → ScreenGameOver → ScreenWarning → ScreenCompany)。
				-- 参照元の Another(OutFox 動作確認済み)も、コース時は ScreenDataSaveSummary を返す。
				-- この先は AfterDataSaveSummary() → ScreenDataSaveSummaryEnd → ScreenGameOver と
				-- 続くので、THANK YOU は最後にちゃんと出る。
				return (type(LogoutScreenName) == "function") and LogoutScreenName() or "ScreenDataSaveSummary"
			end
			
		else
			if GAMESTATE:IsEventMode() then
				return SelectMusicOrCourse()
			elseif STATSMAN:GetCurStageStats():AllFailed() then
				-- DIY方式のExtra/Encore Extraでは、ネイティブのGetCurrentStage()が
				-- "Stage_Extra1"/"Stage_Extra2"を返さないため、この分岐に入れず
				-- ScreenGameOverへ流れてしまっていた。ManualExtraStageLevelで先に判定する。
				if (ManualExtraStageLevel or 0) >= 1
					or GAMESTATE:GetCurrentStage() == "Stage_Extra1" or GAMESTATE:GetCurrentStage() == "Stage_Extra2" then
					return "ScreenEvaluationSummary"
				elseif type(FailContinueToFinal) == "function" and FailContinueToFinal("ProfileSave") then
					-- プロファイルを使っている回は FINAL まで続ける(2026-09-25。残りは AfterEvaluation で足してある)
					return SelectMusicOrCourse()
				else
					local Players = GAMESTATE:GetHumanPlayers()
					-- if string.find(string.lower(GAMESTATE:GetPlayerState("PlayerNumber_P1"):GetPlayerOptionsString("ModsLevel_Preferred")) ,"battery")  
						-- or string.find(string.lower(GAMESTATE:GetPlayerState("PlayerNumber_P1"):GetPlayerOptionsString("ModsLevel_Preferred")) ,"lives")  
						-- or string.find(string.lower(GAMESTATE:GetPlayerState("PlayerNumber_P2"):GetPlayerOptionsString("ModsLevel_Preferred")) ,"lives") 
						-- then
					
					if AnyHumanPlayerUsesLivesMeter()
					then --ReadOrCreateGameplayMeterTypeForPlayer  See BGAnimations/ScreenGameply decorations/OptionsHack.lua
					
						
						for pn in ivalues(Players) do
							for i=1, math.max(0, FailContinueStagesWanted() - GAMESTATE:GetNumStagesLeft(pn)) do
								GAMESTATE:AddStageToPlayer(pn)
							end
						end
						
						if FailContinueStagesWanted() <= 0 then
							return "ScreenEvaluationSummary"
						else
							return SelectMusicOrCourse();
						end
					else
						-- Failedで継続しない通常プレイも、保存後にトータルリザルトへ。
						return "ScreenEvaluationSummary"
					end
				end
			elseif GAMESTATE:GetSmallestNumStagesLeftForAnyHumanPlayer() <= 0 then
				return "ScreenEvaluationSummary"
			else
				return SelectMusicOrCourse()
			end
		end

	end,
	
	
	GetGameInformationScreen = function()
		bTrue = PREFSMAN:GetPreference("ShowInstructions")
		return (bTrue and GoToMusic() or "ScreenGameInformation")
	end,
	BackOutOfStageInformation = function()
		if type(DDRStageCancelPending)=="function" then DDRStageCancelPending("stage-info-back") end
		-- 適正レベル測定(ゲストの救済)を遊ばずに抜けたらトータルリザルトへ(→ Scripts/07 LCYL.lua)
		if type(LCYLBackOut) == "function" then
			local ok, nxt = pcall(LCYLBackOut)
			if ok and type(nxt) == "string" then return nxt end
		end
		if type(GuestHowToPlayBackOut) == "function" then
			local ok, nxt = pcall(GuestHowToPlayBackOut)
			if ok and type(nxt) == "string" then return nxt end
		end
		return SelectMusicOrCourse()
	end,
	AfterSelectMusic = function()
		if SCREENMAN:GetTopScreen():GetGoToOptions() then
			return "ScreenStageInformation"
		else
			return "ScreenStageInformation"
		end
	end,
	
	PlayerOptions = function()
		local pm = GAMESTATE:GetPlayMode()
		local restricted = { "PlayMode_Oni", "PlayMode_Rave","PlayMode_Nonstop"
			--"PlayMode_Battle" -- ??
		}
		local optionsScreen = "ScreenPlayerOptions"
		for i=1,#restricted do
			if restricted[i] == pm then
				--optionsScreen = "ScreenPlayerOptionsRestricted"
				optionsScreen = "ScreenStageInformation"
			end
		end
		if SCREENMAN:GetTopScreen():GetGoToOptions() then
	return optionsScreen
    	else
			return "ScreenStageInformation"
		end
	end,
	SongOptions = function()
		if SCREENMAN:GetTopScreen():GetGoToOptions() then
			return "ScreenSongOptions"
		else
			return "ScreenStageInformation"
		end
	end,
	-- NextScreen metrics may evaluate before song selection or during preparation.
    -- Keep this resolver pure; validation/preparation belong to ConfirmSong.
	GameplayScreen = function()
		return IsRoutine() and "ScreenGameplayShared" or "ScreenGameplay"
	end,
	AfterGameplay = function()
		-- pick an evaluation screen based on settings.
		if IsNetSMOnline() then
			return "ScreenNetEvaluation"
		else
			-- todo: account for courses etc?
			return "ScreenEvaluationNormal"
		end
	end,
	AfterEvaluation = function()
		-- 適正レベル測定(1st STAGE をゲストが失敗したときの救済 / その測定を終えたあと)。→ Scripts/07 LCYL.lua
		-- 対象外なら nil が返り、以下は従来どおり
		if type(LCYLAfterEvaluation) == "function" then
			local ok, nxt = pcall(LCYLAfterEvaluation)
			if ok and type(nxt) == "string" then return nxt end
		end
		--extra attack
		--normal
		if GAMESTATE:GetSmallestNumStagesLeftForAnyHumanPlayer() >= 1 then
			return "ScreenProfileSave"
		elseif GAMESTATE:GetCurrentStage() == "Stage_Extra1" or GAMESTATE:GetCurrentStage() == "Stage_Extra2" then
			return "ScreenProfileSave"
		elseif GAMESTATE:IsCourseMode() then
			return "ScreenProfileSaveSummary"
		elseif STATSMAN:GetCurStageStats():AllFailed() then
			-- Extra / Encore（DIY）を失敗しても Final は既にクリア済みなので
			-- トータルリザルトへ（本家準拠。2026-09-15 ユーザー要望。GALAXY のトータル背景もここで効く）。
			if (ManualExtraStageLevel or 0) >= 1 then
				return "ScreenEvaluationSummary"
			end
			-- プロファイルを使っている回は FINAL まで続ける(上の FailContinueToFinal)
			if FailContinueToFinal("失敗") then
				return "ScreenProfileSave"
			end
			-- ゲストだけの回(DOUBLE で LCYL の救済が無い等)は、落ちてもトータルリザルト → ログアウト画面
			-- (2026-09-30 ユーザー確定。従来はトータルリザルトを飛ばしてログアウト画面へ行っていた)
			if type(AllGuestPlayers) == "function" and AllGuestPlayers() then
				return "ScreenEvaluationSummary"
			end
			-- if string.find(string.lower(GAMESTATE:GetPlayerState("PlayerNumber_P1"):GetPlayerOptionsString("ModsLevel_Preferred")) ,"battery")  
				-- or string.find(string.lower(GAMESTATE:GetPlayerState("PlayerNumber_P2"):GetPlayerOptionsString("ModsLevel_Preferred")) ,"battery") 
				-- or string.find(string.lower(GAMESTATE:GetPlayerState("PlayerNumber_P1"):GetPlayerOptionsString("ModsLevel_Preferred")) ,"lives")  
				-- or string.find(string.lower(GAMESTATE:GetPlayerState("PlayerNumber_P2"):GetPlayerOptionsString("ModsLevel_Preferred")) ,"lives") 
				-- then
			if AnyHumanPlayerUsesLivesMeter()
			then	 --ReadOrCreateGameplayMeterTypeForPlayer  See BGAnimations/ScreenGameply decorations/OptionsHack.lua
				return "ScreenProfileSave"
				
			else
				-- プロファイルありも、ゲストと同様にトータルリザルトを挟む。
				-- 保存／ログアウトは既存AfterSummary以降の経路へ引き継ぐ。
				return "ScreenEvaluationSummary"
			end
		
		else
			return "ScreenEvaluationSummary"
		end
	end,
	
	-- CAUTION の次。ゲスト / 初プレイの保存プロファイルを共通のプレイ可能な HOW TO PLAY へ。
	-- プロファイルの対象条件は従来どおり、マスタープレイヤーの総プレイ曲数が 0 のとき。
	-- 旧動画画面 ScreenTutorial は使わない。SINGLE 以外や曲が無い場合は選曲へ進む。
	-- TUTORIAL_ENABLE はプロファイル側、GUEST_HOWTOPLAY_ENABLE は全員ゲスト側の設定。
	HowToPlay = function()
		-- ゲストだけなら HOW TO PLAY(Lesson by DJ)を遊ばせる(→ Scripts/07 GuestHowToPlay.lua)
		if type(GuestHowToPlayStart) == "function" then
			local okg, nxt = pcall(GuestHowToPlayStart)
			if okg and type(nxt) == "string" then return nxt end
		end
		local function musicScreen()
			return (type(MusicOrLevelScreen) == "function") and MusicOrLevelScreen() or "ScreenSelectMusic"
		end
		if not TUTORIAL_ENABLE then return musicScreen() end
		local ok, played = pcall(function()
			local pn = GAMESTATE:GetMasterPlayerNumber()
			if not PROFILEMAN:IsPersistentProfile(pn) then return nil end
			return PROFILEMAN:GetProfile(pn):GetTotalNumSongsPlayed()
		end)
		if ok and played == 0 then
			if type(GuestHowToPlayStart) == "function" then
				local started, nxt = pcall(GuestHowToPlayStart, "profile-first-play")
				if started and type(nxt) == "string" then return nxt end
				if not started then Trace("[Tutorial] HOW TO PLAY の開始に失敗: " .. tostring(nxt)) end
			end
			Trace("[Tutorial] プレイ可能な HOW TO PLAY を開始できないため選曲へ")
		end
		return musicScreen()
	end,

	AfterSummary = "ScreenProfileSaveSummary",
	Network = function()
		return IsNetConnected() and "ScreenTitleMenu" or "ScreenTitleMenu"
	end,
 	AfterSaveSummary = function()
		if PROFILEMAN:GetNumLocalProfiles() >= 1 then
			-- 全員ゲストならログアウト画面を出さない(→ Scripts/07 Card.lua)
			return (type(LogoutScreenName) == "function") and LogoutScreenName() or "ScreenDataSaveSummary"
		else
			return "ScreenGameOver"
		end
	end,
	AfterDataSaveSummary = function()
		if GAMESTATE:AnyPlayerHasRankingFeats() then
			return "ScreenDataSaveSummaryEnd"
		else
			return "ScreenDataSaveSummaryEnd"
		end
	end,
	
}
