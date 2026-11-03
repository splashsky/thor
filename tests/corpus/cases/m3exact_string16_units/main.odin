package m3exact_string16_units

value :: string16("A\U0001f600B")
#assert(len(value) == 4)
#assert(value[0] == 65 && value[1] == 0xd83d && value[2] == 0xde00 && value[3] == 66)
#assert(len(cstring16("a\x00b")) == 3)
#assert(value == string16("A") + string16("\U0001f600B"))
