-- 明示的な#BACKGROUND → 主BGCHANGESの最初の拍、という表示区間だけを補う。
-- エンジン/テーマ動画/DanceStageのいずれでも同じ判定を使う。
local plan = nil
local function Refresh(root)
	plan = SongInitialBackground(GAMESTATE:GetCurrentSong())
	root:visible(false)
	if not plan then return end
	local image = root:GetChild("InitialImage")
	image:Load(plan.path):scale_or_crop_background()
	-- underlayは本体の背景暗幕より上なので、背景の明るさをここで反映する。
	local brightness = PREFSMAN:GetPreference("BGBrightness")
	root:GetChild("InitialDim"):diffusealpha(1 - math.max(0, math.min(1, brightness)))
	Trace("[InitialBG] " .. plan.path .. " → beat=" .. tostring(plan.beat))
end

return Def.ActorFrame{
	OnCommand=function(s)
		Refresh(s)
		s:SetUpdateFunction(function(self)
			local beat = GAMESTATE:GetSongPosition():GetSongBeat()
			self:visible(plan ~= nil and beat < plan.beat)
		end)
	end,
	-- ScreenGameplayを再作成しないコースでも、その曲の宣言に切り替える。
	CurrentSongChangedMessageCommand=function(s) Refresh(s) end,
	Def.Quad{
		InitCommand=function(s) s:FullScreen():diffuse(Color.Black) end,
	},
	Def.Sprite{ Name="InitialImage" },
	Def.Quad{
		Name="InitialDim",
		InitCommand=function(s) s:FullScreen():diffuse(Color.Black) end,
	},
}
