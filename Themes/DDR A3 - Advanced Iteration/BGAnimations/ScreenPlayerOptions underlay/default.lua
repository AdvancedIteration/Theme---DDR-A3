local closeSoundPlayed = false
local function PlayOptionsCloseSound()
    if closeSoundPlayed then return end
    closeSoundPlayed = true
    SOUND:PlayOnce(THEME:GetPathS("ScreenSelectMusic","swoosh"))
end

local t = Def.ActorFrame{
    -- Off begins before WaitForChildrenBeforeTweeningOut; out.On begins afterwards.
    OffCommand=function()
        MESSAGEMAN:Broadcast("SelectionOptionsClosing")
    end,
	Def.Quad{
		InitCommand=function(s) s:diffuse(color("0,0,0,0.5")):FullScreen() end,
		OnCommand=function(s) closeSoundPlayed=false; s:diffusealpha(0):sleep(0.1):linear(0.2):diffusealpha(0.5) end,
		OffCommand=function(s) s:linear(0.2):diffusealpha(0) end,
	};
};


t[#t+1] = LoadActor(THEME:GetPathS("ScreenSelectMusic","swoosh"))..{
	OnCommand=cmd(queuecommand,"Play");
	PlayCommand=cmd(play);
};

for _,pn in pairs(GAMESTATE:GetEnabledPlayers()) do
	t[#t+1] = LoadActor("options.lua",pn)..{
		InitCommand=function(s) s:zoom(0.667):xy(pn==PLAYER_1 and _screen.cx-143 or _screen.cx+143,_screen.cy-160.5) end,
	};
end;

-- DAN_MODE : 変更できない行(行名が Dan で終わる)で左右キーを押したら
-- ブザーを鳴らす。行の値そのものは選択肢が 1 つしか無いので動かない。
--
-- CONSTANT : CONSTANT 行が OFF の間、CONSTANT TIME 行をロックする(本家 DDR WORLD の
-- 「矢印の表示時間」と同じ。赤枠は options.lua の IsLockedRow)。こちらは選択肢が 291 個あるので
-- エンジンは左右で動かしてしまう。毎フレームの見張りで「ロック中に動いたら前フレームの位置へ
-- SetChoiceInRowWithFocus で戻す」ことで値を固定し、戻したときに震え(LockedRowInvalid)を出す。
-- 戻すのは 2 段構え: 入力コールバック(エンジン処理後に呼ばれるので即座に戻せる。長押しの Repeat も)と、
-- 順序に依存しないための毎フレームの見張り。表示側(options.lua)はロック中、フォーカスではなく
-- CONSTANT_MS_FOCUS の固定値を描くので、動いた瞬間の値が一瞬見えることも無い(→ docs/constant.md)。
-- 見張りが出す CONSTANT_MS_FOCUS[pn](0 始まり)を OptionRowConstantMs の SaveSelections が使う
-- (SelectOne 行は左右で「選択」も動くため、list ではなく固定したフォーカスを保存する)。
CONSTANT_MS_FOCUS = {}
-- CONSTANT : APPEARANCE が HIDDEN / SUDDEN / STEALTH の間は CONSTANT 行もロックする(2026-10-28。
-- APPEARANCE が優先)。表示は OFF の赤枠(options.lua)、フォーカスは直前の位置に固定して保存値を残す
-- = 外れたら元の ON / OFF に戻る(アシスト 3 行と同じ)。表示時間の行も同じ間ロックする。
-- 見張りが出す CONSTANT_ROW_FOCUS[pn](0 = OFF / 1 = ON)を OptionRowConstant の SaveSelections が使う。
CONSTANT_ROW_FOCUS = {}
local OPTIONS_CLOSE_ON_WRAP = true
local CONSTANT_LOCK_BUZZ = true   -- ロック中に左右を押したときブザーを鳴らす

-- ASSIST : フレアゲージ選択中は アシスト 3 行(Cut / Freeze / Jump)も同じ作法で固定する。
-- 表示(赤枠・白文字・強制値)は options.lua、実効値の確定は OptionRowGauge の
-- SaveSelections と ScreenGameplay decorations の保険。ここは移動を阻むだけ。
-- IMPORTANT: この 3 行は metrics の list 行なので、エンジンは左右で「選択値」も動かす。
-- SetChoiceInRowWithFocus で戻せるのはフォーカスだけ = 裏で選択値がずれる。
-- そのずれは上記の 2 か所が打ち消しモディファイアで上書きするので実害は無い。
local ASSIST_LOCK_BUZZ = true

-- IMPORTANT: SetUpdateFunction は ActorFrame のメソッド。Def.Actor には無く、
-- "attempt to call a nil value (method 'SetUpdateFunction')" で見張りが動かなかった(実績 2026-09-04)。
t[#t+1] = Def.ActorFrame{
	OnCommand = function(self)
		local screen = SCREENMAN:GetTopScreen()
		if not screen then return end

		-- 行名 → index。画面生成後に 1 回だけ探す(見つからなければ CONSTANT の行が無い画面)
		local constIdx, msIdx = nil, nil
		local appIdx = nil            -- CONSTANT : APPEARANCE 行(行名 AppearancePlus)
		local gaugeIdx = nil          -- ASSIST : ゲージ行(行名 Gauge。段位は GaugeDan なので見つからない)
		local assistIdx = {}          -- ASSIST : Cut / Freeze / Jump の行 index
		local assistName = {}         -- ASSIST : [行 index] = 行名
		local ASSIST = FLARE_FORCED_ASSIST_CHOICE or {}
		local function FindRows()
			DANCESTAGE_ROW_INDEX=nil
			constIdx, msIdx, appIdx, gaugeIdx, assistIdx, assistName = nil, nil, nil, nil, {}, {}
			for i = 0, 40 do
				local ok, name = pcall(function() return screen:GetOptionRow(i):GetName() end)
				if not ok or type(name) ~= "string" then break end
				if name == "Constant" then constIdx = i end
				if name == "AppearancePlus" then appIdx = i end
				if name == "ConstantMs" then msIdx = i end
				if name == "Gauge" then gaugeIdx = i end
				if name == "DanceStage" then DANCESTAGE_ROW_INDEX=i end
				if ASSIST[name] ~= nil then
					assistIdx[#assistIdx+1] = i
					assistName[i] = name
				end
			end
		end
		pcall(FindRows)
		-- ASSIST : 前の画面の値を持ち越さない(段位 ⇔ 通常でロック行の構成が違う)。
		if type(FLARE_ASSIST_FOCUS) == "table" then
			for k in pairs(FLARE_ASSIST_FOCUS) do FLARE_ASSIST_FOCUS[k] = nil end
		end
		-- CONSTANT : 前の画面の固定値を持ち越さない
		for k in pairs(CONSTANT_ROW_FOCUS) do CONSTANT_ROW_FOCUS[k] = nil end
		-- DDR SELECTION : 強制オプションの「画面に入ったときの値」も持ち越さない
		DDRSELECTION_OPT_BASE = {}

		-- DDR SELECTION : 1st-5th の強制オプション(2026-09-22 に作り直し。本家 wiki どおり)。
		--   ・画面を開くと強制値に見える … **フォーカスだけ**を強制値へ移す(選択値は触らない)
		--   ・何も動かさなければ … 選択値は元のまま = 以前のオプションがエクスポートされ次の曲へ引き継がれる
		--   ・動かすと … エンジンはフォーカス(= 強制値)から 1 つ動かし、選択値もそこへ移る = その値が引き継がれる
		--   ・どちらでもプレーは強制値(ModsLevel_Song と Scripts/04 Other.lua の読み出し)
		-- IMPORTANT: 赤ロック / 押し戻し / Preferred の控えと戻しは**やめた**(2026-09-21 の作り。再導入しないこと)。
		local selLock = false
		if type(DDRSelectionOptionLock) == "function" then
			local okL, on = pcall(DDRSelectionOptionLock)
			selLock = (okL and on and type(DDRSELECTION_FORCED_CHOICE) == "table") and true or false
		end
		local forcedTable = DDRSELECTION_FORCED_CHOICE
		-- 適正レベル測定(Steps to the Star)も同じ作法で x1 に見せる(→ Scripts/07 LCYL.lua)
		if not selLock and type(LCYLActive) == "function" and LCYLActive() and type(LCYL_FORCED_CHOICE) == "table" then
			selLock = true
			forcedTable = LCYL_FORCED_CHOICE
		end
		if selLock then
			local moved = 0
			for i = 0, 40 do
				local ok, name = pcall(function() return screen:GetOptionRow(i):GetName() end)
				if not ok or type(name) ~= "string" then break end
				local want = forcedTable[name]
				if want ~= nil then
					for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
						if pcall(function() screen:GetOptionRow(i):SetChoiceInRowWithFocus(pn, want) end) then moved = moved + 1 end
					end
				end
			end
			-- 値の文字は MenuLeft/Right のメッセージで描き直される(options.lua)ので、それを送って描き直させる
			for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
				MESSAGEMAN:Broadcast("MenuLeft" .. ToEnumShortString(pn))
			end
		end
		local function EnforceSelection() end

		-- CONSTANT : APPEARANCE 行のフォーカスが CONSTANT と両立しない値(HIDDEN / SUDDEN / STEALTH)か
		local function IsAppearanceBlocking(pn)
			if type(CSpeedActive)=="function" and CSpeedActive(pn,screen) then return true end
			if constIdx == nil or appIdx == nil then return false end
			if type(CONSTANT_BLOCKING_APPEARANCE) ~= "table" or type(AppearancePlusChoices) ~= "function" then return false end
			local ok, c = pcall(function() return screen:GetOptionRow(appIdx):GetChoiceInRowWithFocus(pn) end)
			if not ok or type(c) ~= "number" then return false end
			return CONSTANT_BLOCKING_APPEARANCE[AppearancePlusChoices()[c + 1]] == true
		end
		local lastConst = {}   -- [pn] = 直前フレームの CONSTANT 行のフォーカス(0 = OFF / 1 = ON)
		local function EnforceConstant()
			if constIdx == nil then return end
			for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
				local ok, cur = pcall(function() return screen:GetOptionRow(constIdx):GetChoiceInRowWithFocus(pn) end)
				if ok and cur ~= nil then
					if IsAppearanceBlocking(pn) and lastConst[pn] ~= nil and cur ~= lastConst[pn] then
						pcall(function() screen:GetOptionRow(constIdx):SetChoiceInRowWithFocus(pn, lastConst[pn]) end)
					else
						lastConst[pn] = cur
					end
					CONSTANT_ROW_FOCUS[pn] = lastConst[pn]
				end
			end
		end

		local lastMs = {}   -- [pn] = 直前フレームの CONSTANT TIME 行のフォーカス(0 始まり)
		local function IsMsLocked(pn)
			if constIdx == nil then return false end
			if IsAppearanceBlocking(pn) then return true end
			local ok, c = pcall(function() return screen:GetOptionRow(constIdx):GetChoiceInRowWithFocus(pn) end)
			return ok and c == 0
		end
		local function Enforce()
			if msIdx == nil then return end
			for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
				local ok, cur = pcall(function() return screen:GetOptionRow(msIdx):GetChoiceInRowWithFocus(pn) end)
				if ok and cur ~= nil then
					if IsMsLocked(pn) then
						if lastMs[pn] ~= nil and cur ~= lastMs[pn] then
							pcall(function() screen:GetOptionRow(msIdx):SetChoiceInRowWithFocus(pn, lastMs[pn]) end)
						else
							lastMs[pn] = cur
						end
					else
						lastMs[pn] = cur
					end
					CONSTANT_MS_FOCUS[pn] = lastMs[pn]
				end
			end
		end
		-- ASSIST : フレア選択中はアシスト 3 行のフォーカスを動かさせない。
		local lastAssist = {}   -- [pn][rowIdx] = 直前フレームのフォーカス
		local function IsFlareLocked(pn)
			if gaugeIdx == nil then return false end
			if type(IsFlareGaugeChoice) ~= "function" then return false end
			local ok, c = pcall(function() return screen:GetOptionRow(gaugeIdx):GetChoiceInRowWithFocus(pn) end)
			return ok and IsFlareGaugeChoice(c)
		end
		local function EnforceAssist()
			if #assistIdx == 0 then return end
			for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
				local locked = IsFlareLocked(pn)
				if lastAssist[pn] == nil then lastAssist[pn] = {} end
				if type(FLARE_ASSIST_FOCUS) == "table" and FLARE_ASSIST_FOCUS[pn] == nil then
					FLARE_ASSIST_FOCUS[pn] = {}
				end
				for _, ri in ipairs(assistIdx) do
					local ok, cur = pcall(function() return screen:GetOptionRow(ri):GetChoiceInRowWithFocus(pn) end)
					if ok and cur ~= nil then
						if locked and lastAssist[pn][ri] ~= nil and cur ~= lastAssist[pn][ri] then
							pcall(function() screen:GetOptionRow(ri):SetChoiceInRowWithFocus(pn, lastAssist[pn][ri]) end)
						else
							lastAssist[pn][ri] = cur
						end
						-- ASSIST : 画面に見えている値を公開する。ゲージ行の SaveSelections が
						-- これを使って 3 行ぶんのモディファイアを組み立て直す(→ AssistModsFromFocus)。
						-- ロックの有無によらず常に出す(ずれるのはロック中だけだが、
						-- 非ロック時に出しておかないと「表示どおり」の保証が途切れる)。
						local nm = assistName[ri]
						if nm and type(FLARE_ASSIST_FOCUS) == "table" and FLARE_ASSIST_FOCUS[pn] then
							FLARE_ASSIST_FOCUS[pn][nm] = lastAssist[pn][ri]
						end
					end
				end
			end
		end

		-- 行の移動を本家と同じ行き止まりにする(2026-09-18 ユーザー指定)。
		-- IMPORTANT: **エンジンの行移動は止められない。** トップ画面ではエンジンの Input が
		-- 先に走り、その後に呼ばれる入力コールバックの戻り値は捨てられる(exe で確認済み)。
		-- 行を動かす Lua API も無い(ScreenOptions の公開は GetCurrentRowIndex / GetNumRows /
		-- GetOptionRow / AllAreOnLastRow / FocusedItemEndsScreen の 5 つだけ)。
		-- そこで**回った後に検知**する。
		--   最終行 -> 先頭行(一番下で下)… オプションを閉じる
		--   先頭行 -> 最終行(一番上で上)… 止められない。既知の制限
		local lastRow, closing = {}, false
		local function WatchRowWrap()
			if closing or not OPTIONS_CLOSE_ON_WRAP then return end
			local ok, n = pcall(function() return screen:GetNumRows() end)
			if not ok or type(n) ~= "number" or n < 2 then return end
			for _, pn in pairs(GAMESTATE:GetEnabledPlayers()) do
				local ok2, cur = pcall(function() return screen:GetCurrentRowIndex(pn) end)
				if ok2 and type(cur) == "number" then
					-- 最終行 -> 先頭行(下)/ 先頭行 -> 最終行(上)のどちらでも閉じる
					-- (2026-09-18 ユーザー確定。上は「回らせない」ことができないため)
					if (lastRow[pn] == n - 1 and cur == 0) or (lastRow[pn] == 0 and cur == n - 1) then
						closing = true
						PlayOptionsCloseSound()
						-- IMPORTANT: "SM_GoToNextScreen" で閉じると各行の SaveSelections(ExportOptions)が
						-- 走らず、変更が捨てられる(2026-09-20 ユーザー報告)。Exit 行で決定したときにエンジンが
						-- 通す "SM_ExportOptions"(全行を Export してから SM_GoToNextScreen)で閉じる。
						-- exe に登録名あり(AutoScreenMessage)。ExportOnChange の行は元から即時保存。
						if not pcall(function() screen:StartTransitioningScreen("SM_ExportOptions") end) then
							if not pcall(function() screen:StartTransitioningScreen("SM_GoToNextScreen") end) then
								pcall(function() screen:Cancel() end)
							end
						end
						return
					end
					lastRow[pn] = cur
				end
			end
		end

        local choiceState = {}
        local function ReadChoice(pn)
            local ok, index, choice, count = pcall(function()
                local i = screen:GetCurrentRowIndex(pn)
                local row = screen:GetOptionRow(i)
                local n = row:GetNumChoices()
                if row:GetName()=="CharacterOutfit" then
                    n = #DDRCharacterOutfits.PlaySelection(screen,pn).labels
                end
                return i, row:GetChoiceInRowWithFocus(pn), n
            end)
            if ok and type(index)=="number" and type(choice)=="number" and type(count)=="number" then
                return {index=index,choice=choice,count=count}
            end
        end
        local function RememberChoices()
            for _,pn in pairs(GAMESTATE:GetEnabledPlayers()) do choiceState[pn]=ReadChoice(pn) end
        end
        local function AtChoiceEnd(before,current,button)
            if not before or not current or before.index~=current.index or before.choice~=current.choice then return false end
            return current.count>0 and ((button=="MenuLeft" and current.choice==0)
                or (button=="MenuRight" and current.choice==current.count-1))
        end
        local blockedHolds = {}
        local function ReleaseBlocked(event)
            if event.PlayerNumber and event.GameButton and (event.type=="InputEventType_Release" or event.type=="InputEventType_FirstPress") then
                local held=blockedHolds[event.PlayerNumber]
                if held then held[event.GameButton]=nil end
            end
        end
        local function FeedbackOnce(event,index,buzz)
            local pn,button=event.PlayerNumber,event.GameButton
            blockedHolds[pn]=blockedHolds[pn] or {}
            if blockedHolds[pn][button] then return end
            blockedHolds[pn][button]=true
            if buzz~=false then SOUND:PlayOnce(THEME:GetPathS("", "CursorError")) end
            MESSAGEMAN:Broadcast("LockedRowInvalid", {PlayerNumber=pn,RowIndex=index})
        end
        local function LockKind(pn,name)
            if name=="Characters" and DanceStageNoneFocused(screen,pn) then return "character",true end
            if name=="CharacterOutfit" and #DDRCharacterOutfits.PlaySelection(screen,pn).labels==1 then return "outfit",true end
            if name=="ConstantMs" and IsMsLocked(pn) then return "ms",CONSTANT_LOCK_BUZZ end
            if name=="Constant" and IsAppearanceBlocking(pn) then return "constant",CONSTANT_LOCK_BUZZ end
            if ASSIST[name]~=nil and IsFlareLocked(pn) then return "assist",ASSIST_LOCK_BUZZ end
            if name:sub(-3)=="Dan" then return "dan",true end
        end
        local function BlockedInput(event)
            ReleaseBlocked(event)
            if not event.PlayerNumber or (event.type~="InputEventType_FirstPress" and event.type~="InputEventType_Repeat") then return false end
            local b=event.GameButton
            if b~="MenuLeft" and b~="MenuRight" then return false end
            if SCREENMAN:GetTopScreen()~=screen or (screen.IsTransitioning and screen:IsTransitioning()) then return false end
            local current=ReadChoice(event.PlayerNumber)
            if not current then return false end
            local ok,name=pcall(function()return screen:GetOptionRow(current.index):GetName()end)
            if not ok or type(name)~="string" then return false end
            local kind,buzz=LockKind(event.PlayerNumber,name)
            if kind or AtChoiceEnd(current,current,b) then
                FeedbackOnce(event,current.index,buzz)
                return true
            end
            return false
        end
        self.blockedInputRegistration={screen=screen,filter=BlockedInput}
        DDR_OPTIONS_BLOCKED_INPUT=self.blockedInputRegistration
        RememberChoices()
        self:SetUpdateFunction(function()
            EnforceConstant(); Enforce(); EnforceAssist(); EnforceSelection(); WatchRowWrap()
            RememberChoices()
        end)

        screen:AddInputCallback(function(event)
            ReleaseBlocked(event)
            if not event.PlayerNumber then return end
            local pn=event.PlayerNumber
            local previous=choiceState[pn]
            local current=ReadChoice(pn)
            choiceState[pn]=current
            if not current or (event.type~="InputEventType_FirstPress" and event.type~="InputEventType_Repeat") then return end
            local b=event.GameButton
            if b~="MenuLeft" and b~="MenuRight" then return end
            if screen.IsTransitioning and screen:IsTransitioning() then return end
            local ok,name=pcall(function()return screen:GetOptionRow(current.index):GetName()end)
            if not ok or type(name)~="string" then return end
            local kind,buzz=LockKind(pn,name)
            if kind then
                -- Fallback if the SystemLayer guard is unavailable; preserve locked focus.
                local value
                if kind=="outfit" or kind=="character" then
                    local g, slot=DDRCharacterOutfits.play.current(pn)
                    value=(kind=="outfit" and slot or g.index)-1
                elseif kind=="ms" then value=lastMs[pn]
                elseif kind=="constant" then value=lastConst[pn]
                elseif kind=="assist" then value=lastAssist[pn] and lastAssist[pn][current.index] end
                if type(value)=="number" then pcall(function()screen:GetOptionRow(current.index):SetChoiceInRowWithFocus(pn,value)end) end
                FeedbackOnce(event,current.index,buzz)
            elseif name=="CharacterOutfit" and current.choice>=current.count then
                screen:GetOptionRow(current.index):SetChoiceInRowWithFocus(pn,current.count-1)
                FeedbackOnce(event,current.index,true)
            elseif AtChoiceEnd(previous,current,b) then
                FeedbackOnce(event,current.index,true)
            end
        end)
    end,
    OffCommand=function(self)
        if DDR_OPTIONS_BLOCKED_INPUT==self.blockedInputRegistration then DDR_OPTIONS_BLOCKED_INPUT=nil end
    end,
}

-- 実際の選曲ポップアップは ScreenPlayerOptions / Dan / Restricted を積む。
-- PopUp decorations だけに置くと通常選曲では読み込まれない。
-- SHORTCUT_CLOSE_BEGIN
t[#t+1] = Def.ActorFrame{
	B2LKeypadActionMessageCommand=function(self,params)
		local screen=self.optionsScreen
		if not screen or SCREENMAN:GetTopScreen()~=screen or self.b2lClosing then return end
		local pn=params.Side=="P1" and PLAYER_1 or params.Side=="P2" and PLAYER_2 or nil
		if not pn or not GAMESTATE:IsHumanPlayer(pn) then return end
		if B2LShortcutFind(params.Key,pn)~="OptionsPopup" then return end
		if screen.IsTransitioning and screen:IsTransitioning() then return end
		self.b2lClosing=true
		self:queuecommand("SaveAndClose")
	end,
	OnCommand=function(self)
		self.b2lClosing=false
		local screen=SCREENMAN:GetTopScreen()
		if not screen or not screen:GetName():lower():match("^screenplayeroptions") then return end
		local shortcuts=ShortcutTables()
		local held, closing, opened, armed={}, false, GetTimeSinceStart(), false
		self.optionsScreen=screen
		self.closeInput=function(event)
			if closing or SCREENMAN:GetTopScreen()~=screen then return false end
			if screen.IsTransitioning and screen:IsTransitioning() then return false end
			local pn=event.PlayerNumber
			local keys=pn and held[pn] or {}
			if pn then held[pn]=keys end
			if type(ShortcutUpdatePressed)=="function" then ShortcutUpdatePressed(keys,event)
			elseif event.GameButton and event.GameButton~="" then keys[event.GameButton]=event.type~="InputEventType_Release" and true or nil end
			if event.type=="InputEventType_Release" then armed=true end
			if event.type~="InputEventType_FirstPress" or (not armed and GetTimeSinceStart()-opened<0.15) then return false end
			for _,player in ipairs(GAMESTATE:GetHumanPlayers()) do
				if ShortcutMatch(shortcuts[player].OptionsPopup,player,event,keys,false) then
					closing=true
					self:queuecommand("SaveAndClose")
					return true
				end
			end
			return false
		end
		screen:AddInputCallback(self.closeInput)
		DDR_OPTIONS_CLOSE_INPUT={screen=screen,filter=self.closeInput}
	end,
	SaveAndCloseCommand=function(self)
		local screen=self.optionsScreen
		if SCREENMAN:GetTopScreen()==screen and not (screen.IsTransitioning and screen:IsTransitioning()) then
			-- ExportOptions を通して全行を保存。単なる PopTopScreen は使わない。
			PlayOptionsCloseSound()
			screen:StartTransitioningScreen("SM_ExportOptions")
		end
	end,
	OffCommand=function(self)
		if self.optionsScreen and self.closeInput then self.optionsScreen:RemoveInputCallback(self.closeInput) end
		if DDR_OPTIONS_CLOSE_INPUT and DDR_OPTIONS_CLOSE_INPUT.filter==self.closeInput then DDR_OPTIONS_CLOSE_INPUT=nil end
	end,
}
-- SHORTCUT_CLOSE_END

return t;
