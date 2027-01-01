-- Full-screen, draft-only group editor. The system-layer worker owns preparation.
local PAGE_SIZE = 7
local ROW_HEIGHT = 30
local HELP_Y, STATUS_Y = 442, 456
local DIALOG_Y, DIALOG_WIDTH, DIALOG_HEIGHT = 246, 660, 196
local ACTION_Y, ACTION_WIDTH, ACTION_HEIGHT, ACTION_ROW_GAP = 244, 560, 256, 31
local COMPARE_Y, COMPARE_WIDTH, COMPARE_HEIGHT = 244, 740, 340
local COMPARE_ROW_Y, COMPARE_ROW_GAP = 212, 25
local CONVERT_COLOR = "#FF73BE"
local COMPARE_FONT, COMPARE_FONT_SCALE, COMPARE_OUTLINE_RADIUS = "_notosans medium 20px", 1.20, .55
local UI_FONT = "Common Normal"
local languageOK, language = pcall(function() return THEME:GetCurLanguage() end)
if languageOK and language == "ko" then
	UI_FONT, COMPARE_FONT = "Korean/_levelconvert ko 20px", "Korean/_levelconvert ko 20px"
end
local G = LevelConvertGroups
if type(G) ~= "table" or type(G.List) ~= "function" or type(G.Save) ~= "function" or type(G.Songs) ~= "function" then
	Trace("[LevelConvertGroups] editor unavailable: restart required")
	return Def.ActorFrame{}
end
local function Text(key, fallback) return G.Text(key, fallback) end
local function Play(name)
	local path = THEME:GetPathS("", name, true)
	if path and path ~= "" then SOUND:PlayOnce(path) end
end
local sx, sy = SCREEN_WIDTH / 854, SCREEN_HEIGHT / 480
local gold, cyan, white, dim = color("#EAD56E"), color("#1FE4D4"), color("#FFFFFF"), color("#BFCBCB")
local pink = color(CONVERT_COLOR)
local lists, rows, buttons = {}, {}, {}
local focus, page, owner, callback, previous = 5, 1, nil, nil, {}
local queuedExit, saving, cleaned = false, false, false
local dirty = false
local frame, counter, preview, previewEmpty, previewName, previewState, status, pages
local imageKey = nil
local songGroup, groupFocus, groupPage, help, subtitle, listTitle
local dialog, dialogText, dialogTitle, dialogChoices = nil, nil, nil, {}
local pending, dialogChoice = nil, 2
local actionPanel, actionTitle, actionLabels, actionFills = nil, nil, {}, {}
local actionMode, actionChoice, actionItems = nil, 1, {}
local comparison, comparisonTitle, comparisonStatus, comparisonItem, comparisonJob
local comparisonCells = {sp = {}, dp = {}}
local operations = {"all-on", "all-off", "old-on", "modern-off"}

local function Count()
	local n = 0
	for _, entry in ipairs(lists) do if G.Summary(entry) > 0 then n = n + 1 end end
	return n
end
local function GroupIndex() return not songGroup and focus >= 5 and focus <= #lists + 4 and focus - 4 or nil end
local function SongIndex() return songGroup and focus <= #G.Songs(songGroup) and focus or nil end
local function FirstFooter() return #lists + 5 end
local function FooterIndex()
	if songGroup then return focus == #G.Songs(songGroup) + 1 and 5 or nil end
	return focus >= FirstFooter() and focus - FirstFooter() + 5 or nil
end
local function GroupState(entry)
	local count, total = G.Summary(entry)
	if count > 0 and count < total then return string.format(Text("Partial", "Partial %d/%d"), count, total) end
	return Text((total == 0 and entry.target or count > 0) and "Included" or "Excluded")
end
local function SongState(entry, item)
	if not G.SongTarget(entry, item) then return Text("Excluded") end
	if G.SongForced(entry, item) then return Text("Forced") end
	local protection = G.Protection(item)
	return Text(protection == "protected" and "Protected" or "Included")
end
local function ConfiguredTarget(entry)
	if songGroup then return G.SongTarget(songGroup, entry) end
	local count, total = G.Summary(entry)
	return count > 0 or total == 0 and entry.target
end
local function Notice(key, fallback)
	if status then status:settext(Text(key, fallback)) end
end
local function Refresh()
	local entries = songGroup and G.Songs(songGroup) or lists
	local selected = songGroup and SongIndex() or GroupIndex()
	if selected then page = math.floor((selected - 1) / PAGE_SIZE) + 1 end
	page = math.max(1, math.min(page, math.max(1, math.ceil(#entries / PAGE_SIZE))))
	if counter then
		if songGroup then counter:settext(string.format(Text("SongCount", "%d / %d songs selected"), G.Summary(songGroup)))
		else counter:settext(string.format(Text("Count", "%d / %d groups selected"), Count(), #lists)) end
	end
	if subtitle then subtitle:settext(songGroup and songGroup.name or Text("Title", "Conversion target groups")) end
	if listTitle then listTitle:settext(Text(songGroup and "Songs" or "Groups")) end
	if help then help:settext(Text(songGroup and "SongHelp" or "Help")) end
	local first = (page - 1) * PAGE_SIZE + 1
	for i, actors in ipairs(rows) do
		local n = first + i - 1
		local entry = entries[n]
		actors.frame:visible(entry ~= nil)
		if entry then
			local active = selected == n
			actors.name:settext(entry.name):diffuse(white)
			local target = ConfiguredTarget(entry)
			local converting = target and (not songGroup or G.SongForced(songGroup, entry) or G.Protection(entry) ~= "protected")
			actors.bg:diffuse(active and (converting and pink or cyan) or color("#152126"))
			actors.state:settext(songGroup and SongState(songGroup, entry) or GroupState(entry))
				:diffuse(active and white or (converting and pink or (target and cyan or dim)))
		end
	end
	for i, actors in ipairs(buttons) do
		actors.frame:visible(not songGroup or i == 5)
		local active = not songGroup and i <= 4 and focus == i or FooterIndex() == i
		actors.bg:diffuse(active and cyan or color("#152126"))
		if i == 5 then actors.text:settext(Text(songGroup and "ReturnGroups" or "Save")) end
		actors.text:diffuse(active and white or gold)
	end
	if pages then pages:settext(#entries == 0 and "0 / 0" or string.format("%d-%d / %d", first, math.min(first + PAGE_SIZE - 1, #entries), #entries)) end
	local entry = entries[selected or math.min(first, #entries)]
	if previewName then previewName:settext(entry and entry.name or Text("NoGroups", "No song groups")) end
	if previewState then
		local value = entry and ConfiguredTarget(entry)
		local text = entry and GroupState(songGroup or entry) or ""
		if songGroup and entry then
			local protected = G.Protection(entry)
			local reason = G.SongForced(songGroup, entry) and "ForceReason" or entry.reason == "history" and "HistoryReason"
				or entry.reason == "location" and "LocationReason"
				or entry.reason == "meter" and "MeterReason" or "Protection_" .. protected
			text = SongState(songGroup, entry) .. "\n" .. Text(reason)
		end
		local converting = value and (not songGroup or G.SongForced(songGroup, entry) or G.Protection(entry) ~= "protected")
		previewState:settext(text):diffuse(converting and pink or (value and cyan or dim))
	end
	if previewEmpty then previewEmpty:settext(Text(songGroup and "NoJacket" or "NoImage")) end
	local key = entry and (songGroup and "song:" .. entry.key or "group:" .. entry.key) or "empty"
	if preview and imageKey ~= key then
		imageKey = key
		local ok, path = pcall(function()
			if not entry then return "" end
			return songGroup and entry.song:GetJacketPath() or SONGMAN:GetSongGroupBannerPath(entry.name)
		end)
		local exists = ok and type(path) == "string" and path ~= "" and FILEMAN:DoesFileExist(path)
		preview:visible(false)
		if exists then
			local good = pcall(function()
				preview:Load(path)
				local w, h = preview:GetWidth(), preview:GetHeight()
				if w > 0 and h > 0 then preview:zoom(math.min(235 * sx / w, 154 * sy / h)):visible(true) end
			end)
			exists = good and preview:GetVisible()
		end
		if previewEmpty then previewEmpty:visible(not exists) end
	end
end
local function ComparisonRefresh()
	local job = comparisonJob
	for style, cells in pairs(comparisonCells) do
		for i, actors in ipairs(cells) do
			local row = job and job.rows and job.rows[style][i]
			actors.before:settext(row and not row.ambiguous and tostring(row.before) or "—")
			actors.after:settext(row and not row.ambiguous and (job.ready and (row.after and tostring(row.after) or "—") or "…") or "—")
			actors.label:diffuse(row and white or dim)
			actors.arrow:visible(row ~= nil)
		end
	end
	if comparisonStatus then
		local key = "ComparePreparing"
		if job and job.ready then
			local missing, count = false, 0
			for _, rows in pairs(job.rows) do for _, row in pairs(rows) do count = count + 1 if not row.after then missing = true end end end
			if count == 0 then missing = true end
			key = missing and "CompareUnavailable" or job.legacy and "CompareLegacy" or "CompareReadOnly"
		end
		comparisonStatus:settext(Text(key))
	end
end
local function OpenComparison(item)
	if not G.SongTarget(songGroup, item) or not G.SongForced(songGroup, item) and G.Protection(item) == "protected" then Notice("NoConversion") return end
	comparisonItem = item
	comparisonTitle:settext(item.name)
	local ok, job = pcall(function()
		if item.comparison then return item.comparison end
		if type(LevelConvertNativePreviewStart) ~= "function" then error("restart required") end
		return LevelConvertNativePreviewStart(item.song)
	end)
	if not ok then
		Trace("[LevelConvertPreview] " .. tostring(job))
		job = {ready = true, rows = {sp = {}, dp = {}}}
	end
	comparisonJob = job
	comparison:visible(true) ComparisonRefresh()
	if not ok then comparisonStatus:settext(Text("CompareUnavailable")) end
	Play("ScreenSelectMusic difficulty harder")
end
local function CloseComparison()
	if comparisonJob and comparisonJob.ready and comparisonItem then comparisonItem.comparison = comparisonJob end
	comparisonItem, comparisonJob = nil, nil
	comparison:visible(false) Play("Common start")
end
local function DialogRefresh()
	if dialog then dialog:visible(pending ~= nil) end
	for i, actor in ipairs(dialogChoices) do
		actor:visible(pending ~= nil and i <= #pending.labels)
		if pending and pending.labels[i] then actor:settext(Text(pending.labels[i])):diffuse(i == dialogChoice and cyan or white) end
	end
end
local function OpenDialog(text, labels, apply, default, title)
	pending, dialogChoice = {labels = labels, apply = apply}, default or #labels
	dialogText:settext(text) dialogTitle:settext(title or "")
	Play("ScreenOptions next") DialogRefresh()
end
local function RequestChange(label, needsConfirm, apply)
	if not needsConfirm then apply() return end
	OpenDialog(string.format(Text("ConfirmReplace", "Replace song settings with %s?"), label), {"ReplaceYes", "ReplaceNo"},
		function(choice) if choice == 1 then apply() else Play("_Screen cancel") end end)
end
local function ReturnGroups()
	songGroup, focus, page = nil, groupFocus, groupPage
	Play("_Screen cancel") Refresh() Notice(dirty and "Unsaved" or "DraftHelp")
end
local function Cleanup()
	if cleaned then return end
	cleaned = true
	if owner and callback then owner:RemoveInputCallback(callback) end
	for _, pn in ipairs({PLAYER_1, PLAYER_2}) do
		SCREENMAN:set_input_redirected(pn, previous[pn] == true)
	end
	if frame then frame:SetUpdateFunction(nil) end
end
local function SetGroup(value)
	local index = GroupIndex()
	if not index then return end
	local entry = lists[index]
	RequestChange(Text(value and "Included" or "Excluded"), G.HasOverrides({entry}), function()
		if G.ResetGroup(entry, value) then dirty = true Play("ScreenOptions change") Notice("Unsaved") Refresh() end
	end)
end
local function SetSong(value)
	local index = SongIndex()
	if not index then return end
	local item = G.Songs(songGroup)[index]
	if value and (G.Protection(item) == "protected" or G.SongForced(songGroup, item)) then
		OpenDialog(Text("ForcePrompt"), {"RestoreAuto", "ForceOld", "ReplaceNo"}, function(choice)
			if choice == 3 then Play("_Screen cancel") return end
			if G.SetForce(songGroup, item, choice == 2) then
				dirty = true Play("ScreenOptions change") Notice("Unsaved") Refresh()
			else Play("Common start") Notice("Unchanged") end
		end, 3, item.name)
	elseif G.SetSong(songGroup, item, value) then
		dirty = true Play("ScreenOptions change") Notice("Unsaved") Refresh()
	end
end
local function Save()
	local ok, reason = G.Save(lists)
	if ok then saving = true actionMode = nil actionPanel:visible(false) Play("Common start") Notice("Preparing")
	else Notice(reason or "SaveError") end
end
local function Discard()
	if not dirty then queuedExit = true Play("_Screen cancel") return end
	OpenDialog(Text("ConfirmDiscard"), {"DiscardYes", "ReplaceNo"}, function(choice)
		if choice == 1 then queuedExit = true Play("_Screen cancel") else Play("_Screen cancel") end
	end)
end
local function Bulk(operation)
	local include = operation == "all-on" or operation == "old-on"
	RequestChange(Text(include and "Included" or "Excluded"), G.HasOverrides(lists, operation), function()
		local changed = G.Bulk(lists, operation)
		if changed > 0 then dirty = true Play("ScreenOptions change") end
		actionMode = nil actionPanel:visible(false)
		Notice(changed > 0 and "Unsaved" or "Unchanged") Refresh()
	end)
end
local function Recommend()
	OpenDialog(Text("ConfirmRecommended"), {"ReplaceYes", "ReplaceNo"}, function(choice)
		if choice ~= 1 then Play("_Screen cancel") return end
		local changed = G.Recommend(lists)
		if changed > 0 then dirty = true Play("ScreenOptions change") end
		actionMode = nil actionPanel:visible(false)
		Notice(changed > 0 and "RecommendedApplied" or "Unchanged") Refresh()
	end)
end
local function ActionRefresh()
	actionPanel:visible(actionMode ~= nil)
	if not actionMode then return end
	actionTitle:settext(Text(actionMode == "bulk" and "AllGroups" or "ActionMenu"))
	for i, label in ipairs(actionLabels) do
		label:visible(actionItems[i] ~= nil) actionFills[i]:visible(actionItems[i] ~= nil)
		if actionItems[i] then
			label:settext(Text(actionItems[i].label)):diffuse(white)
			actionFills[i]:diffuse(i == actionChoice and cyan or color("#152126"))
		end
	end
end
local function OpenActions(mode)
	actionMode, actionChoice, actionItems = mode or "actions", 1, {}
	if actionMode == "bulk" then
		for i, label in ipairs({"AllOn", "AllOff", "OldOn", "ModernOff"}) do
			local operation = operations[i]
			actionItems[#actionItems + 1] = {label = label, apply = function() Bulk(operation) end}
		end
		actionItems[#actionItems + 1] = {label = "Recommended", apply = Recommend}
	else
		actionItems = {
			{label = "Resume", apply = function() actionMode = nil Play("Common start") ActionRefresh() end},
			{label = "Save", apply = Save},
			{label = "BulkMenu", apply = function() OpenActions("bulk") end},
		}
		if songGroup then actionItems[#actionItems + 1] = {label = "ReturnGroups", apply = function() actionMode = nil ActionRefresh() ReturnGroups() end} end
		actionItems[#actionItems + 1] = {label = "Discard", apply = Discard}
	end
	Play("ScreenOptions next") ActionRefresh()
end
local function Confirm()
	if songGroup then
		if SongIndex() then OpenComparison(G.Songs(songGroup)[SongIndex()]) else ReturnGroups() end
	elseif focus <= 4 then
		Bulk(operations[focus])
	elseif GroupIndex() then
		groupFocus, groupPage = focus, page
		songGroup = lists[GroupIndex()]
		focus, page = 1, 1
		Play("ScreenOptions next") Refresh() Notice("SongDraftHelp")
		Trace("[LevelConvertGroups] songs open group=" .. songGroup.name .. " songs=" .. #G.Songs(songGroup))
	else
		local button = FooterIndex()
		if button == 5 then
			Save()
		elseif button == 6 then Discard()
		elseif button == 7 then Recommend() end
	end
end

local function Input(event)
	if SCREENMAN:GetTopScreen() ~= owner or owner:IsTransitioning() then return false end
	if saving or queuedExit then return true end
	if event.type ~= "InputEventType_FirstPress" and event.type ~= "InputEventType_Repeat" then return true end
	local b = event.GameButton
	if not b or b == "" then b = event.button end
	local repeatPress = event.type == "InputEventType_Repeat"
	if comparisonItem then
		if not repeatPress and (b == "Start" or b == "Center" or b == "Back") then CloseComparison() end
		return true
	end
	if pending then
		if b == "Back" and not repeatPress then pending = nil Play("_Screen cancel") DialogRefresh()
		elseif (b == "Start" or b == "Center") and not repeatPress then
			local apply = pending.apply pending = nil DialogRefresh() apply(dialogChoice)
		elseif b == "MenuLeft" or b == "Left" or b == "MenuUp" or b == "Up" then dialogChoice = math.max(1, dialogChoice - 1) Play("ScreenOptions next") DialogRefresh()
		elseif b == "MenuRight" or b == "Right" or b == "MenuDown" or b == "Down" then dialogChoice = math.min(#pending.labels, dialogChoice + 1) Play("ScreenOptions next") DialogRefresh() end
		return true
	end
	if actionMode then
		if b == "Back" and not repeatPress then
			if actionMode == "bulk" then OpenActions() actionChoice = 3 ActionRefresh()
			else actionMode = nil Play("_Screen cancel") ActionRefresh() end
		elseif (b == "Start" or b == "Center") and not repeatPress then actionItems[actionChoice].apply()
		elseif b == "MenuUp" or b == "Up" or b == "MenuDown" or b == "Down" then
			local direction = (b == "MenuUp" or b == "Up") and -1 or 1
			actionChoice = (actionChoice - 1 + direction + #actionItems) % #actionItems + 1
			Play("ScreenOptions next") ActionRefresh()
		end
		return true
	end
	if b == "Back" then
		if not repeatPress then
			OpenActions()
		end
	elseif b == "Start" or b == "Center" then
		if not repeatPress then Confirm() end
	elseif b == "MenuUp" or b == "Up" or b == "MenuDown" or b == "Down" then
		local direction = (b == "MenuUp" or b == "Up") and -1 or 1
		local last = songGroup and #G.Songs(songGroup) + 1 or #lists + 7
		focus = (focus - 1 + direction + last) % last + 1
		Play("ScreenOptions next") Refresh()
	elseif b == "MenuLeft" or b == "Left" or b == "MenuRight" or b == "Right" then
		local right = b == "MenuRight" or b == "Right"
		if songGroup then
			if SongIndex() then SetSong(right) end
		elseif GroupIndex() then SetGroup(right)
		elseif focus <= 4 then focus = math.max(1, math.min(4, focus + (right and 1 or -1))) Play("ScreenOptions next") Refresh()
		else focus = math.max(#lists + 5, math.min(#lists + 7, focus + (right and 1 or -1))) Play("ScreenOptions next") Refresh() end
	end
	return true
end

local function Label(name, x, y, zoom, text, width, align)
	return LoadFont(UI_FONT) .. {
		Name = name,
		InitCommand = function(self)
			self:xy(x * sx, y * sy):zoom(zoom * math.min(sx, sy)):strokecolor(Color.Black):settext(text or "")
			if width then self:maxwidth(width * sx / (zoom * math.min(sx, sy))) end
			if align then self:halign(align) end
			if name == "Help" then help = self elseif name == "Subtitle" then subtitle = self elseif name == "Groups" then listTitle = self end
		end,
	}
end
local function Button(index, x, y, w, label)
	-- Children can initialize before their frame. Share the mutable references,
	-- rather than copying a still-nil parent into the child's registration.
	local actors = {}
	buttons[index] = actors
	return Def.ActorFrame{
		Name = "GroupButton" .. index,
		InitCommand = function(self) actors.frame = self self:xy(x * sx, y * sy) end,
		Def.Quad{InitCommand = function(self) self:setsize(w * sx, 25 * sy):diffuse(gold) end},
		Def.Quad{
			Name = "ButtonFill" .. index,
			InitCommand = function(self) actors.bg = self self:setsize((w - 2) * sx, 23 * sy):diffuse(color("#152126")) end,
		},
		LoadFont(UI_FONT) .. {
			Name = "ButtonText" .. index,
			InitCommand = function(self)
				actors.text = self self:zoom(0.40 * math.min(sx, sy)):maxwidth((w - 10) * sx / (0.40 * math.min(sx, sy))):settext(label):strokecolor(Color.Black)
			end,
		},
	}
end
local content = Def.ActorFrame{
	Name = "LevelConvertGroupEditor",
	OnCommand = function(self)
		frame = self lists = G.List() focus = #lists > 0 and 5 or 1 page = 1 imageKey = nil
		queuedExit, saving, cleaned = false, false, false
		dirty = false
		songGroup, pending = nil, nil DialogRefresh()
		actionMode = nil ActionRefresh()
		comparisonItem, comparisonJob = nil, nil comparison:visible(false)
		owner = SCREENMAN:GetTopScreen()
		for _, pn in ipairs({PLAYER_1, PLAYER_2}) do
			previous[pn] = SCREENMAN:get_input_redirected(pn)
			SCREENMAN:set_input_redirected(pn, true)
		end
		callback = Input owner:AddInputCallback(callback)
		Refresh() Notice("DraftHelp", "Choose groups, then save to enable conversion.")
		self:SetUpdateFunction(function()
			if SCREENMAN:GetTopScreen() ~= owner then return end
			if comparisonJob and not comparisonJob.ready and type(LevelConvertNativePreviewTick) == "function" then
				local ok, err = pcall(LevelConvertNativePreviewTick, comparisonJob, .002)
				if not ok then comparisonJob.ready = true Trace("[LevelConvertPreview] " .. tostring(err)) end
				ComparisonRefresh()
			end
			if saving and type(LevelConvertNativePreparationDone) == "function" and LevelConvertNativePreparationDone() then queuedExit = true end
			if queuedExit and not owner:IsTransitioning() then
				Cleanup() owner:StartTransitioningScreen("SM_GoToNextScreen")
			end
		end)
		Trace("[LevelConvertGroups] editor open groups=" .. #lists .. " targets=" .. Count())
	end,
	OffCommand = Cleanup,
	CancelCommand = Cleanup,
	LoadActor(THEME:GetPathB("", "_GameSettingBackground")),
	Def.Quad{InitCommand = function(self) self:FullScreen():diffuse(color("0,0,0,0.55")) end},
	LoadActor(THEME:GetPathG("ScreenWithMenuElements", "header/" .. Model() .. "base")) .. {
		InitCommand = function(self) self:xy(SCREEN_CENTER_X, 19 * sy):setsize(470 * sx, 42 * sy) end,
	},
	LoadActor(THEME:GetPathG("ScreenWithMenuElements", "header/" .. Model() .. "OPTIONS")) .. {
		InitCommand = function(self) self:xy(SCREEN_CENTER_X, 19 * sy):setsize(310 * sx, 25 * sy) end,
	},
	Label("Title", 55, 62, 0.60, "LEVEL CONVERT", 560, 0),
	Label("Subtitle", 55, 82, 0.40, Text("Title", "Conversion target groups"), 650, 0),
	Def.Quad{InitCommand = function(self) self:xy(SCREEN_CENTER_X, 264 * sy):setsize(758 * sx, 339 * sy):diffuse(gold) end},
	Def.Quad{InitCommand = function(self) self:xy(SCREEN_CENTER_X, 264 * sy):setsize(754 * sx, 335 * sy):diffuse(color("0.02,0.04,0.06,0.97")) end},
	LoadFont(UI_FONT) .. {
		InitCommand = function(self) counter = self self:xy(61 * sx, 107 * sy):halign(0):zoom(.42 * math.min(sx, sy)):strokecolor(Color.Black) end,
	},
	Button(1, 110, 135, 97, Text("AllOn", "Select all")),
	Button(2, 220, 135, 110, Text("AllOff", "Clear all")),
	Button(3, 428, 135, 260, Text("OldOn", "Include old-level DDR")),
	Button(4, 676, 135, 208, Text("ModernOff", "Exclude DDR X and later")),
	Label("Groups", 67, 160, 0.35, Text("Groups", "Group folder"), 400, 0),
	Label("Target", 482, 160, 0.35, Text("Target", "Target"), 100),
	Def.Quad{InitCommand = function(self) self:xy(667 * sx, 254 * sy):setsize(244 * sx, 158 * sy):diffuse(color("#000000")) end},
	Def.Sprite{InitCommand = function(self) preview = self self:xy(667 * sx, 254 * sy):visible(false) end},
	LoadFont(UI_FONT) .. {
		InitCommand = function(self) previewEmpty = self self:xy(667 * sx, 254 * sy):zoom(.44 * math.min(sx, sy)):settext(Text("NoImage", "No group image")):diffuse(dim) end,
	},
	LoadFont(UI_FONT) .. {
		InitCommand = function(self) previewName = self self:xy(667 * sx, 350 * sy):zoom(.42 * math.min(sx, sy)):maxwidth(238 * sx / (.42 * math.min(sx, sy))):strokecolor(Color.Black) end,
	},
	LoadFont(UI_FONT) .. {
		Name = "PreviewState",
		InitCommand = function(self) previewState = self self:xy(667 * sx, 380 * sy):zoom(.36 * math.min(sx, sy)):maxwidth(242 * sx / (.36 * math.min(sx, sy))):strokecolor(Color.Black) end,
	},
	LoadFont(UI_FONT) .. {
		InitCommand = function(self) pages = self self:xy(297 * sx, 393 * sy):zoom(.38 * math.min(sx, sy)):strokecolor(Color.Black) end,
	},
	Button(5, 186, 410, 244, Text("Save", "Save and enable")),
	Button(6, 397, 410, 145, Text("Cancel", "Cancel")),
	Button(7, 662, 410, 244, Text("Recommended", "Recommended")),
	Label("Help", 427, HELP_Y, .34, Text("Help", "Up/Down: Move | Left/Right: Exclude/Include | Start: Confirm | Back: Cancel"), 750),
	LoadFont(UI_FONT) .. {
		Name = "Status",
		InitCommand = function(self) status = self self:xy(SCREEN_CENTER_X, STATUS_Y * sy):zoom(.32 * math.min(sx, sy)):maxwidth(750 * sx / (.32 * math.min(sx, sy))):diffuse(gold):strokecolor(Color.Black) end,
	},
}
for i = 1, PAGE_SIZE do
	local actors = {}
	content[#content + 1] = Def.ActorFrame{
		InitCommand = function(self) actors.frame = self rows[i] = actors self:xy(297 * sx, (184 + (i - 1) * ROW_HEIGHT) * sy) end,
		Def.Quad{Name = "RowFill" .. i, InitCommand = function(self) actors.bg = self self:setsize(468 * sx, 27 * sy):diffuse(color("#152126")) end},
		LoadFont(UI_FONT) .. {
			InitCommand = function(self) actors.name = self self:x(-221 * sx):halign(0):zoom(.42 * math.min(sx, sy)):maxwidth(330 * sx / (.42 * math.min(sx, sy))):strokecolor(Color.Black) end,
		},
		LoadFont(UI_FONT) .. {
			Name = "RowState" .. i,
			InitCommand = function(self) actors.state = self self:x(184 * sx):zoom(.38 * math.min(sx, sy)):maxwidth(95 * sx / (.38 * math.min(sx, sy))):strokecolor(Color.Black) end,
		},
	}
end
content[#content + 1] = Def.ActorFrame{
	Name = "ReplaceConfirmation",
	InitCommand = function(self) dialog = self self:visible(false):draworder(100) end,
	Def.Quad{InitCommand = function(self) self:FullScreen():diffuse(color("0,0,0,0.8")) end},
	Def.Quad{InitCommand = function(self) self:xy(SCREEN_CENTER_X, DIALOG_Y * sy):setsize(DIALOG_WIDTH * sx, DIALOG_HEIGHT * sy):diffuse(gold) end},
	Def.Quad{InitCommand = function(self) self:xy(SCREEN_CENTER_X, DIALOG_Y * sy):setsize((DIALOG_WIDTH - 3) * sx, (DIALOG_HEIGHT - 3) * sy):diffuse(color("#152126")) end},
	LoadFont(UI_FONT) .. {
		Name = "DialogTitle",
		InitCommand = function(self) dialogTitle = self self:xy(SCREEN_CENTER_X, (DIALOG_Y - 65) * sy):zoom(.48 * math.min(sx, sy)):maxwidth((DIALOG_WIDTH - 40) * sx / (.48 * math.min(sx, sy))):strokecolor(Color.Black) end,
	},
	LoadFont(UI_FONT) .. {
		Name = "DialogText",
		InitCommand = function(self) dialogText = self self:xy(SCREEN_CENTER_X, (DIALOG_Y - 30) * sy):zoom(.44 * math.min(sx, sy)):maxwidth((DIALOG_WIDTH - 35) * sx / (.44 * math.min(sx, sy))):strokecolor(Color.Black) end,
	},
	LoadFont(UI_FONT) .. {
		Name = "DialogChoice1",
		InitCommand = function(self) dialogChoices[1] = self self:xy(SCREEN_CENTER_X, (DIALOG_Y + 15) * sy):zoom(.48 * math.min(sx, sy)):maxwidth(600 * sx / (.48 * math.min(sx, sy))):strokecolor(Color.Black) end,
	},
	LoadFont(UI_FONT) .. {
		Name = "DialogChoice2",
		InitCommand = function(self) dialogChoices[2] = self self:xy(SCREEN_CENTER_X, (DIALOG_Y + 43) * sy):zoom(.48 * math.min(sx, sy)):maxwidth(600 * sx / (.48 * math.min(sx, sy))):strokecolor(Color.Black) end,
	},
	LoadFont(UI_FONT) .. {
		Name = "DialogChoice3",
		InitCommand = function(self) dialogChoices[3] = self self:xy(SCREEN_CENTER_X, (DIALOG_Y + 71) * sy):zoom(.48 * math.min(sx, sy)):maxwidth(600 * sx / (.48 * math.min(sx, sy))):strokecolor(Color.Black) end,
	},
}
local actionDefinition = Def.ActorFrame{
	Name = "ActionMenu",
	InitCommand = function(self) actionPanel = self self:visible(false):draworder(95) end,
	Def.Quad{InitCommand = function(self) self:FullScreen():diffuse(color("0,0,0,0.8")) end},
	Def.Quad{InitCommand = function(self) self:xy(SCREEN_CENTER_X, ACTION_Y * sy):setsize(ACTION_WIDTH * sx, ACTION_HEIGHT * sy):diffuse(gold) end},
	Def.Quad{InitCommand = function(self) self:xy(SCREEN_CENTER_X, ACTION_Y * sy):setsize((ACTION_WIDTH - 3) * sx, (ACTION_HEIGHT - 3) * sy):diffuse(color("#152126")) end},
	LoadFont(UI_FONT) .. {
		Name = "ActionTitle",
		InitCommand = function(self) actionTitle = self self:xy(SCREEN_CENTER_X, (ACTION_Y - 98) * sy):zoom(.52 * math.min(sx, sy)):maxwidth((ACTION_WIDTH - 40) * sx / (.52 * math.min(sx, sy))):strokecolor(Color.Black) end,
	},
}
for i = 1, 5 do
	local y = ACTION_Y - 58 + (i - 1) * ACTION_ROW_GAP
	actionDefinition[#actionDefinition + 1] = Def.Quad{
		Name = "ActionFill" .. i,
		InitCommand = function(self) actionFills[i] = self self:xy(SCREEN_CENTER_X, y * sy):setsize((ACTION_WIDTH - 48) * sx, 27 * sy) end,
	}
	actionDefinition[#actionDefinition + 1] = LoadFont(UI_FONT) .. {
		Name = "ActionLabel" .. i,
		InitCommand = function(self) actionLabels[i] = self self:xy(SCREEN_CENTER_X, y * sy):zoom(.47 * math.min(sx, sy)):maxwidth((ACTION_WIDTH - 65) * sx / (.47 * math.min(sx, sy))):strokecolor(Color.Black) end,
	}
end
content[#content + 1] = actionDefinition
-- All comparison labels use the same typeface and explicit black outlines.
local function CompareText(name, x, y, zoom, text, width, align, tint, bind)
	local glyphs, core = {}, nil
	local z = zoom * COMPARE_FONT_SCALE * math.min(sx, sy)
	local ref = {}
	function ref:settext(value)
		for _, glyph in ipairs(glyphs) do glyph:settext(value) end
		core:settext(value) return self
	end
	function ref:diffuse(value) core:diffuse(value) return self end
	local function Init(self, dx, dy, ink)
		self:xy((x + dx) * sx, (y + dy) * sy):zoom(z):settext(text or ""):diffuse(ink):strokecolor(color("0,0,0,0")):shadowlength(0)
		if width then self:maxwidth(width * sx / z) end
		if align ~= nil then self:halign(align) end
	end
	local t = Def.ActorFrame{Name = name .. "Frame"}
	for i, offset in ipairs({{-1,0},{1,0},{0,-1},{0,1},{-1,-1},{-1,1},{1,-1},{1,1}}) do
		t[#t + 1] = LoadFont(COMPARE_FONT) .. {
			InitCommand = function(self)
				glyphs[i] = self Init(self, offset[1] * COMPARE_OUTLINE_RADIUS, offset[2] * COMPARE_OUTLINE_RADIUS, Color.Black)
			end,
		}
	end
	t[#t + 1] = LoadFont(COMPARE_FONT) .. {
		Name = name,
		InitCommand = function(self) core = self Init(self, 0, 0, tint or white) if bind then bind(ref) end end,
	}
	return t
end
local function CompareArrow(name, x, y, bind)
	local t = Def.ActorFrame{
		Name = name,
		InitCommand = function(self) self:xy(x * sx, y * sy) bind(self) end,
	}
	for _, ink in ipairs({Color.Black, white}) do
		local edge = ink == Color.Black and 1.1 or 0
		for _, part in ipairs({{0,0,10,0},{3.5,-1.5,5,45},{3.5,1.5,5,-45}}) do
			t[#t + 1] = Def.Quad{
				InitCommand = function(self)
					self:xy(part[1] * sx, part[2] * sy):setsize((part[3] + edge) * sx, (1.2 + edge) * sy):rotationz(part[4]):diffuse(ink)
				end,
			}
		end
	end
	return t
end
local comparePanel = Def.ActorFrame{
	Name = "ConversionComparison",
	InitCommand = function(self) comparison = self self:visible(false):draworder(110) end,
	Def.Quad{InitCommand = function(self) self:FullScreen():diffuse(color("0,0,0,0.8")) end},
	Def.Quad{InitCommand = function(self) self:xy(SCREEN_CENTER_X, COMPARE_Y * sy):setsize(COMPARE_WIDTH * sx, COMPARE_HEIGHT * sy):diffuse(gold) end},
	Def.Quad{InitCommand = function(self) self:xy(SCREEN_CENTER_X, COMPARE_Y * sy):setsize((COMPARE_WIDTH - 3) * sx, (COMPARE_HEIGHT - 3) * sy):diffuse(color("#152126")) end},
	CompareText("ComparisonTitle", 427, 113, .52, "", 700, nil, white, function(ref) comparisonTitle = ref end),
	CompareText("ComparisonStatus", 427, 351, .36, "", 700, nil, dim, function(ref) comparisonStatus = ref end),
	CompareText("ComparisonClose", 427, 391, .48, Text("CompareClose"), 400),
}
for _, style in ipairs({"sp", "dp"}) do
	local shift = style == "sp" and 0 or 362
	comparePanel[#comparePanel + 1] = CompareText("CompareStyle" .. style, 246 + shift, 153, .55, style == "sp" and "Single" or "Double", 200)
	comparePanel[#comparePanel + 1] = CompareText("CompareBefore" .. style, 287 + shift, 183, .38, Text("CompareBefore"), 70)
	comparePanel[#comparePanel + 1] = CompareText("CompareAfter" .. style, 362 + shift, 183, .38, Text("CompareAfter"), 70)
	for i, name in ipairs({"BEGINNER", "BASIC", "DIFFICULT", "EXPERT", "CHALLENGE"}) do
		local actors, y = {}, COMPARE_ROW_Y + (i - 1) * COMPARE_ROW_GAP
		comparisonCells[style][i] = actors
		comparePanel[#comparePanel + 1] = CompareText("CompareDifficulty" .. style .. i, 101 + shift, y, .37, name, 150, 0, white, function(ref) actors.label = ref end)
		comparePanel[#comparePanel + 1] = CompareText("CompareOld" .. style .. i, 287 + shift, y, .48, "", 50, nil, white, function(ref) actors.before = ref end)
		comparePanel[#comparePanel + 1] = CompareArrow("CompareArrow" .. style .. i, 325 + shift, y, function(actor) actors.arrow = actor end)
		comparePanel[#comparePanel + 1] = CompareText("CompareNew" .. style .. i, 362 + shift, y, .48, "", 50, nil, pink, function(ref) actors.after = ref end)
	end
end
content[#content + 1] = comparePanel
-- Decorations roots are flattened; lifecycle callbacks must live on a child.
return Def.ActorFrame{content}
