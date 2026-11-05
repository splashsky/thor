package p

when (true) {
	@(init, private) start :: (proc "contextless" () {})
	@(fini, private) stop :: (proc "contextless" () {})
}
