package main
import "core:fmt"
main::proc(){#unroll for ch,i in "aβ" {fmt.println(int(ch),i)}}
