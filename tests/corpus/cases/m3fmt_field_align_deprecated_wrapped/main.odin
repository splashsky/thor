package main
Old :: (struct #field_align((4)) { a: (u8), b: (u8) })
#assert((size_of((Old)) == 8) && (align_of((Old)) == 4) && (offset_of((Old), b) == 4))
