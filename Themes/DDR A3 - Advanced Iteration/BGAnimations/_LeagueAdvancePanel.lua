-- GOLDEN LEAGUE : アドバンスボーダー突破のアナウンス(2026-09-17)。→ docs/golden-league.md
--
-- ログアウト画面(`ScreenDataSaveSummary`)で、**この回のプレイでアドバンスボーダーに届いた**
-- プレイヤーにだけ出す(判定は `LeagueAdvanceCrossed(pn)`。Scripts/07 League.lua)。
-- 408x252 の筐体枠に、突破先ランク・選択言語別の内側を重ねる。
-- 動き(中央から縦に展開 / 退場)は「開催中」「結果発表」のパネルと同じ。
--
-- クラスの画像: 「突破」はアドバンスボーダー(= 次のクラスへの線)への到達なので
--   **越えた先のクラス**の画像(2026-09-17 ユーザー確定):
--   所属なし → bronze / BRONZE → silver / SILVER → gold / GOLD(維持線)→ gold。
-- 呼び方(位置・大きさ・描画順は**引数**で渡す。`..{ InitCommand = }` で上書きしない):
--   LoadActor(THEME:GetPathB("", "_LeagueAdvancePanel"), pn,
--             { x = .., y = .., zoom = 0.667, draworder = 200 })
--   panel:playcommand("LeagueShow", { d = <LeagueAdvanceCrossed の戻り値> })

local pn, opts = ...
opts = opts or {}

-- === 調整値 ==================================================================
local OPEN_SEC   = opts.opensec or 0.1     -- 中央から広がる秒数(退場と同じ速さ)
local OFF_SLEEP  = 0.3                     -- 退場: プロファイルのフレーム(BG01/BG02)と同じ
local OFF_SEC    = 0.1

local G = "GoldenLeague/advance_"
local frame = Model() == "blue_" and "White" or "Gold"
local language = ({jp_="JP", en_="EN", kor_="KO"})[Language()] or "EN"

local function TargetRank(rank)
	rank = tonumber(rank) or 0
	if rank >= 2 then return "Gold" end
	if rank == 1 then return "Silver" end
	return "Bronze"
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
	Name = "Frame",
	Texture = THEME:GetPathG("", G .. "Frame-" .. frame .. ".png"),
	InitCommand=function(s) s:zoomto(408,252) end,
}

t[#t+1] = Def.Sprite{
	Name = "Image",
	-- 内側の左上は枠の左上から (21,36)。両レイヤーを親で一緒に伸縮する。
	InitCommand=function(s) s:halign(0):valign(0):xy(21-204,36-126) end,
	LeagueFillCommand=function(s, p)
		local file = G .. TargetRank(p.d.rank) .. "-" .. language .. ".png"
		s:Load(THEME:GetPathG("", file))
		s:zoomto(364,206)
	end,
}

return t
