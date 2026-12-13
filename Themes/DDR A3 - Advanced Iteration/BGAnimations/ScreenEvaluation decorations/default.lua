if type(DDRStageCommitResult)=="function" then DDRStageCommitResult() end
local FLARE_BADGE_ZOOM = 0.225 -- 320x360 high-resolution badge; quarter of the former 0.9 scale.
-- DDR SELECTION : 版のアナウンサー(1st = DDR 1st Mix 等)をここで DDR A へ戻す。
-- IMPORTANT: このファイルはリザルト画面の Init で評価される = エンジンが evaluation * のアナウンスを解決する前。
-- ここより後ろへ動かさないこと(→ docs/ddr-selection.md「段階 3a」)。
if type(DDRSelectionRestoreAnnouncer) == "function" then pcall(DDRSelectionRestoreAnnouncer, "Evaluation") end

-- Course results describe the selected whole Trail, not the final song's Steps.
-- Display only: keep all score/save lookups bound to the original Trail.
local function EvaluationChartDisplay(pn)
	if GAMESTATE:IsCourseMode() then
		local trail = GAMESTATE:GetCurrentTrail(pn)
		if not trail then return nil, "" end
		local diff = trail:GetDifficulty()
		if type(CourseTrailDisplayDifficulty) == "function" then
			diff = CourseTrailDisplayDifficulty(trail) or diff
		end
		if type(IsDanCourse) == "function" and IsDanCourse() then diff = "Difficulty_Challenge" end
		local meter = type(CourseTrailMaxMeter) == "function" and CourseTrailMaxMeter(trail) or trail:GetMeter()
		return diff, meter
	end
	local steps = GAMESTATE:GetCurrentSteps(pn)
	if not steps then return nil, "" end
	local meter = type(LevelConvertMeter) == "function"
		and LevelConvertMeter(steps, GAMESTATE:GetCurrentSong()) or steps:GetMeter()
	return steps:GetDifficulty(), meter
end

-- スター獲得演出(星・nine・bar)を出さない条件をまとめたもの。
--  ・コースモード中: スター制度自体が対象外
--  ・ALLOW EXTRA STAGE が有効: ネイティブのExtra機能を使うため、
--    独自のスター進出制度とは併用しない
function IsStarDisplayDisabled()
	if GAMESTATE:IsCourseMode() then return true end
	if PREFSMAN:GetPreference("AllowExtraStage") then return true end
	-- ゲストだけのプレイはスター制度の対象外(9 個の枠・獲得演出・効果音とも出さない。→ Scripts/07 Card.lua)
	if type(AllGuestPlayers) == "function" and AllGuestPlayers() then return true end
	return false
end

-- EXTRA_GAUGE : Extra 進出時のゲージ(2026-09-11 ユーザー要望)。
-- FLAREを維持し、混在VERSUSでは相手のNORMALも維持。選択済みのバッテリーは残機数ごと維持。
-- FLARE混在でないNORMALは従来のExtra既定値LIFE4へ。
local EXTRA_KEEP_FLARE = true
-- ENCORE_COND : Encore 進出条件にフレア Ⅵ 以上に加えて LIFE4 / RISKY(バッテリー)を含める(2026-09-11 ユーザー要望。
--   どちらもフレア Ⅵ より厳しい)。Preferred / Song どちらかのモディファイアに 4Lives / 1Lives があれば真。
local ENCORE_ACCEPT_BATTERY = true
local ENCORE_PER_PLAYER = true   -- 2026-09-27: 進出条件をプレイヤーごとに見る(false で従来)

-- DAN_MODE : 段位認定のリザルトに出す段(コース名)の位置と大きさ(songinfo 枠の座標。通常の曲名は y -9 / zoom 0.9)
-- GOLDEN LEAGUE : プレイヤーネームの下に出す TOTAL LEAGUE SCORE の帯。
-- → docs/golden-league.md / BGAnimations/_LeagueScoreBand.lua
-- 名前プレート(_shared/<model>player 306x62 を zoom 0.667)の中心が cy-181 なので、
-- その下端(cy-160.5)のすぐ下に置く。x は画面の外側ぞろえ。
local GL_BAND_X    = 0       -- 画面の左端 / 右端からの距離(名前プレートと同じく端に付ける)
local GL_BAND_Y    = -161    -- cy からの距離(帯の上端)
local GL_BAND_ZOOM = 0.45
-- IMPORTANT: 本家は **登場: 名前プレート -> 0.15 秒後に GL 帯 / 退場: GL 帯 -> 0.15 秒後に名前プレート**
--   (2026-09-13 ユーザーが本家で確認)。**登場と退場で順番が逆**なので、
--   退場はプレート側(と BPL バッジ)を遅らせている。
local GL_BAND_DELAY = 0.10
-- 名前プレート(と BPL バッジ)の入場。**ドアが開き切ってから**動き出す
-- (2026-09-13 ユーザー指定。ドアは `ScreenEvaluation in/Cleared/Normal.lua` が
--  `sleep(0.2) -> linear(0.1)` で消えるので 0.3 秒。そこに余白を足した)。
local PLATE_IN_DELAY = 0.35   -- 動き出すまで
local PLATE_IN_SEC   = 0.18   -- スライドにかける秒数(2026-09-13 に 0.25 から速く)
local PLATE_IN_DX    = 300    -- 画面外からの距離(退場の addx と同じ)

local DAN_NAME_Y    = 0
local DAN_NAME_ZOOM = 1.0

local t = Def.ActorFrame{};
t[#t+1]=Def.Actor{
    Name="StagePolicyResultRecorder",
    InitCommand=function()
        if type(DDRStageCommitResult)=="function" then DDRStageCommitResult() end
    end,
}

local StageIndex = GAMESTATE:GetCurrentStageIndex()
local FinalStage = PREFSMAN:GetPreference("SongsPerPlay")

-- 「結果画面が対象としているステージ」はSTATSMAN:GetCurStageStats()を正とする。
-- GAMESTATE:GetCurrentStage()は「次に進むステージ」を返している可能性があり、
-- EXTRA進出確定後のFinal結果画面でExtra1と誤検出される原因になっていたため、
-- STATSMANが取得できる限りはそちらだけを見て、GAMESTATEにはフォールバックしない。
local function GetEvalStageString()
	if type(DDRStageResultRole)=="function" then
		local role=DDRStageResultRole(); if role then return role end
	end
	local ss = STATSMAN:GetCurStageStats()
	if ss then
		return tostring(ss:GetStage())
	end
	return tostring(GAMESTATE:GetCurrentStage())
end

local function IsExtra1StageCurrent()
	local s = GetEvalStageString()
	return s == "Stage_Extra1" or s == "Extra1"
end

local function IsExtra2StageCurrent()
	local s = GetEvalStageString()
	return s == "Stage_Extra2" or s == "Extra2"
end

-- GAMESTATE:IsExtraStage()/IsExtraStage2()は、このビルドでは「現在のステージがExtraである」ではなく
-- 「EXTRA進出条件が確定した」ことを示している疑いがある(Finalの結果画面で早々にtrueになり、
-- スター演出行全体が非表示になる不具合の原因と推測される)。STATSMAN優先のIsExtra1/2StageCurrent()
-- のみで判定し、これらのネイティブ関数には依存しない。
local function IsExtraStageCurrent()
	return IsExtra1StageCurrent() or IsExtra2StageCurrent()
end

local function IsFinalStageCurrent()
	if IsExtraStageCurrent() then return false end
	local s = GetEvalStageString()
	-- STATSMANの"Stage_Final"文字列判定は実測で確実に機能しているため、これのみで判定する。
	-- (StageIndexとFinalStageの数値比較によるフォールバックは、索引の始点の想定違いにより
	--  2曲設定の1曲目でも誤ってtrueを返すバグの原因になっていたため削除した)
	return s == "Stage_Final" or s == "Final"
end

local function GetPlayerStateVars(pn)
	local enabled = GAMESTATE:IsPlayerEnabled(pn)
	local real = 0
	local earned = 0
	if enabled then
		real = (type(GetPlayerStarCount) == "function") and GetPlayerStarCount(pn) or 0
		earned = (type(CalculateEarnedStars) == "function") and CalculateEarnedStars(pn) or 0
		-- VERSUS でゲストが混ざったとき、ゲスト側の星は落とさない(落下演出と効果音も出ない)
		if type(IsGuestPlayer) == "function" and IsGuestPlayer(pn) then real, earned = 0, 0 end
	end
	local display = math.min(real + earned, 9)
	return enabled, real, earned, display
end

t[#t+1] = Def.ActorFrame{
	StandardDecorationFromFile("Header","Header");
	StandardDecorationFromFileOptional("Footer","Footer");
}

-- NEW RECORD判定。
-- ネイティブのGetPersonalHighScoreIndex()/GetMachineHighScoreIndex()は、エンジン内部の
-- ハイスコアリスト順位(ダンスポイント率ベースで並んでいる)を見ているため、画面に出している
-- 1,000,000点満点のDDRスコアとは順位が一致せず、「DDRスコアは更新したのにNEW RECORDが
-- 出ない」という逆転が起きていた。そのため、DDRスコア(pss:GetScore())で直接比較する。
local function IsNewDDRRecord(pn)
	local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats(pn)
	if not pss then return false end
	local curScore = pss:GetScore() or 0
	if curScore <= 0 then return false end

	-- COURSE_MODE : コースの記録は (曲, 譜面) ではなく (コース, Trail) 単位で
	-- 保存されている(Save/LocalProfiles/{ID}/Stats.xml の <CourseScores>)。
	-- 以前はコース中でも曲/譜面で引いていたため、最終曲のハイスコアリストと
	-- 突き合わせることになり **NEW RECORD が一度も出なかった**(2026-09-05 修正)。
	-- 引き方はクリアランプ(Graphics/MusicWheelItem Course NormalPart/grade.lua)と同じ。
	-- 比較に使うスコアは通常プレイと同じ pss:GetScore()(= 1,000,000 点換算の DDR スコア)。
	local key1, key2
	if GAMESTATE:IsCourseMode() then
		key1 = GAMESTATE:GetCurrentCourse()
		key2 = GAMESTATE:GetCurrentTrail(pn)
	else
		key1 = GAMESTATE:GetCurrentSong()
		key2 = GAMESTATE:GetCurrentSteps(pn)
	end
	if not key1 or not key2 then
		-- 比較材料が取れない場合のみ、従来のネイティブ判定にフォールバックする
		return pss:GetMachineHighScoreIndex() == 0 or pss:GetPersonalHighScoreIndex() == 0
	end

	-- 記録リストは既に今回のプレイを含んだ状態で参照されるため、
	-- 「今回のスコア以上の記録が1件(=今回自身)だけ」なら自己ベスト更新とみなす。
	local function CountAtLeast(profile)
		if not profile then return 0 end
		local ok, list = pcall(function() return profile:GetHighScoreList(key1, key2) end)
		if not ok or not list then return 0 end
		local okScores, scores = pcall(function() return list:GetHighScores() end)
		if not okScores or not scores then return 0 end
		local n = 0
		for _, hs in ipairs(scores) do
			local okS, sc = pcall(function() return hs:GetScore() end)
			if okS and sc and sc >= curScore then n = n + 1 end
		end
		return n
	end

	if CountAtLeast(PROFILEMAN:GetProfile(pn)) == 1 then return true end
	if CountAtLeast(PROFILEMAN:GetMachineProfile()) == 1 then return true end
	return false
end

-- GOLDEN LEAGUE : リザルトの加点。→ docs/golden-league.md
-- IMPORTANT: **プレイヤーのループより前に置くこと。** InitCommand は t に足した順に走るので、
--   後ろに置くと同じ画面の TOTAL LEAGUE SCORE の帯(_LeagueScoreBand)が
--   **加点前の値を読んでしまう**(2026-09-13 実機で 0 のまま動かなかった)。
t[#t+1] = LoadActor(THEME:GetPathB("ScreenEvaluation", "decorations/LeagueSaver"))

for _,pn in pairs(GAMESTATE:GetEnabledPlayers()) do
	local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats(pn)
	-- GUEST : ゲストは 3 つ星の枠を出さない。名前プレートは出し、名前の代わりに PLAYER 1 / 2(本家どおり。→ Scripts/07 Card.lua)
	local isGuest = type(IsGuestPlayer) == "function" and IsGuestPlayer(pn)
	if IsNewDDRRecord(pn) then
		t[#t+1] = Def.Sprite{
			Texture="Record",
			InitCommand=function(s) s:zoomx(0.667):xy(pn==PLAYER_1 and _screen.cx-195 or _screen.cx+232,_screen.cy-65) end,
			OnCommand=function(s) s:zoomy(0):sleep(2.3):linear(0.1):zoomy(0.667) end,
			OffCommand=function(s) s:decelerate(0.05):zoomy(0) end,
		};
		t[#t+1] = Def.Sound {
			File=THEME:GetPathS("ScreenEvaluation", "NewRecord"),
			-- 適正レベル測定のリザルトは画面の入場で同じ音を鳴らす(in/default.lua)ので、ここでは鳴らさない(二重になる)
			Condition=not (type(LCYLResultActive) == "function" and LCYLResultActive()),
			OnCommand=function(s) s:play() end,
		};
	end
	t[#t+1] = Def.Sprite{
		Texture=Language().."exp",
		InitCommand=function(s) s:xy(pn==PLAYER_1 and _screen.cx-212.5 or _screen.cx+212.5,_screen.cy+179):zoom(0.6) end,
		OffCommand=function(s) s:sleep(0.2):linear(0.2):addx(pn==PLAYER_1 and -700 or 700)  end,
	};

	local bplStr = ""
	local profile = PROFILEMAN:GetProfile(pn)
	if profile then
		local profileID = nil
		local numProfiles = PROFILEMAN:GetNumLocalProfiles()
		for i = 0, numProfiles - 1 do
			local id = PROFILEMAN:GetLocalProfileIDFromIndex(i)
			local pObj = PROFILEMAN:GetLocalProfileFromIndex(i)
			if pObj and profile:GetGUID() == pObj:GetGUID() then
				profileID = id
				break
			end
		end

		if profileID and type(LoadDDRProfileDataByProfileID) == "function" then
			local pData = LoadDDRProfileDataByProfileID(profileID)
			if pData and pData.BPL then
				bplStr = tostring(pData.BPL)
			end
		elseif type(LoadDDRProfileData) == "function" then
			local pData = LoadDDRProfileData(pn)
			if pData and pData.BPL then
				bplStr = tostring(pData.BPL)
			end
		end
	end

	local imgPath = THEME:GetPathG("","BPL/" .. bplStr .. ".png", true)
	if bplStr ~= "" and bplStr ~= "0" and imgPath and FILEMAN:DoesFileExist(imgPath) then
		t[#t+1] = LoadActor(imgPath) .. {
			InitCommand=function(s)
				s:xy(pn==PLAYER_1 and SCREEN_LEFT+72 or SCREEN_RIGHT-72, _screen.cy-217)
				 :zoom(0.43)
				 :draworder(60)
				local imgWidth = s:GetWidth()
				if imgWidth and imgWidth > 0 then
					local fadeRatio = 10 / imgWidth
					s:fadeleft(fadeRatio):faderight(fadeRatio)
				end
			end,
			OnCommand=function(s)
				s:addx(pn==PLAYER_1 and -PLATE_IN_DX or PLATE_IN_DX)
				s:sleep(PLATE_IN_DELAY):linear(PLATE_IN_SEC)
				s:addx(pn==PLAYER_1 and PLATE_IN_DX or -PLATE_IN_DX)
			end,
			-- GOLDEN LEAGUE : 退場は **GL 帯 -> 0.15 秒後に名前プレート**(2026-09-13 ユーザー指定)
			OffCommand=function(s)
				s:sleep(0.2 + GL_BAND_DELAY):linear(0.2):addx(pn==PLAYER_1 and -300 or 300)
			end,
		}
	end

	local IsScore = "NORMAL.png"
	if IsEXScore() then
		IsScore = "EX.png"
	end
	
	t[#t+1] = Def.ActorFrame{
		InitCommand=function(s) s:zoom(0.667):xy(pn==PLAYER_1 and _screen.cx-208 or _screen.cx+220,_screen.cy-40) end,
		OffCommand=function(s) s:sleep(0.2):linear(0.2):diffusealpha(0) end,
		Def.Sprite{
			Texture=IsScore,
			InitCommand=function(s) s:xy(-124,-36) end,
		};
	};
	
	t[#t+1] = Def.ActorFrame{
		InitCommand=function(s) s:zoom(0.667):xy(pn==PLAYER_1 and _screen.cx-195 or _screen.cx+230,_screen.cy-42) end,
		OffCommand=function(s) s:sleep(0.2):linear(0.2):diffusealpha(0) end,
		Def.RollingNumbers{
			File="ScreenEvaluation ScoreNumber",
			InitCommand=function(s) s:x(0):playcommand("Set") end,
			OffCommand=function(s) s:sleep(0.067):zoom(0) end,
			SetCommand=function(s)
				local score
				-- ゲストは記録を残さないためダンスポイントを 0 にしている(ScreenGameplay decorations)。
				--   確認用にこの画面で筐体の記録順位を出す(-1 = 入っていない)
				if type(IsGuestPlayer) == "function" and IsGuestPlayer(pn) then
					local ok, idx = pcall(function() return pss:GetMachineHighScoreIndex() end)
					Trace("[GuestRecord] リザルト " .. ToEnumShortString(pn) .. " 筐体の記録順位=" .. tostring(ok and idx))
				end
				if IsEXScore() and type(IsGuestPlayer) == "function" and IsGuestPlayer(pn) then
					-- ダンスポイントが 0 なので判定数から EX を出す
					score = pss:GetTapNoteScores("TapNoteScore_W1") * 3 + pss:GetTapNoteScores("TapNoteScore_W2") * 2
						+ pss:GetTapNoteScores("TapNoteScore_W3") + pss:GetHoldNoteScores("HoldNoteScore_Held") * 3
					s:Load("RollingNumbersEvaluationEXScore"):targetnumber(score)   -- リザルト専用(2.3 秒で数え上げる。metrics)
				elseif IsEXScore() then
					score = (pss:GetPossibleDancePoints())*(pss:GetPercentDancePoints())
					s:Load("RollingNumbersEvaluationEXScore"):targetnumber(score)   -- リザルト専用(2.3 秒で数え上げる。metrics)
				else
					score = pss:GetScore()
					s:Load("RollingNumbersEvaluation"):targetnumber(score)
				end
			end,
		};
	};
	
	t[#t+1] = LoadActor("Grade")..{
		InitCommand=cmd(zoom,0.667;draworder,11;x,_screen.cx-268;y,_screen.cy-215);
		OffCommand=cmd(sleep,0.2;linear,0.2;diffusealpha,0);
	};
	
	t[#t+1] = Def.ActorFrame{
		Name="StepsDisplay",
		InitCommand=function(s) s:xy(pn==PLAYER_1 and _screen.cx-153 or _screen.cx+149,_screen.cy-201):zoom(0.667) end,
		OffCommand=function(s) s:linear(0.25):diffusealpha(0) end,
		Def.Sprite{
			Texture=THEME:GetPathG("", "_shared/Style"),
			InitCommand=function(s) s:xy(2,5):pause():queuecommand("Set") end,
			SetCommand=function(self)
				local style = GAMESTATE:GetCurrentStyle()
				if style:GetStyleType() == "StyleType_OnePlayerOneSide" then
					self:setstate(0);
				elseif style:GetStyleType() == "StyleType_TwoPlayersTwoSides" then
					self:setstate(1);
				elseif style:GetStyleType() == "StyleType_OnePlayerTwoSides" then
					self:setstate(2);
				end;
			end;
		};
		Def.BitmapText{
			Font="_impact 32px",
			InitCommand=function(self)
				self:x(3):y(31):zoom(0.74)
				local diff = EvaluationChartDisplay(pn)
				self:settext(diff and THEME:GetString("CustomDifficulty",ToEnumShortString(diff)) or "")
				self:diffuse(diff and GameColor.Difficulty[diff] or color("White"))
			end,
		};
		Def.BitmapText{
			Font="EvaluationMeter",
			InitCommand=function(self)
				self:xy(-3,52):shadowlength(0):zoom(0.34):diffuse(color("White"))
				local _, meter = EvaluationChartDisplay(pn)
				self:settext(meter)
			end,
		};
Def.Sprite{
		Name="FlareBadge"..ToEnumShortString(pn),
		InitCommand=function(s)
			s:xy(pn==PLAYER_1 and 36 or -25, 145):zoom(FLARE_BADGE_ZOOM):visible(false)
				local level
				if type(FlareModeForPlayer) == "function" then level = FlareModeForPlayer(pn) else level = FlareMode end
				if not level then return end
			local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats(pn)
			if not pss then return end
			if not pss:GetFailed() then
				-- FLOATING はクリアした時点のレベル(Scripts/07 FloatingFlare.lua)
					local lv = level
				if type(FloatingResultLevel) == "function" then lv = FloatingResultLevel(pn) or lv end
				s:Load(THEME:GetPathG("","Flare/badge_flare"..lv..".png"))
				s:visible(true)
			end
		end,
	};
	};
	t[#t+1] = Def.ActorFrame{
		-- 名前プレートは TOTAL LEAGUE SCORE の帯と同じ層(50)。適正レベル測定の図解(20)より上に出すため(2026-09-25)
		InitCommand=function(s) s:draworder(50) end,
		Def.Sprite{
			Texture=THEME:GetPathG("","_shared/"..Model().."player"),
			InitCommand=function(s) s:xy(pn==PLAYER_1 and SCREEN_LEFT+48 or SCREEN_RIGHT-48,_screen.cy-181):zoom(0.667):rotationy(pn==PLAYER_1 and 0 or 180) end,
			OnCommand=function(s)
				s:addx(pn==PLAYER_1 and -PLATE_IN_DX or PLATE_IN_DX)
				s:sleep(PLATE_IN_DELAY):linear(PLATE_IN_SEC)
				s:addx(pn==PLAYER_1 and PLATE_IN_DX or -PLATE_IN_DX)
			end,
			OffCommand=function(s) s:sleep(0.2 + GL_BAND_DELAY):linear(0.2):addx(pn==PLAYER_1 and -300 or 300) end,
		};
		Def.BitmapText{
			Font="scorename",
			InitCommand=function(s)
				s:xy(pn==PLAYER_1 and SCREEN_LEFT+100 or SCREEN_RIGHT-100,_screen.cy-181)
				s:horizalign(pn==PLAYER_1 and right or left)
				if PROFILEMAN:GetNumLocalProfiles() >= 1 and not isGuest then
					s:settext(string.upper(PROFILEMAN:GetPlayerName(pn)))
				else
					s:settext(pn==PLAYER_1 and "PLAYER 1" or "PLAYER 2")
				end
				s:draworder(50):maxwidth(150):diffuse(color("#feec0a")):zoomx(0.53):zoomy(0.52);
			end,
			OnCommand=function(s)
				s:addx(pn==PLAYER_1 and -PLATE_IN_DX or PLATE_IN_DX)
				s:sleep(PLATE_IN_DELAY):linear(PLATE_IN_SEC)
				s:addx(pn==PLAYER_1 and PLATE_IN_DX or -PLATE_IN_DX)
			end,
			OffCommand=function(s) s:sleep(0.2 + GL_BAND_DELAY):linear(0.2):addx(pn==PLAYER_1 and -300 or 300) end,
		};
	};

	-- GOLDEN LEAGUE : TOTAL LEAGUE SCORE の帯。**登場は名前プレートの 0.15 秒後、
	-- 退場は帯が先で名前プレートが 0.15 秒後**(本家と同じ。GL_BAND_DELAY)。
	-- 出す値が無いとき(ゲスト / GOLDEN LEAGUE が Off)は中で丸ごと隠れる。
	t[#t+1] = LoadActor(THEME:GetPathB("", "_LeagueScoreBand"), pn, "stage", {
		x = pn==PLAYER_1 and SCREEN_LEFT+GL_BAND_X or SCREEN_RIGHT-GL_BAND_X,
		y = _screen.cy+GL_BAND_Y,
		right = (pn ~= PLAYER_1),
		zoom = GL_BAND_ZOOM,
		draworder = 50,
		enterx = pn==PLAYER_1 and SCREEN_LEFT+GL_BAND_X-PLATE_IN_DX or SCREEN_RIGHT-GL_BAND_X+PLATE_IN_DX,
		entersec = PLATE_IN_SEC,
		enterdelay = PLATE_IN_DELAY + GL_BAND_DELAY,
	})..{
		-- IMPORTANT: **退場は帯が先**。名前プレート側が 0.15 秒あとに動く。
		OffCommand=function(s) s:sleep(0.2):linear(0.2):addx(pn==PLAYER_1 and -300 or 300) end,
	};

	if not IsExtraStageCurrent() and not isGuest then
		t[#t+1] = LoadActor(THEME:GetPathB("ScreenEvaluation","decorations/stars")) .. {
			InitCommand=function(s) s:xy(pn==PLAYER_1 and _screen.cx-54 or _screen.cx+278,_screen.cy-10):zoom(0.667) end,
			OffCommand=function(s) s:sleep(0.2):linear(0.2):addx(pn==PLAYER_1 and -700 or 700) end,
		};
	end;
end;

-- COURSE_BANNER : コースバナーの表示設定。通常プレイのジャケットとは独立して管理する。
-- 2026-09-11 に段位とコースで枠を分けた(ユーザー相談)。実データの内訳:
--   段位 22 枚 = 全部 889x169 / X2・X3・A20 の 63 枚 = 256x256・512x512(ジャケット型) /
--   Default・A20 の 11 枚 = 512x160・256x80(16:5)。
-- 方式は "fit"(縦横比を保って枠に収める。**拡大も許す**)を推奨。"cover"(枠いっぱいに拡大して
-- はみ出しを切り抜く)はジャケット型で絵の 7 割を捨てるので既定にしない。切り分け用に残す。
COURSE_BANNER_MODE  = "fit"      -- "fit" | "cover"
COURSE_BANNER_UPSCALE = true     -- 枠より小さい画像(256x80 等)を枠まで拡大する(旧: 拡大しない)
-- コース(段位以外)の枠。ジャケット型は 144x144、16:5 は 275x86 になる
COURSE_BANNER_MAX_W = 275
COURSE_BANNER_MAX_H = 144
-- 段位の枠。889x169 なので 275x52。合否バッジ(SCREEN_TOP+65、高さ 52)の直下に来るため、
-- 高さは控えめにし、位置も別に持つ
DAN_BANNER_MAX_W    = 275
DAN_BANNER_MAX_H    = 60
-- 画面中央からの縦位置。y は下方向が正なので、**数値を大きくすると下がる**
-- (通常プレイは -134 のまま。ここだけコース用)。
-- 2026-09-05: -124 から 6px 下げた(ユーザー指示)。
COURSE_BANNER_Y     = -118
DAN_BANNER_Y        = -114       -- 段位だけ 4px 下(バッジとの余白を取る。実機で追い込む)

t[#t+1] = Def.ActorFrame{
	Name="Jacket";
	InitCommand=function(s)
		s:x(_screen.cx+1):draworder(1)
		-- COURSE_MODE : コースはバナー(横長)でジャケットと形が違うため、
		-- 縦位置を別管理にしている。通常プレイ側の -134 は変更しないこと。
		if GAMESTATE:IsCourseMode() then
			local dan = (type(IsDanCourse) == "function") and IsDanCourse()
			s:y(_screen.cy + (dan and DAN_BANNER_Y or COURSE_BANNER_Y))
		else
			s:y(_screen.cy - 134)
		end
	end;
	Def.Sprite {
		OnCommand=function(s)
			-- COURSE_MODE : コースのリザルトは1回だけで、内容はコース全体の合計。
			-- そのため曲のジャケットではなくコースのバナーを出す。
			-- バナーが用意されていない場合は共通のフォールバック画像を使う。
			if GAMESTATE:IsCourseMode() then
				local course = GAMESTATE:GetCurrentCourse()
				if course and course:HasBanner() then
					s:Load(course:GetBannerPath())
				else
					s:Load(THEME:GetPathG("Common","fallback banner"))
				end
				-- バナーは作品ごとにサイズがまちまち(冒頭の COURSE_BANNER_* を参照)。
				local dan = (type(IsDanCourse) == "function") and IsDanCourse()
				local boxW = dan and DAN_BANNER_MAX_W or COURSE_BANNER_MAX_W
				local boxH = dan and DAN_BANNER_MAX_H or COURSE_BANNER_MAX_H
				local w, h = s:GetWidth(), s:GetHeight()
				s:cropleft(0):cropright(0):croptop(0):cropbottom(0)
				if w and h and w > 0 and h > 0 then
					if COURSE_BANNER_MODE == "cover" then
						-- 枠いっぱいに拡大し、はみ出す側を左右 / 上下均等に切り抜く
						local scale = math.max(boxW / w, boxH / h)
						s:zoom(scale)
						local cx = math.max(0, (w * scale - boxW) / (w * scale) / 2)
						local cy = math.max(0, (h * scale - boxH) / (h * scale) / 2)
						s:cropleft(cx):cropright(cx):croptop(cy):cropbottom(cy)
					else
						local scale = math.min(boxW / w, boxH / h)
						if not COURSE_BANNER_UPSCALE then scale = math.min(scale, 1) end
						s:zoom(scale)
					end
				end
				return
			end
			local song = GAMESTATE:GetCurrentSong()
			if song then
				if type(GetJacketPath) == "function" then
					s:Load(GetJacketPath(song))
				elseif song:HasJacket() then
					s:Load(song:GetJacketPath())
				elseif song:HasBackground() then
					s:Load(song:GetBackgroundPath())
				else
					s:Load(THEME:GetPathG("","_blank"))
				end
			else
				s:Load(THEME:GetPathG("","_blank"))
			end;
			s:setsize(144,144)
		end;
		OffCommand=cmd(sleep,0.2;bouncebegin,0.175;zoomy,0);
	};
};

t[#t+1] = Def.ActorFrame{
	Name="songinfo",
	-- COURSE_MODE : コースでは曲名・アーティスト名を出さないため枠ごと隠す。
	-- DAN_MODE : 段位認定だけは段(コース名。コース選択画面と同じ CourseDisplayName)を枠の中央に出す
	--   (2026-09-11 ユーザー指定。アーティスト行は無いので 1 行を中央に、文字は少しだけ大きく)。
	Condition=(not GAMESTATE:IsCourseMode()) or (type(IsDanCourse) == "function" and IsDanCourse()),
	InitCommand=function(s) s:xy(_screen.cx,_screen.cy-40):zoom(0.667) end,
	OffCommand=function(s) s:linear(0.2):zoomy(0) end,
	Def.Sprite{ 
		Texture=THEME:GetPathG("","_shared/song info"), 
		InitCommand=function(s) s:setsize(300,47) end,
	};
	Def.BitmapText{
		Font="_arial black 28px",
		InitCommand=function(s)
			s:maxwidth(300):zoom(0.9)
			local song = GAMESTATE:GetCurrentSong()
			local course = GAMESTATE:GetCurrentCourse()
			-- IMPORTANT: コース中も GetCurrentSong() は最終曲を返す(2026-09-11 実機で段位のリザルトに
			--   FINAL STAGE の曲名が出た)。コース中は曲より先にコース名を採る。
			if GAMESTATE:IsCourseMode() and course then
				local name = nil
				if type(CourseDisplayName) == "function" then
					local ok, v = pcall(CourseDisplayName, course)
					if ok and type(v) == "string" and v ~= "" then name = v end
				end
				s:settext(name or course:GetDisplayTitle()):y(DAN_NAME_Y):zoom(DAN_NAME_ZOOM)
			elseif song then
				local title = type(GetSongName) == "function" and GetSongName(song) or song:GetDisplayMainTitle()
				s:settext(title):y(-9)
			else
				s:settext("")
			end
		end,
	};      
	Def.BitmapText{
		Font="_arial black 28px",
		InitCommand=function(s)
			s:maxwidth(390):y(13):x(2):zoom(0.7)
			local song = GAMESTATE:GetCurrentSong()
			if song and not GAMESTATE:IsCourseMode() then
				local artist = type(GetArtistName) == "function" and GetArtistName(song) or song:GetDisplayArtist()
				s:settext(artist)
			else
				s:settext("")
			end
		end,
	};
};

if #GAMESTATE:GetEnabledPlayers() == 1 then
	t[#t+1] = LoadActor("frame", GAMESTATE:GetMasterPlayerNumber(),PLAYER_1,(GAMESTATE:GetMasterPlayerNumber() ~= PLAYER_1))..{
		InitCommand=cmd(xy,_screen.cx-164,_screen.cy+85;zoom,0.667);
	};
	t[#t+1] = LoadActor("frame", GAMESTATE:GetMasterPlayerNumber(),PLAYER_2,(GAMESTATE:GetMasterPlayerNumber() ~= PLAYER_2))..{
		InitCommand=cmd(xy,_screen.cx+168,_screen.cy+85;zoom,0.667);
	};
else
	t[#t+1] = LoadActor("frame", PLAYER_1,PLAYER_1,false)..{
		InitCommand=cmd(xy,_screen.cx-164,_screen.cy+85;zoom,0.667);
	};
	t[#t+1] = LoadActor("frame", PLAYER_2,PLAYER_2,false)..{
		InitCommand=cmd(xy,_screen.cx+168,_screen.cy+85;zoom,0.667);
	};
end

-- 適正レベル測定のリザルトの図解と窓(→ LCYLPopup/default.lua、Scripts/07 LCYL.lua「リザルトの演出」)。
-- IMPORTANT: frame(下の「測定結果」のページ)より後に足すこと。ページは LCYLPopupWanted を見て
--   窓が閉じるまで結果を伏せ、窓の終わりの LCYLReveal で結果を出す。
if type(LCYLResultActive) == "function" and LCYLResultActive() then
	-- 上部の図解(guide_<言語>.png。1018 x 300 を画面 637 px 幅に)。
	-- IMPORTANT: 窓(LCYLPopup。draworder 150)とは別の層。ジャケット(1)とグレード(11)は覆い、
	--   名前プレート / TOTAL LEAGUE SCORE の帯(50)/ BPL(60)より下に来るよう draworder 20(2026-09-25 ユーザー指定)
	local LCYL_GUIDE_X, LCYL_GUIDE_Y, LCYL_GUIDE_W, LCYL_GUIDE_IMG_W, LCYL_GUIDE_ORDER = _screen.cx, SCREEN_TOP + 124, 637, 1018, 20
	local lang = ({ jp_ = "jp", en_ = "en", kor_ = "kor" })[Language()] or "en"
	t[#t+1] = Def.Sprite{
		Texture = THEME:GetPathB("ScreenEvaluation", "decorations/LCYLPopup/guide_" .. lang .. ".png"),
		InitCommand = function(s) s:xy(LCYL_GUIDE_X, LCYL_GUIDE_Y):zoom(LCYL_GUIDE_W / LCYL_GUIDE_IMG_W):draworder(LCYL_GUIDE_ORDER) end,
		OffCommand = function(s) s:stoptweening():sleep(0.2):linear(0.2):diffusealpha(0) end,
	}
	t[#t+1] = LoadActor("LCYLPopup")
end

local x_positions = { -100.5, -75.5, -50.5, -25.5, 0.5, 25.5, 50.5, 75.5, 100.5 }
local extra_colors = {
	color("#fff22b"),
	color("#a6f93c"),
	color("#43ed2e"),
	color("#59f8d2"),
	color("#2867bf"),
	color("#2b13ca"),
	color("#6620b2"),
	color("#de12a3"),
	color("#f61b30")
}

-- EXTRA_ANIM_SPEED : 9 個そろった Extra 進出の星の演出の再生速度(1 = 元の速さ。2026-10-13 にプレビューで 0.7 に決定)。
-- 色の移り変わり・芯の明滅・光の筋の明滅の時間をすべてこの値で割る(フェードイン / アウトの 0.2 秒は対象外)。
-- EXTRA_FLASH_COLOR : 光の筋(flash.png)にも星と同じ色を付ける。false で従来どおり白。
local EXTRA_ANIM_SPEED = 0.7
local EXTRA_FLASH_COLOR = true

local function ExtraAnimSec(sec)
	return sec / EXTRA_ANIM_SPEED
end

-- 9 色を i 番目の色から順に移り変わらせ、終わったら LoopShift で繰り返す
local function ExtraColorShift(s, i)
	local seg = ExtraAnimSec(0.15)
	s:stoptweening()
	for k = 0, 8 do
		s:linear(seg):diffuse(extra_colors[((i - 1 + k) % 9) + 1])
	end
	s:queuecommand("LoopShift")
end

t[#t+1] = Def.Sound {
	Name = "StarGetSound",
	File = THEME:GetPathS("", "extrastar"),
	PlaySoundCommand = function(s)
		s:stop():play()
	end
}

local hasAdvancedThisScreen
local hasUpdatedStarsThisScreen

local nineGroup = Def.ActorFrame {
	InitCommand = function(s)
		-- リセットはInitCommand側で行う(1度の画面訪問につき1回だけ確実に発火する)。
		-- OnCommandはタブ切り替え等で複数回再発火することがあり、そちらでリセットすると
		-- そのたびにスター加算処理が繰り返し実行されてしまう不具合があったため。
		hasAdvancedThisScreen = false
		hasUpdatedStarsThisScreen = false
		SharedP1Real, SharedP1Display, SharedP2Real, SharedP2Display = nil, nil, nil, nil
		s:xy(_screen.cx, _screen.cy + 177):zoom(0.7)
		-- コース中、およびネイティブの ALLOW EXTRA STAGE が有効なときは
		-- スター制度自体が対象外なので、まとめて隠す。
		-- 星の各スロットは自前のOnCommandで表示判定を持っており、親のOnCommandで
		-- visible(false)にしても子が個別に表示を戻してしまう。ここで親ごと
		-- 非表示にしておけば、nine(9個の器)・bar・星のすべてが確実に消える。
		if IsStarDisplayDisabled() then
			s:visible(false)
		end
	end,
	OnCommand = function(s)
		local isCurrentExtra = IsExtraStageCurrent()
		-- COURSE_MODE : コース中はスター制度そのものを対象外にする。
		-- 見た目(星・bar・nine)を隠すだけでなく、スターの加算処理も行わない。
		local isCourse = IsStarDisplayDisabled()
		-- isVisibleStage: 進出判定など、ロジック自体を続けるかどうかの判定(早期returnに使う)。
		-- DIY版Extra/Encoreステージ中でも、判定ロジックは止めてはいけないため、
		-- ManualExtraStageLevelはここに含めない。
		-- 一方コースは進出判定自体が不要なので、こちらに含めて丸ごと止める。
		local isVisibleStage = not GAMESTATE:IsEventMode() and not isCourse
		-- shouldShowStarDisplay: 実際に見た目(星の表示)を出すかどうか。
		-- DIY版Extra/Encoreステージ中は見た目だけ隠したいので、こちらにだけ条件を追加する。
		local shouldShowStarDisplay = isVisibleStage and not isCurrentExtra and ManualExtraStageLevel == 0

		s:visible(shouldShowStarDisplay):diffusealpha(0):linear(0.2):diffusealpha(1)
		-- InitCommandで非表示にしてあるので、ここで表示に戻さない。
		if isCourse then s:visible(false) end
		
		if not isVisibleStage then return end
		
		local p1_en, p1_Real, p1_Earned, p1_Display = GetPlayerStateVars(PLAYER_1)
		local p2_en, p2_Real, p2_Earned, p2_Display = GetPlayerStateVars(PLAYER_2)

		-- 各StarSlot側が独自にGetPlayerStateVarsを呼び直すと、この後の保存処理で
		-- 値が更新された後だと「既に加算後の値」を読んでしまい、見た目がズレる
		-- (アニメーション対象と所持済み判定が食い違う)ため、ここで確定した値を
		-- 共有変数として渡す。
		SharedP1Real, SharedP1Display = p1_Real, p1_Display
		SharedP2Real, SharedP2Display = p2_Real, p2_Display
		
		local isFinal = IsFinalStageCurrent()
		
		-- 独自のスター集計(CalculateEarnedStars/GetPlayerStarCount)に基づき、
		-- Extra進出条件を自前で判定する。ネイティブのHasEarnedExtraStageには依存しない。
		local okQualify, hasEarnedExtra = pcall(IsStarExtraQualified)
		if not okQualify then
			hasEarnedExtra = false
		end
		if hasEarnedExtra and (type(DDRStageHasCandidates)~="function" or not DDRStageHasCandidates(1)) then
            Trace("[DDRStagePolicy] EXTRA blocked: no eligible songs; keep earned stars")
            hasEarnedExtra=false
        end
		local IsExtraQualified = hasEarnedExtra

		-- EXTRA_SKIP : 進出を見送る長押しは「今この画面で進出が確定した」ときだけ効かせる。
		-- 画面に入るたびに落とし、下の進出処理が通ったときだけ立てる。
		-- (立てっぱなしだと Extra ステージ自身のリザルトでも効いてしまう)
		SkipExtraArmed = false

		if hasEarnedExtra and not hasAdvancedThisScreen and ManualExtraStageLevel == 0 then
			hasAdvancedThisScreen = true
			-- EXTRA_SKIP : リセット前の所持数を控える。見送ったときはこれを戻す。
			-- p*_Display は「今ステージ獲得分を足して 9 で頭打ちにした値」。
			SkipExtraArmed = true
			SkipExtraStarBackup = {
				[PLAYER_1] = p1_en and p1_Display or 0,
				[PLAYER_2] = p2_en and p2_Display or 0,
			}
			hasUpdatedStarsThisScreen = true -- ここで確実にスターをリセットするため、後段の加算処理は行わせない
			-- 版スキンで曲中だけNORMALにしたFLARE選択も、Extraの引継ぎ判定では復元する。
			if type(DDRSelectionRestoreGauge) == "function" then DDRSelectionRestoreGauge() end
			local mixedVersus = EXTRA_KEEP_FLARE and #GAMESTATE:GetHumanPlayers() > 1 and FlareMode ~= nil
			ManualExtraStageLevel = 1
			for pn in ivalues(GAMESTATE:GetEnabledPlayers()) do
				if GAMESTATE:IsHumanPlayer(pn) then
					GAMESTATE:AddStageToPlayer(pn)
					local ownFlare = type(FlareModeForPlayer) == "function" and FlareModeForPlayer(pn)
					local preferred = GAMESTATE:GetPlayerState(pn):GetPlayerOptions("ModsLevel_Preferred")
					local life = preferred:LifeSetting()
					if life == "LifeType_Battery" or (EXTRA_KEEP_FLARE and (ownFlare or mixedVersus)) then
						Trace("[ExtraStage] ゲージ維持 pn=" .. tostring(pn)
							.. " life=" .. tostring(life) .. " flare=" .. tostring(ownFlare))
					else
						GAMESTATE:ApplyPreferredModifiers(pn, "4 lives,battery,failimmediate")
						if type(GAUGE_FLARE_SEL) == "table" then GAUGE_FLARE_SEL[pn] = nil end
					end
				end
			end
			if type(GaugeSyncFlareMode) == "function" then GaugeSyncFlareMode() end
			-- 進出したこの場でスターを確実にリセットする(タイミングのズレを避けるため)
			if p1_en then UpdatePlayerStarCount(PLAYER_1, 0, true) end
			if p2_en then UpdatePlayerStarCount(PLAYER_2, 0, true) end
		end

		-- STAGE 2: DIY版Extra → DIY版Encore Extra
		-- (本家仕様: フレアⅥ~EXでのクリア、PFC不問)
		-- isFinal(IsFinalStageCurrent())は条件に含めない。DIY版Extraステージでは
		-- AddStageToPlayer済みのためSTATSMANが"Stage_Extra1"を返し、
		-- IsFinalStageCurrent()は必ずfalseになってしまい、条件が永久に成立しなかった。
		-- ManualExtraStageLevel == 1 自体が「今はDIY版Extraステージ」を意味しており、
		-- 同一画面での二重発動は hasAdvancedThisScreen が既に防いでいる。
		if not hasAdvancedThisScreen and ManualExtraStageLevel == 1 and IsExtra1StageCurrent() then
			-- 2026-09-27: 進出条件は**プレイヤーごと**に見る(ユーザー指定)。
			--   「ゲストでない」「その人が落ちていない」「その人のゲージがフレア VI 以上 / LIFE4 / RISKY」を
			--   満たす人が 1 人でもいれば進出。旧: 条件(フレアは全員共通の FlareMode / バッテリーは誰か)と
			--   クリア(誰か 1 人)を別々に見ていたので、VERSUS で条件を満たした人が落ち、もう一方が
			--   NORMAL でクリアすると進出できてしまった。ENCORE_PER_PLAYER = false で従来。
			local isFlareVIToEX, isBattery, clearedOk = false, false, false
			local qualified = false
			local why = {}
			local function PlayerBattery(pn)
				for _, lvl in ipairs({ "ModsLevel_Preferred", "ModsLevel_Song" }) do
					local ok, arr = pcall(function() return GAMESTATE:GetPlayerState(pn):GetPlayerOptionsArray(lvl) end)
					if ok and type(arr) == "table" then
						for _, m in ipairs(arr) do
							if m == "4Lives" or m == "1Lives" then return true end
						end
					end
				end
				return false
			end
			if ENCORE_PER_PLAYER then
				for pn in ivalues(GAMESTATE:GetEnabledPlayers()) do
					local guest = (type(IsGuestPlayer) == "function") and IsGuestPlayer(pn) or false
					local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats(pn)
					local failed = (pss == nil) or pss:GetFailed()
					local lvl = (type(GAUGE_FLARE_SEL) == "table") and GAUGE_FLARE_SEL[pn] or nil
					local flareOK = type(lvl) == "number" and lvl >= 6
					-- FLOATING はクリアした時点のレベルで判定(VI 以上。ユーザー判断 ⑦)
					local fl = (type(FloatingResultLevel) == "function") and FloatingResultLevel(pn) or nil
					if fl then
						flareOK = (fl == "EX") or ((tonumber(fl) or 0) >= 6)
						lvl = "FLOATING:" .. fl
					elseif type(IsFloatingPlayer) == "function" and IsFloatingPlayer(pn) then
						flareOK = false
					end
					local batOK = ENCORE_ACCEPT_BATTERY and PlayerBattery(pn)
					local ok = (not guest) and (not failed) and (flareOK or batOK)
					if ok then qualified = true end
					if flareOK then isFlareVIToEX = true end
					if batOK then isBattery = true end
					if not failed then clearedOk = true end
					why[#why + 1] = string.format("%s guest=%s failed=%s flare=%s battery=%s -> %s",
						ToEnumShortString(pn), tostring(guest), tostring(failed), tostring(lvl), tostring(batOK), tostring(ok))
				end
			else
				if FlareMode == "EX" then
					isFlareVIToEX = true
				elseif tonumber(FlareMode) and tonumber(FlareMode) >= 6 then
					isFlareVIToEX = true
				end
				if ENCORE_ACCEPT_BATTERY then
					for pn in ivalues(GAMESTATE:GetEnabledPlayers()) do
						if PlayerBattery(pn) then isBattery = true end
					end
				end
				clearedOk = not STATSMAN:GetCurStageStats():AllFailed()
				qualified = (isFlareVIToEX or isBattery) and clearedOk
			end
            if qualified and (type(DDRStageHasCandidates)~="function" or not DDRStageHasCandidates(2)) then
                Trace("[DDRStagePolicy] ENCORE blocked: no eligible songs")
                qualified=false
            end
			Trace("[ExtraStage] Encore 判定: flareVI+=" .. tostring(isFlareVIToEX) .. " battery=" .. tostring(isBattery)
				.. " cleared=" .. tostring(clearedOk) .. " -> " .. tostring(qualified) .. "  " .. table.concat(why, " / "))

			if qualified then
				hasAdvancedThisScreen = true
				ManualExtraStageLevel = 2
				for pn in ivalues(GAMESTATE:GetEnabledPlayers()) do
					if GAMESTATE:IsHumanPlayer(pn) then
						GAMESTATE:AddStageToPlayer(pn)
					end
				end
				-- ENCORE進出演出(TRY ENCORE EXTRA STAGE!!)を発動させる。
				-- スコアのカウントアップ(約2.3秒)が終わるのを待ってから行う。
				-- GALAXY : 進出の合図は退場の白フェードに置き換えるので、この告知は出さない(2026-09-11 ユーザー指定)。
				local galaxy = (type(IsGalaxyExtra) == "function") and IsGalaxyExtra()
				if galaxy then
					Trace("[ExtraStage] GALAXY なので TRY ENCORE EXTRA STAGE の告知は出しません")
					-- ENCORE : 次の選曲画面の難易度を EXPERT に(鳳へのカーソル合わせの前提。→ Scripts/07 Galaxy.lua)
					if type(GalaxyEncorePrepare) == "function" then pcall(GalaxyEncorePrepare) end
				else
					s:sleep(2.3):queuecommand("TriggerEncoreAnim")
				end
			end
		end

		-- スター加算(進出時のリセットは上のSTAGE 1処理内で完結させたため、ここでは
		-- 通常ステージでの新規獲得分の加算のみを扱う)
		if not hasUpdatedStarsThisScreen and ManualExtraStageLevel == 0 and not isCurrentExtra then
			hasUpdatedStarsThisScreen = true
			if p1_en and p1_Earned > 0 then
				UpdatePlayerStarCount(PLAYER_1, p1_Earned, false)
			end
			if p2_en and p2_Earned > 0 then
				UpdatePlayerStarCount(PLAYER_2, p2_Earned, false)
			end
		end
		-- 元々9個以上持っていた場合のみ、即座に9個点灯状態として扱う
		-- (パターン③相当:落下アニメーション無しで即座に全点灯+演出開始)
		local isPattern3 = (p1_en and p1_Real >= 9) or (p2_en and p2_Real >= 9)
		
		local baseDelay = 2.3
		local stepInterval = 0.25
		local maxSteps = 0

		-- DIY版Extra/Encoreステージ中は星の表示自体を隠しているため、落下アニメーションの
		-- 予約(queuecommand"AnimateIn")も行わない。予約してしまうと、見た目は非表示のまま
		-- AnimateInCommand内のStarGetSoundだけが獲得数分だけ再生されてしまうため。
		if shouldShowStarDisplay and not isPattern3 then
			local p1_seq = {}
			for k = p1_Real + 1, p1_Display do table.insert(p1_seq, k) end
			
			local p2_seq = {}
			for k = p2_Real + 1, p2_Display do table.insert(p2_seq, 10 - k) end
			
			maxSteps = math.max(#p1_seq, #p2_seq)
			for step = 1, maxSteps do
				local stepDelay = baseDelay + (step - 1) * stepInterval
				if p1_seq[step] then
					local child = s:GetChild("StarSlot_" .. p1_seq[step])
					if child then child:sleep(stepDelay):queuecommand("AnimateIn") end
				end
				if p2_seq[step] then
					local child = s:GetChild("StarSlot_" .. p2_seq[step])
					if child then child:sleep(stepDelay):queuecommand("AnimateIn") end
				end
			end
		end

		if IsExtraQualified then
			local totalAnimTime = baseDelay
			if not isPattern3 and maxSteps > 0 then
				totalAnimTime = baseDelay + (maxSteps - 1) * stepInterval + 0.25
			end
			s:sleep(totalAnimTime):queuecommand("TriggerExtraAnim")
		end
	end,
	TriggerExtraAnimCommand = function(s)
		MESSAGEMAN:Broadcast("PlayExtraDecoration")
		for k = 1, 9 do
			local child = s:GetChild("StarSlot_" .. k)
			if child then
				-- 新規追加分の星は、AnimateInの遅延キュー(sleep+queuecommand)が
				-- まだ残っていることがあり、そのままだとStartExtraAnimがその後ろに
				-- 並んでしまい、数秒遅れて発火する。finishtweeningで保留中のキューを
				-- 即座に完了させてから、確実に今すぐStartExtraAnimを発火させる。
				child:finishtweening()
				child:queuecommand("StartExtraAnim")
			end
		end
	end,
	-- ENCOREの発動はスコアのカウントアップ(約2.3秒)が終わるのを待ってから行う
	TriggerEncoreAnimCommand = function(s)
		MESSAGEMAN:Broadcast("PlayEncoreDecoration")
	end,
	OffCommand = function(s)
		-- スター加算・リセット処理はOnCommand側へ移動済み(重複実行防止のため、
		-- ここでは行わない)
		s:linear(0.2):diffusealpha(0)
	end,

	LoadActor(THEME:GetPathG("", "_shared/stars/" .. Model() .. "nine"))
}

for i = 1, 9 do
	nineGroup[#nineGroup+1] = Def.ActorFrame {
		Name = "StarSlot_" .. i,
		InitCommand = function(s)
			s:xy(x_positions[i], 1)
		end,
		OnCommand = function(s)
			if IsExtraStageCurrent() then
				s:visible(false)
				return
			end
			
			local p1_en, p1_Real, p1_Earned, p1_Display = GetPlayerStateVars(PLAYER_1)
			local p2_en, p2_Real, p2_Earned, p2_Display = GetPlayerStateVars(PLAYER_2)
			-- p1_Real/p1_Displayは、親(nineGroup)が保存処理より前に確定させた値を
			-- 使う(このStarSlotが読み直すと、既に加算後の値になっているため)
			if SharedP1Real ~= nil then p1_Real = SharedP1Real end
			if SharedP1Display ~= nil then p1_Display = SharedP1Display end
			if SharedP2Real ~= nil then p2_Real = SharedP2Real end
			if SharedP2Display ~= nil then p2_Display = SharedP2Display end
			
			-- 独自スター集計で進出条件(9個)を満たしているかどうか(演出トリガー用に別途使う)
			local hasEarnedExtra = IsStarExtraQualified()
			local isQualified = hasEarnedExtra
			
			local isOwned = false
			local isNew = false
			
			-- p1_Real(元々の所持数)・p1_Display(今回の獲得を含めた表示数)を使えば、
			-- 9個到達で進出条件を満たした場合も自然に「新規」として扱われるため、
			-- isQualifiedによる特別扱いは行わない
			if p1_en then
				if i <= math.min(p1_Real, 9) then isOwned = true end
				if i > p1_Real and i <= p1_Display then isNew = true end
			end
			if p2_en then
				local p2_idx = 10 - i
				if p2_idx <= math.min(p2_Real, 9) then isOwned = true end
				if p2_idx > p2_Real and p2_idx <= p2_Display then isNew = true end
			end
			
			s:visible(isOwned or isNew)
			
			local baseSprite = s:GetChild("BaseSprite")
			local glowSprite = s:GetChild("GlowSprite")
			
			local isPattern3 = (p1_en and p1_Real >= 9) or (p2_en and p2_Real >= 9)
			
			if isPattern3 then
				if isOwned or isNew then
					if baseSprite then baseSprite:diffusealpha(1):y(0):zoomx(1.0):zoomy(1.0) end
					if glowSprite then
						glowSprite:diffusealpha(1):y(0):zoomx(1.0):zoomy(1.0)
						glowSprite:playcommand("StartGlow")
					end
				end
			else
				if isOwned then
					if baseSprite then baseSprite:diffusealpha(1):y(0):zoomx(1.0):zoomy(1.0) end
					if glowSprite then
						glowSprite:diffusealpha(1):y(0):zoomx(1.0):zoomy(1.0)
						glowSprite:playcommand("StartGlow")
					end
				elseif isNew then
					if baseSprite then baseSprite:diffusealpha(0):y(-25):zoomx(0.5):zoomy(1.5) end
					if glowSprite then glowSprite:diffusealpha(0):y(-25):zoomx(0.5):zoomy(1.5) end
				end
			end
		end,
		AnimateInCommand = function(s)
			local soundActor = s:GetParent():GetParent():GetChild("StarGetSound")
			if soundActor then
				soundActor:playcommand("PlaySound")
			end
			
			local baseSprite = s:GetChild("BaseSprite")
			local glowSprite = s:GetChild("GlowSprite")
			
			if baseSprite then
				baseSprite:stoptweening()
					  :diffusealpha(0.5)
					  :decelerate(0.2)
					  :y(0):diffusealpha(1):zoomx(1.0):zoomy(1.0)
			end
			if glowSprite then
				glowSprite:stoptweening()
					  :diffusealpha(0):y(-25):zoomx(0.5):zoomy(1.5)
					  :decelerate(0.2)
					  :y(0):zoomx(1.0):zoomy(1.0)
					  :queuecommand("StartGlow")
			end
		end,
		StartExtraAnimCommand = function(s)
			s:visible(true)
			
			local baseSprite = s:GetChild("BaseSprite")
			local glowSprite = s:GetChild("GlowSprite")
			if baseSprite then baseSprite:stoptweening():linear(0.2):diffusealpha(0) end
			if glowSprite then glowSprite:stoptweening():linear(0.2):diffusealpha(0) end
			
			local extraFrame = s:GetChild("ExtraStarFrame")
			if extraFrame then
				extraFrame:visible(true):diffusealpha(0):linear(0.2):diffusealpha(1)
				
				local extraSprite = extraFrame:GetChild("ExtraSprite")
				if extraSprite then
					extraSprite:playcommand("StartShift")
				end
				
				local extraCore = extraFrame:GetChild("ExtraCoreSprite")
				if extraCore then
					extraCore:playcommand("StartCoreGlow")
				end
				
				local flashFrame = extraFrame:GetChild("ExtraFlashFrame")
				if flashFrame then
					flashFrame:playcommand("StartShift")
					local flash1 = flashFrame:GetChild("ExtraFlash1")
					local flash2 = flashFrame:GetChild("ExtraFlash2")
					if flash1 then flash1:playcommand("StartFlash") end
					if flash2 then flash2:playcommand("StartFlash") end
				end
			end
		end,
		

		DDRStarVisual(THEME:GetPathG("", "_shared/stars/star")) .. {
			Name = "GlowSprite",
			InitCommand = function(s)
				s:zoom(1.12):diffuse(color("1,.95,.025,0"))
			end,
			StartGlowCommand = function(s)
				s:stoptweening():linear(0.01):smooth(0.3):diffusealpha(1)
				s:diffuseramp():effectcolor1(color("1,.95,.025,.35")):effectcolor2(color("1,.95,.025,.85")):effectperiod(0.70)
			end
		},
		
		DDRStarVisual(THEME:GetPathG("", "_shared/stars/star")) .. {
			Name = "BaseSprite",
			InitCommand = function(s) s:diffusealpha(1) end
		},
		-- Extra Star Special Layer --
		-- 9 個そろった Extra 進出の演出。星の本体(ExtraSprite)と光の筋(ExtraFlash1/2)は
		-- 同じ色を同じ順番・同じ間隔で移り変わる(2026-10-13。筋は以前は白一色だった)。
		-- 筋の色は筋を包む ExtraFlashFrame に付ける(親の diffuse は子に乗算される)。
		-- 筋そのものの tween は明滅(diffusealpha)だけなので、色の tween とぶつからない。
		-- 時間はすべて EXTRA_ANIM_SPEED で割る(冒頭の定数)。
		Def.ActorFrame {
			Name = "ExtraStarFrame",
			InitCommand = function(s)
				s:visible(false)
			end,
			
			DDRStarVisual(THEME:GetPathG("", "_shared/stars/star")) .. {
				Name = "ExtraSprite",
				InitCommand = function(s)
					s:diffusealpha(1)
				end,
				StartShiftCommand = function(s)
					ExtraColorShift(s, i)
				end,
				LoopShiftCommand = function(s)
					s:playcommand("StartShift")
				end
			},
			DDRStarVisual(THEME:GetPathG("", "_shared/stars/star"),true) .. {
				Name = "ExtraCoreSprite",
				InitCommand = function(s)
					s:blend(Blend.Add):diffuse(color("1,1,1,0.85")):zoom(0.75)
				end,
				StartCoreGlowCommand = function(s)
					s:diffuseshift():effectcolor1(color("1,1,1,0.95")):effectcolor2(color("1,1,1,0.3")):effectperiod(ExtraAnimSec(0.125))
				end
			},
			Def.ActorFrame {
				Name = "ExtraFlashFrame",
				StartShiftCommand = function(s)
					if EXTRA_FLASH_COLOR then ExtraColorShift(s, i) end
				end,
				LoopShiftCommand = function(s)
					s:playcommand("StartShift")
				end,
				LoadActor(THEME:GetPathB("ScreenEvaluation", "decorations/stars/flash.png")) .. {
					Name = "ExtraFlash1",
					InitCommand = function(s)
						s:blend(Blend.Add):diffusealpha(0):zoomy(0)
					end,
					StartFlashCommand = function(s)
						s:playcommand("LoopExpand")
					end,
					LoopExpandCommand = function(s)
						local seg = ExtraAnimSec(0.033)
						s:stoptweening()
						  :linear(seg):zoomy(0.5):diffusealpha(1)
						  :linear(seg):zoomy(1.0):diffusealpha(0.3)
						  :linear(seg):zoomy(0.5):diffusealpha(1)
						  :linear(seg):zoomy(0.0):diffusealpha(0)
						  :sleep(ExtraAnimSec(0.08))
						  :queuecommand("LoopExpand")
					end
				},
				LoadActor(THEME:GetPathB("ScreenEvaluation", "decorations/stars/flash.png")) .. {
					Name = "ExtraFlash2",
					InitCommand = function(s)
						s:blend(Blend.Add):diffusealpha(0)
					end,
					StartFlashCommand = function(s)
						local groupOffset = 0
						if i == 1 or i == 4 or i == 7 then
							groupOffset = 0.0
						elseif i == 3 or i == 6 or i == 9 then
							groupOffset = 0.04
						elseif i == 2 or i == 5 or i == 8 then
							groupOffset = 0.08
						end
						s:stoptweening():sleep(ExtraAnimSec(groupOffset)):queuecommand("LoopFlash")
					end,
					LoopFlashCommand = function(s)
						local seg = ExtraAnimSec(0.033)
						s:stoptweening()
						  :linear(seg):diffusealpha(1)
						  :linear(seg):diffusealpha(0.2)
						  :linear(seg):diffusealpha(1)
						  :linear(seg):diffusealpha(0)
						  :sleep(ExtraAnimSec(0.08))
						  :queuecommand("LoopFlash")
					end
				}
			}
		}
	}
end

t[#t+1] = nineGroup

t[#t+1] = LoadActor(THEME:GetPathB("ScreenEvaluation", "decorations/FlareClearSaver"))

-- 落ちた回(E)を筐体内の記録に載せる / エンジンの記録に押し出されたものを整理する(→ Scripts/07 MachineFailedScores.lua)。
-- エンジンが筐体の記録を書き終えた後に見るので、1 フレーム待ってから
t[#t+1] = Def.Actor{
	InitCommand=function(s) s:queuecommand("MachineFailed") end,
	MachineFailedCommand=function(s)
		if type(MachineFailedRecordResult) == "function" then MachineFailedRecordResult() end
	end,
}

-- Extra/Encoreは常にロードしておき、実際の再生はnineGroupのOnCommand内
-- (TriggerExtraAnim/TriggerEncoreAnim)からのメッセージ発火に任せる。
-- ここ(ファイル構築時)でIsExtraQualified/IsEncoreQualifiedを判定して
-- 条件付きでLoadActorするとGAMESTATE/STATSMANの値が確定する前に評価されうるため、
-- Encoreが発動しない不具合の原因になっていた。判定はOnCommand側に一本化する。
t[#t+1] = LoadActor("Extra")
t[#t+1] = LoadActor("Encore")

-- EXTRA_SKIP : Extra 進出を見送ってトータルリザルトへ抜ける長押し。
-- 効くのは SkipExtraArmed が立っているとき(= この画面で進出が確定したとき)だけ。
t[#t+1] = LoadActor(THEME:GetPathB("ScreenEvaluation", "decorations/SkipExtra"))

t[#t+1] = Def.Actor {
	OnCommand = function(self)
		if IsExtraStageCurrent() then
			for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
				local pnStr = ToEnumShortString(pn)
				setenv("HasConsumedStars_" .. pnStr, true)
				if PROFILEMAN:IsPersistentProfile(pn) then
					local prof = PROFILEMAN:GetProfile(pn)
					if prof and prof.GetGUID then
						if type(SetStarConsumed) == "function" then
							SetStarConsumed(prof:GetGUID(), true)
						end
					end
				end
			end
		end
	end
}

-- DAN_MODE : 段位の合否演出。Legacy から移植済みだったが読み込みが漏れていた。
-- この中で RecordDanClearAllPlayers() が呼ばれ、合格段位の記録も走る。
if GAMESTATE:IsCourseMode() and IsDanCourse() then
	t[#t+1] = LoadActor(THEME:GetPathB("", "ScreenEvaluation decorations/DanResult"))..{
		InitCommand=function(s) s:draworder(999) end,
	}
end

-- GALAXY : Extra → Encore は画面全体を白へフェードして渡す(→ ScreenEvaluation out.lua / _ScreenCover.lua)。
-- そのとき、ジャケット・スコア・名前プレート等が個別の OffCommand で滑り出る / 縮む動きは要らない
-- (2026-09-11 ユーザー指定)。OffCommand はエンジンがツリー全体へ配るので子ごとに止められない。
-- 定義ツリーを 1 度歩き、OffCommand を「白フェードの回なら何もしない」ラッパで包む。
-- 判定は呼ばれた瞬間に行う(ファイル先頭で決めると焼き付く既知の罠)。ドア(FINAL → Extra)は対象外。
-- IMPORTANT: 白フェードの回でも OffCommand の中に**演出以外の処理**があれば失われる。
--   このファイルの OffCommand は全部 tween だけ(スター処理は OnCommand 側に移動済み)なので問題ない。
--   OffCommand に副作用を足すときは、その処理をラッパの外(別のコマンドや OnCommand)で行うこと。
local GALAXY_WHITE_SKIP_OFF = true
local function WhiteOutNow()
	if type(GalaxyEncoreWhiteNeeded) ~= "function" then return false end
	local ok, v = pcall(GalaxyEncoreWhiteNeeded)
	return ok and v == true
end
local function WrapOff(node, depth)
	if type(node) ~= "table" or depth > 12 then return 0 end
	local n = 0
	if type(node.OffCommand) == "function" then
		local orig = node.OffCommand
		node.OffCommand = function(self, ...)
			if WhiteOutNow() then return end
			return orig(self, ...)
		end
		n = n + 1
	end
	for i = 1, #node do n = n + WrapOff(node[i], depth + 1) end
	if type(node.children) == "table" then
		for i = 1, #node.children do n = n + WrapOff(node.children[i], depth + 1) end
	end
	return n
end
if GALAXY_WHITE_SKIP_OFF then
	local n = WrapOff(t, 0)
	Trace("[Galaxy] リザルトの OffCommand を " .. tostring(n) .. " 個包みました(白フェードの回は退場アニメーションなし)")
end

return t;
