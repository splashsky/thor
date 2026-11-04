package m3stmt_proc_argument_capture

main :: proc() {
	local := 1
	apply :: proc "contextless" (f: proc "contextless" ()) {_ = f}
	apply(proc "contextless" () {_ = local})
	_ = local
}
