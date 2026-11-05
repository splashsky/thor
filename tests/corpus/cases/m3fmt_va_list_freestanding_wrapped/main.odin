package main
import "base:intrinsics"
List :: (intrinsics.c_va_list)
#assert((size_of((List)) == 24) && (align_of((List)) == 8))
#assert((offset_of((List), gp_offset) == 0) && (offset_of((List), fp_offset) == 4))
#assert((offset_of((List), overflow_arg_area) == 8) && (offset_of((List), reg_save_area) == 16))
