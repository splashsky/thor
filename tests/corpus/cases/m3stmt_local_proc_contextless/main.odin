package m3stmt_local_proc_contextless

main :: proc() {
	f := proc "contextless" () {_ = 1}
	f()
	g :: proc "contextless" () {}
	g()
}
