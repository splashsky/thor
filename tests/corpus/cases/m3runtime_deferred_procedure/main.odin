package p

finish :: proc(x: int) {}
@(deferred_out=finish)
start :: proc() -> int { return 1 }
