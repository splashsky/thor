package main
import "base:intrinsics"
List :: (intrinsics.c_va_list)
#assert((size_of((List)) == size_of((rawptr))))
#assert((align_of((List)) == align_of((rawptr))))
