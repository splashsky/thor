package main
import "core:fmt"
main::proc(){count:=0;#unroll for in 0..<3 {count+=1};fmt.println(count)}
