package m3stmt_defer_break_return

loop_direct :: proc() -> int {for {defer break}}
loop_block :: proc() -> int {for {defer {break}}}
switch_direct :: proc() -> int {switch {case: defer break; return 1}}
switch_block :: proc() -> int {switch {case: defer {break}; return 1}}
optional_direct :: proc() -> int {for {defer (1 == 1) or_break}}
optional_block :: proc() -> int {for {defer {((1 == 1)) or_break}}}
inner_loop :: proc() -> int {for {defer for {break}}}
inner_switch :: proc() -> int {switch {case: defer for {break}; return 1}}

main :: proc() {}
