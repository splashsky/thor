package main
import "core:fmt"
main::proc(){sum:=0;#unroll for i in 0..<4 {if i==1 {continue};sum+=i};fmt.println(sum)}
