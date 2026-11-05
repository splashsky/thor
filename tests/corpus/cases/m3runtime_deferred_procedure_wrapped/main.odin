package p

when (true) {
	finish :: (proc(x: (int)) {})
}
@(deferred_out=(finish))
start :: (proc() -> (int) { return (1) })
