package p

f :: proc(a: ^[2]int, s: []int, text: string, i: int) {
	a[i] = s[i]
	s[i] = a[i]
	_ = a[i:]
	_ = s[i:]
	_ = text[i]
	_ = text[i:]
}
