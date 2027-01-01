-- COURSE_MODE : LoadFallbackB() はエンジン標準テーマの ScreenGameplay decorations を
-- 読み込む。コースモードではそこにパーセンテージ・難易度・曲名などの独自表示が
-- 含まれており、画面下部に意図しない表示が出てしまう(Another は使用していない)。
-- 通常プレイでは従来どおり読み込む。
if type(DDRStageBegin)=="function" and not GAMESTATE:IsDemonstration() then DDRStageBegin() end
if DDRGameplayAnnouncer then DDRGameplayAnnouncer.Start() end
local t = GAMESTATE:IsCourseMode() and Def.ActorFrame{} or LoadFallbackB()

t[#t+1] = StatsEngine()
if DDRGameplayAnnouncer then t[#t+1] = DDRGameplayAnnouncer.Actor() end

-- Autoplay 監視。記録系(フレアクリア・段位合格・リーグ加点)を
-- スコア対象の判定時に Autoplay 中だったプレーでは残さない。
-- 判定と保持は Scripts\02 DDRProfileData.lua の AUTOPLAY_WATCH 側。
--
-- IMPORTANT: リセットは OnCommand ではなく InitCommand に置く。
-- BGAnimations の定義は画面訪問ごとに読み直されないことがあり、
-- OnCommand はタブ切替等で複数回発火する。
t[#t+1] = Def.ActorFrame{
    InitCommand=function(s)
        if type(ResetAutoplayWatch) == "function" then ResetAutoplayWatch() end
    end,
    JudgmentMessageCommand=function(_, params)
        if params and type(MarkAutoplayAtJudgment) == "function" then
            MarkAutoplayAtJudgment(params.Player)
        end
    end,
};

-- =============================================================
-- B-1 : EVENT MODE の「閉店」(→ docs/legacy-diff.md)
--
-- EVENT MODE ではエンジンが曲を打ち切らないので、ゲージが 0 になっても
-- 最後まで遊べてしまい、リザルトも CLEARED 扱いになる。本家は閉店する。
-- Legacy(`DDR A3 legacy/BGAnimations/ScreenGameplay decorations/default.lua:22-59`)と
-- 同じ条件で、**参加者全員**が
--   ライフ 0 かつ ミスコンボ >= 5 x 譜面レベル + 25
-- になったら `SM_NotesEnded` を投げてその場で終わらせる。
--
-- IMPORTANT: **判定結果は `EveryoneFailed`(素のグローバル)で下流へ渡す。**
--   エンジンの `pss:GetFailed()` は false のままなので、リザルトのドア・グレード・
--   out の背景は**この変数を見ないと CLEARED のまま**になる。消費側は 4 か所:
--     BGAnimations/ScreenEvaluation in/default.lua(ドア)
--     BGAnimations/ScreenEvaluation decorations/Grade.lua(グレードと FC リング)
--     BGAnimations/ScreenGameplay out/{Normal,GoldenLeague}.lua(背景を赤に)
-- IMPORTANT: **コースでは絶対に投げない。** `SM_NotesEnded` はコースだと
--   「次の曲へ」になってしまう(Legacy のコメントにも警告がある)。
-- IMPORTANT: Legacy は EVENT MODE 以外でも動く書き方だったが、
--   **EVENT MODE に限定した**(通常プレイはエンジンが即座に閉店させるので不要。
--   バッテリー系ゲージで `GetLife()` が 0 に見える瞬間に誤爆させないため)。
-- IMPORTANT: **2026-09-14 に false へ戻した(B-1 の撤回)。**
-- このテーマは EVENT MODE でもモディファイアに failimmediate が付くので、
-- **ゲージ 0 の瞬間にエンジンが曲を終わらせる**(実機で確認)。
-- したがって「ゲージ 0 かつ ミスコンボ 5 x レベル + 25」という Legacy の条件は
-- **到達しようがない**。有効にしておいても発火せず、EveryoneFailed も立たない死にコード。
-- 再挑戦するなら、まず failimmediate を外す話から始めること。→ docs/legacy-diff.md「B-1」
local EVENT_FAIL_ENABLE     = false
local EVENT_FAIL_PER_LEVEL  = 5    -- ミスコンボの条件 = これ x 譜面レベル + 下の値
local EVENT_FAIL_BASE       = 25

-- IMPORTANT: 状態は**アクターのフィールドではなくファイルスコープの local** に持つ
--   (SM のアクターは userdata。任意のフィールドを生やすのは当てにできない)。
--   BGAnimation は使い回されるので、**リセットは InitCommand で必ず行う**。
local eventFailZero  = {}
local eventFailFired = false

t[#t+1] = Def.Actor{
    InitCommand=function(s)
        EveryoneFailed = false
        eventFailZero, eventFailFired = {}, false
    end,
    CurrentSongChangedMessageCommand=function(s)
        eventFailZero, eventFailFired = {}, false
    end,
    LifeChangedMessageCommand=function(s, p)
        if not EVENT_FAIL_ENABLE or eventFailFired then return end
        if GAMESTATE:IsCourseMode() then return end
        if not GAMESTATE:IsEventMode() then return end
        if not p or not p.Player or not p.LifeMeter then return end

        eventFailZero[p.Player] = (p.LifeMeter:GetLife() <= 0)

        -- 参加者**全員**が「ライフ 0」かつ「ミスコンボが閾値以上」か
        local all = true
        for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
            local steps = GAMESTATE:GetCurrentSteps(pn)
            local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats(pn)
            if not eventFailZero[pn] or not steps or not pss then
                all = false
            else
                local need = EVENT_FAIL_PER_LEVEL * steps:GetMeter() + EVENT_FAIL_BASE
                if pss:GetCurrentMissCombo() < need then all = false end
            end
        end
        if not all then return end

        eventFailFired = true
        EveryoneFailed = true
        local screen = SCREENMAN:GetTopScreen()
        if screen then screen:PostScreenMessage("SM_NotesEnded", 0) end
    end,
};

t[#t+1] = Def.Actor{
    AfterStatsEngineMessageCommand = function(self, params)
        local pn = params.Player
        local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats(pn)

        local aScore = params.Data.AScoring
        pss:SetScore(aScore.Score)
        pss:SetCurMaxScore(aScore.MaxScore)

        local fast, slow = 0, 0

        local fastSlow = params.Data.FastSlowRecord
        if fastSlow then
            fast = fastSlow.Fast
            slow = fastSlow.Slow
        end

        local short = ToEnumShortString(pn)
        setenv("numFast"..short, fast)
        setenv("numSlow"..short, slow)

    end;
};

-- =============================================================
-- READY のアナウンスまでアナウンサーを黙らせる。
--
-- IMPORTANT: **退避先はファイル外側の local にしてはいけない**(2026-09-08 修正)。
-- BGAnimations は画面訪問ごとに読み直されないことがあり、外側の local は
-- **ファイル読み込み時に 1 回しか評価されない**。最初に読まれた瞬間の値が固定され、
-- そのとき既に黙っていたら以後ずっとその値へ「復元」してしまう。
-- しかも Lua では**空文字も真**なので `if lastAnnouncer then` を素通りする。
-- → 退避は InitCommand(1 訪問 1 回)で行う。
--
-- IMPORTANT: **復元を PlayCommand だけに任せてはいけない**(同上)。
-- PlayCommand は sleep(BeginReadyDelay()) の後なので、**その前に曲が終わる /
-- 失敗する / 中断すると復元が走らず、以後ずっとアナウンサーが無音のまま残る**。
-- (ユーザー報告「Announcer が勝手にオフになることがあるが、トリガーが不明」)
-- → OffCommand を保険にする。画面を出るときは必ず通る。
--
-- IMPORTANT: **黙らせた値そのものを退避しない**。BREAK TIME 側
-- (overlay/CourseTransition/default.lua)も別に黙らせるので、そちらが有効な間に
-- ここが退避すると「無音」を復元してしまう。空文字と DAN_SILENT_ANNOUNCER は退避しない。
-- =============================================================
local ANNOUNCER_MUTE = ''
local function SaveAnnouncer(s)
    local cur = ANNOUNCER:GetCurrentAnnouncer()
    -- 黙らせるための値だったら退避しない(復元時は何もしない)
    if cur == nil or cur == '' or cur == ANNOUNCER_MUTE then cur = nil end
    if cur ~= nil and DAN_SILENT_ANNOUNCER ~= nil and cur == DAN_SILENT_ANNOUNCER then cur = nil end
    s.savedAnnouncer = cur
end
local function RestoreAnnouncer(s)
    if s.savedAnnouncer == nil then return end
    if DDRGameplayAnnouncer and DDRGameplayAnnouncer.active then
        DDRGameplayAnnouncer.pack=s.savedAnnouncer
    else ANNOUNCER:SetCurrentAnnouncer(s.savedAnnouncer) end
    s.savedAnnouncer = nil
end
t[#t+1] = Def.ActorFrame {
    Def.Actor {
        InitCommand=function(s)
            SaveAnnouncer(s)
            ANNOUNCER:SetCurrentAnnouncer(ANNOUNCER_MUTE)
            s:sleep(BeginReadyDelay()):queuecommand('Play')
        end,
        SongDanceIntroMessageCommand=function(s)
            s:stoptweening():queuecommand('Play')
        end,
        PlayCommand=function(s)
            -- HOW TO PLAY(Lesson by DJ)はアナウンサーを止めたまま(曲側の音声に Here we go 等が入っているため。
            -- 2026-09-30 ユーザー指定)。戻すのは下の OffCommand(画面を出るとき)
            local song = GAMESTATE:GetCurrentSong()
            if song and not GAMESTATE:IsCourseMode() and song:GetDisplayFullTitle() == "Lesson by DJ" then return end
            RestoreAnnouncer(s)
            if ANNOUNCER:GetCurrentAnnouncer() == A3AnnouncerName("DDR 1st Mix") then
                -- 遅延PlayAnnouncerを避けてREADYを直接解決する比較経路。
                local directory = "/Announcers/" .. A3AnnouncerName("DDR 1st Mix") .. "/gameplay ready/"
                local files = FILEMAN:GetDirListing(directory, false, true) or {}
                local sounds = {}
                for _, path in ipairs(files) do
                    if path:lower():match("%.ogg$") or path:lower():match("%.mp3$") or path:lower():match("%.wav$") then
                        if not path:find("/", 1, true) then path = directory .. path end
                        if FILEMAN:DoesFileExist(path) then sounds[#sounds+1] = path end
                    end
                end
                if #sounds > 0 then
                    local path = sounds[math.random(#sounds)]
                    SOUND:PlayOnce(path)
                    return
                end
            end
            (DDRGameplayAnnouncer and DDRGameplayAnnouncer.Speak or function(scene) SOUND:PlayAnnouncer(scene) end)('gameplay ready',true) end,
        -- 保険: READY まで到達しなかった(失敗 / 中断 / 早期終了)ときもここで必ず戻す
        OffCommand=function(s) RestoreAnnouncer(s) end,
    },
};

if not GAMESTATE:IsDemonstration() then
    if ShowCutIns() then 
        if GetUserPref("OptionRowGameplayBackground")=='DanceStages' then
            t[#t+1] = LoadActor("Cut-In/DanceStages")
        elseif GetUserPref("OptionRowGameplayBackground")=='SNCharacters' then
            t[#t+1] = LoadActor("Cut-In/SNCharacters")
        end
    end
end
    
for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do  
    t[#t+1] = LoadActor("DangerFilter",pn);  
    t[#t+1] = LoadActor("ScreenFilter",pn); 
end;

t[#t+1] = LoadActor("ScreenGameplay Danger");

-- ASSIST : フレアゲージはアシストオプション(タイミング別カット / フリーズアロー / 同時踏み)を
-- 禁止する。オプション画面のロック(underlay/options.lua と underlay/default.lua)は表示と操作を
-- 止めるだけで、エンジンの list 行が持つ「選択値」までは Lua から変えられない。
-- OptionRowGauge の SaveSelections でも打ち消しモディファイアを当てているが、
-- ExportOnChange はゲージ行より後に触った行が後勝ちになるため、ここで最後に当て直す。
-- Speed-Appearance が Preferred を読む前に置くこと。
-- IMPORTANT: VERSUS ではゲージがプレイヤー別に選べる(2026-09-14)。
-- **フレアを選んだプレイヤーにだけ**当てる。全員に当てると LIFE4 / RISKY 側の
-- カット・フリーズ・同時踏みまで巻き添えで既定へ戻る。
-- IsFlarePlayer が無い(Scripts が古い)ときは従来どおり全員に当てる。
if FlareMode and type(FLARE_FORCED_ASSIST_MODS) == "string" then
    for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
        local mine = true
        if type(IsFlarePlayer) == "function" then mine = IsFlarePlayer(pn) end
        if mine then
            local ok = pcall(function() GAMESTATE:ApplyPreferredModifiers(pn, FLARE_FORCED_ASSIST_MODS) end)
        end
    end
end

t[#t+1] = LoadActor("Speed-Appearance")..{ InitCommand=function(s) s:draworder(1) end, };

-- DDR SELECTION : 1st-5th のオプション制限(実効値)。
-- IMPORTANT: **Speed-Appearance より後に当てること。**
--   あのファイルは読み込みの最後に SetPlayerOptions("ModsLevel_Preferred", ...) をやり直しており、
--   Preferred を代入すると**それより上の層(Song / Current)も一緒に上書きされる**ので、
--   先に当てた ModsLevel_Song が消える(「等倍にならない」の原因)。
-- IMPORTANT: 曲中の速度変更(SpeedKill.lua)も同じことをするので、**定期的に当て直す**。
if type(DDRSelectionOptionLock) == "function" and DDRSelectionOptionLock() then
    t[#t+1] = Def.ActorFrame{
        InitCommand=function(s)
            local acc = 999
            s:SetUpdateFunction(function(self, dt)
                acc = acc + (dt or 0)
                if acc < 0.5 then return end
                acc = 0
                for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
                    DDRSelectionApplyForcedOptions(pn, true)
                end
            end)
        end,
    }
end
-- 落ちたときの失敗の種類をテーマが決める(2026-09-26。→ docs/fail-behavior.md 段階 2)
--   1 曲目(EVENT MODE / コース / Extra を除く)の NORMAL ゲージの人 = FailType_ImmediateContinue(落ちても最後まで流す)
--   それ以外(LIFE4 / RISKY / フレア / 2 曲目以降 / ゲスト含む全員) = FailType_Immediate
--   ゲストは Preferences の DefaultModifiers(OPTIONS の Default Fail Type)の値が付くので、ここで上書きして揃える。
-- IMPORTANT: エンジンは毎フレーム Current の失敗の種類を読み、曲中の速度変更(SpeedKill.lua)は Preferred を当て直して
--   Song / Current を上書きする。1 人プレイで Immediate に戻った瞬間に落ちると曲が止まるので**毎フレーム**見て当て直す。
-- IMPORTANT: Preferred(プロファイルに保存される層)には書かない。
-- 1 人でも Continue を当てた回は FAIL_CONTINUE_STAGE = true(全員が落ちてもエンジンは曲を止めず、
--   曲の終わりに FAILED の演出を出す。その演出の待ちを failed/default.lua が CLEARED に揃える)。
local FAIL_CONTINUE_ENABLE = true
local FAIL_CONTINUE_TRACE  = false
FAIL_CONTINUE_STAGE = false
if FAIL_CONTINUE_ENABLE and Var "LoadingScreen" ~= "ScreenDemonstration" then
    local function IsFirstStageTarget()
        if GAMESTATE:IsEventMode() or GAMESTATE:IsCourseMode() then return false end
        if (ManualExtraStageLevel or 0) >= 1 then return false end
        local ok, idx = pcall(function() return GAMESTATE:GetCurrentStageIndex() end)
        return ok and idx == 0
    end
    local function IsNormalGauge(pn)
        local life = nil
        pcall(function()
            life = GAMESTATE:GetPlayerState(pn):GetPlayerOptions("ModsLevel_Current"):LifeSetting()
        end)
        if life ~= "LifeType_Bar" then return false end
        if type(IsFlarePlayer) == "function" and IsFlarePlayer(pn) then return false end
        return true
    end
    local want = {}
    local first = IsFirstStageTarget()
    for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
        want[pn] = (first and IsNormalGauge(pn)) and "FailType_ImmediateContinue" or "FailType_Immediate"
        if want[pn] == "FailType_ImmediateContinue" then FAIL_CONTINUE_STAGE = true end
    end
    -- 毎フレーム呼ばれるので、層の表と pcall に渡す関数は作り置きにする
    local FAIL_LEVELS = { "ModsLevel_Song", "ModsLevel_Current" }
    local function SetFailAt(pn, lv, w)
        local po = GAMESTATE:GetPlayerState(pn):GetPlayerOptions(lv)
        if po:FailSetting() ~= w then
            po:FailSetting(w)
            return true
        end
        return false
    end
    local function ApplyFail(pn, why)
        local w = want[pn]
        if not w then return end
        -- FLOATING FLARE: 全滅するまで落ちない(FailType_Off)。全滅で Immediate(Scripts/07 FloatingFlare.lua)
        if type(FloatingWantFail) == "function" then w = FloatingWantFail(pn) or w end
        if type(FixedFlareWantFail) == "function" then w = FixedFlareWantFail(pn) or w end
        local changed = false
        for _, lv in ipairs(FAIL_LEVELS) do
            local ok, did = pcall(SetFailAt, pn, lv, w)
            if ok and did then changed = true end
        end
        if changed and FAIL_CONTINUE_TRACE and why then
            Trace("[FailType] " .. ToEnumShortString(pn) .. " -> " .. w .. " (" .. why .. ")")
        end
    end
    for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do ApplyFail(pn, "init") end
    if FAIL_CONTINUE_TRACE then
        local parts = {}
        for pn, w in pairs(want) do parts[#parts+1] = ToEnumShortString(pn) .. "=" .. w end
        Trace("[FailType] 1 曲目=" .. tostring(first) .. " " .. table.concat(parts, " "))
    end
    t[#t+1] = Def.ActorFrame{
        InitCommand=function(s)
            s:SetUpdateFunction(function()
                for pn, _ in pairs(want) do ApplyFail(pn, "update") end
            end)
        end,
    }
end
-- 適正レベル測定(Steps to the Star): x1 / NORMAL ゲージ。Speed-Appearance が Preferred を書き直した後に当て直す
-- (ゲージの種別はこの画面のライフメーター生成時に決まるので、ここ = decorations の読み込み時で間に合う)。
if type(LCYLActive) == "function" and LCYLActive() then
    for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do LCYLApply(pn) end
    t[#t+1] = Def.ActorFrame{
        InitCommand=function(s)
            local acc = 999
            s:SetUpdateFunction(function(self, dt)
                acc = acc + (dt or 0)
                if acc < 0.5 then return end
                acc = 0
                for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do LCYLApply(pn, true) end
            end)
        end,
    }
end
-- 適正レベル測定(LET'S CHECK YOUR LEVEL!)の集計。描画は持たない(→ Scripts/07 LCYL.lua)。
-- 譜面は Player が用意できてから読む(ShockArrow と同じく 0.1 秒ごとに再試行)。結果は OffCommand で確定。
if type(IsLCYLMeasureSong) == "function" and not GAMESTATE:IsCourseMode() and IsLCYLMeasureSong(GAMESTATE:GetCurrentSong()) then
    local lcylTry = 0
    t[#t+1] = Def.ActorFrame{
        -- IMPORTANT: 1 プレーごとに捨てる(同じ曲を続けて遊ぶと前回の集計に足し込んでいた。2026-09-25 実機ログ)
        InitCommand=function(s) lcylTry = 0; LCYL_MEASURE = {}; LCYL_RESULT = {}; s:queuecommand("LCYLScan") end,
        LCYLScanCommand=function(s)
            local screen = SCREENMAN:GetTopScreen()
            local pending = false
            for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
                if not LCYL_MEASURE[pn] then
                    local nd = nil
                    pcall(function()
                        local p = screen and screen:GetChild("Player" .. ToEnumShortString(pn))
                        if p and p.GetNoteData then nd = p:GetNoteData() end
                    end)
                    if type(nd) ~= "table" and type(DDRCompatReadNoteData)=="function" then
                        nd=DDRCompatReadNoteData(GAMESTATE:GetCurrentSteps(pn),GAMESTATE:GetCurrentSong())
                    end
                    if type(nd) == "table" and #nd > 0 then
                        LCYLMeasureStart(pn, nd)
                    else
                        pending = true
                    end
                end
            end
            lcylTry = lcylTry + 1
            if pending and lcylTry < 50 then s:sleep(0.1):queuecommand("LCYLScan") end
        end,
        JudgmentMessageCommand=function(s, params)
            local beat = 0
            pcall(function() beat = GAMESTATE:GetSongPosition():GetSongBeat() end)
            LCYLMeasureJudgment(params, beat)
        end,
        OffCommand=function(s)
            for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do LCYLMeasureFinish(pn) end
        end,
    }
end
-- 適正レベル測定のゲスト救済(Scripts/07 LCYL.lua)のプレー中だけ: ステージ名の下に「■ボタンでスキップ」を
-- ゆっくり明滅させ、決定(■)で測定せずにトータルリザルトへ(本家どおり。2026-09-25 ユーザー指定)。
-- 抜け方はプレー中の Back と同じ begin_backing_out = ステージを数えずに PrevScreen
-- (Branch.BackOutOfStageInformation → LCYLBackOut → ScreenEvaluationSummary)へ。普通に選んだ測定の曲では出さない。
-- 2026-09-30: ゲストだけの HOW TO PLAY(Scripts/07 GuestHowToPlay.lua)でも同じ表示と ■ で抜ける。こちらは曲の終わりにも自分で抜ける
local GUEST_HTP_ON = type(GuestHowToPlayArmed) == "function" and GuestHowToPlayArmed()
if ((type(LCYLRescueArmed) == "function" and LCYLRescueArmed()) or GUEST_HTP_ON) and not GAMESTATE:IsCourseMode() then
    -- 位置はステージ名の「CHECKING」(TOP+35)に被せる(本家どおり。2026-09-25 ユーザー指定)/ 大きさはフッターと同じ
    -- 画像は LCYLSkip/<モデル>_<言語>.png(■ は白、文字はダークグレーの白縁。Tools_lcylart.py --only skip。2 倍サイズに調整済み)
    local SKIP_Y, SKIP_ZOOM, SKIP_IMG_SCALE = SCREEN_TOP + 35, 0.667, 2   -- 2026-09-30: +42 → +35(ステージ名の文字に重ねる)
    local SKIP_FADE, SKIP_HOLD, SKIP_REST = 0.9, 1.0, 0.3  -- 明滅: フェードの時間 / 出している時間 / 消えている時間
    local SKIP_DRAWORDER = 200                              -- decorations の中で一番手前(ゲージのフレームは 99 / 100、難易度などは 101)
    local SKIP_FROM = 1.0                                   -- 画面に入ってからこの秒数までは ■ を受けない(押しっぱなしの誤爆よけ)
    local skipLang = ({ jp_ = "jp", en_ = "en", kor_ = "kor" })[Language()] or "en"
    local skipPath = ""
    -- 2026-11-16: 承認済みのグレー文字＋白縁。■の切り出し位置は各言語別に維持。
    local SKIP_USE_GRAY = true
    if SKIP_USE_GRAY then
        pcall(function() skipPath = THEME:GetPathB("ScreenGameplay", "decorations/LCYLSkip/" .. Model() .. skipLang .. ".png", true) or "" end)
    end
    if skipPath ~= "" then
        SKIP_ZOOM = SKIP_ZOOM / SKIP_IMG_SCALE
    else
        -- 無ければフッターの白い画像(従来)
        skipPath = THEME:GetPathG("", "ScreenWithMenuElements footer/" .. Model() .. Language() .. "esum.png", true)
    end
    local skipDone, skipCbAdded, skipAt = false, false, nil
    local function SkipInput(event)
        if skipDone or not skipAt or not event or event.type ~= "InputEventType_FirstPress" then return false end
        if event.GameButton ~= "Start" then return false end
        if GetTimeSinceStart() - skipAt < SKIP_FROM then return false end
        local top = SCREENMAN:GetTopScreen()
        if not top or top:IsTransitioning() then return false end
        skipDone = true
        local ok, err = pcall(function() top:begin_backing_out() end)
        if LCYL_TRACE then Trace("[LCYL] 救済の測定を ■ で飛ばす → トータルリザルト ok=" .. tostring(ok) .. " " .. tostring(err or "")) end
        if ok then
            if type(LCYLSound) == "function" then pcall(LCYLSound, "playSkip") end
        else
            skipDone = false
        end
        return false
    end
    t[#t+1] = Def.ActorFrame{
        -- 最前面に(2026-09-25 本番でゲージのフレーム(draworder 99 / 100)の下になっていた)
        InitCommand=function(s) skipDone = false; skipCbAdded = false; skipAt = nil; s:draworder(SKIP_DRAWORDER) end,
        OnCommand=function(s)
            skipAt = GetTimeSinceStart()
            local top = SCREENMAN:GetTopScreen()
            if top and not skipCbAdded then
                pcall(function() top:AddInputCallback(SkipInput) end)
                skipCbAdded = true
            end
        end,
        -- ゲストの HOW TO PLAY: 最後のノーツ + 余韻で自分から抜ける(普通に終わるとステージに数えられるため)
        Def.ActorFrame{
            Condition = GUEST_HTP_ON,
            InitCommand=function(s)
                local song = GAMESTATE:GetCurrentSong()
                local last = song and song:GetLastSecond() or nil
                local closedAt=LESSON_DOOR_AT+GUEST_HOWTOPLAY_DOOR_CLOSE_SECONDS
                -- LASTSECONDHINT keeps the native NoteField and song clock running
                -- after the final step, including engines without SetCustomLastSecond.
                local endConfigured=false
                local deferredEnd=last and last>=closedAt
                s:SetUpdateFunction(function()
                    if skipDone or not last then return end
                    local top = SCREENMAN:GetTopScreen()
                    if not top or top:GetName()~='ScreenGameplay'then return end
                    if not endConfigured then
                        endConfigured=true
                        if not deferredEnd and type(top.SetCustomLastSecond)=='function'then
                            local ok=pcall(function()top:SetCustomLastSecond(closedAt+1)end)
                            deferredEnd=ok
                        end
                    end
                    local sec = LessonClock()
                    if deferredEnd then
                        local closeAt=closedAt-GUEST_HOWTOPLAY_DOOR_CLOSE_SECONDS
                        if sec<closeAt then return end
                        if not GUEST_HTP.preclosing then
                            GUEST_HTP.ended,GUEST_HTP.preclosing,GUEST_HTP.endWait=true,true,0
                            GUEST_HTP.doorClosedAt=math.max(closedAt,sec+GUEST_HOWTOPLAY_DOOR_CLOSE_SECONDS)
                            MESSAGEMAN:Broadcast('GuestHowToPlayDoorClose')
                        end
                        if sec<GUEST_HTP.doorClosedAt then return end
                    elseif sec < last + (GUEST_HOWTOPLAY_END_AT or 0.02) then return end
                    -- エンジンは最後のノーツの約 0.15 秒後に曲を終わらせる(= 1 ステージに数え、リザルトへ)。
                    -- その前に抜ける。余韻は抜けた後の暗転(ScreenGameplay cancel.lua)で持つ
                    if not top or top:IsTransitioning() then return end
                    skipDone = true
                    if type(GUEST_HTP) == "table" then
                        GUEST_HTP.ended = true
                        if not deferredEnd then
                            GUEST_HTP.endWait=GuestHowToPlayEndWait(sec)
                            GUEST_HTP.tailStart,GUEST_HTP.tailSecond=GetTimeSinceStart(),sec
                        end
                    end
                    local ok, err = pcall(function() top:begin_backing_out() end)
                end)
            end,
        },
        OffCommand=function(s)
            local top = SCREENMAN:GetTopScreen()
            if top and skipCbAdded then pcall(function() top:RemoveInputCallback(SkipInput) end) end
            skipCbAdded = false
        end,
        Def.Sprite{
            Condition = (skipPath ~= ""),
            Texture = skipPath,
            InitCommand=function(s) s:xy(SCREEN_CENTER_X, SKIP_Y):zoom(SKIP_ZOOM):diffusealpha(0) end,
            OnCommand=function(s) s:queuecommand("Blink") end,
            BlinkCommand=function(s)
                s:linear(SKIP_FADE):diffusealpha(1):sleep(SKIP_HOLD):linear(SKIP_FADE):diffusealpha(0):sleep(SKIP_REST):queuecommand("Blink")
            end,
            OffCommand=function(s) s:stoptweening():linear(0.2):diffusealpha(0) end,
        },
    }
    if GUEST_HTP_ON then
        t[#t+1]=LoadActor(THEME:GetPathB('ScreenGameplay','cancel'),'natural-preclose')
    end
end
-- CONSTANT(矢印の表示時間を一定に保つ)の毎フレーム処理。Speed-Appearance が Preferred に
-- Sudden を入れた後に読む(InitCommand で Preferred の Sudden を見て有効化を決めるため)。
-- 描画は持たない。詳細は Constant/default.lua 冒頭。
t[#t+1] = LoadActor("Constant");
-- ガイドライン(小節線)のプレイヤー別出し分け。描画は持たない。詳細は Guideline/default.lua 冒頭。
t[#t+1] = LoadActor("Guideline");

-- Enable native Marvelous before the first judgment, for regular songs and courses.
t[#t+1] = Def.Actor{
    InitCommand=function() if type(DDRScoreW1Apply) == "function" then DDRScoreW1Apply("Gameplay Init") end end,
    OnCommand=function() if type(DDRScoreW1Apply) == "function" then DDRScoreW1Apply("Gameplay On") end end,
};

-- Common tap profile first; DDR SELECTION's W5 correction remains last.
t[#t+1]=Def.Actor{
    InitCommand=function()DDRTiming.Apply("Gameplay Init")end,
    OnCommand=function()DDRTiming.Apply("Gameplay On")end,
};
-- フリーズアローを離してよい時間をこのテーマのプレイ中だけ延ばす(→ Scripts/07 HoldWindow.lua)。
-- 戻すのは常駐レイヤー(ScreenSystemLayer overlay.lua)の ScreenChanged。描画は持たない。
t[#t+1] = Def.Actor{
	InitCommand=function(s) if type(HoldWindowApply) == "function" then HoldWindowApply("Gameplay Init") end end,
	OnCommand=function(s) if type(HoldWindowApply) == "function" then HoldWindowApply("Gameplay On") end end,
};
-- DDR SELECTION の判定(段階 1: Trace だけ。見た目は変えない)。→ docs/ddr-selection.md
-- Scripts/07 DDRSelection.lua が無い(再起動前)なら何もしない。
t[#t+1] = Def.Actor {
	InitCommand = function(s)
		if type(DDRSelectionDetect) == "function" then pcall(DDRSelectionDetect) end
	end,
};

-- Apply after selection detection and before the first gameplay judgment.
t[#t+1] = Def.Actor{
	InitCommand=function()
		if type(DDRSelectionNoAlmostApply) == "function" then DDRSelectionNoAlmostApply("Gameplay Init") end
	end,
	OnCommand=function()
		if type(DDRSelectionNoAlmostApply) == "function" then DDRSelectionNoAlmostApply("Gameplay On") end
	end,
	JudgmentMessageCommand=function(_, params)
		if params and params.TapNoteScore == "TapNoteScore_W5"
			and type(DDRSelectionNoAlmostActive) == "function" and DDRSelectionNoAlmostActive() then
		end
	end,
};

-- N.G.(フリーズを離した)でコンボを切る。本家準拠。→ docs/score.md
-- エンジンにこれを行うメトリックが無いため Player:SetCombo を直接呼ぶ。
t[#t+1] = LoadActor("DDRCombo");
-- VERSUS で片方が落ちたとき、その側の判定表示が固まって残るのを消す(2026-09-22)
t[#t+1] = LoadActor("FailHide");
-- FLOATING FLARE(段階 2): 判定ごとにゲージを書く
t[#t+1] = LoadActor("FloatingFlare");
-- 固定フレアの残量もプレイヤー別に書く。
t[#t+1] = LoadActor("PersonalFlare");

-- FLARE / LCYL の開始位置だけを満タンにする。実ライフは従来の処理に任せる。
-- OutFox 0.4 / 0.5 は満タンに向かう StreamDisplay を 1 更新につき 10 回進める。
-- 最初の時間付き更新でのみ、親の LifeP1/P2 から 1 本分の経過時間を渡す。
if type(ProductVersion) == "function" and tostring(ProductVersion()):match("^0%.[45]")
    and not GAMESTATE:IsCourseMode() and not GAMESTATE:IsDemonstration()
    and (LCYLActive() or PersonalFlareActive() or FloatingActive()) then
    local fullTime = 1 / (10 * THEME:GetMetric("StreamDisplay", "VelocityMax"))
    local lifeOrder = 2 -- metrics.ini の LifeP1OnCommand / LifeP2OnCommand
    local bars, sortedScreen

    t[#t+1] = Def.ActorFrame{
        Name="FullGaugeStart",
        InitCommand=function(s)
            bars, sortedScreen = {}, nil
            s:draworder(-100)
            s:SetUpdateFunction(function(self, dt)
                local screen = SCREENMAN:GetTopScreen()
                if dt > 0 then self:SetUpdateFunction(nil) end
                if not screen or not screen.GetLifeMeter then return end
                for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
                    if LCYLActive() or FixedFlareSelected(pn) or IsFloatingPlayer(pn) then
                        local meter = screen:GetLifeMeter(pn)
                        local stream = meter and meter:GetChild("Stream")
                        if stream then bars[pn] = { meter=meter, stream=stream } end
                    end
                end
                if dt <= 0 then return end
                -- 先頭ノートが即 MISS でも、Player より先に表示位置を初期化する。
                for _, bar in pairs(bars) do
                    if bar.meter:GetLife() == 1 then
                        bar.rate = bar.meter:GetUpdateRate()
                        bar.meter:draworder(-1):SetUpdateRate(fullTime / dt)
                        sortedScreen = screen
                    end
                end
                if sortedScreen then sortedScreen:SortByDrawOrder() end
            end)
        end,
    }
    t[#t+1] = Def.ActorFrame{
        Name="FullGaugeFinish",
        InitCommand=function(s)
            s:draworder(90)
            s:SetUpdateFunction(function(self, dt)
                if dt <= 0 then
                    -- 入場直後は dt=0。補間が進まないこの描画だけマスクを開く。
                    for _, bar in pairs(bars) do
                        if bar.meter:GetLife() == 1 then
                            local stream = bar.stream
                            for i = 1, stream:GetNumChildren() do stream:GetChildAt(i):cropright(0) end
                        end
                    end
                    return
                end
                -- 同フレームの描画前に復元。P2 だけを動かした時も P1 → P2 の順を保つ。
                if sortedScreen then
                    for pn, bar in pairs(bars) do
                        if bar.rate then
                            local order = pn == PLAYER_2 and lifeOrder + 1 or lifeOrder
                            bar.meter:draworder(order):SetUpdateRate(bar.rate)
                        end
                    end
                    sortedScreen:SortByDrawOrder()
                    if bars[PLAYER_2] and bars[PLAYER_2].rate then bars[PLAYER_2].meter:draworder(lifeOrder) end
                end
                bars, sortedScreen = {}, nil
                self:SetUpdateFunction(nil)
            end)
        end,
    }
end


-- ゲストの記録を筐体に残さない(2026-09-27。→ docs/card-login.md 末尾)。
-- エンジン(ProfileManager::AddStepsScore / AddCourseScore)は達成率(ダンスポイントの割合)が
-- MinPercentageFor*HighScore 以上のときだけ筐体の記録に入れる(exe で確定)。そこでゲストだけ
-- 毎フレーム ActualDancePoints を 0 に戻す。プロファイルありの人には触らない(VERSUS でも記録は残る)。
-- スコア・EX・グレードはテーマが判定数から出しているので見た目は変わらない。
-- 切り分け: GUEST_NO_RECORD = false で従来(記録が残る)。
local GUEST_NO_RECORD       = true
local GUEST_NO_RECORD_TRACE = false
local GUEST_MIN_PERCENT     = 0.0001   -- 設定が 0 以下だと「0 以上」で通ってしまうので、この値に上げる
t[#t+1] = Def.ActorFrame{
	InitCommand=function(self)
		if not GUEST_NO_RECORD or type(IsGuestPlayer) ~= "function" then return end
		local guests = {}
		for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
			if IsGuestPlayer(pn) then guests[#guests + 1] = pn end
		end
		if #guests == 0 then return end
		for _, key in ipairs({ "MinPercentageForMachineSongHighScore", "MinPercentageForMachineCourseHighScore" }) do
			local ok, v = pcall(function() return PREFSMAN:GetPreference(key) end)
			if ok and type(v) == "number" and v <= 0 then
				PREFSMAN:SetPreference(key, GUEST_MIN_PERCENT)
			end
		end
		local zeroed = {}
		self:SetUpdateFunction(function()
			for _, pn in ipairs(guests) do
				local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats(pn)
				if pss then
					local ok, dp = pcall(function() return pss:GetActualDancePoints() end)
					if ok and type(dp) == "number" and dp ~= 0 then
						if type(pss.SetDancePoints) == "function" then
							pss:SetDancePoints(0)   -- OutFox: possible is unchanged.
						else
							-- SM5/ITG expose the same actual/possible pair under a different name.
							pss:SetDancePointLimits(0, pss:GetPossibleDancePoints())
						end
						zeroed[pn] = (zeroed[pn] or 0) + 1
						if GUEST_NO_RECORD_TRACE and (zeroed[pn] == 1 or zeroed[pn] % 200 == 0) then
						end
					end
				end
			end
		end)
		if GUEST_NO_RECORD_TRACE then
			local names = {}
			for _, pn in ipairs(guests) do names[#names + 1] = ToEnumShortString(pn) end
		end
	end,
};

-- ショックアローを「行」で扱う見張り(コンボの切断 / 加算 と 行数のスキャン)。
-- 描画は持たない。詳細は ShockArrow/default.lua 冒頭。→ docs/score.md
-- CUT2(4 分と 8 分だけ残す)の譜面の間引き。CUT2 を選んだプレイヤーだけ。→ Scripts/07 Cut2.lua(2026-10-01)
t[#t+1] = LoadActor("Cut2");
t[#t+1] = LoadActor("ShockArrow");

-- 最後の 90 度同時踏みの向きをランダムにする(Tohoku EVOLVED)。
-- 対象曲以外には一切触らない。詳細は RandomStep/default.lua 冒頭。→ docs/random-song.md
t[#t+1] = LoadActor("RandomStep");

-- GALAXY STAGE : リザルト以降の条件を決めるため「いま遊んでいるステージ」を控える。
-- 描画も音も持たない。詳細は Galaxy/default.lua 冒頭。→ docs/galaxy-stage.md
t[#t+1] = LoadActor("Galaxy");
t[#t+1] = LoadActor("StageFrame")..{ InitCommand=function(s) s:draworder(1) end, };

-- DDR SELECTION の版ごとのオプションアイコンの置き場(無い版は A3 の位置)。Extreme(2026-09-17 ユーザー指定): スコア枠中央の
-- 灰色の帯(frame.png の x 312..527 / y 88..101 = 上段 1P、y 105..118 = 下段 2P。枠は y BOTTOM-156 から 854x156)に、枠より上(draworder 100)で
-- X2 / 2014(Inori 版原典): x = cx ∓ 296 / y = cy + 252(1280x720)→ 0.667 倍。1P と 2P で左右
local OPTICON_SKIN = {
    -- F-2(2026-09-24): リバース時はアイコンも 32px 下げる(枠 / スコアと一緒に)
    -- 2026-09-24(ユーザー指定): Normal も Reverse と同じ下げたレイアウトに(alwaysRev。ScoreFrame の TEXT_SKIN.Extreme と対)
    Extreme = { x = SCREEN_CENTER_X + 5, y1 = SCREEN_BOTTOM - 156 + 95, y2 = SCREEN_BOTTOM - 156 + 112, y1Rev = SCREEN_BOTTOM - 156 + 95 + 32, y2Rev = SCREEN_BOTTOM - 156 + 112 + 32, alwaysRev = true, zoomx = 0.58, zoomy = 0.5, draworder = 100 },
    -- F-6/F-5(2026-09-24): リバース時は受け皿が下にくるので、オプションアイコンを上(ライフゲージ・難易度の下)へ。y1Rev/y2Rev
    --   2026-09-24: 反転した難易度枠の下端(X2 53.0 / 2014 50.0。ScoreFrame の INORI 冒頭)にアイコンの上端(中心 - 28 x 0.63 / 2 = 8.82)を付ける
    X2 = { x = SCREEN_CENTER_X - 296 * 0.667, x2 = SCREEN_CENTER_X + 296 * 0.667, y1 = SCREEN_CENTER_Y + 252 * 0.667, y2 = SCREEN_CENTER_Y + 252 * 0.667, y1Rev = SCREEN_TOP + 53.0 + 8.82, y2Rev = SCREEN_TOP + 53.0 + 8.82, zoomx = 0.64, zoomy = 0.63, draworder = 100 },
    ["2014"] = { x = SCREEN_CENTER_X - 296 * 0.667, x2 = SCREEN_CENTER_X + 296 * 0.667, y1 = SCREEN_CENTER_Y + 252 * 0.667 - 2, y2 = SCREEN_CENTER_Y + 252 * 0.667 - 2, y1Rev = SCREEN_TOP + 50.0 + 8.82, y2Rev = SCREEN_TOP + 50.0 + 8.82, zoomx = 0.64, zoomy = 0.63, draworder = 100 },
}
-- 版スキンごとの上下の微調整(従来の位置からの px。OPTICON_SKIN を持たない版はこちらだけ効く)
-- 1st: 2026-09-21 ユーザー指定で 10px 上へ
local OPTICON_DY = { ["1st"] = -10 }
-- Reverse のときだけ足す(px)。SuperNOVA2(F-4A 2026-09-24): ライフゲージ直下に難易度タブ(画面 y 41..57)を出すので、
--   アイコン(高さ 28 x 0.63 = 17.6、従来の中心 cy-179 = 61)の上端をタブの下端(40.34 + 16 = 56.34)に付ける = 中心 65.2 -> +4
local OPTICON_DY_REV = { SuperNOVA2 = 4 }
local OPTICON_SKINNAME = (type(DDRSelectionSkin) == "function") and (DDRSelectionSkin() or "") or ""
local OPTICON = OPTICON_SKIN[OPTICON_SKINNAME]
local OPTICON_ADDY = OPTICON_DY[OPTICON_SKINNAME] or 0
local OPTICON_ADDY_REV = OPTICON_DY_REV[OPTICON_SKINNAME] or 0
for _,pn in pairs(GAMESTATE:GetEnabledPlayers()) do
    t[#t+1] = LoadActor("lifeframe",pn);
    t[#t+1] = LoadActor(THEME:GetPathG("","OptionIcon"),pn)..{
        InitCommand=function(s)
            if OPTICON then
                -- F-5/F-6(2026-09-24): reverse なら y1Rev/y2Rev(上へ)。持たない版(Extreme は F-2 で対応)は従来位置のまま
                local orev = IsReverse(pn)
                if type(DDRSelectionEffectiveReverse) == "function" then orev = DDRSelectionEffectiveReverse(pn) end
                if OPTICON.alwaysRev then orev = true end
                s:player(pn):zoomx(OPTICON.zoomx):zoomy(OPTICON.zoomy):draworder(OPTICON.draworder):x((pn ~= PLAYER_1 and OPTICON.x2) and OPTICON.x2 or OPTICON.x)
                s:y(pn==PLAYER_1 and ((orev and OPTICON.y1Rev) or OPTICON.y1) or ((orev and OPTICON.y2Rev) or OPTICON.y2))
                return
            end
            s:player(pn):zoomx(0.64):zoomy(0.63):draworder(1):x(pn==PLAYER_1 and _screen.cx-296 or _screen.cx+318)
            -- F-1(2026-09-24): 1st はリバース強制 OFF なので EffectiveReverse=false=下(Normal)。SN2 等は従来どおり IsReverse
            -- IMPORTANT: A and f() or g() は f()=false のとき g() に落ちる(CLAUDE.md の罠)。if で分ける
            local rev = IsReverse(pn)
            if type(DDRSelectionEffectiveReverse) == "function" then rev = DDRSelectionEffectiveReverse(pn) end
            s:y((rev and (_screen.cy-179 + OPTICON_ADDY_REV) or _screen.cy+161) + OPTICON_ADDY)
        end,
    };
end

t[#t+1] = LoadActor("ScoreFrame")..{ InitCommand=function(s) s:draworder(99) end, };
-- GAME OVER は READY / HERE WE GO(99)より下(2026-09-27 ユーザー指定)。本体は overlay/GameOver
t[#t+1] = LoadActor(THEME:GetPathB("ScreenGameplay", "overlay/GameOver"))..{ InitCommand=function(s) s:draworder(98) end, };
local LBDJ = IsLessonByDJ()
if not LBDJ then
    t[#t+1] = LoadActor("message")..{ InitCommand=function(s) s:draworder(99) end }
end

if not GAMESTATE:IsDemonstration() then
    t[#t+1] = LoadActor("doors")..{ InitCommand=function(s) s:draworder(99) end, };
end

-- DDR SELECTION の版スキン中のジャケットの消え方(→ docs/ddr-selection.md「段階 2b-3」)。
-- X2 は黒い板ごと **0.1 秒で縦に潰れつつ横に 1.5 倍**(原典 ScreenGameplay in の zoomy 0 / zoomx 1.5)。消える時刻は A3 と同じ BeginReadyDelay()。
local JK_SKIN_GP = (type(DDRSelectionSkin) == "function") and DDRSelectionSkin() or nil
local JK_X2 = (JK_SKIN_GP == "X2")
-- 1st: ジャケットの代わりに CD 画像(無ければ出さない)
local JK_MODE, JK_CD = "a3", nil
if type(DDRSelectionJacket) == "function" then
	local ok, m, p = pcall(DDRSelectionJacket, GAMESTATE:GetCurrentSong())
	if ok then JK_MODE, JK_CD = m, p end
end
local JK_CDMODE = (JK_MODE == "cd")
local JK_FADE_SEC = 0.45    -- 2014: 背景と一緒に消える秒数(Doors/2014.lua の BG_FADE と同じにすること)
-- CD の退場(2026-09-17 ユーザー指定): シャッターが開く(Doors/1st.lua の 0.734 秒)のと同時に上へスピンしながら滑り出す
local CD_OUT_SEC = 0.734
local CD_OUT_Y   = -420
local CD_SPIN    = 1080
local JK_PAD = 4            -- 黒い板がジャケットより広い px(ステージ情報画面と同じ値にすること)
local JK_OUT = 0.1          -- 潰れる秒数(原典 0.1)
local JK_OUT_ZOOMX = 1.5    -- 潰れるときの横の zoom(原典 1.5)
t[#t+1] = Def.ActorFrame {
    -- ゲストの HOW TO PLAY はステージ情報画面を通らないのでジャケットも出さない(2026-09-30)
    Condition=not GAMESTATE:IsDemonstration() and not (type(GuestHowToPlayArmed) == "function" and GuestHowToPlayArmed()),
    -- draworder はドア(99)より上。コース中の曲間演出でドアに隠れないようにするため。
    InitCommand=function(s) s:x(_screen.cx):y(_screen.cy+12):draworder(100) end,
    OnCommand=function(s)
        -- 開扉時に一度だけ判定。Init / CurrentSongChanged の予約を各表示・音声で同時に差し替える。
        if s.danceIntroSent then return end
        local intro = SongDanceIntroTiming()
        if intro then
            s.danceIntroSent = true
            MESSAGEMAN:Broadcast("SongDanceIntro", intro)
        end
        if LBDJ or intro then
            -- 冒頭の字幕や専用振付を隠さないよう、扉が開くのと同時に消す
            s:linear(0.06):zoom(1.5):diffusealpha(0)
        elseif JK_CDMODE then
            s:linear(CD_OUT_SEC):addy(CD_OUT_Y):rotationz(CD_SPIN):diffusealpha(0)
        elseif JK_MODE == "board" and JK_SKIN_GP == "2014" then
            -- 2014: 板ごと縦に潰れて消える(0.1 秒)。2026-09-23 ユーザー指定: READY が出るまで残す(原典は待ちなし)
            -- 位置はステージ情報画面のジャケットと同じ(cy。旧: cy+12 で 12px ずれて見えた)
            s:y(_screen.cy):sleep(BeginReadyDelay()):linear(0.1):zoomy(0)
        elseif JK_MODE == "board" then
            -- X2(Inori 版原典): 0.2 秒待って 0.05 秒で zoomx 1.5 / zoomy 0 に潰れる(板ごと)
            s:y(_screen.cy - 20 * 0.667):sleep(0.2):linear(JK_OUT):zoomy(0):zoomx(JK_OUT_ZOOMX)
        elseif JK_X2 then
            s:sleep(BeginReadyDelay()):linear(JK_OUT):zoomy(0):zoomx(JK_OUT_ZOOMX)
        else
            s:sleep(BeginReadyDelay()):linear(0.06):zoom(1.5):diffusealpha(0)
        end
    end,
    Def.Quad {
        Condition=(JK_X2 or JK_MODE == "board"),
        InitCommand=function(s)
            local sz = (JK_SKIN_GP == "X2") and 460 * 0.667 or ((JK_SKIN_GP == "2014") and 320 * 0.667 or 300)
            local pad = (JK_SKIN_GP == "X2") and 4 * 0.667 or ((JK_SKIN_GP == "2014") and 6 * 0.667 or JK_PAD)
            s:zoomto(sz + pad, sz + pad):diffuse(Color.Black)
        end,
    };
    -- COURSE_MODE : コース中は曲が変わるたびにジャケットを差し替えて出し直す。
    -- 非コース時は下の2つのハンドラは何もしないので、従来の挙動は変わらない。
    NextCourseSongMessageCommand=function(s)
        if not GAMESTATE:IsCourseMode() then return end
        if IsDanCourse() then return end   -- 段位はBreakTime中にジャケットを出さない(Break明けにドア演出)
        -- この時点では GetCurrentSong() はまだ前の曲を指している。
        -- GetSong() はコース中 GetLoadingCourseSongIndex を見るため次の曲を返す。
        local song = GetSong()
        if song then
            s:GetChild('Actual Jacket'):Load(GetJacketPath(song)):setsize(300,300)
        end
        s:finishtweening():diffusealpha(0):zoom(1):sleep(1.85):linear(0.2):diffusealpha(1)
    end,
    CurrentSongChangedMessageCommand=function(s)
        if not GAMESTATE:IsCourseMode() then return end
        s:sleep(BeginReadyDelay()):linear(0.06):zoom(1.5):diffusealpha(0)
    end,
    -- 段位: 演出フェーズ開始(DanBreakToOutro)で、これからプレイする曲のジャケットを提示。
    DanBreakToOutroMessageCommand=function(s)
        if not IsDanCourse() then return end
        local song = GetSong()   -- コース中は次にロードする曲を返す
        if song then s:GetChild('Actual Jacket'):Load(GetJacketPath(song)):setsize(300,300) end
        s:finishtweening():diffusealpha(0):zoom(1):sleep(1.85):linear(0.2):diffusealpha(1)
    end,
    Def.Sprite {
        Name='Actual Jacket',
        OnCommand=function(s)
        if JK_CDMODE then
            if JK_CD and JK_CD ~= "" then s:Load(JK_CD):setsize(300,300) else s:visible(false) end
            return
        end
        local song = GAMESTATE:GetCurrentSong()
        if song then
            s:Load(GetJacketPath(song))
        end;
        local sz = (JK_SKIN_GP == "X2") and 460 * 0.667 or ((JK_SKIN_GP == "2014") and 320 * 0.667 or 300)
        s:setsize(sz, sz)
        end,
    };
};

-- 2014 のステージ名(2026-09-23)。ステージ情報画面と同じくジャケットより手前(draworder 101)に描き、
-- プレイ画面に変わった瞬間に消す(背景と同時。Doors/2014.lua の BG_OUT と同じ秒数)
if JK_SKIN_GP == "2014" and not GAMESTATE:IsDemonstration() and not GAMESTATE:IsCourseMode()
   and type(DDRSelectionStageImage) == "function" and type(DDRSelectionStageShort) == "function" then
    local ok, p = pcall(function() return DDRSelectionStageImage(DDRSelectionStageShort()) end)
    if ok and type(p) == "string" and p ~= "" then
        t[#t+1] = Def.Sprite{ Texture=p,
            InitCommand=function(s) s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y + 5):zoom(0.667):draworder(101) end,
            OnCommand=function(s) s:linear(0.1):diffusealpha(0) end,
        }
    end
end

-- =========================================================================
-- COURSE_MODE : コース中の曲間演出(ドア開閉・ジャケット枠・アナウンス)
-- 起点はエンジンから飛んでくる ChangeCourseSongIn。
-- 「間」そのものは BGAnimations\ScreenGameplay out\default.lua の sleep が作る。
-- あちらが待たないと、この演出は進行中のゲームプレイを覆い隠すだけになるので注意。
-- コースモード以外では一切生成しないため、通常プレイに影響はない。
-- =========================================================================
-- 曲が終わってから曲間演出(ドア閉じ)を始めるまでの秒数(余韻)。
-- コース中の最終曲以外では BeginOutDelay() が 0.001 しか返さない設計のため、
-- 余韻はここで自前に持たせる。0 にすると最後のノーツ直後に演出が始まる。
-- Final(out\Normal.lua)は AnimationSleep=1.35 でドアが閉じ切るので、
-- 「この値 + ドアが暗転し切るまで約0.7秒」が 1.35〜1.45 になるよう合わせている。
COURSE_OUTRO_DELAY = 0.7

-- ドアを閉じてから開くまでの上限秒数(保険)。通常は曲の切り替わり検知の方が
-- 先に来るため、この値まで待つことはない。切り替わりが来ない異常時の保険。
COURSE_DOOR_OPEN_DELAY = 4.5
-- 曲が切り替わってから実際にドアを開くまでの秒数。
-- 切り替わり直後は画面の描画が追いついていないことがあるため、僅かに置く。
COURSE_DOOR_SETTLE = 0.35
-- 段位: Break明けにジャケットを提示してからドアを開くまでの間(通常の曲間尺に合わせる)
DAN_DOOR_OPEN_DELAY = 3.0
-- ドアが開いた直後に背景を覆っておく秒数。背景の切り替えが遅れて
-- 前の曲の背景が一瞬見える場合はこの値を増やす。
COURSE_BG_COVER = 0.4

-- ドアの状態フラグ。
--   doorClosing : 曲間演出が始まってドアを閉じた後かどうか。
--                 これが false のときに来た「曲が変わった」合図は無視する
--                 (1曲目の開始時にも合図は飛ぶため)。
--   doorOpened  : 既に開く合図を出したか。切り替わり検知と保険の両方が
--                 走る可能性があるので、先に来た方だけを有効にする。
doorClosing = false
doorOpened = false

-- ドアを開く共通処理。どちらの経路から呼ばれても1回だけ実行される。
function OpenCourseDoor()
    if doorOpened or not doorClosing then return end
    doorOpened = true
    doorClosing = false
    MESSAGEMAN:Broadcast('CourseDoorOpen')
end
-- ステージ表示(2nd STAGE 等)とステージ名アナウンスを出すまでの秒数。
-- 曲が終わった時点(ChangeCourseSongIn)から数える。表示と音声は同時に出る。
-- Final の CLEARED と同じく「ドアが閉まり切る瞬間」に画像+音を決めるため、
-- COURSE_OUTRO_DELAY + ドアが閉じ切るまでの約0.65 に一致させている。
-- COURSE_OUTRO_DELAY を動かしたら、この値も同じ量だけ動かして同期を保つこと。
COURSE_STAGE_MSG_DELAY = 1.35

-- 曲間に出すステージ画像の名前を返す。最終曲なら Final。
function CourseStageImage()
    local curStage = GAMESTATE:GetLoadingCourseSongIndex()+1
    local course = GAMESTATE:GetCurrentCourse()
    local names = {"1st","2nd","3rd","4th","5th","6th","7th","8th","9th"}
    local image = names[curStage] or "Next"
    if course and curStage >= course:GetEstimatedNumStages() then
        image = "Final"
    end
    -- Missing artwork must not open a blocking MissingThemeElement dialog.
    if THEME:GetPathG("", "_shared/message/" .. image, true) ~= "" then
        return image
    end
    return "COURSE"
end

if GAMESTATE:IsCourseMode() and not GAMESTATE:IsDemonstration() then
    -- 演出の起動役(閉じる側)。
    -- 待機を持つActorは役割ごとに分ける。1つのActorに複数の待機を持たせると、
    -- stoptweening() が別の待機まで消してしまい処理が壊れるため。
    t[#t+1] = Def.Actor{
        ChangeCourseSongInMessageCommand=function(s)
            doorClosing = true
            doorOpened = false
            -- COURSE_OUTRO_DELAY ぶん待ってから演出を始める(余韻)。
            s:stoptweening():sleep(COURSE_OUTRO_DELAY):queuecommand('Shutter')
        end,
        ShutterCommand=function(s)
            MESSAGEMAN:Broadcast('NextCourseSong')
        end,
    };

    -- ドアを開く合図(その1): 曲が実際に切り替わったのを検知して開く。
    -- 時間だけで開くと、曲の読み込みが遅い場合に前の曲の背景やステージ名が
    -- 一瞬見えてしまうため、こちらを本命にしている。
    -- doorClosing が立っていないとき(1曲目の開始時など)は無視する。
    -- 無視しないと、閉じてもいないのに開く合図が飛んで演出が二重に走る。
    t[#t+1] = Def.Actor{
        CurrentSongChangedMessageCommand=function(s)
            if not doorClosing then return end
            s:stoptweening():sleep(COURSE_DOOR_SETTLE):queuecommand('DoOpen')
        end,
        DoOpenCommand=function(s) OpenCourseDoor() end,
    };

    -- ドアを開く合図(その2): 保険。切り替わりの合図が来ない異常時に、
    -- COURSE_DOOR_OPEN_DELAY 秒でドアが開かないままにならないようにする。
    t[#t+1] = Def.Actor{
        ChangeCourseSongInMessageCommand=function(s)
            -- 段位はBreakTime(+DAN_BREAK_SECONDS)ぶん保険を後ろへ。Break中にドアが開かないようにする。
            local extra = IsDanCourse() and ((DAN_BREAK_SECONDS or 60) + (DAN_COUNT_START_DELAY or 3) + 5) or 0
            s:stoptweening():sleep(COURSE_OUTRO_DELAY + COURSE_DOOR_OPEN_DELAY + extra):queuecommand('DoOpen')
        end,
        DoOpenCommand=function(s) OpenCourseDoor() end,
    };

    -- ドアが開いた直後に背景を覆う板。
    -- ドアを開くタイミングは制御できても、背景の切り替えはエンジン側の都合で
    -- 数フレーム遅れることがあり、その隙間に前の曲の背景が一瞬見えてしまう。
    -- 開いた直後だけ黒板を残し、COURSE_BG_COVER 秒かけて消すことで隙間を埋める。
    t[#t+1] = Def.Quad{
        InitCommand=function(s) s:FullScreen():diffuse(color("0,0,0,1")):diffusealpha(0):draworder(98) end,
        CourseDoorOpenMessageCommand=function(s)
            s:stoptweening():diffusealpha(1):linear(COURSE_BG_COVER):diffusealpha(0)
        end,
    };

    -- ステージ表示とステージ名アナウンスを同時に出すための合図役。
    -- ドア開閉とは独立して数える必要があるため、別のActorに分けている。
    t[#t+1] = Def.Actor{
        -- 通常コース: 曲終了+COURSE_STAGE_MSG_DELAY で出す。
        -- 段位: BreakTimeがあるため Break明け(CurrentSongChanged=ドアが開く時)に出す。
        ChangeCourseSongInMessageCommand=function(s)
            if IsDanCourse() then return end
            s:stoptweening():sleep(COURSE_STAGE_MSG_DELAY):queuecommand('StageMsg')
        end,
        DanBreakToOutroMessageCommand=function(s)
            if not IsDanCourse() then return end
            s:stoptweening():queuecommand('StageMsg')
        end,
        StageMsgCommand=function(s)
            -- 次曲開始でステージ効果音(ScreenStageInformation と同じ音)を鳴らす。
            -- StageSound.ogg は本来 ScreenStageInformation(1曲目の曲情報画面)専用で
            -- コースの曲間では鳴らないため、ここで明示的に再生する。
            -- 段位・通常コースの双方でステージ表示と同じタイミングになるよう
            -- StageMsg 側にまとめている。
            SOUND:PlayOnce(THEME:GetPathS("ScreenStageInformation","StageSound"))
            MESSAGEMAN:Broadcast('CourseStageMsg')
        end,
    };

    -- 曲間のドア(閉じる→次の曲のジャケットを見せる→開く)
    --
    -- 段位では曲終了後にホワイトアウトして BreakTime へ入るため、ここでドアが
    -- 閉じる音(Sounds\DoorClose.ogg)が鳴るのは不自然。
    -- 音は共有ファイル ScreenStageInformation decorations\_doors.lua の
    -- CloseCommand(AnimClose の 0.32 秒後)が鳴らしているが、そのファイルは
    -- 通常のステージ表示でも使うため直接は編集しない。
    -- 代わりに「読み込んだ定義テーブルの CloseCommand を実行前にラップ」して、
    -- DAN_SUPPRESS_DOOR_CLOSE が立っている間だけ無音にする。
    DAN_SUPPRESS_DOOR_CLOSE = false
    local doorsDef = loadfile(THEME:GetPathB("ScreenStageInformation","decorations/_doors"))()
    local function PatchDoorCloseSound(node, seen)
        if type(node) ~= "table" then return end
        seen = seen or {}
        if seen[node] then return end
        seen[node] = true
        if type(node.CloseCommand) == "function" then
            local orig = node.CloseCommand
            node.CloseCommand = function(s)
                if DAN_SUPPRESS_DOOR_CLOSE then return end
                return orig(s)
            end
        end
        for _, v in pairs(node) do PatchDoorCloseSound(v, seen) end
    end
    PatchDoorCloseSound(doorsDef)

    -- IMPORTANT: 段位の BreakTime 中は**ドアを描かない**(2026-09-05)。
    -- ドアは AnimClose の 0.68 秒後にスライドインするが、段位のホワイトアウトは
    -- 曲終了の 0.8 秒後(DAN_OUTRO_HOLD)に始まる。つまり閉じたドアが
    -- **約 0.1 秒だけ素で見えてから**白に覆われる。
    -- 以前はこれが見えなかったが、それは Graphics/_doors/GoldenLeague/<リーグ>/door の
    -- 参照が壊れていて(旧名 gold_door)ドアが 1 枚も描画されていなかったためで、
    -- 2026-09-05 にその参照を直した副作用として露出した(= 元からあった作りのバグ)。
    --
    -- BreakTime の背景は不透明で、BreakEnd で 0.4 秒かけて消える。
    -- CourseTransition/default.lua の BreakEndCommand に
    -- 「閉じたドアが見え、そこから開く演出につながる」とあるとおり、
    -- ドアは **BreakTime の間は隠し、DanBreakToOutro で閉じた状態のまま出す**のが正しい。
    -- 通常コース(段位以外)は従来どおりドアを見せる。
    local DAN_HIDE_DOORS_IN_BREAK = true

    t[#t+1] = doorsDef..{
        InitCommand=function(s) s:draworder(99):visible(true) end,
        NextCourseSongMessageCommand=function(s)
            -- 段位のBreak突入時だけドア閉じ音を止める(ドアの動き自体は従来どおり)
            DAN_SUPPRESS_DOOR_CLOSE = IsDanCourse()
            s:playcommand("AnimClose")
            -- 段位は BreakTime の間だけ丸ごと隠す。AnimClose は走らせたままなので、
            -- 再表示した時点で「閉じきったドア」の状態になっている。
            if DAN_HIDE_DOORS_IN_BREAK and IsDanCourse() then s:visible(false) end
        end,
        CourseDoorOpenMessageCommand=function(s) s:playcommand("AnimOpen") end,
        -- 段位の演出フェーズ開始で「切り替え」の合図としてドア閉じ音(ドアは既に閉なので音のみ)。
        -- ここからは通常どおり鳴らしたいので抑制を解除する。
        DanBreakToOutroMessageCommand=function(s)
            DAN_SUPPRESS_DOOR_CLOSE = false
            s:visible(true)
            SOUND:PlayOnce(THEME:GetPathS("","DoorClose"))
        end,
    };

    -- ジャケットの枠が走査線状に現れる演出
    t[#t+1] = Def.ActorFrame{
        InitCommand=function(s) s:setsize(300,300):xy(_screen.cx,_screen.cy+12):draworder(100) end,
        Def.Sprite{
            Texture=THEME:GetPathG("","_doors/jacket frame"),
            InitCommand=function(s) s:diffusealpha(0) end,
            NextCourseSongMessageCommand=function(s)
                if IsDanCourse() then return end   -- 段位はBreak明けに(下のCurrentSongChanged)
                s:queuecommand("ScanReveal")
            end,
            DanBreakToOutroMessageCommand=function(s)
                if IsDanCourse() then s:queuecommand("ScanReveal") end
            end,
            ScanRevealCommand=function(s)
                s:finishtweening():zoomy(0.0129):zoomx(1.3):diffusealpha(0)
                :sleep(1.2):diffusealpha(1)
                :sleep(0.017):diffusealpha(0):zoomy(0.0645)
                :sleep(0.017):diffusealpha(1)
                :sleep(0.017):diffusealpha(0):zoomy(0.1741)
                :sleep(0.033):diffusealpha(1)
                :sleep(0.017):diffusealpha(0):zoomy(0.2806):zoomx(1.265)
                :sleep(0.017):diffusealpha(1)
                :sleep(0.017):diffusealpha(0):zoomy(0.407):zoomx(1.245)
                :sleep(0.017):diffusealpha(1)
                :sleep(0.017):diffusealpha(0):zoomy(0.527):zoomx(1.201)
                :sleep(0.017):diffusealpha(1)
                :sleep(0.017):diffusealpha(0):zoomy(0.7):zoomx(1.126)
                :sleep(0.017):diffusealpha(1)
                :sleep(0.017):diffusealpha(0):zoomy(0.790):zoomx(1.116)
                :sleep(0.017):diffusealpha(1)
                :sleep(0.017):diffusealpha(0):zoomy(0.952):zoomx(1.066)
                :sleep(0.017):diffusealpha(1)
                :sleep(0.017):diffusealpha(0)
            end,
        };
    };

    -- 曲間のステージ表示(2nd STAGE / FINAL STAGE など)。
    -- ScreenStageInformation はコース開始時にしか出ないため、2曲目以降はここで出す。
    -- アニメーションは ScreenStageInformation decorations\StageDisplay.lua と
    -- 同一の値にしてある(1曲目と見た目を揃えるため)。
    -- 表示の合図は CourseStageMsg。ステージ名アナウンスと同じ合図で動くため、
    -- 音声と表示が必ず同時になる。タイミングは COURSE_STAGE_MSG_DELAY で調整。
    -- 親フレームの zoom(0.667) は必須。ScreenStageInformation 側の StageDisplay.lua は
    -- 親フレームでこの縮小が掛かった状態で描画されており、これが無いと
    -- 1曲目や通常プレイに比べて約1.5倍の大きさで表示されてしまう。
    t[#t+1] = Def.ActorFrame{
        InitCommand=function(s) s:xy(SCREEN_CENTER_X,SCREEN_CENTER_Y):zoom(0.667):draworder(101) end,
        Def.Sprite{
            Texture=THEME:GetPathG("","_shared/message/BLUE"),
            InitCommand=function(s) s:x(0):y(10):zoom(1):diffusealpha(0) end,
            CourseStageMsgMessageCommand=function(s)
                s:finishtweening():diffusealpha(0)
                s:diffusealpha(1):zoomx(1):zoomy(1)
                s:linear(0.1):diffusealpha(1):zoomx(1.2):zoomy(1.2)
                s:linear(0.1):diffusealpha(1):zoomx(1.1):zoomy(1.1)
                s:sleep(0.3):sleep(0.1)
                s:linear(0.1):zoomx(1):zoomy(1)
                s:sleep(0.85):linear(0.04):diffusealpha(0):zoomx(0.8*1.2):zoomy(0)
                s:queuecommand("HideMsg")
            end,
            HideMsgCommand=function(s) s:visible(false):zoom(1):diffusealpha(0) end,
        };
        Def.Sprite{
            -- Texture を最初から指定しておく。未指定のまま後から Load すると、
            -- 割り当て前の状態で描画され、無関係な画像が意図しない位置・サイズで
            -- 表示されることがある(コース2曲目以降にだけ出ていた原因)。
            Texture=THEME:GetPathG("","_shared/message/1st"),
            InitCommand=function(s) s:x(0):y(5):zoom(1):diffusealpha(0):visible(false) end,
            CourseStageMsgMessageCommand=function(s)
                s:visible(true)
                s:Load(THEME:GetPathG("","_shared/message/"..CourseStageImage()))
                s:finishtweening():diffusealpha(0)
                s:diffusealpha(1):linear(0.1):diffusealpha(1)
                :zoomx(1.1):zoomy(1.2):linear(0.1)
                :zoomx(1.2):zoomy(1.1):linear(0.15)
                :zoomx(1.15):zoomy(1.1):sleep(0.3):linear(0.1)
                :zoomx(1):zoomy(1)
                :sleep(0.8):linear(0.04):diffusealpha(0.2):zoomx(1.8*2):zoomy(0)
                -- 元のアニメーションは alpha 0.2 で終わるため、そのままだと
                -- 引き伸ばされた画像がうっすら残り続ける。確実に消して非表示に戻す。
                s:sleep(0.01):diffusealpha(0):queuecommand("HideMsg")
            end,
            HideMsgCommand=function(s) s:visible(false):zoom(1):diffusealpha(0) end,
        };
        Def.Sprite{
            Texture=THEME:GetPathG("","_shared/message/1st"),
            InitCommand=function(s) s:x(0):y(0):zoom(0.9):blend(Blend.Add):diffusealpha(0):visible(false) end,
            CourseStageMsgMessageCommand=function(s)
                s:visible(true)
                s:Load(THEME:GetPathG("","_shared/message/"..CourseStageImage()))
                s:finishtweening():diffusealpha(0)
                s:diffusealpha(0.5):zoom(1.5):linear(0.1):diffusealpha(0.5)
                :zoomx(1.1):zoomy(1.2):linear(0.15)
                :zoomx(1.5):zoomy(1.8):linear(0.15)
                :zoomx(2):zoomy(2.1):diffusealpha(0)
                s:queuecommand("HideMsg")
            end,
            HideMsgCommand=function(s) s:visible(false):zoom(0.9):diffusealpha(0) end,
        };
    };

    -- 2曲目以降の「Ready」アナウンス
    t[#t+1] = Def.Actor{
        CurrentSongChangedMessageCommand=function(s)
            local curStage = GAMESTATE:GetLoadingCourseSongIndex()+1
            if curStage > 1 then
                s:stoptweening():sleep(BeginReadyDelay()):queuecommand('Play')
            end
        end,
        PlayCommand=function(s) (DDRGameplayAnnouncer and DDRGameplayAnnouncer.Speak or function(scene) SOUND:PlayAnnouncer(scene) end)('gameplay ready',true) end,
    };

    -- 「2nd STAGE」「FINAL STAGE」等のアナウンス。
    -- 起点も待ち時間もステージ表示(画像)と揃えてあるため、画像と音声が同時に出る。
    t[#t+1] = Def.Actor{
        CourseStageMsgMessageCommand=function(s)
            s:queuecommand('Play')
        end,
        PlayCommand=function(s)
            local curStage = GAMESTATE:GetLoadingCourseSongIndex()+1
            local stageName = 'stage ' .. curStage
            local course = GAMESTATE:GetCurrentCourse()
            if course and curStage == course:GetEstimatedNumStages() then
                stageName = 'stage final'
            end
            if DDRGameplayAnnouncer then DDRGameplayAnnouncer.Speak(stageName,true) else SOUND:PlayAnnouncer(stageName) end
            if DDRGameplayAnnouncer then DDRGameplayAnnouncer.PlayCourseStageCrowd() end
        end,
    };
end

-- -------------------------------------------------------------------------
-- TARGET SCORE REALTIME DIFFERENCE LAYER
-- -------------------------------------------------------------------------
for _, pn in pairs(GAMESTATE:GetEnabledPlayers()) do
    local pnStr = ToEnumShortString(pn)
    local targetX = SCREEN_CENTER_X

    local st = GAMESTATE:GetCurrentStyle():GetStepsType()
    local Center1Player = Center1Player()
    if not (st == "StepsType_Dance_Double" or st == "StepsType_Dance_Solo" or Center1Player) then
        local numPlayers = GAMESTATE:GetNumPlayersEnabled()
        local numSides = GAMESTATE:GetNumSidesJoined()
        local strPlayer = (numPlayers == 1) and "OnePlayer" or "TwoPlayers"
        local strSide = (numSides == 1) and "OneSide" or "TwoSides"
        targetX = THEME:GetMetric("ScreenGameplay", "Player" .. ToEnumShortString(pn) .. strPlayer .. strSide .. "X")
    end

    local finalX = targetX + 25

    local popts = GAMESTATE:GetPlayerState(pn):GetCurrentPlayerOptions("ModsLevel_Current")
    local isReverse = popts:Reverse() ~= 0
    local targetY = isReverse and (SCREEN_CENTER_Y + 90) or (SCREEN_CENTER_Y - 52)

    -- 縁取りは同じ文字を黒く染めた 12 枚を円周上にずらして下に敷く方式(元の実装)。
    -- rivalnum(黒縁焼き込み)+ 内側の影も試したが、こちらの方が理想に近いとの判断で戻した(2026-09-04)。
    local TARGET_DIFF_FONT = "_target_score_font"
    local TARGET_DIFF_ZOOM = 0.36
    local strokeOffsets = {
        { 0.0, -1.2}, { 0.6, -1.0}, { 1.0, -0.6}, { 1.2,  0.0},
        { 1.0,  0.6}, { 0.6,  1.0}, { 0.0,  1.2}, {-0.6,  1.0},
        {-1.0,  0.6}, {-1.2,  0.0}, {-1.0, -0.6}, {-0.6, -1.0}
    }

    local targetFrame = Def.ActorFrame {
        InitCommand = function(s)
            s:xy(finalX, targetY):visible(false):draworder(1)
        end,
        JudgmentMessageCommand = function(s, params)
            if params.Player ~= pn then return end

            local targetIdx = getenv("TargetIndex_" .. pnStr) or 0
            local targetScore = getenv("TargetScore_" .. pnStr) or 0

            if targetIdx == 0 or targetScore == 0 then
                s:visible(false)
                return
            end

            local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats(pn)
            local w1 = pss:GetTapNoteScores('TapNoteScore_W1')
            local w2 = pss:GetTapNoteScores('TapNoteScore_W2')
            local w3 = pss:GetTapNoteScores('TapNoteScore_W3')
            local w4 = pss:GetTapNoteScores('TapNoteScore_W4')
            local w5 = pss:GetTapNoteScores('TapNoteScore_W5')
            local miss = pss:GetTapNoteScores('TapNoteScore_Miss')
            local held = pss:GetHoldNoteScores('HoldNoteScore_Held')

            local current_notes = w1 + w2 + w3 + w4 + w5 + miss + held

            if current_notes <= 0 then
                s:visible(false)
                return
            end

            local steps = GAMESTATE:GetCurrentSteps(pn)
            if not steps then
                s:visible(false)
                return
            end

            local radar = steps:GetRadarValues(pn)
            local total_notes = math.max(1, radar:GetValue('RadarCategory_TapsAndHolds') + radar:GetValue('RadarCategory_Holds') + radar:GetValue('RadarCategory_Rolls'))

            local current_raw = ((w1 + w2 + w3 * 0.6 + w4 * 0.2 + held) * 100000 / total_notes) - (w2 + w3 + w4)
            local current_score_100k = math.max(0, math.floor(current_raw + 0.5) * 10)

            local pacing_raw = (targetScore / 10 / total_notes) * current_notes
            local target_pacing_score = math.floor(pacing_raw + 0.5) * 10

            local score_diff = current_score_100k - target_pacing_score

            local textStr = ""
            local mainColor = color("#FFFFFF")

            if score_diff > 0 then
                textStr = "+" .. score_diff
                mainColor = color("#AAA3E9")
            elseif score_diff < 0 then
                textStr = tostring(score_diff)
                mainColor = color("#FC5558")
            else
                textStr = "±0"
                mainColor = color("#FFFFFF")
            end

            s:visible(true)
            s:playcommand("SetDiffText", { Text = textStr, Color = mainColor })
        end
    }

    for _, off in ipairs(strokeOffsets) do
        targetFrame[#targetFrame+1] = Def.BitmapText {
            Font = TARGET_DIFF_FONT,
            InitCommand = function(s)
                s:xy(off[1], off[2]):zoom(TARGET_DIFF_ZOOM):diffuse(color("0,0,0,1"))
            end,
            SetDiffTextMessageCommand = function(s, p)
                s:settext(p.Text):diffuse(color("0,0,0,1"))
            end
        }
    end

    targetFrame[#targetFrame+1] = Def.BitmapText {
        Font = TARGET_DIFF_FONT,
        InitCommand = function(s)
            s:xy(0, 0):zoom(TARGET_DIFF_ZOOM)
        end,
        SetDiffTextMessageCommand = function(s, p)
            s:settext(p.Text):diffuse(p.Color)
        end
    }

    t[#t+1] = targetFrame
end

return t
