package p
outer :: (proc() {
	@(no_instrumentation=(true)) inner :: (proc() { _ = (missing) })
	(inner)()
})
