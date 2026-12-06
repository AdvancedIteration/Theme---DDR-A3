-- ゲーム開始前の画面(タイトル / デモ等)でカードを受ける常駐部品。→ Scripts/07 Card.lua
-- ScreenSystemLayer overlay.lua が 1 つだけ読む。通常の入力は登録guardのSystemLayer受付が先取りする。
-- 画面ごとのコールバックはguardを使えない場合のフォールバック。
--   タイトルは PersistScreens で使い回されるので、同じ画面に 2 回張らないよう弱参照で覚える。
-- IMPORTANT: 新規ファイル + 常駐レイヤーなので反映には再起動が要る。

local HOOKED = setmetatable({}, { __mode = "k" })

return Def.ActorFrame {
	Name = "CardListener",
	ScreenChangedMessageCommand = function(self)
		-- キャンセル復帰は画面変更時に解除する。遅延Hookでは新しい受付を消さない。
		local top = SCREENMAN:GetTopScreen()
		if type(CardIsPreGameScreen) == "function" and top and CardIsPreGameScreen(top:GetName()) and not CARD_BUSY then
			if type(CardClearPending) == "function" then CardClearPending("開始前の画面に復帰") else CARD_PENDING = nil end
		end
		self:stoptweening():sleep(0.05):queuecommand("CardHook")
	end,
	CardHookCommand = function(self)
		if type(CardIsPreGameScreen) ~= "function" then return end
		local top = SCREENMAN:GetTopScreen()
		if not top then return end
		local name = top:GetName()
		if not CardIsPreGameScreen(name) then return end
		if HOOKED[top] then return end
		local ok, err = pcall(function()
			top:AddInputCallback(function(event) CardPreGameInput(event) end)
		end)
		if ok then HOOKED[top] = true end
		if type(CardTrace) == "function" then
			CardTrace(string.format("%s に受け口を張りました ok=%s %s", tostring(name), tostring(ok), ok and "" or tostring(err)))
		end
	end,
	-- 白が閉じ切ったら言語選択へ(本家と同じくそこからログイン画面)。
	-- IMPORTANT: 待ちは**別の子アクター**に積む。親は ScreenChanged のたびに stoptweening するので、
	--   白の最中にアトラクトのタイマーで画面が進むと待ちが消えて遷移しなかった(2026-09-18 実機)。
	Def.Actor {
		CardGoLoginMessageCommand = function(self, params)
			local wait = (params and tonumber(params.delay)) or math.max(CARD_PASS_CLOSE_SEC or 0.25,
				(CARD_PASS_SOUND_SECONDS or 1.470408163265306) + (CARD_PASS_AFTER_SOUND or 0.5))
			self:stoptweening():sleep(wait):queuecommand("CardGo")
		end,
		CardGoCommand = function(self)
			-- IMPORTANT: HOW TO PLAY / デモは画面が持つ仮の曲を GAMESTATE の現在の曲にしている。
			--   そのまま SetNewScreen すると画面(と曲)が消えた後もエンジンが毎フレームその曲の
			--   TimingData を読み、EXCEPTION_ACCESS_VIOLATION で落ちた(2026-09-18 実機。
			--   GameSoundManager::Update -> UpdateSongPosition -> GetBeatAndBPSFromElapsedTime)。
			--   先に現在の曲を外す。
			pcall(function()
				for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do GAMESTATE:SetCurrentSteps(pn, nil) end
			end)
			local okSong, errSong = pcall(function() GAMESTATE:SetCurrentSong(nil) end)
			CardTrace("現在の曲を外しました ok=" .. tostring(okSong) .. (okSong and "" or (" " .. tostring(errSong))))
			local ok, err = pcall(function()
				GAMESTATE:ApplyGameCommand("applydefaultoptions")
				GAMESTATE:ApplyGameCommand("playmode,regular")
				SCREENMAN:SetNewScreen(CARD_NEXT_SCREEN or "ScreenSelectLanguage")
			end)
			CARD_BUSY = false
			if not ok then
				if type(CardClearPending) == "function" then CardClearPending("言語選択への遷移失敗") else CARD_PENDING = nil end
				Trace("[Card] 言語選択へ移れませんでした: " .. tostring(err))
				MESSAGEMAN:Broadcast("ScreenCover", { op = "open" })
			else
				CardTrace("言語選択へ移ります")
			end
		end,
	},
}
