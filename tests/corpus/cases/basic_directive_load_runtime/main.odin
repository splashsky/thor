package main
import "core:fmt"
main::proc(){fmt.println(string(#load("data.txt"))=="abc\n",#exists("data.txt"),#exists("missing.dat"),#load_hash("data.txt","crc32")==#hash("abc\n","crc32"),len(#load_directory("assets")))}
