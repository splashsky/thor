package p

f :: proc "contextless" () {
	get :: (proc "contextless" () -> (int) {return (x)})
	@(thread_local = ("localexec")) x := (1)
	_ = (get)()
}
