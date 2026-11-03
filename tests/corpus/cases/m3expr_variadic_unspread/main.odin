package p

f :: proc "contextless" (items: ..int) {}
g :: proc(items: []int) {
	f(items)
}
