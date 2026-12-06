-- DIY版Extra/Encoreステージ中は GAMESTATE:GetCurrentStage() が 'Stage_Final' を
-- 返すため、Final判定が先にヒットして「Final Stage」とアナウンスされていた。
-- 他ファイル(ScreenStageInformationのsStage判定等)と同様に、ManualExtraStageLevel
-- による判定を最優先で行う。
local Announcer
if ManualExtraStageLevel == 1 then
	Announcer = "stage extra1"
elseif ManualExtraStageLevel == 2 then
	Announcer = "stage extra2"
elseif GAMESTATE:IsCourseMode() then
	-- コース中は 'Stage_Nonstop' が返り、下の分岐がどれも成立しないため
	-- Announcer が nil のままになってしまう。コースの何曲目かで鳴らし分ける。
	-- なお ScreenStageInformation はコースが始まる前にも表示されるため、
	-- GetLoadingCourseSongIndex() が -1 等を返して "stage 0" のような
	-- 存在しない名前になり無音になることがある(エラーは出ない)。
	-- そのため 1 未満にならないよう丸めている。
	local idx = GAMESTATE:GetLoadingCourseSongIndex() or 0
	local curStage = idx + 1
	if curStage < 1 then curStage = 1 end
	local course = GAMESTATE:GetCurrentCourse()
	if course and curStage >= course:GetEstimatedNumStages() then
		Announcer = "stage final"
	else
		Announcer = "stage " .. curStage
	end
elseif (GAMESTATE:IsExtraStage()) then
	Announcer = "stage extra1"
elseif (GAMESTATE:IsExtraStage2()) then
	Announcer = "stage extra2"
elseif (GAMESTATE:GetCurrentStage() == 'Stage_1st') then
	Announcer = "stage 1"
elseif (GAMESTATE:GetCurrentStage() == 'Stage_2nd') then
	Announcer = "stage 2"
elseif (GAMESTATE:GetCurrentStage() == 'Stage_3rd') then
	Announcer = "stage 3"
elseif (GAMESTATE:GetCurrentStage() == 'Stage_4th') then
	Announcer = "stage 4"
elseif (GAMESTATE:GetCurrentStage() == 'Stage_Final') then
	Announcer = "stage final"
elseif (GAMESTATE:IsEventMode()) then
	Announcer = "stage event"
end

if not GAMESTATE:IsCourseMode() and type(DDRStageNextRole)=="function" then
    local voices={Stage_1st="stage 1",Stage_2nd="stage 2",Stage_3rd="stage 3",Stage_4th="stage 4",
        Stage_5th="stage 5",Stage_6th="stage 6",Stage_Final="stage final",
        Stage_Extra1="stage extra1",Stage_Extra2="stage extra2",Stage_Event="stage event"}
    Announcer=voices[DDRStageNextRole(true)] or Announcer
end

-- どの条件にも当てはまらなかった場合でも PlayAnnouncer に nil を渡さない。
if not Announcer then
	Announcer = "stage 1"
end

-- DDR SELECTION: 版スキン中は A3 の効果音 "stage sound X" を鳴らさない。2014 は原典の音声ファイル(Sounds/DDRSelection 2014 stage *)で発声
-- IMPORTANT: 判定(Detect)をここで行う。このファイルは ScreenStageInformation in.lua から読まれ、
--   decorations/default.lua より先に評価されることがあるため(そちらでも Detect している)。
if type(DDRSelectionDetect) == "function" then pcall(DDRSelectionDetect) end
local skinVoice, skinActive = nil, false
if type(DDRSelectionSkin) == "function" then
	local ok, s = pcall(DDRSelectionSkin)
	skinActive = ok and s ~= nil
	if type(DDRSelectionStageVoicePath) == "function" then
		local ok2, p = pcall(DDRSelectionStageVoicePath)
		if ok2 then skinVoice = p end
	end
end
-- ステージ名を発声しない版(1st。2026-09-21 ユーザー指定)。本家の IR スキンは発声しない。
-- IMPORTANT: 表示(_stg フォントの STAGE 名)は出したまま。止めるのは音だけ。
local noAnnounce = false
if type(DDRSelectionSuppressStageAnnounce) == "function" then
	local ok3, v = pcall(DDRSelectionSuppressStageAnnounce)
	noAnnounce = (ok3 and v == true)
end

-- ---- 発声のタイミング(2026-09-20)------------------------------------------
-- ステージ名の発声は**ステージ名が出るのと同じ流れ**で鳴らす(2026-09-20 ユーザー指定)。
-- 導入ムービー(→ docs/ddr-selection.md)があるときは、従来の演出ごと INTRO 秒ずれているので
-- 発声も INTRO 秒後にする。**動画の頭で鳴らしてはいけない。**
--
-- IMPORTANT: **`SOUND:PlayAnnouncer` は「あとから」呼ぶと鳴らない**(2026-09-20 実機ログで確定。
--   画面の構築中に呼んだときだけ鳴る。原因は未特定)。同じタイミングで呼んだ
--   `SOUND:PlayOnce(パス)` は鳴ったので、**遅らせるときはフォルダを自分で読んで PlayOnce する**
--   (= エンジンの PlayOnceFromDir と同じことを Lua でやる)。
-- IMPORTANT: **導入ムービーが無いとき(通常曲 / 20th / Celebration)は従来の `PlayAnnouncer` のまま。**
--   動いているものを触らない。
local INTRO = 0
if type(DDRSelectionIntroDelay) == "function" then
	local ok, d = pcall(DDRSelectionIntroDelay)
	if ok and type(d) == "number" then INTRO = d end
end

local SOUND_EXT = { mp3 = true, ogg = true, oga = true, wav = true, opus = true, flac = true }

-- 現在のアナウンサーの <name> フォルダから 1 つ選んで鳴らす(PlayAnnouncer の代わり)
local function PlayAnnouncerLate(name)
	if type(name) ~= "string" or name == "" then return false end
	local ann = "DDR A"
	pcall(function()
		local cur = ANNOUNCER:GetCurrentAnnouncer()
		if type(cur) == "string" and cur ~= "" then ann = cur end
	end)
	local dir = "/Announcers/" .. ann .. "/" .. name .. "/"
	local listing = nil
	pcall(function() listing = FILEMAN:GetDirListing(dir, false, true) end)
	local pick = {}
	if type(listing) == "table" then
		for _, f in pairs(listing) do
			local file = tostring(f)
			-- IMPORTANT: Lua のパターンで "/" にバックスラッシュを付けない。
			-- "\/" は**無効なエスケープ**でファイルごと読み込み失敗する
			-- (2026-09-20 に踏んだ。Tools_luacheck.py の lupa は通してしまう)。
			local ext = string.lower(file:match("%.([^%./]+)$") or "")
			if SOUND_EXT[ext] then
				-- bReturnPathToo = true ならフルパスで返るが、念のため前置も面倒を見る
				if not file:find("/") then file = dir .. file end
				pick[#pick + 1] = file
			end
		end
	end
	if #pick == 0 then
		Trace("[DDRSelection] アナウンスの音が無い(無音でよい): " .. dir)
		return false
	end
	local path = pick[math.random(#pick)]
	Trace("[DDRSelection] ステージ名の発声(遅延) " .. path)
	SOUND:PlayOnce(path)
	return true
end

-- decorations/default.lua の子アクターが INTRO 秒後に呼ぶ
function DDRSelectionPlayStageAnnounce()
	local a = DDR_SELECTION_PENDING_ANNOUNCE
	if not a then return end
	DDR_SELECTION_PENDING_ANNOUNCE = nil
	if a.noAnnounce then
		local cur = ""
		pcall(function() cur = ANNOUNCER:GetCurrentAnnouncer() or "" end)
		Trace("[DDRSelection] ステージ名は発声しない版(そのときのアナウンサー=" .. tostring(cur) .. ")")
		return
	end
	if a.voice then
		Trace("[DDRSelection] ステージ名の発声は版の音声 " .. a.voice)
		SOUND:PlayOnce(a.voice)
		return
	end
	if not a.skinActive then PlayAnnouncerLate("stage sound X") end
	PlayAnnouncerLate(a.announcer)
end

if INTRO > 0 then
	-- 導入ムービーあり: 鳴らす内容を預けるだけ(decorations が INTRO 秒後に鳴らす)
	DDR_SELECTION_PENDING_ANNOUNCE = { announcer = Announcer, voice = skinVoice, skinActive = skinActive, noAnnounce = noAnnounce }
	return Def.ActorFrame{}
end

-- ゲストだけの HOW TO PLAY: ステージ名も効果音も鳴らさない(2026-09-30)。この画面は CAUTION の間に
-- 事前準備され、このファイルは読み込まれた瞬間に鳴らすので、CAUTION 中に「1st STAGE」が鳴っていた
if type(GuestHowToPlayArmed) == "function" and GuestHowToPlayArmed() then
	Trace("[GuestHowToPlay] ステージ名の発声を止めました(ENJOY)")
	return Def.ActorFrame{}
end
-- ---- 従来どおり(読み込まれた瞬間に鳴らす)。ここは変えない ----
if noAnnounce then
	Trace("[DDRSelection] ステージ名は発声しない版")
	return Def.ActorFrame{}
end
if skinVoice then
	Trace("[DDRSelection] ステージ名の発声は版の音声 " .. skinVoice)
	SOUND:PlayOnce(skinVoice)
	return Def.ActorFrame{}
end
if not skinActive then SOUND:PlayAnnouncer("stage sound X") end
-- 適正レベル測定の曲(LET'S CHECK YOUR LEVEL! / Steps to the Star)はステージ番号を言わない(表示は ENJOY。
-- → StageDisplay.lua / Scripts/07 LCYL.lua)。効果音(stage sound X)は上で鳴らしたまま。
if not GAMESTATE:IsCourseMode() and type(IsLCYLSong) == "function" then
	local ok4, lcyl = pcall(IsLCYLSong, GAMESTATE:GetCurrentSong())
	if ok4 and lcyl then
		Trace("[LCYL] ステージ番号の発声を止めました(ENJOY)")
		return Def.ActorFrame{}
	end
end
return Def.ActorFrame{
	SOUND:PlayAnnouncer(Announcer);
};
