-- Dedicated reusable graphic assembled from the language-selection material.
function DDRPayButtonLayer(name,texture,width,height,sourceWidth,sourceHeight,cap,additive,commands)
    return LoadActor(THEME:GetPathG("","ArcadePay/Button.lua"), {
        name=name,texture=texture,width=width,height=height,
        sourceWidth=sourceWidth,sourceHeight=sourceHeight,cap=cap,
        additive=additive,commands=commands,
    })
end
