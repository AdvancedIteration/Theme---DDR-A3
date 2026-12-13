local function IsExtraStageCurrent()
	local ss = STATSMAN:GetCurStageStats()
	if ss then
		local stage = ss:GetStage()
		if stage == "Stage_Extra1" or stage == "Stage_Extra2" or stage == "Extra1" or stage == "Extra2" then
			return true
		end
	end
	return false
end

local star_offsets = { -47.5, -23, 3.5 }

return Def.ActorFrame {
	InitCommand = function(s)
		s:diffusealpha(1)
		-- コース中、および ALLOW EXTRA STAGE が有効なときはスター制度が対象外なので
		-- 台座(base/bar)ごと隠す。判定は ScreenEvaluation decorations\default.lua の
		-- IsStarDisplayDisabled() に集約してある。
		-- InitCommandで消しておかないと、子要素が個別に表示を戻すことがある。
		if IsStarDisplayDisabled and IsStarDisplayDisabled() then
			s:visible(false)
		end
	end,
	OnCommand = function(s)
		local isVisibleStage = not GAMESTATE:IsEventMode() and not IsExtraStageCurrent() and ManualExtraStageLevel == 0
		local hide = IsStarDisplayDisabled and IsStarDisplayDisabled()
		if hide then isVisibleStage = false end
		s:visible(isVisibleStage):diffusealpha(0):linear(0.2):diffusealpha(1)
		if hide then s:visible(false) end
	end,
	OffCommand = function(s)
		s:linear(0.2):diffusealpha(0)
	end,

	-- Top Base Frame --
	LoadActor(THEME:GetPathB("ScreenEvaluation", "decorations/stars/" .. Model() .. "base")) .. {
		InitCommand = function(s)
			s:xy(-2.16, 1)
		end
	},

	-- Top Earned Stars --
	Def.ActorFrame {
		InitCommand = function(s)
			s:xy(-1.8, 0.4)
		end,
		OnCommand = function(s)
			local parent = s:GetParent()
			local pn = PLAYER_1
			if parent and parent.GetX then
				if parent:GetX() > _screen.cx then
					pn = PLAYER_2
				end
			end
			
			local earned = 0
			if type(CalculateEarnedStars) == "function" then
				earned = CalculateEarnedStars(pn)
			end
			
			for i = 1, 3 do
				local child = s:GetChild("EarnedStarContainer_" .. i)
				if child then
					child:visible(i <= earned)
				end
			end
		end,

		Def.ActorFrame {
			Name = "EarnedStarContainer_1",
			InitCommand = function(s) s:x(star_offsets[1]) end,

			DDRStarVisual(THEME:GetPathG("", "_shared/stars/star")) .. {
				InitCommand = function(s)
					s:zoom(1.12):diffuse(color("1,.95,.025,0")):linear(0.01):smooth(0.3):diffusealpha(1)
					s:diffuseramp():effectcolor1(color("1,.95,.025,.35")):effectcolor2(color("1,.95,.025,.85")):effectperiod(0.70)
				end
			},
			DDRStarVisual(THEME:GetPathG("", "_shared/stars/star")) .. {
				InitCommand = function(s) s:diffusealpha(1) end
			}
		},
		Def.ActorFrame {
			Name = "EarnedStarContainer_2",
			InitCommand = function(s) s:x(star_offsets[2]) end,

			DDRStarVisual(THEME:GetPathG("", "_shared/stars/star")) .. {
				InitCommand = function(s)
					s:zoom(1.12):diffuse(color("1,.95,.025,0")):linear(0.01):smooth(0.3):diffusealpha(1)
					s:diffuseramp():effectcolor1(color("1,.95,.025,.35")):effectcolor2(color("1,.95,.025,.85")):effectperiod(0.70)
				end
			},
			DDRStarVisual(THEME:GetPathG("", "_shared/stars/star")) .. {
				InitCommand = function(s) s:diffusealpha(1) end
			}
		},
		Def.ActorFrame {
			Name = "EarnedStarContainer_3",
			InitCommand = function(s) s:x(star_offsets[3]) end,

			DDRStarVisual(THEME:GetPathG("", "_shared/stars/star")) .. {
				InitCommand = function(s)
					s:zoom(1.12):diffuse(color("1,.95,.025,0")):linear(0.01):smooth(0.3):diffusealpha(1)
					s:diffuseramp():effectcolor1(color("1,.95,.025,.35")):effectcolor2(color("1,.95,.025,.85")):effectperiod(0.70)
				end
			},
			DDRStarVisual(THEME:GetPathG("", "_shared/stars/star")) .. {
				InitCommand = function(s) s:diffusealpha(1) end
			}
		}
	}
}