package p
outer :: proc() {
	@(no_instrumentation) inner :: proc() { _ = missing }
	inner()
}
