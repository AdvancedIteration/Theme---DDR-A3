-- 本体の名前入力が必須とするカーソル。metrics の CursorOnCommand で隠す。
return Def.Quad { InitCommand = function(self) self:zoomto(32, 24) end }
