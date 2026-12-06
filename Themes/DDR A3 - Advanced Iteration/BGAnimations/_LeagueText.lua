-- GOLDEN LEAGUE のパネルで使う**言語まわり**。→ docs/golden-league.md
--
-- ログイン画面のパネル(`_LeaguePanel.lua`)と結果発表のパネル(`_LeagueResultPanel.lua`)の
-- **両方が読む**。言い回しを 2 か所に書かないための共有モジュール。
--
--   local M = (loadfile(THEME:GetPathB("", "_LeagueText")))()
--   M.TXT / M.LP / M.DateStr(day) / M.PeriodStr(d) / M.RemainStr(d)
--
-- IMPORTANT: BGAnimation なので **Ctrl+F2 で言い回しを直せる**(Scripts に置かない理由)。
-- IMPORTANT: `THEME:GetPathB` は**前方一致**。`_League` で始まる 4 つ
--   (`_LeaguePanel` / `_LeagueResultPanel` / `_LeagueScoreBand` / `_LeagueText`)は
--   互いに前方一致しない名前にしてある。似た名前を足すときは注意。

local function LangPrefix()
	-- IMPORTANT: `Language()`(Scripts/04 Other.lua)が返すのは **"jp_" / "en_" / "kor_"**
	--   の接尾辞そのもの。言語名ではない。
	-- 韓国語は専用の画像・作成済みフォントを使用する(2026-11-04)。
	local lang = (type(Language) == "function") and Language() or "jp_"
	if lang == "jp_" then return "jp_" end
	if lang == "kor_" then return "kor_" end
	return "en_"
end
local LP = LangPrefix()

-- 文言。韓国語も画像と同じ言語へ切り替える。英語の言い回しは本家の
-- `参考_ログイン画面英語.png` から採った(Entry Period / Advance Border /
-- ACCUMULATED LEAGUE SCORE / Class)。
local TXT = (LP == "jp_") and {
	title  = "第%s回 GOLDEN LEAGUE A3",
	period = "開催期間",
	adv    = "アドバンスボーダー",
	rate   = "レート",
	class  = "クラス",
	total  = "累計 LEAGUE SCORE %d",
	-- アドバンスボーダーを期間内に達成したときの表示(2026-09-13 ユーザー指定)
	done   = "  突破!",
	days   = "残り %d 日",
	songs  = "あと %d 曲",
	dash   = " ～ ",
	week   = { "日", "月", "火", "水", "木", "金", "土" },
	ord    = function(n) return tostring(n) end,
} or (LP == "kor_") and {
	title  = "제%s회 GOLDEN LEAGUE A3",
	period = "개최 기간",
	adv    = "승격 기준선",
	rate   = "레이트",
	class  = "클래스",
	total  = "누적 LEAGUE SCORE %d",
	done   = "돌파!",
	days   = "%d일 남음",
	songs  = "%d곡 남음",
	dash   = " ~ ",
	week   = { "일", "월", "화", "수", "목", "금", "토" },
	ord    = function(n) return tostring(n) end,
} or {
	title  = "GOLDEN LEAGUE A3 %s",
	period = "Entry Period",
	adv    = "Advance Border",
	rate   = "Rate",
	class  = "Class",
	total  = "ACCUMULATED LEAGUE SCORE %d",
	done   = "CLEARED!",
	days   = "%d days left",
	songs  = "%d songs left",
	dash   = " ~ ",
	week   = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" },
	ord    = function(n)
		-- 1st / 2nd / 3rd / 4th …(11th〜13th は th)
		local t, h = n % 10, n % 100
		if h >= 11 and h <= 13 then return n .. "th" end
		if t == 1 then return n .. "st" end
		if t == 2 then return n .. "nd" end
		if t == 3 then return n .. "rd" end
		return n .. "th"
	end,
}

-- IMPORTANT: 1970-01-01 は **木曜**。よって曜日は `(通算日 + 4) % 7`(0 = 日曜)。
local function DateStr(day)
	if type(day) ~= "number" or type(LeagueCivilFromDay) ~= "function" then
		return "----.--.--"
	end
	local y, m, d = LeagueCivilFromDay(day)
	local w = (math.floor(day) + 4) % 7
	return string.format("%04d.%02d.%02d(%s)", y, m, d, TXT.week[w + 1])
end

local function PeriodStr(d)
	if not d.startDay then return "-" end
	return DateStr(d.startDay) .. TXT.dash .. DateStr(d.endDay)
end

local function RemainStr(d)
	if d.songsLeft then return string.format(TXT.songs, d.songsLeft) end
	if d.daysLeft then
		-- 英語の 1 日だけ単数形にする
		if LP == "en_" and d.daysLeft == 1 then return "1 day left" end
		return string.format(TXT.days, d.daysLeft)
	end
	return ""
end

return {
	LP = LP,
	TXT = TXT,
	DateStr = DateStr,
	PeriodStr = PeriodStr,
	RemainStr = RemainStr,
}
