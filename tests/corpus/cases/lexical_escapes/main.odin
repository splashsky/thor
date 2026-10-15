package main
Text :: "\e\x41\u03BB\U0001F642\101"
#assert(len(Text) == 9)
#assert(Text[0] == 27)
#assert(Text[8] == 65)
main :: proc() {}
