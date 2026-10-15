package lexer

Kind :: enum u8 {
	Invalid,
	EOF,
	Whitespace,
	Newline,
	Byte_Order_Mark,
	Line_Comment,
	Block_Comment,
	File_Tag,
	Identifier,
	Integer,
	Float,
	Imaginary,
	Rune,
	String,
	Raw_String,
	Multiline_String,
	Multiline_Raw_String,
	Kw_Import,
	Kw_Foreign,
	Kw_Package,
	Kw_Typeid,
	Kw_When,
	Kw_Where,
	Kw_If,
	Kw_Else,
	Kw_For,
	Kw_Switch,
	Kw_In,
	Kw_Not_In,
	Kw_Do,
	Kw_Case,
	Kw_Break,
	Kw_Continue,
	Kw_Fallthrough,
	Kw_Defer,
	Kw_Return,
	Kw_Proc,
	Kw_Struct,
	Kw_Union,
	Kw_Enum,
	Kw_Bit_Set,
	Kw_Bit_Field,
	Kw_Map,
	Kw_Dynamic,
	Kw_Auto_Cast,
	Kw_Cast,
	Kw_Transmute,
	Kw_Distinct,
	Kw_Using,
	Kw_Context,
	Kw_Or_Else,
	Kw_Or_Return,
	Kw_Or_Break,
	Kw_Or_Continue,
	Kw_Asm,
	Kw_Matrix,
	Assign,
	Not,
	Hash,
	At,
	Dollar,
	Pointer,
	Question,
	Add,
	Subtract,
	Multiply,
	Divide,
	Remainder,
	Modulo,
	And,
	Or,
	Xor,
	And_Not,
	Shift_Left,
	Shift_Right,
	Logical_And,
	Logical_Or,
	Double_Star,
	Add_Assign,
	Subtract_Assign,
	Multiply_Assign,
	Divide_Assign,
	Remainder_Assign,
	Modulo_Assign,
	And_Assign,
	Or_Assign,
	Xor_Assign,
	And_Not_Assign,
	Shift_Left_Assign,
	Shift_Right_Assign,
	Logical_And_Assign,
	Logical_Or_Assign,
	Increment,
	Decrement,
	Arrow,
	Undefined,
	Equal,
	Not_Equal,
	Less,
	Greater,
	Less_Equal,
	Greater_Equal,
	Open_Paren,
	Close_Paren,
	Open_Bracket,
	Close_Bracket,
	Open_Brace,
	Close_Brace,
	Colon,
	Semicolon,
	Dot,
	Comma,
	Range,
	Range_Half,
	Range_Full,
	Backslash,
}

@(require_results)
classify_word :: proc "contextless" (text: string) -> Kind {
	switch text {
	case "import": return .Kw_Import
	case "foreign": return .Kw_Foreign
	case "package": return .Kw_Package
	case "typeid": return .Kw_Typeid
	case "when": return .Kw_When
	case "where": return .Kw_Where
	case "if": return .Kw_If
	case "else": return .Kw_Else
	case "for": return .Kw_For
	case "switch": return .Kw_Switch
	case "in": return .Kw_In
	case "not_in": return .Kw_Not_In
	case "do": return .Kw_Do
	case "case": return .Kw_Case
	case "break": return .Kw_Break
	case "continue": return .Kw_Continue
	case "fallthrough": return .Kw_Fallthrough
	case "defer": return .Kw_Defer
	case "return": return .Kw_Return
	case "proc": return .Kw_Proc
	case "struct": return .Kw_Struct
	case "union": return .Kw_Union
	case "enum": return .Kw_Enum
	case "bit_set": return .Kw_Bit_Set
	case "bit_field": return .Kw_Bit_Field
	case "map": return .Kw_Map
	case "dynamic": return .Kw_Dynamic
	case "auto_cast": return .Kw_Auto_Cast
	case "cast": return .Kw_Cast
	case "transmute": return .Kw_Transmute
	case "distinct": return .Kw_Distinct
	case "using": return .Kw_Using
	case "context": return .Kw_Context
	case "or_else": return .Kw_Or_Else
	case "or_return": return .Kw_Or_Return
	case "or_break": return .Kw_Or_Break
	case "or_continue": return .Kw_Or_Continue
	case "asm": return .Kw_Asm
	case "matrix": return .Kw_Matrix
	case "notin": return .Kw_Not_In
	}
	return .Identifier
}

@(private="package", require_results)
classify_symbol :: proc "contextless" (text: string) -> Kind {
	switch text {
	case "=": return .Assign
	case "!": return .Not
	case "#": return .Hash
	case "@": return .At
	case "$": return .Dollar
	case "^": return .Pointer
	case "?": return .Question
	case "+": return .Add
	case "-": return .Subtract
	case "*": return .Multiply
	case "/": return .Divide
	case "%": return .Remainder
	case "%%": return .Modulo
	case "&": return .And
	case "|": return .Or
	case "~": return .Xor
	case "&~": return .And_Not
	case "<<": return .Shift_Left
	case ">>": return .Shift_Right
	case "&&": return .Logical_And
	case "||": return .Logical_Or
	case "**": return .Double_Star
	case "+=": return .Add_Assign
	case "-=": return .Subtract_Assign
	case "*=": return .Multiply_Assign
	case "/=": return .Divide_Assign
	case "%=": return .Remainder_Assign
	case "%%=": return .Modulo_Assign
	case "&=": return .And_Assign
	case "|=": return .Or_Assign
	case "~=": return .Xor_Assign
	case "&~=": return .And_Not_Assign
	case "<<=": return .Shift_Left_Assign
	case ">>=": return .Shift_Right_Assign
	case "&&=": return .Logical_And_Assign
	case "||=": return .Logical_Or_Assign
	case "++": return .Increment
	case "--": return .Decrement
	case "->": return .Arrow
	case "---": return .Undefined
	case "==": return .Equal
	case "!=": return .Not_Equal
	case "<": return .Less
	case ">": return .Greater
	case "<=": return .Less_Equal
	case ">=": return .Greater_Equal
	case "(": return .Open_Paren
	case ")": return .Close_Paren
	case "[": return .Open_Bracket
	case "]": return .Close_Bracket
	case "{": return .Open_Brace
	case "}": return .Close_Brace
	case ":": return .Colon
	case ";": return .Semicolon
	case ".": return .Dot
	case ",": return .Comma
	case "..": return .Range
	case "..<": return .Range_Half
	case "..=": return .Range_Full
	case "\\": return .Backslash
	}
	return .Invalid
}

@(require_results)
is_trivia :: proc "contextless" (kind: Kind) -> bool {
	#partial switch kind {
	case .Whitespace, .Newline, .Byte_Order_Mark, .Line_Comment, .Block_Comment, .File_Tag:
		return true
	case:
		return false
	}
}
