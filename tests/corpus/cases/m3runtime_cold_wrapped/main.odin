package p
@(cold) global :: (proc "contextless" () {})
outer :: (proc "contextless" () {
	@(cold) local :: (proc "contextless" () {})
	@(cold=(false)) warm :: (proc "contextless" () {})
	(local)()
	(warm)()
})
