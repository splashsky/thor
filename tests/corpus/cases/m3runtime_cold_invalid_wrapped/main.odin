package p
outer :: (proc "contextless" () {
	@(cold=(1)) local :: (proc "contextless" () {})
	(local)()
})
