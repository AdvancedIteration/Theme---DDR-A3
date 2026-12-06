-- Fixed scroll-speed choices use the engine's own CMod option storage.
function CSpeedActive(pn,screen)
	if not IsFullOptionEnabled() or (type(IsDanCourse)=="function" and IsDanCourse()) then return false end
	if type(DDRSelectionOptionLock)=="function" and DDRSelectionOptionLock() then return false end
	if type(LCYLActive)=="function" and LCYLActive() then return false end
	if type(EncoreConstantForced)=="function" and EncoreConstantForced() then return false end
	if screen then
		for i=0,40 do
			local ok,row=pcall(function() return screen:GetOptionRow(i) end)
			if not ok or not row then break end
			if row:GetName()=="Speed" then return row:GetChoiceInRowWithFocus(pn)>=24 end
		end
	end
	local po=GAMESTATE:GetPlayerState(pn):GetPlayerOptions("ModsLevel_Preferred")
	local value=po:CMod()
	return type(value)=="number" and value>0
end

function OptionRowDDRSeriesOnly()
	return {
		Name="DDRSeriesOnly",LayoutType="ShowAllInRow",SelectType="SelectOne",
		OneChoiceForAllPlayers=true,Choices={"ALL","DDR"},ExportOnChange=false,
		LoadSelections=function(self,list) list[ReadPrefFromFile("DDRSeriesOnly")=="On" and 2 or 1]=true end,
		SaveSelections=function(self,list) WritePrefToFile("DDRSeriesOnly",list[2] and "On" or "Off") end,
	}
end

-- Actual selected-chart timing, with core BPM weighted by elapsed time.
function OptionChartBPMInfo(song,steps)
	if not song then return nil end
	local ok,td=pcall(function() return steps and steps:GetTimingData() or song:GetTimingData() end)
	if not ok or not td then return nil end
	local good,actual=pcall(function() return td:GetActualBPM() end)
	if not good or type(actual)~="table" then actual=song:GetDisplayBpms() end
	local low,high=tonumber(actual[1]),tonumber(actual[2])
	if not low or not high then return nil end
	local segments={}
	local got,raw=pcall(function() return td:GetBPMsAndTimes(true) end)
	if not got or type(raw)~="table" then got,raw=pcall(function() return td:GetBPMs() end) end
	for _,v in ipairs(got and type(raw)=="table" and raw or {}) do
		local beat,bpm
		if type(v)=="table" then beat,bpm=tonumber(v[1]),tonumber(v[2])
		elseif type(v)=="string" then local a,b=v:match("^%s*([%-%d%.]+)%s*=%s*([%d%.]+)");beat,bpm=tonumber(a),tonumber(b) end
		if beat and bpm and bpm>0 then segments[#segments+1]={beat,bpm} end
	end
	table.sort(segments,function(a,b) return a[1]<b[1] end)
	local endOK,last=pcall(function() return steps and steps:GetLastBeat() or song:GetLastBeat() end)
	local weights={}
	if endOK and type(last)=="number" then
		for i,v in ipairs(segments) do
			local first=math.max(0,v[1]);local finish=math.min(last,segments[i+1] and segments[i+1][1] or last)
			if finish>first then
				local times,a,b=pcall(function() return td:GetElapsedTimeFromBeat(first),td:GetElapsedTimeFromBeat(finish) end)
				local seconds=(times and type(a)=="number" and type(b)=="number") and math.max(0,b-a) or (finish-first)*60/v[2]
				weights[v[2]]=(weights[v[2]] or 0)+seconds
			end
		end
	end
	local core,best=nil,-1
	for bpm,seconds in pairs(weights) do
		if seconds>best or (seconds==best and (not core or bpm<core)) then core,best=bpm,seconds end
	end
	return {min=low,core=core or high,max=high}
end

function OptionChartBPMText(song,steps,mult)
	local info=OptionChartBPMInfo(song,steps)
	if not info then return "?" end
	local function value(bpm) return tostring(math.floor(bpm*(tonumber(mult) or 1)+0.5)) end
	if info.min==info.max then return value(info.min) end
	return value(info.min).." - "..value(info.core).." - "..value(info.max)
end
