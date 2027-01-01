-- =============================================================
-- CUT2(タイミング別カット 2 = 4 分と 8 分だけ残す)(2026-10-01)
--
-- 本家 DDR A3: CUT1 = 4 分だけ / CUT2 = 4 分と 8 分だけ。どちらもアシスト扱い
-- (矢印が 1 つでも消えたらフルコンボ不可・クリアランプは紫。消えなければアシスト無しと同じ)。
-- スコアは「消えた矢印のぶん減る」= 分母は元の譜面のまま(bemaniwiki A3 基礎知識)。
-- → StatsEngine の分母は元から譜面のレーダー値なので**スコアの補正は要らない**。
--
-- エンジンに「8 分まで残す」モディファイアは無い(CUT1 はエンジンの little)。そこで:
--   ・選択の目印 = **dizzyholds**(Dizzy が 0 なら何の効果も無い)。metrics の Cut 行の 3 つ目が付ける。
--     プロファイルの既定モディファイアと記録の GetModifiers に残るので、選択の保存と
--     ランプ / FC のアシスト判定(文字列で "dizzyholds" を探す)にそのまま使える。
--   ・譜面 = 曲の頭に Player:GetNoteData() を読み、8 分の格子に乗らない行を消して
--     SetNoteDataFromLua で書き戻す(ScreenGameplay decorations/Cut2)。
-- IMPORTANT: **ショックアロー(Mine)は消さない。** ShockArrow が曲頭に読む行数と食い違うと
--            消えた行が「避けた = O.K.」に数えられるため。
-- IMPORTANT: `CUT2_ENABLE = false` で譜面の間引きを止める(選択と表示は残る)。
-- =============================================================

CUT2_ENABLE = true
CUT2_TRACE  = false
CUT2_GRID   = 2        -- 1 拍あたりの格子(2 = 8 分)。CUT1 は 1 に相当
CUT2_EPS    = 0.01     -- 格子からのずれの許容(拍 x CUT2_GRID の単位)

function Cut2Supported()
	return not (type(DDRCompatSMFamily)=="function" and DDRCompatSMFamily())
end

-- そのプレイヤーが CUT2 を選んでいるか(今のモディファイアに目印があるか)
function Cut2Active(pn)
	if not Cut2Supported() then return false end
	local ok, r = pcall(function()
		local po = GAMESTATE:GetPlayerState(pn):GetPlayerOptions("ModsLevel_Current")
		if po.DizzyHolds then
			local v = po:DizzyHolds()
			if type(v) == "boolean" then return v end
		end
		local s = string.lower(GAMESTATE:GetPlayerState(pn):GetPlayerOptionsString("ModsLevel_Current") or "")
		return string.find(s, "dizzyholds", 1, true) ~= nil
	end)
	return ok and r == true
end

local function OnGrid(beat)
	if type(beat) ~= "number" then return true end
	local v = beat * CUT2_GRID
	return math.abs(v - math.floor(v + 0.5)) < CUT2_EPS
end

-- 8 分の格子に乗らないノーツを除いた新しい表と、消した件数を返す。
-- フリーズは頭の拍で判断し、尾が別の項目で来る場合は頭と一緒に消す。
function Cut2Filter(nd)
	local out, removed = {}, 0
	local deadTails = {}
	for _, e in ipairs(nd) do
		local t = e[3]
		if t ~= "TapNoteType_HoldTail" and t ~= "TapNoteType_Mine" and not OnGrid(e[1]) then
			removed = removed + 1
			if type(e[5]) == "number" and e[5] > 0 then
				deadTails[tostring(e[2]) .. "@" .. string.format("%.3f", e[1] + e[5])] = true
			end
		end
	end
	for _, e in ipairs(nd) do
		local t = e[3]
		if t == "TapNoteType_Mine" then
			out[#out + 1] = e
		elseif t == "TapNoteType_HoldTail" then
			if deadTails[tostring(e[2]) .. "@" .. string.format("%.3f", e[1])] then
				removed = removed + 1
			else
				out[#out + 1] = e
			end
		elseif OnGrid(e[1]) then
			out[#out + 1] = e
		end
	end
	return out, removed
end
