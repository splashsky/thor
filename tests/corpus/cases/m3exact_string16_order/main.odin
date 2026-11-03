package m3exact_string16_order

#assert(string16("\u0100") < string16("\u00ff"))
empty :: string16("")
slice :: string16("x")[1:1]
joined :: empty + empty
#assert(empty == slice && empty == joined)
#assert(empty < slice && joined < slice)
#assert(!(empty < joined) && !(joined < empty))
