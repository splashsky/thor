package m3stmt_deferred_divergence_fallthrough

first :: proc() -> int { defer unreachable() }
second :: proc() -> int { defer (unreachable()) }

main :: proc() {}
