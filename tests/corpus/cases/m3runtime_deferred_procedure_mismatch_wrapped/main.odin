package p

finish :: (proc(x: (bool)) {})
@(deferred_out=(finish))
start :: (proc() -> (int) { return (1) })
