package main
import "base:intrinsics"
List :: (intrinsics.c_va_list)
#assert((size_of((List)) == 32) && (align_of((List)) == 8))
#assert((offset_of((List), __stack) == 0) && (offset_of((List), __gr_top) == 8))
#assert((offset_of((List), __vr_top) == 16) && (offset_of((List), __gr_offs) == 24))
#assert((offset_of((List), __vr_offs) == 28))
