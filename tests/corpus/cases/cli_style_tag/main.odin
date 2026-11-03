#+vet !semicolon
package main
main :: proc() { a := 1; _ = a; }
broken :: ;
