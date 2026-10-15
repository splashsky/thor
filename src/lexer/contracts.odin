package lexer

import "../source"

Token_Index :: distinct u32

Token_Range :: struct {
	file: source.File_ID,
	start: Token_Index,
	end: Token_Index,
}
