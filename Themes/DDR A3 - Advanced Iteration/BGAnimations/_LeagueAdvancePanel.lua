-- GOLDEN LEAGUE : アドバンスボーダー突破のアナウンス(2026-09-17)。→ docs/golden-league.md
--
-- ログアウト画面(`ScreenDataSaveSummary`)で、**この回のプレイでアドバンスボーダーに届いた**
-- プレイヤーにだけ出す(判定は `LeagueAdvanceCrossed(pn)`。Scripts/07 League.lua)。
-- 画像は `Graphics/GoldenLeague/advance_{gold,silver,bronze}.png`(408x252)。
-- **frame.png と丸ごと入れ替わる単独のパネル**(自前の金枠とタブを持つ)。
-- 動き(中央から縦に展開 / 退場)は「開催中」「結果発表」のパネルと同じ。
--
-- クラスの画像: 「突破」はアドバンスボーダー(= 次のクラスへの線)への到達なので
--   **越えた先のクラス**の画像(2026-09-17 ユーザー確定):
--   所属なし → bronze / BRONZE → silver / SILVER → gold / GOLD(維持線)→ gold。
--   逆(今のクラス)にしたければ `ImageFor` の対応を 1 段ずらす。
-- 英語表示でも同じ画像(英語版の素材は無い。ユーザー確定)。
--
-- 呼び方(位置・大きさ・描画順は**引数**で渡す。`..{ InitCommand = }` で上書きしない):
--   LoadActor(THEME:GetPathB("", "_LeagueAdvancePanel"), pn,
--             { x = .., y = .., zoom = 0.667, draworder = 200 })
--   panel:playcommand("LeagueShow", { d = <LeagueAdvanceCrossed の戻り値> })

local pn, opts = ...
opts = opts or {}

-- === 調整値 ==================================================================
local IMG_W      = 408                     -- 画像の実寸で出す(frame.png と同じ幅)
local IMG_Y      = 0                       -- フレーム中央からの縦のずれ(frame ローカル px)
local OPEN_SEC   = opts.opensec or 0.1     -- 中央から広がる秒数(退場と同じ速さ)
local OFF_SLEEP  = 0.3                     -- 退場: プロファイルのフレーム(BG01/BG02)と同じ
local OFF_SEC    = 0.1

local G = "GoldenLeague/"

-- クラス(0..3)-> 画像名。IMPORTANT: `GoldenLeague/advance` は前方一致で 3 枚に当たるので**フルネーム**。
local function ImageFor(rank)
	rank = tonumber(rank) or 0
	if rank >= 2 then return "advance_gold.png" end     -- SILVER → GOLD / GOLD の維持線
	if rank == 1 then return "advance_silver.png" end   -- BRONZE → SILVER
	return "advance_bronze.png"                         -- 所属なし → BRONZE
end

local t = Def.ActorFrame{
	InitCommand=function(s)
		s:visible(false)
		s:xy(opts.x or 0, opts.y or 0)
		s:zoom(opts.zoom or 1)
		if opts.draworder then s:draworder(opts.draworder) end
	end,
	LeagueShowCommand=function(s, params)
		local d = params and params.d
		if type(d) ~= "table" then return end
		s:visible(true)
		s:zoomy(0):linear(OPEN_SEC):zoomy(opts.zoom or 1)
		s:playcommand("LeagueFill", { d = d })
	end,
	LeagueCloseCommand=function(s)
		s:stoptweening():linear(OFF_SEC):zoomy(0):queuecommand("LeagueHide")
	end,
	LeagueHideCommand=function(s)
		s:stoptweening():visible(false)
	end,
	OffCommand=function(s)
		s:stoptweening():sleep(OFF_SLEEP):linear(OFF_SEC):zoomy(0)
	end,
}

t[#t+1] = Def.Sprite{
	Name = "Image",
	InitCommand=function(s) s:xy(0, IMG_Y):visible(false) end,
	LeagueFillCommand=function(s, p)
		local file = G .. ImageFor(p.d.rank)
		local path = THEME:GetPathG("", file, true)
		if not path or path == "" then
			Trace("[LeagueAdvance] 画像が見つかりません: " .. file)
			s:visible(false) return
		end
		s:Load(path)
		s:zoomto(IMG_W, IMG_W * s:GetHeight() / s:GetWidth()):visible(true)
	end,
}

return t
