-- =============================================================
-- ショックアローを「行」で扱う見張り(2026-09-08)
--
-- やること 3 つ:
--   1. 曲の頭で Player:GetNoteData() を読み、**3 個以上の mine が同時にある拍**を
--      ショックアロー 1 行として数える(Scripts/07 ShockArrow.lua)
--   2. 踏んだら **コンボを切る**(本家: 全部踏で MAX COMBO 50)
--   3. 全4列/DP片側4列/全8列を避けて通過したら **コンボを 1 増やす**(全8列も1。ほかの配置は加算なし)
--
-- スコアの分母(総ノーツ数)の補正は Scripts/05 Score.lua と
-- Other/_StatsEngine Modules.lua が Scripts/07 ShockArrow.lua を読んで行う。
--
-- IMPORTANT: **`SHOCK_FIX_ENABLE = false`(Scripts/07 ShockArrow.lua)で丸ごと止まる。**
-- IMPORTANT: **`SetUpdateFunction` は ActorFrame のメソッド。** Def.Actor に付けると黙って動かない。
-- IMPORTANT: **`Player:GetPlayerTimingData()` は呼ばない**(戻り値のメソッドでゲームごと落ちる)。
--            拍は GAMESTATE の SongPosition から取る。→ docs/full-combo.md
-- IMPORTANT: `Scripts/` は再起動しないと反映されない。古いままでも落ちないよう、
--            公開関数はすべて `type(...) == "function"` で確認してから呼ぶ。
-- =============================================================

local SHOCK_RETRY_SECONDS = 5.0   -- Player から譜面が取れるまで待つ上限
local SHOCK_RETRY_INTERVAL = 0.1

-- ▼ プレー中の O.K./N.G. 表示の調整値 --------------------------------
-- 本家はショックアローにも O.K.(避けた) / N.G.(踏んだ) を出す(2026-09-08 ユーザー確認)。
-- 画像とアニメーションはフリーズ用と同じものを使う
-- (`Graphics/HoldJudgment label 1x2` と metrics.ini [HoldJudgment] の 2 行)。
-- IMPORTANT: エンジンの HoldJudgment は**ホールドノートにしか出ない**ので、
--            ショック用はここで自前に出す。
local SHOCK_LABEL_ENABLE  = true
local SHOCK_LABEL_DRAWORDER = 99   -- ドア(99)や message(99) と同じ層。隠れるなら上げる
-- IMPORTANT: **ここを下げて「判定表示優先度 = Arrow」に追従させる案は 2026-09-09 に実機で失敗した。**
--   -100 にしたら矢印の奥へ行くのではなく**他の decorations に隠れてラベルが消えた**。
--   = **decorations 層そのものが Player より上**なので、この中で幾ら下げても矢印の奥には行かない。
--   追従させるならラベルを **Player より下の層(background)へ移す**しかない。→ docs/score.md
--   **同じことを試さないこと。**
-- IMPORTANT: **位置 / 大きさ / コマ番号は BGAnimations/_ShockLabel.lua へ移した**
-- (2026-09-09)。2 つの層で同じ絵を出すので**定義は 1 か所だけ**にしてある。
-- 直前の通常判定を消して**入れ替える**(本家は重ならない)。false で従来どおり重ねる。
local SHOCK_LABEL_REPLACE_JUDGMENT = true
-- 2026-09-23: **ラベルを判定表示アクター(Graphics/Player judgment/default.lua)の中に描く。**
--   判定表示はエンジンが TapJudgmentsUnderField に従って矢印の前 / 後に描くので、
--   判定表示優先度にそのまま追従する(exe の Player::DrawPrimitives で確認)。
--   上の「decorations 層は Player より上」は推論で、誤りの可能性が高い。
--   → docs/hold-shock-investigation-opus.md 末尾「両モデル比較の結論」
--   **false で従来(decorations の _ShockLabel.lua 1 枚)に戻る**(切り分けの第一手)。
local SHOCK_LABEL_IN_JUDGMENT = true
-- O.K. を出すタイミング。行の拍からこの拍数だけ過ぎたら「避けた」と確定して表示する。
-- 小さいほど通常判定に近づくが、**0 にすると同じフレームで踏んだ判定が間に合わず、
-- O.K. を出した直後に N.G. も出る**恐れがある。1〜2 フレームぶんを見込んだ値。
local SHOCK_LABEL_LEAD = 0.05

-- ▼ 感電演出を全レーンに出す(2026-09-09 ユーザー要望) ----------------
-- 本家は 1 か所踏むと全パネル(SINGLE 4 / DOUBLE 8)に感電演出が出る。
-- IMPORTANT: **NoteSkin の不具合でもテーマの不具合でもない。**
--   今出ているのは NoteSkin の `<方向> HitMine Explosion`(SCH-* が各自持っている)で、
--   **エンジンは踏んだ mine の列にしか出さない**。DDR のショックアローは全パネルに
--   mine が並んだ 1 行だが、OutFox は mine を 1 個ずつ独立に判定するため、
--   踏んでいない列は「避けた」扱いのまま光らない。→ docs/score.md
-- そこで**同じアクターをテーマ側で列ぶん用意し、行を踏んだ瞬間に一斉に鳴らす**。
-- 作り方は NoteSkin の `Fallback Explosion.lua:89` と同一。
local SHOCK_SPARK_ENABLE  = true
local SHOCK_SPARK_SPACING = 64      -- 列の間隔。_fallback [ArrowEffects] ArrowSpacing と同値
local SHOCK_SPARK_DX      = 0       -- 全体の横ずらし(実機で追い込む)
local SHOCK_SPARK_DY      = 0       -- 全体の縦ずらし
-- 消え方(2026-11-06 ユーザー指定): ステップゾーン側から遠い端へ消えていく。全体で 0.3 秒以内。
-- 以前は NoteSkin の HitMineCommand(0.3 秒保って 0.3 秒で全体が同時に薄くなる)をそのまま使っていた。
-- 通常は上から下、リバースは下から上へ消す。false でNoteSkinの消え方。
-- IMPORTANT: 踏んだ列にエンジンが出す感電(NoteField の中)は NoteSkin の metrics が決める。
--   Appearance/NoteSkins/dance/SCH-*/metrics.ini のFallback Explosion.luaも同じ秒数・方向にしてある。
local SHOCK_SPARK_WIPE      = true
local SHOCK_SPARK_WIPE_HOLD = 0.05   -- 下まで出したまま保つ秒数
local SHOCK_SPARK_WIPE_SEC  = 0.3    -- 遠い端へ消し切るまでの秒数
local SHOCK_SPARK_WIPE_EDGE = 0.1    -- 消えていく境目のぼかし(画像の高さに対する割合)
-- ---------------------------------------------------------------------

-- IMPORTANT: ノートフィールドの中心 x は **Scripts/07 ShockArrow.lua の ShockFieldX(pn)**
-- へ移した(2026-09-09)。ラベルを別の層へ分けたので **2 か所に写すと食い違う**ため。
-- 感電演出(下)と _ShockLabel.lua の両方がその 1 つを使う。
-- そのプレイヤーのノートスキン名。`NOTESKIN:LoadActorForNoteSkin` に渡すために使う。
-- IMPORTANT: **`NOTESKIN:LoadActor`(名前を渡さない形)は「現在のノートスキン」に依存し、
--   この画面の decorations を組み立てる時点では設定されていないことがある。**
--   2026-09-09 に実機で **4 列とも nil** になり感電演出が全く出なくなった
--   (それ以前の「9 回中 1 回」の取りこぼしも同じ原因と見てよい)。
--   **名前を明示する LoadActorForNoteSkin なら状態に依存しない**
--   (CyberiaStyle LAST APPROACH に使用実績あり)。
local function NoteSkinNameFor(pn)
	local name
	pcall(function()
		name = GAMESTATE:GetPlayerState(pn):GetPlayerOptions("ModsLevel_Preferred"):NoteSkin()
	end)
	if type(name) ~= "string" or name == "" then return nil end
	return name
end

-- 列ごとの感電演出。NoteSkin の HitMine Explosion をそのまま列ぶん並べる。
-- IMPORTANT: **位置は親の ActorFrame で持ち、NoteSkin のアクター自身には触らない。**
-- InitCommand を上書きすると NoteSkin の `MineInitCommand`(加算合成・初期 alpha)が
-- 効かなくなり、出っぱなしになる。
local function SparkFrameFor(pn)
    local selectedSkin = NoteSkinNameFor(pn)
    if SHOCK_SPARK_ENABLE and selectedSkin and selectedSkin:lower():match("^sch%-") and not selectedSkin:lower():find("smnote", 1, true) then
        return loadfile(THEME:GetCurrentThemeDirectory() .. "BGAnimations/ScreenGameplay decorations/ShockArrow/TwoPattern.lua")(pn, selectedSkin)
    end
	local frame = Def.ActorFrame{ Name = "ShockSpark" .. ToEnumShortString(pn) }
	if not SHOCK_SPARK_ENABLE then return frame end
	local skin = NoteSkinNameFor(pn)
	local ok, err = pcall(function()
		local style = GAMESTATE:GetCurrentStyle()
		local n     = style:ColumnsPerPlayer()
		local cx    = ShockFieldX(pn)
		local baseY = _screen.cy + (IsReverse(pn) and THEME:GetMetric("Player", "ReceptorArrowsYReverse")
		                                          or  THEME:GetMetric("Player", "ReceptorArrowsYStandard"))
		-- IMPORTANT: メトリックも **名前を明示する形(GetMetricAForNoteSkin)を先に使う**(2026-09-10)。
		-- `GetMetricA` は「現在のノートスキン」依存で、**起動直後の 1 曲目**は decorations を
		-- 組む時点でまだ設定されておらず nil になった。すると `MineInitCommand`
		-- (初期 alpha 0)が当たらず、**4 列とも感電演出が出っぱなし**になる
		-- (ショックの有無に関わらず 1 曲目だけ。2026-09-10 ユーザー報告)。
		-- さらに保険として、どちらも取れなくても必ず alpha 0 から始める。
		local mineInit, mineHit
		if skin ~= nil then
			pcall(function() mineInit = NOTESKIN:GetMetricAForNoteSkin("GhostArrowBright", "MineInitCommand", skin) end)
			pcall(function() mineHit  = NOTESKIN:GetMetricAForNoteSkin("GhostArrowBright", "HitMineCommand",  skin) end)
		end
		if type(mineInit) ~= "function" then
			pcall(function() mineInit = NOTESKIN:GetMetricA("GhostArrowBright", "MineInitCommand") end)
		end
		if type(mineHit) ~= "function" then
			pcall(function() mineHit  = NOTESKIN:GetMetricA("GhostArrowBright", "HitMineCommand") end)
		end
		if type(mineInit) ~= "function" or type(mineHit) ~= "function" then
			Trace(string.format("[ShockSpark] pn=%s skin=%s MineInitCommand=%s HitMineCommand=%s(取れない側は既定で補う)",
				tostring(pn), tostring(skin), type(mineInit), type(mineHit)))
		end
		local skinInit = mineInit
		mineInit = function(s)
			if type(skinInit) == "function" then pcall(skinInit, s) end
			s:diffusealpha(0)   -- 何があっても最初は見えない
		end
		if type(mineHit) ~= "function" then
			mineHit = function(s) s:finishtweening():diffusealpha(1):sleep(0.3):linear(0.3):diffusealpha(0) end
		end
		if SHOCK_SPARK_WIPE then
			local rev = IsReverse(pn)
			mineHit = function(s)
				s:finishtweening():diffusealpha(1):cropbottom(0):croptop(0):fadebottom(0):fadetop(0)
				if rev then
					s:fadebottom(SHOCK_SPARK_WIPE_EDGE):sleep(SHOCK_SPARK_WIPE_HOLD):linear(SHOCK_SPARK_WIPE_SEC):cropbottom(1)
				else
					s:fadetop(SHOCK_SPARK_WIPE_EDGE):sleep(SHOCK_SPARK_WIPE_HOLD):linear(SHOCK_SPARK_WIPE_SEC):croptop(1)
				end
				s:sleep(0.001):diffusealpha(0):cropbottom(0):croptop(0):fadebottom(0):fadetop(0)
			end
		end
		for i = 1, n do
			local info   = style:GetColumnInfo(pn, i)
			local button = (type(info) == "table" and info.Name) or "Down"
			-- XOffset があればそれを使う。無ければ等間隔で並べる。
			local xoff = (type(info) == "table" and tonumber(info.XOffset))
			           or ((i - (n + 1) / 2) * SHOCK_SPARK_SPACING)
			local px, py = cx + xoff + SHOCK_SPARK_DX, baseY + SHOCK_SPARK_DY
			-- IMPORTANT: **戻り値は必ず `type(def) == "table"` で確かめ、列ごとに独立させる。**
			-- `nil .. {}` は `attempt to concatenate a nil value` になり、
			-- **列を 1 つ落とすだけでその回の演出が丸ごと消える**(2026-09-09 に踏んだ)。
			-- **名前を明示する方を先に試す**(現在のノートスキン状態に依存しない)。
			-- 取れなければ従来の LoadActor に落とす。
			local def
			if skin ~= nil then
				pcall(function() def = NOTESKIN:LoadActorForNoteSkin(button, "HitMine Explosion", skin) end)
			end
			if type(def) ~= "table" then
				pcall(function() def = NOTESKIN:LoadActor(button, "HitMine Explosion") end)
			end
			if type(def) ~= "table" then
				Trace(string.format("[ShockSpark] col=%d (%s) の NoteSkin アクターが取れません(skin=%s。この列だけ飛ばします)",
					i, tostring(button), tostring(skin)))
			else
				frame[#frame + 1] = Def.ActorFrame{
					InitCommand = function(s) s:xy(px, py) end,
					def .. {
						InitCommand    = mineInit,
						HitMineCommand = mineHit,
					},
				}
			end
		end
	end)
	if not ok then
		Trace("[ShockSpark] 組み立てで例外(演出は出しません): " .. tostring(err))
		return Def.ActorFrame{ Name = "ShockSpark" .. ToEnumShortString(pn) }
	end
	return frame
end

-- 全レーンに感電演出を出す
local function FireSpark(self, pn)
	if not SHOCK_SPARK_ENABLE then return end
	-- 落ちて譜面を隠した人には出さない(FailHide。2026-09-27)
	if type(FAIL_HIDDEN) == "table" and FAIL_HIDDEN[pn] then return end
	local f = self:GetChild("ShockSpark" .. ToEnumShortString(pn))
	if f == nil then return end
	local ok, err = pcall(function() f:playcommand("HitMine") end)
	if not ok then Trace("[ShockSpark] 発火で例外: " .. tostring(err)) end
end

-- IMPORTANT: **`Scripts/` に新しい関数を足したら、ここにも足すこと。**
-- `Scripts/` は再起動しないと反映されないので、古いままだと nil 呼び出しで
-- ハンドラが途中で死ぬ(2026-09-08 に `ShockRowAtBeat` で踏んだ。
-- N.G. だけ動いて O.K. が出ない、という切り分けにくい症状になった)。
-- ここで全部まとめて確認し、1 つでも欠けていたら**何もしない**に落とす。
local REQUIRED = {
	"ShockScanFromNoteData", "ShockAdvance", "ShockReset", "ShockScanned",
	"ShockRowTotal", "ShockRowsHit", "ShockRowsAvoided", "ShockRowsAvoidedFinal",
	"ShockMarkHitAtBeat", "ShockRowAtBeat", "ShockRowIsHit",
	"ShockFieldX", "ShockMarkHitFromJudgment", "ShockComboRowsAvoided",
}
local readyWarned = false
local function Ready()
	if SHOCK_FIX_ENABLE ~= true then return false end
	for _, name in ipairs(REQUIRED) do
		if type(_G[name]) ~= "function" then
			if not readyWarned then
				readyWarned = true
				Trace("[Shock] Scripts/07 ShockArrow.lua が古いか読めていません(" .. name
					.. " が無い)。**再起動が要ります。** 今回は何もしません")
			end
			return false
		end
	end
	return true
end

local function PlayerActor(pn)
	local screen = SCREENMAN:GetTopScreen()
	if not screen then return nil end
	return screen:GetChild("Player" .. ToEnumShortString(pn))
end

local function ChartNotesFor(pn)
    local steps, song = GAMESTATE:GetCurrentSteps(pn), GAMESTATE:GetCurrentSong()
    if steps and type(steps.GetNoteData) == "function" then
        local ok, notes = pcall(function() return steps:GetNoteData() end)
        if ok and type(notes)=="table" then return notes end
    end
    if song and steps and type(song.GetNoteData)=="function" then
        for index, candidate in ipairs(song:GetAllSteps()) do
            if candidate == steps then
                local ok, notes = pcall(function() return song:GetNoteData(index) end)
                if ok and type(notes)=="table" then return notes end
            end
        end
    end
    if type(DDRCompatReadNoteData)=="function" then return DDRCompatReadNoteData(steps,song) end
end

-- Permanent visual retirement of the contacted shock row; note data/scoring stay intact.
local hiddenShockRows = {}
local function RetireShockRow(pn, row)
    if type(row) ~= "number" or row < 0 then return end
    local player=PlayerActor(pn)
    local field=player and player:GetChild("NoteField")
    if not field or type(field.add_hidden_regions) ~= "function" then return end
    if hiddenShockRows[pn] == nil or hiddenShockRows[pn].field ~= field then
        hiddenShockRows[pn]={field=field,rows={}}
    end
    local cache=hiddenShockRows[pn]
    if cache.rows[row] then return end
    local beat=row/48
    field:add_hidden_regions({{beat-0.00001,beat+0.00001}})
    cache.rows[row]=true
end

local function SongBeatOf(pn)
	return GAMESTATE:GetPlayerState(pn):GetSongPosition():GetSongBeat()
end
local function CurBeat(pn)
	local ok, b = pcall(SongBeatOf, pn)   -- 毎フレーム呼ばれるので関数を作らない
	if ok and type(b) == "number" then return b end
	return nil
end

local warnedSet = false
local function SetCombo(pn, value)
	local player = PlayerActor(pn)
	if player == nil then return end
	local fn = player.SetCombo
	if type(fn) ~= "function" then
		if not warnedSet then
			warnedSet = true
			Trace("[Shock] Player:SetCombo が見つかりません(コンボ操作は行われません)")
		end
		return
	end
	-- 引数の本数が環境で違う可能性があるので 1 → 2 の順に試す(DDRCombo と同じ作法)
	local ok = pcall(function() fn(player, value) end)
	if not ok then pcall(function() fn(player, value, 0) end) end
end

local function CurrentCombo(pn)
	local ok, v = pcall(function()
		return STATSMAN:GetCurStageStats():GetPlayerStageStats(pn):GetCurrentCombo()
	end)
	if ok and type(v) == "number" then return v end
	return nil
end

-- O.K./N.G. のラベルを 1 枚出す
local labelWarned = false
local hideWarned = false

-- 直前の通常判定を消す(本家は O.K./N.G. と通常判定が重ならず入れ替わる)
local function HideJudgment(self, pn)
	if not SHOCK_LABEL_REPLACE_JUDGMENT then return end
	local p = PlayerActor(pn)
	if p == nil then return end
	local ok, err = pcall(function()
		local j = p:GetChild("Judgment")
		if j then j:finishtweening():diffusealpha(0) end
	end)
	if not ok and not hideWarned then
		hideWarned = true
		Trace("[Shock] 直前の判定を消せませんでした(重なって見えます): " .. tostring(err))
	end
end

-- こちらのラベルを消す。**後から出た通常判定に枠を明け渡すため**。
-- 本家は通常判定と O.K./N.G. が同じ枠で入れ替わる(2026-09-08 ユーザー確認)。
-- 「出す瞬間に相手を消す」だけでは、ラベルが出たあとに来た判定と重なる。
local function HideLabel(self, pn, why)
	MESSAGEMAN:Broadcast("ShockLabelHide", { pn = pn })
end

-- O.K./N.G. のラベルを 1 枚出す。**位置も大きさも動きも通常判定に合わせる**
-- (metrics [Judgment] の JudgmentW2Command と同じ形)。
local function ShowLabel(self, pn, isHit)
	if not SHOCK_LABEL_ENABLE then return end
	-- 実際に描くのは BGAnimations/_ShockLabel.lua(decorations と background の 2 層)。
	-- 判定表示優先度に応じて**どちらか一方だけ**が反応する。
	if SHOCK_LABEL_IN_JUDGMENT then
		-- 判定画像を消すのは受け手(Player judgment)の中で行う。HideJudgment は枠ごと消すので呼ばない
		MESSAGEMAN:Broadcast("ShockLabelShow", { pn = pn, isHit = isHit, inJudgment = true })
	else
		HideJudgment(self, pn)
		MESSAGEMAN:Broadcast("ShockLabelShow", { pn = pn, isHit = isHit })
	end
end

-- 毎フレームの見張り。SetUpdateFunction から直接呼ぶ
-- (以前は playcommand("ShockTick") で、ラベルと感電演出の子まで毎フレームたどっていた。子に ShockTick の受け手は無い)
local function ShockTick(self)
	if not Ready() then return end
	self.lastAvoided = self.lastAvoided or {}
	self.lastComboAvoided = self.lastComboAvoided or {}
	for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
		local k = tostring(pn)
		if ShockScanned(pn) then
			local beat = CurBeat(pn)
			if beat then
				-- IMPORTANT: **通過判定を行の拍ちょうど付近まで前倒しする。**
				-- ShockAdvance は `beat >= 行の拍 + SHOCK_PASS_MARGIN` で数えるので、
				-- 渡す拍を進めておくと実効のしきい値が下がる(Scripts を触らずに済む)。
				-- 実効しきい値 = 行の拍 + SHOCK_LABEL_LEAD。
				ShockAdvance(pn, beat + ((SHOCK_PASS_MARGIN or 0) - SHOCK_LABEL_LEAD))
				-- 踏んだ行は Judgment が先に来て hit 済みなので、ここでは数に入らない
				local avoided = ShockRowsAvoided(pn)
				local last = self.lastAvoided[k] or 0
				local comboAvoided = ShockComboRowsAvoided(pn)
				local lastCombo = self.lastComboAvoided[k] or 0
				if comboAvoided > lastCombo then
					local cur = CurrentCombo(pn)
					if cur then SetCombo(pn, cur + (comboAvoided - lastCombo)) end
				end
				self.lastComboAvoided[k] = comboAvoided
				if avoided > last then
					ShowLabel(self, pn, false)   -- 避けた → O.K.（コンボ対象外の行でも表示）
				end
				self.lastAvoided[k] = avoided
			end
		end
	end
end

local t = Def.ActorFrame{
	InitCommand = function(self)
		self:draworder(SHOCK_LABEL_DRAWORDER)
		self.tries = {}
		self.done  = {}
		if not Ready() then
			Trace("[Shock] Scripts/07 ShockArrow.lua が読めていません(再起動が要る可能性)。何もしません")
			return
		end
		-- コース通算の蓄積をこの画面の頭で捨てる(ScreenGameplay はコース 1 本で 1 回だけ作られる)
		if type(ShockCourseResetAll) == "function" then ShockCourseResetAll() end
		for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
			ShockReset(pn)
			self.tries[tostring(pn)] = 0
			self.done[tostring(pn)]  = false
		end
		self.lastAvoided, self.lastComboAvoided = {}, {}
		self:queuecommand("ShockScan")
		self:SetUpdateFunction(ShockTick)
	end,

	-- コース: 曲が変わるたびに数え直す
	CurrentSongChangedMessageCommand = function(self)
        -- The shared NoteField may survive a course song change.
        for _, cache in pairs(hiddenShockRows) do
            if type(cache.field.clear_hidden_regions)=="function" then cache.field:clear_hidden_regions() end
        end
        hiddenShockRows = {}
		if not Ready() then return end
		for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
			-- IMPORTANT: **消す前にコース通算へ足し込む。** ここを飛ばすと
			-- スコアもリザルトも「最終曲ぶん」しか見なくなる(2026-09-09)。
			if type(ShockCourseFlush) == "function" then ShockCourseFlush(pn) end
			ShockReset(pn)
			self.tries[tostring(pn)] = 0
			self.done[tostring(pn)]  = false
		end
		self.lastAvoided, self.lastComboAvoided = {}, {}
		self:queuecommand("ShockScan")
	end,

	ShockScanCommand = function(self)
		if not Ready() then return end
		local pending = false
		for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
			local k = tostring(pn)
			if not self.done[k] then
				local player = PlayerActor(pn)
				local nd = nil
				if player and type(player.GetNoteData) == "function" then
					local ok, res = pcall(function() return player:GetNoteData() end)
					if ok then nd = res end
				end
				if type(nd) ~= "table" then nd = ChartNotesFor(pn) end
				if type(nd) == "table" then
					-- Use the chart-owned TimingData (the same safe source as CONSTANT).
					-- Player:GetPlayerTimingData is deliberately not used.
					local timing, policyRadar
					pcall(function()
						local steps = GAMESTATE:GetCurrentSteps(pn)
						timing = type(DDRCompatTiming)=="function" and DDRCompatTiming(steps) or (steps and steps:GetTimingData())
						policyRadar = steps and steps:GetRadarValues(pn)
					end)
					ShockScanFromNoteData(pn, nd, timing)
					if type(DDRScorePolicyScan) == "function" then DDRScorePolicyScan(pn, nd, timing, policyRadar) end
					self.done[k] = true
				else
					self.tries[k] = (self.tries[k] or 0) + 1
					if self.tries[k] * SHOCK_RETRY_INTERVAL >= SHOCK_RETRY_SECONDS then
						self.done[k] = true   -- 打ち切り。スキャン未了なので従来動作に落ちる
						Trace("[Shock] pn=" .. k .. " 譜面が取れませんでした(打ち切り)。従来動作に落とします")
					else
						pending = true
					end
				end
			end
		end
		if pending then self:sleep(SHOCK_RETRY_INTERVAL):queuecommand("ShockScan") end
	end,

	-- 毎フレーム: 表示用の通過行と、コンボ対象の完全な4列/8列を独立して数える
	-- IMPORTANT: 「避けた本数」は**プレイヤー別**に持つこと(1 つの数にすると VERSUS で壊れる)
	ShockTickCommand = ShockTick,

    -- Visual-only native NoteSkin contact path; independent of row/score matching.
    DDRShockContactMessageCommand = function(self, params)
        if params and params.Player then FireSpark(self,params.Player) end
    end,

	-- 踏んだ: コンボを切る
	JudgmentMessageCommand = function(self, params)
		if not Ready() then return end
		if params == nil then return end
		local pn = params.Player
		if pn == nil then return end

		-- 後から通常判定が出たら、こちらのラベルを消して枠を明け渡す。
		-- IMPORTANT: **ショック自身の判定(HitMine / AvoidMine)では消さない。**
		-- また **フリーズの O.K./N.G.(HoldNoteScore)でも消さない** —
		-- あちらはエンジンが別の位置に出す(metrics の HoldJudgmentYStandard=-112 に対し
		-- 通常判定は y=-76)ので、枠が競合しない。
		local tns0 = params.TapNoteScore
		if tns0 ~= nil and tns0 ~= "TapNoteScore_HitMine" and tns0 ~= "TapNoteScore_AvoidMine" then
			HideLabel(self, pn, tns0)
		end

		-- IMPORTANT: **`TapNoteScore_AvoidMine` の判定イベントを表示の起点にしてはいけない。**
		-- 毎フレームの「行を通過したか」判定より**遅れて届く**(2026-09-08 実機で確認。
		-- これに変えたら O.K. の遅れと重なりが悪化した)。O.K. は下の ShockTick で出す。
		if tns0 ~= "TapNoteScore_HitMine" then return end
		if not ShockScanned(pn) then return end
		local beat = CurBeat(pn)
		if beat == nil then return end
		local idx = ShockMarkHitFromJudgment(pn, params, beat)
        local row=params.Row
        if type(row) ~= "number" and type(ShockRecordMineJudgment)=="function" then
            row=ShockRecordMineJudgment(pn,params)
        end
        if idx ~= nil then RetireShockRow(pn,row) end
		if idx == nil then return end   -- 同じ行の 2 個目以降。コンボは 1 回だけ切る
		SetCombo(pn, 0)
		ShowLabel(self, pn, true)   -- 踏んだ → N.G.
		FireSpark(self, pn)         -- 全レーンに感電演出(本家準拠)
	end,

	-- IMPORTANT: **子は `children = { ... }` に入れる。**
	-- 名前付きフィールド(各 MessageCommand)と無名の配列要素を混ぜると描画されない
	-- (CLAUDE.md の既知の罠)。ScreenSelectProfile overlay.lua と同じ書き方にする。
	children = {
		-- O.K./N.G. のラベル本体。**decorations 側(矢印より手前)の 1 枚。**
		-- IMPORTANT: **background 層に置く案(判定表示優先度への追従)は 2026-09-09 に失敗した。**
		--   位置も原点も正しかったが、**ScreenFilter(最大 alpha 0.95)の下になって見えない**。
		--   → docs/score.md。**再試行しないこと。**
		-- SHOCK_LABEL_IN_JUDGMENT のときは読まない(判定表示アクターの中の 1 枚が描く)
		SHOCK_LABEL_IN_JUDGMENT and Def.Actor{} or LoadActor(THEME:GetPathB("", "_ShockLabel"), "over"),
	},

}

-- 感電演出の枠を参加プレイヤーぶん足す。
-- IMPORTANT: **`t[#t+1]` ではダメ。** このファイルの `t` は子を **`children = { ... }`** で
-- 持っている(上のコメント参照)。配列側に足してもエンジンから見えず、
-- `GetChild` が nil を返して**演出が一切出ない**(2026-09-09 に踏んだ。
-- ログには位置の Trace だけ出て「枠が見つかりません」が続く、という症状)。
for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
	t.children[#t.children + 1] = SparkFrameFor(pn)
end

return t
