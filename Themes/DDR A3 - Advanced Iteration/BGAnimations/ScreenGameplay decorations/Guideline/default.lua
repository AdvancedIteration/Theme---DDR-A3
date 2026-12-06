-- =============================================================
-- ガイドライン(OFF / BORDER / CENTER)のプレイヤー別出し分け(2026-10-01 に 3 択へ)
--
-- 設定は PLAYER SETTING の「ガイドライン」/ プレイ前オプション(ALL)。
-- 読み出しは Scripts/04 Other.lua の GuidelineModeReadPref(pn) = "Off" / "Center" / "Border"。
--
-- CENTER … エンジンの線(NoteField のビートバー)をそのまま使う。
--          metrics [NoteField] ShowBeatBars は常に false(GuidelineMetric)にしてあり、
--          出したいプレイヤーだけ NoteField:set_beat_bars(true) を呼ぶ。
--          exe で確定: 描く条件は「set_beat_bars のフラグ or メトリック or …」の OR なので、
--          メトリックが false なら true / false がそのまま効く(VERSUS でも別々にできる)。
-- BORDER … エンジンは線の縦位置をずらせない(BeatBarsVShift は exe に無い)ので、
--          ここで同じテクスチャ(Graphics/NoteField bars 1x4)を使って自前で描く。
--          位置は ArrowEffects.GetYOffset / GetYPos(エンジンの DrawBeatBar と同じ計算)なので
--          速度変更・BPM 変化・停止・リバース・CONSTANT に追従する。
--          線は拍から BORDER_OFFSET 拍ずらした位置 = 4 分の矢印が線と線の間に入る。
--
-- 描く層: decorations。Player(矢印)は decorations より上に描かれる(フィルターが矢印を
-- 暗くしないことと整合)ので、ここに描くと「スクリーンフィルターの上・矢印の下」になる見込み。
-- **実機未確認**(線が矢印の上に出たら層の前提が違う)。
--
-- IMPORTANT: この exe に生えているのは **snake_case の set_beat_bars**(CamelCase は無い)。
-- =============================================================

local RETRY_SECONDS  = 5.0    -- NoteField が生えるまで待つ上限
local RETRY_INTERVAL = 0.1    -- 待つ間隔

-- ---- BORDER の調整値 ----
local BORDER_OFFSET    = -0.5   -- 線を拍から何拍ずらすか(-0.5 = 拍と拍のちょうど間。4 分の矢印の縁)
local CENTER_SELF_DRAW = type(DDRCompatSMFamily)=="function" and DDRCompatSMFamily()
local POOL             = 48     -- 1 プレイヤーあたりの線の数の上限
local BEATS_BEHIND     = 4      -- 今の拍より何拍前から描くか
local BEATS_AHEAD      = 64     -- 今の拍より何拍先まで描くか(x0.25 でも画面を埋める数)
-- decorations の子は画面の子として Player と一緒に並び替えられる(2026-10-01 実機: 1 にしたら矢印・判定より上に出た)。
-- 0 なら Player(0、後から足される)より下、先に足されたフィルター・DANGER 表示(0)より上になる。
local DRAW_ORDER       = 0
local TRACE            = true   -- [Guideline] のログ(1 プレイ数行)

local function Metric(group, name, def)
	local ok, v = pcall(function() return THEME:GetMetric(group, name) end)
	if ok and type(v) == "number" then return v end
	return def
end

-- エンジンの DrawBeatBar と同じ値を使う(小節線 / 4 分の線の透明度、描く範囲)
local ALPHA_MEASURE = Metric("NoteField", "BarMeasureAlpha", 1)
local ALPHA_BEAT    = Metric("NoteField", "Bar4thAlpha", 0.25)
local DRAW_AFTER    = Metric("Player", "DrawDistanceAfterTargetsPixels", -128)
local DRAW_BEFORE   = Metric("Player", "DrawDistanceBeforeTargetsPixels", SCREEN_HEIGHT)

local BAR_TEX     = THEME:GetPathG("NoteField", "bars")   -- NoteField bars 1x4.png(16x32、1 コマ 16x8)
local BAR_FRAME_W = 16

local MODE = {}       -- pn -> "Off" / "Center" / "Border"(1 プレイ 1 回決める)

local function ModeFor(pn)
	if type(GuidelineModeReadPref) == "function" then
		local ok, m = pcall(GuidelineModeReadPref, pn)
		if ok and type(m) == "string" then return m end
	elseif type(GuidelineReadPref) == "function" then
		-- Scripts/ を編集してまだ再起動していない(旧 2 択)
		local ok, v = pcall(GuidelineReadPref, pn)
		if ok and v then return "Center" end
	end
	return "Off"
end

local function SelfDrawOffset(pn)
	local m = MODE[pn]
	if m == "Border" then return BORDER_OFFSET end
	if m == "Center" and CENTER_SELF_DRAW then return 0 end
	return nil
end

-- 1 プレイヤーぶんエンジンの線を出す / 出さない。まだ NoteField が無ければ false(= もう一度待つ)。
local function ApplyFor(pn)
	local screen = SCREENMAN:GetTopScreen()
	if not screen then return false end
	local player = screen:GetChild("Player" .. ToEnumShortString(pn))
	local nf = player and player:GetChild("NoteField")
	if not nf then return false end

	local fn = nf.set_beat_bars or nf.SetBeatBars
	if type(fn) ~= "function" then
		if CENTER_SELF_DRAW then
			if TRACE then Trace("[Guideline] native engine: Theme draws CENTER/BORDER pn=" .. ToEnumShortString(pn)) end
			return true
		end
		Trace("[Guideline] set_beat_bars が見つかりません pn=" .. ToEnumShortString(pn))
		return true   -- これ以上待っても変わらない
	end
	local want = (MODE[pn] == "Center") and not CENTER_SELF_DRAW
	local ok, err = pcall(function() fn(nf, want) end)
	if TRACE then
		Trace(string.format("[Guideline] pn=%s mode=%s engine=%s ok=%s%s",
			ToEnumShortString(pn), tostring(MODE[pn]), tostring(want), tostring(ok),
			ok and "" or (" err=" .. tostring(err))))
	end
	return true
end

-- フィールドの幅(エンジンの NoteField::GetWidth と同じ: 列の x の幅 + 64、x ArrowEffects.GetZoom)
local function FieldWidth(pn, ps)
	local w = 64 * 4
	pcall(function()
		local st = GAMESTATE:GetCurrentStyle(pn)
		local n = st:ColumnsPerPlayer()
		local lo, hi
		for c = 1, n do
			local x = st:GetColumnInfo(pn, c).XOffset
			if lo == nil or x < lo then lo = x end
			if hi == nil or x > hi then hi = x end
		end
		if lo then w = hi - lo + 64 end
	end)
	local z = 1
	pcall(function() z = ArrowEffects.GetZoom(ps) or 1 end)
	return w * z
end

-- 自前で描く線(1 プレイヤーぶん)
local function BorderFrame(pn)
	local lines = {}
	local width = nil
	local f = Def.ActorFrame{
		Name = "Guide" .. ToEnumShortString(pn),
		InitCommand = function(self) self:visible(false) end,
		-- 親が NoteField を見つけた後に 1 回だけ呼ぶ(画面レイヤーの OnCommand は届かないことがあるため)
		SetupLinesCommand = function(self)
			if SelfDrawOffset(pn) == nil then return end
			local frame = self
			local ps = GAMESTATE:GetPlayerState(pn)
			width = FieldWidth(pn, ps)
			for i = 1, POOL do
				local s = self:GetChild("L" .. i)
				if s then
					lines[i] = s
					s:customtexturerect(0, 1 / 4, width / BAR_FRAME_W, 2 / 4):zoomx(width / BAR_FRAME_W)
				end
			end
			if TRACE then
				Trace(string.format("[Guideline] 自前の線 pn=%s offset=%s width=%.1f alpha=%s/%s",
					ToEnumShortString(pn), tostring(SelfDrawOffset(pn)), width,
					tostring(ALPHA_MEASURE), tostring(ALPHA_BEAT)))
			end
			local failed = false
			local playerName = "Player" .. ToEnumShortString(pn)
			-- 毎フレーム書くのは線の y だけ。見える / 見えない・コマ・透明度は前のフレームから変わったときだけ書く
			local shown = 0     -- 前のフレームで出していた線の数(lines[1..shown] が visible)
			local lineSt = {}   -- 線ごとに最後に書いたコマ(0 = 小節線 / 1 = 4 分)
			local function Tick()
				local screen = SCREENMAN:GetTopScreen()
				local player = screen and screen:GetChild(playerName)
				local nf = player and player:GetChild("NoteField")
				if not nf or not player:GetVisible() then frame:visible(false) return end
				frame:visible(true)
				local pzx, pzy = player:GetZoomX(), player:GetZoomY()
				frame:xy(player:GetX() + nf:GetX() * pzx, player:GetY() + nf:GetY() * pzy)
				frame:zoomx(pzx * nf:GetZoomX()):zoomy(pzy * nf:GetZoomY())

				local offset = SelfDrawOffset(pn) or 0
				local beat = ps:GetSongPosition():GetSongBeat()
				local used = 0
				local b0 = math.max(0, math.floor(beat) - BEATS_BEHIND)
				for b = b0, math.floor(beat) + BEATS_AHEAD do
					if used >= POOL then break end
					local yo = ArrowEffects.GetYOffset(ps, 1, b + offset)
					if yo >= DRAW_AFTER and yo <= DRAW_BEFORE then
						used = used + 1
						local s = lines[used]
						local measure = (b % 4 == 0)
						local st = measure and 0 or 1
						s:y(ArrowEffects.GetYPos(ps, 1, yo))
						if lineSt[used] ~= st then
							lineSt[used] = st
							s:customtexturerect(0, st / 4, width / BAR_FRAME_W, (st + 1) / 4)
							s:diffusealpha(measure and ALPHA_MEASURE or ALPHA_BEAT)
						end
						if used > shown then s:visible(true) end
					end
				end
				for i = used + 1, shown do lines[i]:visible(false) end
				shown = used
			end
			self:SetUpdateFunction(function()
				if failed then return end
				local ok, err = pcall(Tick)
				if not ok then
					failed = true
					frame:visible(false)
					Trace("[Guideline] 自前の線を止めました pn=" .. ToEnumShortString(pn) .. " err=" .. tostring(err))
				end
			end)
		end,
	}
	for i = 1, POOL do
		f[#f + 1] = Def.Sprite{
			Name = "L" .. i,
			Texture = BAR_TEX,
			InitCommand = function(s) s:animate(false):setstate(1):texturewrapping(true):visible(false) end,
		}
	end
	return f
end

local t = Def.ActorFrame{
	-- IMPORTANT: 訪問ごとのリセットは OnCommand ではなく InitCommand。
	-- BGAnimation の定義は使い回されることがあり、OnCommand は複数回発火する。
	InitCommand = function(self)
		self:draworder(DRAW_ORDER)
		MODE = {}
		for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do MODE[pn] = ModeFor(pn) end
		self.waited = 0
		self.linesSetup = false
		self:queuecommand("ApplyGuide")
	end,
	-- コースは曲替わりで NoteField が作り直される可能性があるので掛け直す。
	CurrentSongChangedMessageCommand = function(self)
		self:stoptweening()
		self.waited = 0
		self:playcommand("ApplyGuide")
	end,
	ApplyGuideCommand = function(self)
		local done = true
		for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
			if not ApplyFor(pn) then done = false end
		end
		if done and not self.linesSetup then
			self.linesSetup = true
			for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
				local c = self:GetChild("Guide" .. ToEnumShortString(pn))
				if c then c:playcommand("SetupLines") end
			end
		end
		if not done then
			self.waited = (self.waited or 0) + RETRY_INTERVAL
			if self.waited < RETRY_SECONDS then
				self:sleep(RETRY_INTERVAL):queuecommand("ApplyGuide")
			else
				Trace("[Guideline] NoteField が取得できませんでした(打ち切り)")
			end
		end
	end,
}

for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
	t[#t + 1] = BorderFrame(pn)
end

return t
