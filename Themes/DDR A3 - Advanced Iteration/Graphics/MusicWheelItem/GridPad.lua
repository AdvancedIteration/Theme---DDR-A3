-- =============================================================
-- 選曲ホイール 3列グリッドの行揃え
-- 置き場所: Graphics\MusicWheelItem\GridPad.lua
--
-- エンジンはホイール項目を 1 つずつ等間隔(metrics.ini [MusicWheel] の
-- ItemTransformFunction の y 係数)で縦送りする。曲を 3 列に並べても
-- 内部 index は 3 つ進むため、展開中フォルダの曲数が 3 の倍数でないと
-- 「最終行に足りない列」の分だけ次の見出しが手前にせり出す。
--
-- ここでは各項目の追加オフセット(dx, dy)を返す。内訳は次の 4 つ。
--   1) 最終行に足りない列数ぶんの押し下げ(食い込み対策)
--   2) 見出しと曲ブロックのあいだの隙間 GAP_HEAD / GAP_TAIL
--      カーソルが乗ったカードは zoom 2.0 に拡大されるため、
--      2 スロット(84px相当)では下の見出しに数 px 重なる。その逃げ。
--   3) カテゴリ(カスタム項目)ブロックの詰めと前後の隙間
--      CUSTOM_STEP / CUSTOM_GAP_HEAD / CUSTOM_GAP_TAIL。
--      詰めたぶんは後続の項目も引き上げないと、カテゴリの後ろに穴が空く。
--   4) 選択中の項目が画面中央から動かないための中央補正
--
-- 横(dx)は縦のずれと同じ比率で動かす。エンジンが x = offset*30 の
-- 「斜めのレール」に沿って項目を並べているため、縦だけ動かすと線から外れる。
--
-- IMPORTANT: 補正はデータ index ではなく「表示位置」で計算する。
-- 曲が少ない環境ではホイール 1 周(GetNumItems)より描画枠(20)の方が
-- 多くなり、同じ項目が画面に 2 回以上出る。データ index で計算すると
-- 2 周目の項目が 1 周目と同じ量ずれて重なる(実機で確認)。
-- 表示位置は Set の params.DrawIndex から復元する。
--
-- 使う側:
--   local chunk = loadfile(THEME:GetPathG("","MusicWheelItem/GridPad.lua"))
--   local GridPad = chunk and chunk() or { Offset = function() return 0, 0 end }
--   local dx, dy = GridPad.Offset(params)
-- =============================================================

-- 調整値
local COLUMNS  = 3     -- グリッドの列数
local STEP_X   = 30    -- metrics.ini [MusicWheel] ItemTransformFunction の x 係数と一致させること
local STEP_Y   = 105   -- 同 y 係数と一致させること(1 スロット)
local GAP_HEAD = 20    -- 見出し → 最初の行 に足す隙間
local GAP_TAIL = 20    -- 最後の行 → 次の見出し に足す隙間

-- カテゴリ(カスタム項目)の縦配置。ボタンの絵は Graphics/MusicWheelItem Custom NormalPart.lua
local SETTLE_SECONDS  = 0.1  -- 補正を送りに追従させる時間。長いとふわつき、0 でカクつく
-- IMPORTANT: CUSTOM_STEP を STEP_Y(105)から変えると、カーソル移動のたびに
-- 差分を吸収する補正が入る。この補正が当たるのはエンジンが送り終わったあと
-- (Set = ホイール再構築のタイミング)なので、送り終わりに必ず段差が見える。
-- 即座に当てればカクつき、トゥイーンさせれば行き過ぎて戻る動きになる(実機で確認)。
-- 間隔を詰めたいときは、位置ではなくボタンの大きさ(Custom NormalPart.lua の
-- BUTTON_ZOOM)で寄せること。
local CUSTOM_STEP     = 105  -- ボタン 1 個ぶんの縦送り(105 = 詰めない)
local CUSTOM_GAP_HEAD = 45   -- 直前のワイドバー → 最初のボタン に足す隙間
local CUSTOM_GAP_TAIL = 45   -- 最後のボタン → 次のワイドバー に足す隙間

-- 左右移動のかくつき対策(2026-10-07。ログで確定: 左右の移動では列が入れ替わり補正が ±608 変わるのに瞬間移動していた)
local FOLLOW_ITEM    = false  -- (旧案。撤回済み)
-- SCREEN_TRACK(2026-10-07 案 2): エンジンの送り(枠の位置が SwitchSeconds 以上かけて指数的に戻る)を毎フレーム打ち消し、
-- カードの画面上の位置をテーマが自分で滑らかに動かす(新レベルソートと同じ見え方)。false で従来どおり
local SCREEN_TRACK   = false
local TRACK_SECONDS  = 0.15   -- 一定の速さで動かす時間(新レベルソートの SWITCH_SECONDS と同じにする)
local TRACK_SNAP     = 900    -- これより離れていたら滑らせず置く(回り込み・初回)
local STEP_X_ITEM    = 30     -- metrics [MusicWheel] ItemTransformFunction の x 係数
local CENTER_DRAW    = 10     -- 描画枠 20 個の中央
local trackOf  = setmetatable({}, { __mode = "k" })  -- actor -> { tx, ty, d, key, item }
local screenOf = {}                                   -- 中身(tag:Index) -> 画面上の位置 { x, y }
local hooked   = setmetatable({}, { __mode = "k" })  -- false で従来どおり
local FOLLOW_SECONDS = 0.15   -- metrics [MusicWheel] SwitchSeconds と同じ値にする
local FOLLOW_MAX     = 700    -- これより大きい差は追従させない(回り込み等)
local lastCorr = setmetatable({}, { __mode = "k" })

-- 端から反対側へ回り込んだ項目を 1 フレームだけ隠す(2026-09-23。上のバナーの件の本当の原因)。
-- exe で確定: WheelBase::Update は SetPositions(0x3f7890)で位置を決めた**あと**に、押しっぱなしの
-- 移動で ChangeMusic → RebuildWheelItems(0x3f7c01)を呼ぶ。RebuildWheelItems は項目の配列を循環シフトし、
-- 端の 1 項目だけに新しい中身を入れて全項目に Set を送る。そのフレームは位置が更新されないので、
-- 回り込んだ項目は「前の端の位置 + 新しい中身と新しい補正」で 1 フレーム描かれる。
-- 普段は補正が小さく画面外に出るが、DDR SELECTION はバナーの押し下げで補正が ±1000 を超えるため、
-- 前の位置と打ち消し合って画面の中央付近に出る(スクショの [2006-2007] がこれ)。
local WRAP_HIDE_ENABLE  = false  -- 2026-09-23 撤回(改善せず、移動のたびに一瞬暗転した)。Apply から処理も外した    -- false で従来どおり(切り分けの第一手)
local WRAP_HIDE_SECONDS = 0.001   -- 次のフレームで戻る長さ。入力で動いた回(位置が正しい回)は同じフレームで戻る

-- DDR SELECTION のフォルダバナー(2026-09-23)。閉じている見出しの下にバナーが付くぶん、
-- 後続の項目を BANNER_EXTRA だけ押し下げる。定義は Graphics/MusicWheelItem/BannerDef.lua。
local FolderBanner = nil
do
	local chunk = loadfile(THEME:GetPathG("","MusicWheelItem/BannerDef.lua"))
	local ok, m = pcall(function() return chunk and chunk() end)
	if ok and type(m) == "table" then FolderBanner = m end
end

local M = { COLUMNS = COLUMNS, STEP_X = STEP_X, STEP_Y = STEP_Y }


-- エンジンが実際に描く項目数(WheelBase は NumWheelItems + 2 個を持つ)
local DRAW_COUNT = 20
do
	local ok, n = pcall(function() return THEME:GetMetric("MusicWheel", "NumWheelItems") end)
	if ok and type(n) == "number" then DRAW_COUNT = math.ceil(n + 2) end
end

local function GetWheel()
	local top = SCREENMAN:GetTopScreen()
	if not top then return nil end
	local ok, wheel = pcall(function() return top:GetMusicWheel() end)
	if not ok then return nil end
	return wheel
end

-- カスタム項目(カテゴリ / COURSE MODE / 段位認定)の数
-- IMPORTANT: THEME:GetMetric を呼ぶと CustomWheelItems() が再評価され、
-- 開いているカテゴリを隠す都合でエンジンが実際に並べた数と食い違うことがある。
-- Scripts/04 DanSelect.lua が「最後にエンジンへ渡した一覧」を残しているのでそれを読む。
local function CustomItemCount()
	local names = CUSTOM_WHEEL_ITEMS_LAST
	if type(names) ~= "string" then
		local ok, metric = pcall(function() return THEME:GetMetric("MusicWheel", "CustomWheelItemNames") end)
		if not ok or type(metric) ~= "string" then return 0 end
		names = metric
	end
	local n = 0
	for _ in string.gmatch(names, "[^,]+") do n = n + 1 end
	return n
end

-- 展開中フォルダの「見出しのデータ index」と「その中の曲数」
-- 曲数 = ホイールの項目数 − 見出しの数 − カスタム項目の数
-- (<Favorites> も見出しの一覧に含まれるので、この引き算で合う。実機ログで照合済み)
local function ExpandedInfo(wheel)
	local name = GAMESTATE:GetExpandedSectionName()
	if not name or name == "" then return nil end
	local sections = wheel:GetCurrentSections()
	if not sections then return nil end

	local header = nil
	for i, n in ipairs(sections) do
		if n == name then header = i - 1 end
	end
	if not header then return nil end

	local songs = wheel:GetNumItems() - #sections - CustomItemCount()
	if songs < 0 then return nil end
	return header, songs
end

-- 最終行に足りない列数(0 / 1 / 2)
local function MissingColumns(songs)
	if songs <= 0 then return 0 end
	return (COLUMNS - (songs % COLUMNS)) % COLUMNS
end

-- ホイール 1 周ぶんの配置情報
local function BuildContext(wheel)
	local numData = wheel:GetNumItems()
	if numData == nil or numData <= 0 then return nil end

	local ctx = {
		numData     = numData,
		header      = -1,   -- 展開中フォルダの見出し
		lastSong    = -1,   -- その最後の曲
		gapHead     = 0,
		gapTail     = 0,
		missing     = 0,    -- 最終行に足りない列数
		customFirst = numData,
		customCount = 0,
		shrink      = 0,    -- カテゴリ 1 個ぶんの詰め量
	}

	local header, songs = ExpandedInfo(wheel)
	if header ~= nil and songs > 0 then
		ctx.header   = header
		ctx.lastSong = header + songs
		ctx.gapHead  = GAP_HEAD
		ctx.gapTail  = GAP_TAIL
		ctx.missing  = MissingColumns(songs)
	end

	local count = CustomItemCount()
	if count > 0 then
		ctx.customFirst = numData - count
		ctx.customCount = count
		ctx.shrink      = STEP_Y - CUSTOM_STEP
	end

	-- バナーの付く見出し(閉じているフォルダ)のデータ index を昇順に。
	-- 見出しはホイール上で GetCurrentSections の順に並び、開いているフォルダの
	-- 見出しより後ろは曲数ぶんずれる(ExpandedInfo と同じ前提)。
	ctx.banners = {}
	ctx.bannerExtra = 0
	if FolderBanner ~= nil and FolderBanner.ENABLE and FolderBanner.IsSelectionSort() then
		local sections = nil
		pcall(function() sections = wheel:GetCurrentSections() end)
		if sections ~= nil then
			local h, songs = ctx.header, (ctx.lastSong - ctx.header)
			for k, name in ipairs(sections) do
				local idx = k - 1
				if h >= 0 and idx > h then idx = idx + songs end
				if idx ~= h and FolderBanner.PathFor(name) ~= nil then
					ctx.banners[#ctx.banners + 1] = idx
				end
			end
			ctx.bannerExtra = FolderBanner.BANNER_EXTRA or 0
		end
	end

	-- 1 周でどれだけ伸び縮みするか(これを周回数ぶん積む)
	ctx.cycleExtra = ctx.gapHead + ctx.gapTail + ctx.missing * STEP_Y
		+ #ctx.banners * ctx.bannerExtra
	if count > 0 then
		ctx.cycleExtra = ctx.cycleExtra + CUSTOM_GAP_HEAD + CUSTOM_GAP_TAIL
			- (count - 1) * ctx.shrink
	end
	return ctx
end

-- 1 周のうち i 番目の項目に入る縦のずれ
local function PhaseOffsetY(i, ctx)
	local y = 0
	if i > ctx.header   then y = y + ctx.gapHead end
	if i > ctx.lastSong then y = y + ctx.gapTail + ctx.missing * STEP_Y end
	if i >= ctx.customFirst then
		y = y + CUSTOM_GAP_HEAD - (i - ctx.customFirst) * ctx.shrink
	end
	-- バナーの付く見出しより後ろの項目は、その見出しの数だけ押し下げる
	if ctx.bannerExtra > 0 then
		for _, b in ipairs(ctx.banners) do
			if i > b then y = y + ctx.bannerExtra end
		end
	end
	return y
end

-- 表示位置 u の項目に入る縦のずれ(中央補正前)
local function RawOffsetY(u, ctx)
	local cycle = math.floor(u / ctx.numData)
	return cycle * ctx.cycleExtra + PhaseOffsetY(u - cycle * ctx.numData, ctx)
end

-- データ index が何番目のカスタム項目か(0 基点)。カスタム項目でなければ nil。
-- カスタム項目はホイールの末尾に CustomWheelItems() の順で並ぶ(実機ログで確認済み)。
function M.CustomIndex(index)
	if index == nil then return nil end
	local wheel = GetWheel()
	if not wheel then return nil end

	local count = CustomItemCount()
	if count <= 0 then return nil end

	local k = index - (wheel:GetNumItems() - count)
	if k < 0 or k >= count then return nil end
	return k
end

-- 項目に足すオフセット。params は Set の引数をそのまま渡す。
-- tag は呼び出し元の識別用(ログにだけ使う)。
function M.Offset(params, tag)
	local index = params and params.Index
	if index == nil then
		return 0, 0
	end

	local wheel = GetWheel()
	if not wheel then return 0, 0 end
	local ctx = BuildContext(wheel)
	if ctx == nil then return 0, 0 end

	local cur = wheel:GetCurrentIndex() or 0

	-- データ index を表示位置へ戻す(同じ項目が複数回描かれる場合の対策)
	local u = index
	local draw = params.DrawIndex
	local r = 0
	if draw ~= nil then
		u = cur - math.floor(DRAW_COUNT / 2) + draw
		r = (index - u) % ctx.numData
		if r ~= 0 then u = u + r end       -- 推定がズレていても index と辻褄を合わせる
	end

	-- 縦のずれ。横は「斜めのレール」に乗せたままにするため同じ比率で動かす。
	local dy = RawOffsetY(u, ctx) - RawOffsetY(cur, ctx)
	local dx = dy * STEP_X / STEP_Y



	return dx, dy
end

-- 位置を actor に反映する。addX / addY は呼び出し側が持つ固有のずれ
-- (曲なら列、カテゴリなら左右の振り分け)。
--
-- IMPORTANT: 補正を即座に当てるとカーソル移動でカクつく。
-- エンジンは 1 スロット(105)ぶんを SwitchSeconds かけて滑らかに送るのに対し、
-- こちらの補正は Set の瞬間に当たるため、詰めた差分(105 - CUSTOM_STEP)が
-- 一瞬だけ戻るように見える。送りと同じ時間で追従させて相殺する。
-- 項目の使い回しや列の移動で大きく飛ぶときは、滑らせずに即置く。
function M.Apply(actor, params, tag, addX, addY)
	-- 新レベルソート(ScreenSelectLevel)は自前のホイールが位置を決めるので、ここでは何もしない(→ Scripts/07 LevelSortAll.lua)
	if LEVEL_WHEEL_SETTING == true then return end
	local dx, dy = M.Offset(params, tag)
	local x = dx + (addX or 0)
	local y = dy + (addY or 0)

	if SCREEN_TRACK and params and params.DrawIndex ~= nil then
		local item = actor:GetParent()
		if tag ~= "Song" and item then item = item:GetParent() end
		trackOf[actor] = { tx = x, ty = y, d = params.DrawIndex,
			key = tostring(tag) .. ":" .. tostring(params.Index), item = item }
		if not hooked[actor] then
			hooked[actor] = true
			actor:stoptweening()
			pcall(function() actor:SetUpdateFunction(function(s, dt) M.Tick(s, dt) end) end)
		end
		return
	end
	local ox, oy = actor:GetX(), actor:GetY()
	actor:stoptweening()
	local slide = math.abs(x - ox) < STEP_Y and math.abs(y - oy) < STEP_Y
	-- FOLLOW_ITEM: 左右の移動でエンジンは枠の中身を 1 つずらし、枠の位置を前の場所から SwitchSeconds で戻す。
	-- 補正だけ一瞬で変わると中身と補正がずれてかくつくので、「その項目が前に持っていた補正」から同じ時間で動かす。
	local key = tostring(tag) .. ":" .. tostring(params and params.Index)
	local prev = FOLLOW_ITEM and lastCorr[key] or nil
	if not slide and prev and actor ~= prev.actor
		and math.abs(x - prev.x) < FOLLOW_MAX and math.abs(y - prev.y) < FOLLOW_MAX then
		actor:xy(prev.x, prev.y)
		ox, oy = prev.x, prev.y
		actor:linear(FOLLOW_SECONDS)
		slide = "follow"
	elseif slide then
		actor:linear(SETTLE_SECONDS)
	end
	actor:xy(x, y)
	if params and params.Index ~= nil then lastCorr[key] = { x = x, y = y, actor = actor } end
end

-- 毎フレーム: 画面上の位置 S を目標(枠の静止位置 + 補正)へ近づけ、エンジンの送りのずれを差し引いて置く
function M.Tick(actor, dt)
	local t = trackOf[actor]
	if not t or not t.item then return end
	local off = (t.d - CENTER_DRAW)
	local idealX, idealY = off * STEP_X_ITEM, off * STEP_Y
	local ix, iy = t.item:GetX(), t.item:GetY()
	local gx, gy = idealX + t.tx, idealY + t.ty
	local S = screenOf[t.key]
	if not S or math.abs(gx - S.x) > TRACK_SNAP or math.abs(gy - S.y) > TRACK_SNAP then
		S = { x = gx, y = gy, gx = gx, gy = gy, fx = gx, fy = gy, e = TRACK_SECONDS }
	else
		if math.abs(gx - S.gx) > 0.01 or math.abs(gy - S.gy) > 0.01 then
			-- 目標が変わった: 今の位置から新レベルソートと同じく一定の速さで TRACK_SECONDS かけて動かす
			S.fx, S.fy, S.gx, S.gy, S.e = S.x, S.y, gx, gy, 0
		end
		S.e = math.min(TRACK_SECONDS, S.e + (dt or 0))
		local k = (TRACK_SECONDS > 0) and (S.e / TRACK_SECONDS) or 1
		S.x = S.fx + (S.gx - S.fx) * k
		S.y = S.fy + (S.gy - S.fy) * k
	end
	screenOf[t.key] = S
	actor:xy(S.x - ix, S.y - iy)
end

return M
