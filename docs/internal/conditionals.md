# Conditional statements and header context

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Initializers, conditions, every written
branch, nested body obligations, and source origins remain explicit. Parsing does
not evaluate conditions, choose branches, infer scopes, skip required checking,
or remove syntax. Semantic analysis must establish roots, dependencies, effects,
traps, and retention reasons before default liveness transformation or emission.

## Implemented boundary

The body grammar now records 'if'/'when', matching alternative chains, braced
bodies, and single-statement 'do' bodies. 'if' retains optional simple-statement
initializers with explicit separators; 'when' has only a condition. Conditions,
initializer statements, separators, and alternatives have distinct syntax roles.
Source-error recovery retains malformed roles with findings rather than inventing
values. No public owner/API, allocator, import allowance, or global grammar mode
was added. The shared four-allocation workspace retains its sizing, cancellation,
allocation-free calls, output atomicity, ownership, and failure-injection rules.

Header frames stop before unparenthesized literal bodies. Unary/binary/conditional
operands and cast values inherit that policy; groups, calls, subscripts, and
literal elements establish their own value context. Header initializers follow
the same brace rule. Leaving a nested expression restores context through frame
ownership. Temporary simple-expression wrappers become condition nodes before
publication, preserving source bytes and all expression children.

Synthetic separators can precede a braced body or an attached 'else'. Initializer
separators must be explicit; an explicit semicolon after a braced branch detaches
'else'. 'do' bodies contain one non-empty statement and start on the same line as
the first condition token or alternative's 'else'. Source line queries borrow the
snapshot through the call without retaining it in scratch. `PAR055` through
`PAR060` identify condition/body, separator, alternative, and 'do' constraints.
Configured style and disallow-do policy remain driver obligations.

All written branches remain syntax, including nested procedure-body regions.
Opaque directive productions still cause whole-body
handoff, retaining prior errors and one counted grammar obligation. A nonzero
handle, clean syntax storage, or literal condition never authorizes semantic use
or branch removal. Runtime branch scopes differ from selected 'when' declaration
visibility; a written block alone cannot decide semantic scope.

## Evidence

Eleven tests cover source-ordered layouts, initializer roles, header brace context,
nested groups/calls/subscripts/casts, newline rules, alternatives, 'do', recovery,
prior findings, body obligations, atomic buffers, and workspace reuse. Nine
operand-position control-keyword cases (`return`/`defer`/`break`/`continue`/
`if`/`when`/`for`/`switch`) pin `PAR013` recovery instead of silent handoff.
Stress
checks use 2,000 nested conditionals, 2,000 alternative-chain links, 2,000 invalid
assignment-condition/'do' levels, and 2,048 generated streams. Every published
result crosses immutable syntax validation. Two driver tests retain exact literal
digits in caller buffers after source/tree/scratch release and preserve body
obligations across every written compile-time branch.

Eighteen original corpus additions record initializer/condition effects, grouped
and nested composite values, 'when' declaration visibility, nested 'do'/alternative
association, accepted newline forms, and thirteen intended rejections tied to
exact diagnostic positions. Selected 'when' declarations, including 'do' forms,
enter the enclosing scope. 'if' initializer names remain available to its branches
but do not escape the statement. Inactive 'when' syntax is checked, while its
semantic checking differs from false runtime 'if' branches, which still diagnose
missing names. Preserve these distinctions before default reachability/DCE.

Local installed-reference probes establish fixture behavior; the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provides primary grammar context. Code and fixtures are original. This milestone
passes 18 component checks, 154 compiler tests, 23 tooling tests, and 176 reference
cases. Raw evidence stays under ignored artifacts. No compiler CLI or
candidate-versus-reference compatibility measurement exists.

## Next sequence

Loop headers and body grammar are covered in `loops.md`.
Switch headers and case grammar are covered in `switches.md`.
Label attachment and branch provenance are covered in `labels.md`.
Polymorphic signatures and constraints are covered in `polymorphic-procedures.md`.
Record headers and unnamed fields are covered in `record-headers.md`.
Matrix/bit-set/bit-field syntax is covered in `specialized-types.md`.
Aggregate header tags are covered in `aggregate-tags.md`.
Procedure suffix tags are covered in `procedure-tags.md`.
Procedure parameter prefixes are covered in `parameter-prefixes.md`.
Shared signature names and prefix placement are covered in `shared-names.md`.
Local declaration attributes are covered in `local-attributes.md`.
Extend type directives, complex mixed fields, file attributes/directives, and file/package policy before full parse success.
Establish owned semantic values and name/type/control-flow checking before typed
IR with default first-class reachability/DCE and direct encoding under an explicit
target/ABI.
