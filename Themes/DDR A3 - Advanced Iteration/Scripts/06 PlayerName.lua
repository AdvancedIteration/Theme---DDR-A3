-- PLAYER_NAME : 記録(ハイスコア)に刻まれる名前の制御(→ docs/player-name.md)
--
-- エンジンはスコア確定時(ScreenGameplay の StageFinished)に名前を刻む。
--   EVENT MODE : Profile の LastUsedHighScoreName。空なら "EVNT"
--   通常       : 穴埋め印 "#P1#"。名前入力画面で本名に置き換わる前提だが、
--                このテーマの導線に名前入力画面は無いので、保存時に空文字になる
-- LastUsedHighScoreName は名前入力画面でしか書かれない。
-- そこで、プレイ開始時にテーマがプロファイルの表示名を書き込み、
-- EVENT MODE の記録が "EVNT" ではなく本名で刻まれるようにする。
-- (通常モードの穴埋め印は ScreenProfileSave で StoreRankingName が置き換える。段階 3)

local TAG = "[PlayerName]"

-- 名前として扱わない文字列。
--   ""        : 名前入力を通らなかった記録
--   "EVNT"    : EVENT MODE の既定(LastUsedHighScoreName が空だったとき)
--   "#P1#" 等 : エンジンの穴埋め印(保存時に空文字になるので実機では見ないはず)
--   "P1" "P2" : 旧コードが暫定で入れていた値
local PLACEHOLDERS = { [""] = true, ["EVNT"] = true, ["P1"] = true, ["P2"] = true }

function IsPlaceholderName(name)
	if type(name) ~= "string" then return true end
	if PLACEHOLDERS[name] then return true end
	if string.sub(name, 1, 1) == "#" then return true end
	return false
end

-- pn がこのセッションで使う名前。
-- プロファイルの表示名 → LastUsedHighScoreName → ""(ゲスト)。
function SessionPlayerName(pn)
	local ok, prof = pcall(function() return PROFILEMAN:GetProfile(pn) end)
	if not ok or not prof then return "" end
	local name = prof:GetDisplayName() or ""
	if IsPlaceholderName(name) then
		name = prof:GetLastUsedHighScoreName() or ""
	end
	if IsPlaceholderName(name) then return "" end
	return name
end

-- スコアの持ち主をローカルプロファイルから探す(点数と日時の一致)。
-- 戻り値は (表示名, プロファイル index)。見つからなければ ("", -1)。
-- 段階 1・3 より前の記録は名前が空なので、これでしか持ち主を引けない。
-- 個人側の一覧は 1 チャート 3 件で頭打ち(同点は後ろに回って落ちる)なので、
-- マシン側にだけ残っている古い記録は見つからないことがある。
function MatchHighScoreOwner(songOrCourse, stepsOrTrail, hs)
	if not (songOrCourse and stepsOrTrail and hs and hs.GetScore) then return "", -1 end
	local score = hs:GetScore()
	if not score or score <= 0 then return "", -1 end
	local date = nil
	pcall(function() date = hs:GetDate() end)

	local n = PROFILEMAN:GetNumLocalProfiles() or 0
	for i = 0, n - 1 do
		local prof = PROFILEMAN:GetLocalProfileFromIndex(i)
		if prof then
			local list = prof:GetHighScoreList(songOrCourse, stepsOrTrail)
			local scores = list and list:GetHighScores()
			if type(scores) == "table" then
				for _, s in ipairs(scores) do
					if s and s.GetScore and s:GetScore() == score then
						local same = true
						if date then
							local d = nil
							local ok = pcall(function() d = s:GetDate() end)
							if ok and d then same = (d == date) end
						end
						if same then
							local name = prof:GetDisplayName() or ""
							if not IsPlaceholderName(name) then return name, i end
						end
					end
				end
			end
		end
	end
	return "", -1
end

-- 表示用の名前解決。戻り値は (名前, 出どころ)。名前が "" なら出さない。
--   "score"     : スコア自身に本名が刻まれている(段階 1・3 以降の記録)
--   "profile:N" : 点数と日時の一致でローカルプロファイル N の持ち物と分かった(旧記録)
--   "none"      : 分からない → 空欄("EVNT" や空文字はここに落ちる)
function ResolveHighScoreName(songOrCourse, stepsOrTrail, hs)
	if not hs then return "", "none" end
	local own = nil
	pcall(function() own = hs:GetName() end)
	if type(own) == "string" and not IsPlaceholderName(own) then
		local fill = false
		pcall(function() fill = hs:IsFillInMarker() end)
		if not fill then return own, "score" end
	end
	local name, idx = MatchHighScoreOwner(songOrCourse, stepsOrTrail, hs)
	if name ~= "" then return name, "profile:" .. idx end
	return "", "none"
end

-- 通常モードの記録の穴埋め印("#P1#")を本名に置き換える(段階 3)。
-- エンジンの名前入力画面がやっていることと同じ。スコア確定後(リザルト以降)に呼ぶ。
-- 副作用: 全員分を当て終えると、マシン記録の一覧が MaxHighScoresPerListForMachine(10)件に
-- 切り詰められる(OutFox は遊んだ曲だけでなく全曲に当てる。実機 2026-09-06)。
function ApplyRankingNames(where)
	for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
		local name = SessionPlayerName(pn)
		if name ~= "" then
			local ok, err = pcall(function() GAMESTATE:StoreRankingName(pn, name) end)
			Trace(string.format("%s %s StoreRankingName '%s' %s (%s)", TAG, ToEnumShortString(pn), name,
				ok and "ok" or ("失敗: " .. tostring(err)), tostring(where)))
		end
	end
end

-- マシン記録を今すぐ保存する。既定では終了時(と EVENT MODE の 3 曲ごと)にしか保存されず、
-- クラッシュするとその日のマシン記録だけが消えるため、個人記録と同じく毎曲保存する。
function SaveMachineProfileNow(where)
	local ok, err = pcall(function() PROFILEMAN:SaveMachineProfile() end)
	Trace(string.format("%s SaveMachineProfile %s (%s)", TAG, ok and "ok" or ("失敗: " .. tostring(err)), tostring(where)))
end

-- 参加中の全プレイヤーについて LastUsedHighScoreName を表示名に揃える。
-- 何度呼んでも無害(違うときだけ書く)。書いたときだけログに出す。
-- where はログ用(どこから呼ばれたか)。
function ApplySessionHighScoreName(where)
	local players = GAMESTATE:GetHumanPlayers()
	for _, pn in ipairs(players) do
		local pnStr = ToEnumShortString(pn)
		local name = SessionPlayerName(pn)
		local prof = PROFILEMAN:GetProfile(pn)
		if name == "" then
			Trace(string.format("%s %s 名前なし(ゲスト)。LastUsedHighScoreName は触らない (%s persistent=%s)",
				TAG, pnStr, tostring(where), tostring(PROFILEMAN:IsPersistentProfile(pn))))
		elseif prof then
			local cur = prof:GetLastUsedHighScoreName() or ""
			if cur ~= name then
				prof:SetLastUsedHighScoreName(name)
				Trace(string.format("%s %s LastUsedHighScoreName '%s' -> '%s' (%s persistent=%s)",
					TAG, pnStr, cur, name, tostring(where), tostring(PROFILEMAN:IsPersistentProfile(pn))))
			end
		end
	end
end
