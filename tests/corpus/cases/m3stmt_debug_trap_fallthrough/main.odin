package m3stmt_debug_trap_fallthrough

import "base:intrinsics"

first :: proc() -> int { intrinsics.debug_trap() }
second :: proc() -> int { (intrinsics.debug_trap()) }

main :: proc() {}
