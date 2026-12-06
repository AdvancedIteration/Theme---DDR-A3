-- Dedicated tween tracks for the selection objects, never the screen/input root.
function SelectionOptionsBlink(actor)
    if not actor then return end
    actor:stoptweening():visible(true):diffusealpha(1)
    local edge, due = 0, GetTimeSinceStart()+0.05
    actor.selectionOptionsBlink=true
    -- visible is not a tween property. Advance it on updates, like EnterDiff.
    actor:SetUpdateFunction(function(s)
        local now=GetTimeSinceStart()
        if now<due then return end
        edge=edge+1
        s:visible(edge%2==0)
        if edge>=7 then s:SetUpdateFunction(nil);s.selectionOptionsBlink=nil
        else due=now+0.05 end
    end)
end

function SelectionOptionsPanelReturn(actor)
    if not actor then return end
    if actor.selectionOptionsBlink then actor:SetUpdateFunction(nil);actor.selectionOptionsBlink=nil end
    actor:stoptweening():visible(true):diffusealpha(0):linear(0.05):diffusealpha(0.75)
        :linear(0.1):diffusealpha(0.25):linear(0.1):diffusealpha(1)
end

-- Expand about the category actor's centre, preserving its configured scale.
function SelectionOptionsCategoryReturn(actor)
    actor:finishtweening()
    local x,y=actor:GetZoomX(),actor:GetZoomY()
    actor:diffusealpha(0):zoomx(x*0.8):zoomy(y*0.4)
        :decelerate(0.2):zoomx(x):zoomy(y):diffusealpha(1)
end
