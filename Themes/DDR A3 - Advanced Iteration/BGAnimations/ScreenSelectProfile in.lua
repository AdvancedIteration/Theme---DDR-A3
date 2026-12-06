return Def.Actor{
    -- 新規登録の画面から戻ったときは入場の待ちを無くす(登場演出を省くため。→ _DDRRegister.lua)。
    OnCommand=function(s) s:sleep(_G.DDR_REGISTER_RETURNING and 0 or 1) end,
}