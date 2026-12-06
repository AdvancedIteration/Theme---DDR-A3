local pn = ...

-- =============================================================
-- クリアランプ(コース/段位のカードに出す)
--
-- 光り方は選曲画面と同一。
-- Graphics\MusicWheelItem Song NormalPart\grade.lua の
-- diffuseshift + effectperiod 0.09 秒(約 11Hz の高速明滅)をそのまま使う。
--
-- IMPORTANT: 加算合成 + diffuseramp は使わない。
-- 一度そちらで実装したが、周期 0.7 秒では「ゆっくり点灯」に見えて
-- 曲側とまるで違う見た目になった(実機で却下)。ストロボ感は
-- **周期の速さ**が作っている。
--
-- 調整値はすべてここ。本文には数値を散らさない。
-- =============================================================

-- ---- ストロボ発光(フルコンボ系のみ)------------------------
-- IMPORTANT: **選曲画面に合わせた値**(2026-09-05。ユーザー判断)。
-- 以前は Legacy / Another 由来の 0.1 / 0.75 だったが、コースカードは
-- 曲カードより大きく、実機でストロボが弱く見えたため
--   Graphics\MusicWheelItem Song NormalPart\grade.lua
-- と同じ 0.09 秒周期・暗側 0.6(MFC だけ 0.7)に揃えた。
-- Legacy / Another の値に戻さないこと。
local STROBE_PERIOD    = 0.09  -- 明滅の周期(秒)。小さいほど速い
local STROBE_ALPHA     = 0.6   -- 暗側のアルファ。小さいほど振れ幅が大きい = 強く光る
local STROBE_ALPHA_MFC = 0.7   -- MFC だけ選曲画面側も 0.7(わずかに穏やか)

-- IMPORTANT: **光るのはフルコンボ系(MFC / PFC / GreatFC / GoodFC)だけ。**
-- 通常クリア(LifeBar / Risky)と Failed は光らせない。
-- Legacy / Another とも effectcolor1 と effectcolor2 が同色で、定義上
-- まったく変化しない = 意図的に「画像が出ているだけ」にしてある。
-- 一度 LifeBar も光らせてみたが、本家にその演出は無いと確認され撤回した。
local STROBE_ON_CLEAR  = false  -- LifeBar / Risky を光らせるか
local STROBE_ON_FAILED = false  -- Failed を光らせるか

-- ---- 発光ハロー(既定 OFF・未検証)---------------------------
-- 本体の上に同じ絵を加算合成で重ねて発光量を増す仕組み。
-- Legacy / Another には無い演出なので既定は OFF。
-- コースカードは曲カードより大きいので、フルコンボ系のストロボが
-- 実機で弱く見えるようなら true にして試す。
-- **コースをフルコンボしないと確認できないため未検証のまま残してある。**
--
-- IMPORTANT: 有効にする場合も **横方向には絶対に拡大しないこと
-- (GLOW_ZOOM_X = 1.00)。** ランプ画像(lamp\ClearedMark *.png)は
-- 「横長の透明画像の左右の端に細い縦バーが 2 本」という作りで、
-- カードの左右の縁に重なるように置いてある。中心を基準に横へ拡大すると
-- **2 本のバーが左右に離れていくだけ**で、本体から外れた位置が光る
-- (実機で却下)。広げてよいのは縦方向だけ。明るさは alpha で稼ぐ。
local GLOW_ENABLE    = false -- 既定 OFF。Legacy / Another に無い演出のため
local GLOW_ZOOM_X    = 1.00  -- 触らない(上記の理由)
local GLOW_ZOOM_Y    = 1.15  -- 縦の発光範囲。バーが上下に伸びる
local GLOW_ALPHA_MIN = 0.30  -- 加算層の暗側
local GLOW_ALPHA_MAX = 1.00  -- 〃 明側。上げるほど白飛びする

-- ---- 未プレイの消灯ランプ ------------------------------------
-- 記録が 1 件も無いコースに出す暗いランプ。光らせない(消灯なので)。
-- 画像は他のランプと同じ 632x172。命名も揃えて "ClearedMark Unplayed.png"。
local SHOW_UNPLAYED   = true       -- false にすると従来どおり何も出さない
local UNPLAYED_LAMP   = "Unplayed"

local LAMP_DIR = "MusicWheelItem Course NormalPart/lamp/ClearedMark"

-- 共通のゴースト層(Graphics/MusicWheelItem/WideLamp.lua)
local WideLamp = nil
do
	local chunk = loadfile(THEME:GetPathG("","MusicWheelItem/WideLamp.lua"))
	local ok, m = pcall(function() return chunk and chunk() end)
	if ok and type(m) == "table" then WideLamp = m end
end

-- =============================================================

-- 高得点からランプの種類を決める。戻り値は ランプ名, 暗側アルファ(nil=光らせない)。
-- 出さないときは nil。

-- このカードのコースの、選択中の難易度の Trail(2026-10-04)。
-- 以前は全カードが GAMESTATE の CurrentTrail(= カーソルのコースの Trail)を使っていたので、
-- カテゴリの上で難易度を変えてもカードのランプが追従しなかった。
-- 難易度はコース画面が覚えている COURSE_PREF_DIFF を優先し、無ければ CurrentTrail の難易度。
-- そのコースに無い難易度なら、下で最も高いもの(無ければ上)。
local TRAIL_ORDER = { "Difficulty_Beginner", "Difficulty_Easy", "Difficulty_Medium", "Difficulty_Hard", "Difficulty_Challenge" }
local function CardTrail(course)
	if type(CourseCardTrail) == "function" then return CourseCardTrail(course, pn) end
	local cur = GAMESTATE:GetCurrentTrail(pn)
	if not course then return cur end
	local want = COURSE_PREF_DIFF and COURSE_PREF_DIFF[pn]
	if want == nil and cur then want = tostring(cur:GetDifficulty()) end
	if want == nil then return cur end
	local st
	pcall(function() st = GAMESTATE:GetCurrentStyle():GetStepsType() end)
	local byDiff = {}
	pcall(function()
		for _, tr in ipairs((type(CourseAllTrails) == "function" and CourseAllTrails(course) or {})) do
			if st == nil or tr:GetStepsType() == st then byDiff[tostring(tr:GetDifficulty())] = tr end
		end
	end)
	if byDiff[want] then return byDiff[want] end
	local idx
	for i, d in ipairs(TRAIL_ORDER) do if d == want then idx = i break end end
	if idx then
		for i = idx - 1, 1, -1 do if byDiff[TRAIL_ORDER[i]] then return byDiff[TRAIL_ORDER[i]] end end
		for i = idx + 1, #TRAIL_ORDER do if byDiff[TRAIL_ORDER[i]] then return byDiff[TRAIL_ORDER[i]] end end
	end
	return cur
end

local function DecideLamp(course, trail)
	if not (course and trail) then return nil end

	local profile
	if PROFILEMAN:IsPersistentProfile(pn) then
		profile = PROFILEMAN:GetProfile(pn)
	else
		profile = PROFILEMAN:GetMachineProfile()
	end
	if not profile then return nil end

	-- IMPORTANT: 以前ここは assert(scorelist) / assert(scores) だった。
	-- nil のときハードエラーでコマンドごと中断するため、原因の切り分けを
	-- 妨げていた。どちらも「出さない」に倒す。
	-- 記録が 1 件も無ければ「未プレイ」。SHOW_UNPLAYED が false なら従来どおり出さない。
	local unplayed = SHOW_UNPLAYED and UNPLAYED_LAMP or nil

	local scorelist = profile:GetHighScoreList(course, trail)
	if not scorelist then return unplayed end

	local scores = scorelist:GetHighScores()
	if not (scores and scores[1]) then return unplayed end

	local top = scores[1]
	-- IMPORTANT: NG(HoldNoteScore_LetGo / MissedHold)もミス扱い。
	-- 本家は N.G. でコンボが切れ、フルコンボ判定からも外れる(→ docs/score.md)。
	-- Song NormalPart/grade.lua は元からこの数え方だった。
	local misses = top:GetTapNoteScore("TapNoteScore_Miss")
				 + top:GetTapNoteScore("TapNoteScore_CheckpointMiss")
				 + top:GetTapNoteScore("TapNoteScore_HitMine")
				 + top:GetTapNoteScore("TapNoteScore_W5")
				 + top:GetHoldNoteScore("HoldNoteScore_LetGo")
				 + top:GetHoldNoteScore("HoldNoteScore_MissedHold")
	local goods     = top:GetTapNoteScore("TapNoteScore_W4")
	local greats    = top:GetTapNoteScore("TapNoteScore_W3")
	local perfects  = top:GetTapNoteScore("TapNoteScore_W2")
	local marvelous = top:GetTapNoteScore("TapNoteScore_W1")

	-- 2026-10-01: アシストクリア(CUT / JUMP OFF / FREEZE OFF。紫点滅)。FC でもアシスト、落ちた記録は未達成
	do
		local mods = string.lower(tostring(top:GetModifiers() or ""))
		if top:GetGrade() ~= 'Grade_Failed' and (string.find(mods, "little", 1, true)
			or string.find(mods, "nojumps", 1, true) or string.find(mods, "noholds", 1, true) or string.find(mods, "dizzyholds", 1, true)) and ((type(AssistFCPenalty) ~= "function") or AssistFCPenalty(top, trail) == 1) then
			return "Assist", STROBE_ALPHA
		end
	end
	if misses == 0 and top:GetScore() > 0 and (marvelous + perfects) > 0 then
		if (greats + perfects) == 0 then return "MFC",     STROBE_ALPHA_MFC end
		if greats == 0             then return "PFC",     STROBE_ALPHA end
		if goods == 0              then return "GreatFC", STROBE_ALPHA end
		return "GoodFC", STROBE_ALPHA
	end

	if top:GetGrade() ~= 'Grade_Failed' then
		local usedBattery = string.find(top:GetModifiers(), "Lives")
		return (usedBattery and "Risky" or "LifeBar"),
			(STROBE_ON_CLEAR and STROBE_ALPHA or nil)
	end
	return "Failed", (STROBE_ON_FAILED and STROBE_ALPHA or nil)
end

-- スプライト参照はこの関数の中に閉じる。ファイル外側の local に置くと、
-- 定義が使い回されたとき P1/P2 で参照が入れ替わる(lifeframe と同じ理由)。
local function LampFrame()
	local spr, glow
	local glowLamp
	local cur_course
    local known,lastCourse,lastStyle,lastWant

	-- IMPORTANT: 画面を抜ける瞬間(コース決定 → 次画面)に CurrentTrailP*Changed が
	-- 飛び、破棄途中の行に対して Refresh が走ることがある。そのとき spr は
	-- "stale Actor referenced" になる(実機ログで 20 回連続を確認)。
	-- 壊れた参照を触ったら参照を捨て、以後は何もしない。OffCommand でも先に捨てる。
	local function RefreshUnsafe()
		if not spr then return end
        local style=GAMESTATE:GetCurrentStyle()
        local st=style and style:GetStepsType()
        local want=COURSE_PREF_DIFF and COURSE_PREF_DIFF[pn]
        if want==nil then
            local tr=GAMESTATE:GetCurrentTrail(pn)
            if tr then want=type(CourseTrailDisplayDifficulty)=="function" and CourseTrailDisplayDifficulty(tr) or tostring(tr:GetDifficulty()) end
        end
        if want==nil then want=GAMESTATE:GetPreferredDifficulty(pn) end
        if known and lastCourse==cur_course and lastStyle==st and lastWant==want then return end

		local lamp, dimAlpha = DecideLamp(cur_course, CardTrail(cur_course))
        known=true;lastCourse,lastStyle,lastWant=cur_course,st,want
		if not lamp then
			spr:visible(false)
			if glow then glow.ghostPulse = false glow:visible(false) end
			glowLamp = nil
			return
		end

		local path = THEME:GetPathG(LAMP_DIR, lamp)

		-- 2026-10-21: 曲カードと同じFC4種の12Hz／光量80%。本体RGBは最低35%。
		-- 白い芯は元素材、周囲のみ各色の焼き込み光彩。横位置は動かさない。
        if spr.loadedCourseLampPath~=path then spr:Load(path);spr.loadedCourseLampPath=path end
        spr:visible(true):stopeffect():diffuse(color("1,1,1,1"))
		if WideLamp and WideLamp.ApplyBodyFade then WideLamp.ApplyBodyFade(spr, lamp) end

		if glow then
			if WideLamp and WideLamp.IsAnimatedLamp(lamp) then
				if glowLamp ~= lamp then   -- 同じランプなら動きを続ける
					glowLamp = lamp
					glow:Load(path):stopeffect()
					WideLamp.SetGhost(glow, lamp, 1, 1, false, spr, "course")
				end
			else
				glowLamp = nil
				glow.ghostPulse = false glow:visible(false)
			end
		end
	end

	local function Refresh()
		local ok, err = pcall(RefreshUnsafe)
		if not ok then
			spr, glow, glowLamp = nil, nil, nil
			if type(err) == "string" and not err:find("stale Actor") then
				Trace("[CourseLamp] Refresh 失敗: " .. err)
			end
		end
	end

	-- 2人プレイ時は左右で分割表示する。
	local function MakeSprite(setRef, additive)
		return Def.Sprite{
			InitCommand = function(self)
				setRef(self)
				self:visible(false)
				if additive then self:blend('BlendMode_Add') end
				if #(GAMESTATE:GetHumanPlayers()) == 2 then
					if pn == PLAYER_1 then
						self:cropright(0.5)
					elseif pn == PLAYER_2 then
						self:cropleft(0.5)
					end
				end
			end,
		}
	end

	return Def.ActorFrame{
		-- Set は _CourseWheel.lua の Redraw から { Course = ... } 付きで届く。
		-- IMPORTANT: 引数なしの Set も別経路から飛んでくる(実機ログで確認。
		-- params が 4〜8 個のものが混ざる)。そのまま受けると担当コースを
		-- nil で潰してしまうので、Course を持たない Set は無視する。
		SetCommand = function(self, param)
			if param == nil or param.Course == nil then return end
			cur_course = param.Course
            known=false
			-- IMPORTANT: queuecommand ではなく直接呼ぶ。queuecommand は
			-- 先行するトゥイーンキューの後ろに並ぶため、**画面に入った 1 回しか
			-- 発火しなかった**(実機ログで確定)。その結果ランプが最初に
			-- 評価された物理的な行に貼り付き、中身だけ入れ替わっていた。
			Refresh()
		end,

		-- 難易度を変えたら引き直す。記録は難易度ごとに別なので、これが無いと
		-- diff フェーズで HARD にしてもランプが追従しない。
		-- 送っているのは _CourseWheel.lua の ApplyDiffTrail()。
		CurrentTrailP1ChangedMessageCommand = function() if pn == PLAYER_1 then Refresh() end end,
		CurrentTrailP2ChangedMessageCommand = function() if pn == PLAYER_2 then Refresh() end end,
		-- カテゴリの上で難易度を変えたとき(_CourseWheel.lua)
		CourseCategoryDiffChangedMessageCommand = function(_, p) if p and p.Player == pn then Refresh() end end,
		-- 画面を抜けたら以後のメッセージで触らない。
		OffCommand = function() spr, glow, glowLamp = nil, nil, nil end,

		-- 本体 → ハローの順。後に足したものが上に描かれる。
		MakeSprite(function(s) spr = s end, false),
		(WideLamp and WideLamp.GhostHolder) and WideLamp.GhostHolder(MakeSprite(function(s) glow = s end, true) .. { Name = "Glow" }, "Glow", pn) or Def.Actor{},
	}
end

return LampFrame()
