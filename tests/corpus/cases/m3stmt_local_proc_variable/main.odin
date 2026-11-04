package m3stmt_local_proc_variable

main :: proc() {
	f := proc() {_ = 1}
	_ = f
	g := (proc() {})
	_ = g
}
