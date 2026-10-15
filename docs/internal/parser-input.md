# Parser input and literal milestone

Reachability and dead-code elimination are default, first-class compiler
capabilities. Input normalization retains raw token origins and source spans;
literal decoding retains exact digits and requires callers to keep provenance.
Neither stage guesses liveness or removes conditional declarations.

## Implemented boundary

Parser input normalization synthesizes semicolons at raw LF/EOF positions and
validates continuations, including comment and chained-continuation behavior.
It preserves explicit separators and file tags, keeps lexical errors visible in
the result, and writes only after validation and capacity checks.

The new `literal` component separates exact spelling/value decoding from grammar
and target conversion. Strings/runes include byte escapes, surrogate replacement,
raw CR removal, multiline exact indentation, blank lines, and CRLF normalization.
Numeric descriptors preserve base digits, decimal fractions, arbitrarily long
exponent digits, imaginary axis, and float bit patterns without host rounding.
This is a representation contract, not a claim that every representable magnitude
is a valid reference constant. Semantic analysis must apply reference limits.

The lexer also distinguishes `#!` line comments and `#+` file tags; `//+` remains
an ordinary comment. Header and literal/newline behavior have original corpus
regressions. The intentional CR/CRLF fixture is binary-attributed in Git to retain
its bytes across platforms. No upstream code or fixtures are vendored.

Installed compiler probes are the oracle for edge cases. Vocabulary/normalization
context comes from the
[official compiler tokenizer](https://github.com/odin-lang/Odin/blob/master/src/tokenizer.cpp)
and [language overview](https://odin-lang.org/docs/overview/).
Normalizing comments and decoding literals are tested through our public component
APIs; corpus runs verify independent reference expectations. A full candidate CLI
still does not exist, so these are not end-to-end compatibility measurements.

## Next sequence

Source-preserving syntax storage and structural declaration outlining now consume
normalized input; see `syntax-outlines.md`. Expand regions into expression/type/body
grammar without treating a clean outline as grammar success. Basic statement bodies
now consume exact regions through a separate entry point; see `bodies.md`.
Wire literal values through explicit syntax/semantic ownership
instead of pointers into temporary decode buffers. Keep recovery distinguishable
from success. Then establish name/type checking and typed IR with the reachability
analysis contract before backend emission. See `reachability.md` for required
roots, conservative effects, retention explanations, and correctness evidence.
