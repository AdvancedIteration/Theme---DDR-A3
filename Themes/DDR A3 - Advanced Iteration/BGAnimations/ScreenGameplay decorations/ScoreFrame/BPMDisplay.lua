-- プレイ中の BPM 表示(ScoreFrame/default.lua がプレイヤーごとに読み、ShowBPMDisplay() で alpha 1 / 0 を決める)。
-- 2026-10-30: 表示しない設定では見張りを付けない。表示する文字が変わったときだけ settext する
--   (以前は毎フレーム GetChild と settext を呼んでいた)。
local function BPMText()
	local bpm = GAMESTATE:GetPlayerState(GAMESTATE:GetMasterPlayerNumber()):GetSongPosition():GetCurBPS() * 60
	return string.format("%02.0f", bpm)
end

local t = Def.ActorFrame{};

t[#t+1] = LoadFont("_impact 32px")..{
	Name="BPMDisplay";
	InitCommand=function(s) s:draworder(101):zoomx(0.9):zoomy(0.68):shadowlength(1) end,
};

t.InitCommand=function(self)
	if type(ShowBPMDisplay) == "function" and not ShowBPMDisplay() then return end
	local bpmDisplay = self:GetChild("BPMDisplay")
	local last = nil
	self:SetUpdateFunction(function()
		local text = BPMText()
		if text ~= last then
			last = text
			bpmDisplay:settext(text)
		end
	end)
end

return t;
