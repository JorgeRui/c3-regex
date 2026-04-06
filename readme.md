# C3 - Regex Engine

This project implements a complete regular expression engine in C3. The core of the engine, located in [`src/lexer.c3`](src/lexer.c3), consists of:

- **Lexer:** Converts the regex pattern string into a stream of tokens.
- **Parser:** Builds an abstract syntax tree (AST) from the token stream.
- **Compiler / VM:** Compiles the AST into a set of bytecode instructions, which are then interpreted by a custom virtual machine.

## Inspiration

This engine is inspired by several excellent projects and blog series:

- [Let's Build a Regex Engine](https://kean.blog/post/lets-build-regex) by Alexander Grebenyuk
- [Regex Engine Internals](https://www.abstractsyntaxseed.com/blog/regex-engine/introduction) by Abstract Syntax Seed
- [Ladybird browser's regex engine](https://github.com/LadybirdBrowser/ladybird/blob/master/Libraries/LibRegex/Rust/src/regex.rs)
- [How do Regular Expressions work](https://www.youtube.com/watch?v=u01jb8YN2Lw)

## Roadmap & TODOs

- [ ] Refactor: Move Lexer into its own module/class for clarity.
- [ ] Refactor: Parser improvements and modularization.
- [ ] Refactor: Add the ability for any Allocator.

- [ ] Feature: Full support for character classes, e.g., `[...]`, including ranges and negation.
- [ ] Feature: Add support for non-capturing groups `(?:...)` and named groups `(?<name>...)`.
- [ ] Feature: Handle backreferences (e.g., `\1`, `\k<name>`).
- [ ] Feature: Unicode support & improved case-insensitive matching logic.
- [ ] Feature: Implement advanced regex constructs (lookahead, lookbehind, etc.).

- [ ] Enhancement: Robust error handling & better user-friendly error messages.
- [ ] Quality: Add fuzz testing and expand the current suite of tests.
- [ ] Docs & Polish: Improve documentation and refine the public API.

If you'd like to contribute, feel free to tackle any of the tasks above or suggest additional features!

## Goal

The goal is to have this library migrated over to the C3, as part of their standard library.

You can check the [C3 Programming language](https://github.com/c3lang/)

## Current status

The lexer, parser, and a working VM that can execute most standard regex patterns (including quantifiers, alternation, grouping, anchors, and simple character classes like `\d`, `\w`) have been implemented. There are example tests and pretty-printers for the AST and bytecode.

Feedback, issues, and contributions are welcome!
