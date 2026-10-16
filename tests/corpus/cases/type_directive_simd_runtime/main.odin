package main
import "core:fmt"
main::proc(){a:=#simd [4]f32{1,2,3,4};b:=a+a;v:=transmute([4]f32)b;fmt.println(v[0],v[3])}
