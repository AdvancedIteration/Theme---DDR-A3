-- Transition actors can receive On while loading, before the user closes options.
-- The underlay Off command owns SelectionOptionsClosing at the real exit start.
return Def.Actor{
    OnCommand=function(s) s:linear(0.1) end,
};
