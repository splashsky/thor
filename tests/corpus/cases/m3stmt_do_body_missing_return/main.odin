package m3stmt_do_body_missing_return

loop :: proc() -> int {for do break}
branch :: proc() -> int {if (1 == 1) do return 1}

main :: proc() {}
