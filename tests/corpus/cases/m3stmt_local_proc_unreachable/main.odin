package m3stmt_local_proc_unreachable

main :: proc() {
	f := proc() {return; _ = 1}
	_ = f
}
