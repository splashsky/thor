package m3stmt_do_body_returns

if_bare :: proc() -> int {if 1 == 1 do return 1; else do return 2}
if_wrapped :: proc() -> int {if (1 == 1) do return 1; else do return 2}
forever :: proc() -> int {for do _ = 1}
loop_bare :: proc() {for 1 == 1 do break}
loop_wrapped :: proc() {for (1 == 1) do break}
loop_continue :: proc() {for do continue}

main :: proc() {}
