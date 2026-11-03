package m3exact_text

main :: proc() {
	#assert('λ' == 955 && '\xE9' == 233)
	#assert("\x00" + "a" == "\x00a")
	#assert(true && !false)
}
