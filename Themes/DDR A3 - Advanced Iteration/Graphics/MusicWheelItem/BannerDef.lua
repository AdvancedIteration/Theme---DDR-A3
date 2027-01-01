-- =============================================================
-- DDR SELECTION のフォルダの「広告つきバナー」(本家 A3 の選曲画面)
-- 置き場所: Graphics\MusicWheelItem\BannerDef.lua(画像は同じ階層の FolderBanner/。同名のファイルとフォルダを並べないための名前)
--
-- 閉じているワイドバー(SectionCollapsed)の下に、フォルダごとのバナーを出す。
-- **選択するものではなく、ただ表示されているだけ**(2026-09-23 ユーザー指定)。
-- 展開中は SectionExpanded で同じ絵と枠を一緒にフェードアウトする。
--
-- 使う側:
--   Graphics/MusicWheelItem SectionCollapsed NormalPart.lua … 絵を出す
--   Graphics/MusicWheelItem/GridPad.lua                    … 後続の項目を押し下げる
--
-- IMPORTANT: 画像のファイル名は **フォルダ名ではなく短い安全な名前**にしてある。
--   フォルダ名は `[1998-2001] …` のように `[` を含み、GetPathG の前方一致(ワイルドカード)
--   で扱えるか不明なため。対応は下の BANNER_OF の 1 か所だけ。
--   名前は互いに前方一致しないものを選ぶ(`a` は `anniv` に当たるので使わない)。
-- IMPORTANT: 素材の作り直しは `Tools_selectionbanner.py`(インストール直下)。
--   出力 `検証/SELECTION/banner/out/FolderBanner/<フォルダ名>.png` をここへコピーして改名する。
-- =============================================================

local M = {}

-- 調整値(内側フレーム座標。内側フレームは zoom 1.8 / フォーカス中 2.2 なので、
-- 画面上の大きさは「値 x 1.8 x ホイールの zoom 0.4」)。
-- ワイドバー gold_normal.png は 614x51 を zoom 0.91 = 558.74 x 46.41(中心 y 2)。
M.EVENT_SCALE  = 0.75 -- Match the reference relative to the screen width.
M.BANNER_W     = 614 * 0.91 * 1.05    -- バナーの幅(ワイドバーの105％)
M.BANNER_TOP   = 2 + 51 * 0.91 / 2     -- バナーの上端の y(eventバーの下端へ密着)
M.BANNER_EXTRA = (105 + 237) * M.EVENT_SCALE - 105    -- 後続の項目を押し下げる量(ホイール単位。1 スロット = 105)
                        -- = バナーの高さ(566 / 4.573 = 124 x 1.8 ≒ 223)+ 隙間
-- Cursor rests 20% down the banner, matching the reference's upper-side arrows.
M.EVENT_HEIGHT = M.BANNER_W * (220 / 1000)
M.BANNER_CURSOR_Y = M.BANNER_TOP + M.EVENT_HEIGHT * 0.20
-- Only a focused banner grows from the ordinary scale of 1.8 to 2.2.
M.EVENT_FOCUS_EXTRA = (2.2 - 1.8) * M.EVENT_SCALE * (M.BANNER_TOP + M.EVENT_HEIGHT)
M.ENABLE       = true   -- false でバナーも押し下げも止める(切り分けの第一手)

-- フォルダ名(Other/SongManager PreferredSongs.txt の --- 行)→ 画像名
M.BANNER_OF = {
	["DDR 20th Anniversary songs"]                  = "anniv",
	["[1998-2001] DanceDanceRevolution 1st - 5th"]  = "y1998",
	["[2001-2002] DDRMAX - DDR EXTREME"]            = "y2001",
	["[2006-2007] DDR SuperNOVA"]                   = "y2006",
	["[2008-2011] DDR X"]                           = "y2008",
	["[2013-] DanceDanceRevolution - DDR A"]        = "y2013",
	["Celebration"]                                 = "celeb",
}

-- バナーを出すソート。DDR SELECTION は唯一の Preferred カテゴリ。
local function IsSelectionSort()
	-- 自前ホイールのSet中はカテゴリを使う。古いエンジンSortOrderを見ない。
	if LEVEL_WHEEL_SETTING == true then return CUSTOM_SONG_CATEGORY == "CatSelection" end
	local ok, s = pcall(function() return GAMESTATE:GetSortOrder() end)
	return ok and s == "SortOrder_Preferred"
end
M.IsSelectionSort = IsSelectionSort

local pathCache = {}
-- フォルダ名 → 画像のフルパス。無ければ nil(optional で引くので起動は止まらない)。
function M.PathFor(sectionName)
	if not M.ENABLE or sectionName == nil then return nil end
	if CUSTOM_SONG_CATEGORY=="CatEvent" then
		if EVENT_SORT_ENABLE then return EventBannerPath(sectionName) end
		return nil
	end
	if type(PickupDescription)=="function" and CUSTOM_SONG_CATEGORY=="CatPickup" then
        local name=sectionName=="FIRST STEP" and "pu_firststep" or (sectionName=="NEXT STEP" and "pu_nextstep")
        if name then return THEME:GetPathG("","MusicWheelItem/FolderBanner/"..name..".png") end
        return nil
    end
    local key = M.BANNER_OF[sectionName]
	if key == nil then return nil end
	if pathCache[key] == nil then
		local ok, p = pcall(function()
			return THEME:GetPathG("", "MusicWheelItem/FolderBanner/" .. key .. ".png", true)
		end)
		pathCache[key] = (ok and type(p) == "string" and p ~= "") and p or false
		if pathCache[key] == false then
		end
	end
	return pathCache[key] or nil
end

function M.ZoomFor(sprite)
	local w, h = sprite:GetWidth(), sprite:GetHeight()
	local z = (w and w > 0) and (M.BANNER_W / w) or .5
	if CUSTOM_SONG_CATEGORY == "CatEvent" and h and h > 0 then
		return math.min(z, M.EVENT_HEIGHT / h)
	end
	return z
end

function M.LoadFor(sprite, sectionName, path)
	if not path or sprite.loaded == path then return path end
	if CUSTOM_SONG_CATEGORY ~= "CatEvent" then
		sprite:Load(path)
		sprite.loaded = path
		return path
	end
	-- A failed local override can still fall back to the distributed PNG.
	for i=1,2 do
		if not path then break end
		if pcall(function() sprite:Load(path) end) and sprite:GetWidth() > 0 then
			sprite.loaded = path
			return path
		end
		sprite.loaded = nil
		path = EventBannerFailed(sectionName, path)
	end
	return nil
end

-- Keep the header, cursor and grid anchored to the same outer rectangle.
-- The parent animates both layers, including at the start of an opening.
function M.SetBanner(container, sectionName, path)
	local art = container:GetChild("Art")
	local frame = container:GetChild("EventFrame")
	frame:visible(false)
	container.bannerPath = M.LoadFor(art, sectionName, path)
	if not container.bannerPath then return false end
	local height
	if CUSTOM_SONG_CATEGORY == "CatEvent" and DDREvents and DDREvents.LayoutBanner then
		height = DDREvents.LayoutBanner(art, frame, 0, 0, M.BANNER_W, M.EVENT_HEIGHT)
	else
		local z = M.ZoomFor(art)
		art:xy(0,0):zoom(z):visible(true)
		height = art:GetHeight()*z
	end
	if not height then container.bannerPath = nil return false end
	container.closeCenterY = M.BANNER_TOP + height/2
	container:xy(0,container.closeCenterY):zoomy(1)
	return true
end

function M.WantFor(sectionName)
	if not M.ENABLE then return false end
	if CUSTOM_SONG_CATEGORY~="CatEvent" and not IsSelectionSort() and CUSTOM_SONG_CATEGORY~="CatPickup" then return false end
	return M.PathFor(sectionName) ~= nil
end

-- =============================================================
-- 曲ジャケット上部のピンク帯(バージョン名。本家 A20 の意匠。2026-09-23)
-- =============================================================
-- DDR SELECTION のソートでだけ出す(他のソートでは出さない)。
-- 20th Anniversary / Celebration のフォルダの曲には出さない(ユーザー指定)。
-- 素材: Graphics/MusicWheelItem/VersionBand/<名前>.png(512x104。帯は上の 47px、下はロゴのはみ出し)。
-- IMPORTANT: 名前に前方一致の親子がある(X / X2 / X3、SuperNOVA / SuperNOVA2、DDRMAX / DDRMAX2)。
--   **必ず `.png` まで付けて引く**(`X.png` は `X2.png` に前方一致しない)。
M.BAND_W   = 207    -- 帯の幅(曲カード gold_card.png 220 x 0.94 = 207 = カードと同じ幅)
M.BAND_TOP = -85.5  -- 帯の上端の y(カードの上端 = -182/2 x 0.94)
M.BAND_ENABLE = true

-- 曲のグループフォルダ(Songs/ 直下)→ 画像名
M.BAND_OF = {
	["01 - DDR 1st"]           = "1stMIX",
	["02 - DDR 2ndMIX"]        = "2ndMIX",
	["03 - DDR 3rdMIX"]        = "3rdMIX",
	["04 - DDR 4thMIX"]        = "4thMIX",
	["05 - DDR 5thMIX"]        = "5thMIX",
	["06 - DDR MAX"]           = "DDRMAX",
	["07 - DDR MAX2"]          = "DDRMAX2",
	["08 - DDR EXTREME"]       = "EXTREME",
	["09 - DDR SuperNOVA"]     = "SuperNOVA",
	["10 - DDR SuperNOVA2"]    = "SuperNOVA2",
	["11 - DDR X"]             = "X",
	["12 - DDR X2"]            = "X2",
	["13 - DDR X3 VS 2ndMIX"]  = "X3",
	["14 - DDR 2013"]          = "2013",
	["15 - DDR 2014"]          = "2014",
	["16 - DDR A"]             = "A",
}
-- These approved songs have absolute assignments, including nine deliberate
-- no-band entries. Additional txt songs use exact group-name matching only.
local fixedByPath = assert(loadfile(THEME:GetPathG("", "MusicWheelItem/SelectionBandSongs.lua")))()
function M.BandKeyFor(song)
    if not song then return nil end
    local key=type(DDRSelectionSongKey)=="function" and DDRSelectionSongKey(song:GetSongDir())
    if key and fixedByPath[key]~=nil then return fixedByPath[key] end
    return M.BAND_OF[song:GetGroupName()]
end

local bandCache = {}
-- 曲 → 帯のフルパス。出さない曲 / 無い素材 / DDR SELECTION 以外のソート では nil。
function M.BandPathFor(song)
	if not M.BAND_ENABLE or song == nil then return nil end
	if not IsSelectionSort() then return nil end
	-- Only songs registered in the txt are eligible; fixed per-song assignments win.
	local bucket = nil
	if type(DDRSelectionBucket) == "function" then
		pcall(function() bucket = DDRSelectionBucket(song) end)
	end
	if bucket == nil then return nil end
	local key = M.BandKeyFor(song)
	if not key then return nil end
	if bandCache[key] == nil then
		local ok, p = pcall(function()
			return THEME:GetPathG("", "MusicWheelItem/VersionBand/" .. key .. ".png", true)
		end)
		bandCache[key] = (ok and type(p) == "string" and p ~= "") and p or false
		if bandCache[key] == false then Trace("[FolderBanner] 帯の画像が見つかりません: " .. key) end
	end
	return bandCache[key] or nil
end

return M
