package m3stmt_proc_argument

main :: proc() {
	apply :: proc "contextless" (f: proc "contextless" ()) {_ = f}
	apply(proc "contextless" () {_ = 1})
}
