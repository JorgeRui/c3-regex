module regex;
import std::io;

// === LEXER ===

enum TokenType : char {
	TOKEN_CHARACTER,	// A single character
	TOKEN_DOT,			// .
	TOKEN_STAR,			// *
	TOKEN_PLUS,			// +
	TOKEN_QUESTION,		// ?
	TOKEN_CARET,		// ^
	TOKEN_DOLLAR,		// $
	TOKEN_PIPE,			// |
	TOKEN_LPAREN,		// (
	TOKEN_RPAREN,		// )
	TOKEN_LBRACKET,		// [
	TOKEN_COMMA,		// ,
	TOKEN_RBRACKET,		// ]
	TOKEN_LBRACE,		// {
	TOKEN_RBRACE,		// }
	TOKEN_ESCAPE,		// \
	TOKEN_CHAR_CLASS,	// [abc], \d, \w, etc.
	TOKEN_EOF			// End of input
}

struct Token {
	TokenType type;
	char ch; 			//Only used for TOKEN_CHARACTER
}

fn Token create_token(TokenType type, char ch) {
	Token token = { .type = type, .ch = ch };
	return token;
}

struct Lexer {
	String input;
	usz input_length;
	usz position;
}

// Returns the current character, or '\0' if at end.
fn char Lexer.peek(Lexer* self)
{
	if (self.position >= self.input_length || self.input[self.position] == '\0') return '\0';
	return self.input[self.position];
}

// Advances position and returns the next character, or '\0' if at end.
fn char Lexer.advance(Lexer* self)
{
	if (self.position >= self.input_length || self.input[self.position] == '\0') return '\0';
	char ch = self.input[self.position];
	self.position += 1;
	return ch;
}

// Returns true if the lexer is at the end of input.
fn bool Lexer.at_end(Lexer* self)
{
	return self.position >= self.input_length || self.input[self.position] == '\0';
}

fn void print_token(Token token) {
	switch (token.type) {
		case TOKEN_CHARACTER:
			io::printfn("TOKEN_CHARACTER: '%c'", token.ch);
		case TOKEN_DOT:
			io::printfn("TOKEN_DOT (.)");
		case TOKEN_STAR:
			io::printfn("TOKEN_STAR (*)");
		case TOKEN_PLUS:
			io::printfn("TOKEN_PLUS (+)");
		case TOKEN_QUESTION:
			io::printfn("TOKEN_QUESTION (?)");
		case TOKEN_CARET:
			io::printfn("TOKEN_CARET (^)");
		case TOKEN_DOLLAR:
			io::printfn("TOKEN_DOLLAR ($)");
		case TOKEN_PIPE:
			io::printfn("TOKEN_PIPE (|)");
		case TOKEN_LPAREN:
			io::printfn("TOKEN_LPAREN (()");
		case TOKEN_RPAREN:
			io::printfn("TOKEN_RPAREN ())");
		case TOKEN_LBRACKET:
			io::printfn("TOKEN_LBRACKET ([)");
		case TOKEN_RBRACKET:
			io::printfn("TOKEN_RBRACKET (])");
		case TOKEN_LBRACE:
			io::printfn("TOKEN_LBRACE ({)");
		case TOKEN_RBRACE:
			io::printfn("TOKEN_RBRACE (})");
		case TOKEN_ESCAPE:
			io::printfn("TOKEN_ESCAPE (\\)");
		case TOKEN_CHAR_CLASS:
			io::printfn("TOKEN_CHAR_CLASS (char class)");
		case TOKEN_EOF:
			io::printfn("TOKEN_EOF (\\0)");
		default:
			io::printfn("UNKNOWN TOKEN (char=\\x%02x)", token.ch);
	}
}

fn Token[] Lexer.lex(Lexer* self, Allocator allocator)
{
	Token[] tokens = alloc::new_array(allocator, Token, self.input_length + 1);
	usz token_index = 0;
	while (!Lexer.at_end(self))
	{
		char c = Lexer.advance(self);
		Token token = {};
		switch (c)
		{
			case '.': token.type = TOKEN_DOT;
			case '|': token.type = TOKEN_PIPE;
			case '(': token.type = TOKEN_LPAREN;
			case ')': token.type = TOKEN_RPAREN;
			case '[': token.type = TOKEN_LBRACKET;
			case ',': token.type = TOKEN_COMMA;
			case ']': token.type = TOKEN_RBRACKET;
			case '{': token.type = TOKEN_LBRACE;
			case '}': token.type = TOKEN_RBRACE;
			case '*': token.type = TOKEN_STAR;
			case '+': token.type = TOKEN_PLUS;
			case '?': token.type = TOKEN_QUESTION;
			case '^': token.type = TOKEN_CARET;
			case '$': token.type = TOKEN_DOLLAR;
			case '\\': {
				char next_character = Lexer.advance(self);
				if (next_character == '\0') {
					io::printfn("Error: Incomplete escape sequence at end of pattern");
					abort();
				}
				switch (next_character) {
					case 'd': case 'D': case 'w': case 'W': case 's': case 'S':
						token.type = TOKEN_CHAR_CLASS;
						token.ch = next_character;
						break;
					case 'n':
						token.type = TOKEN_CHARACTER;
						token.ch = '\n';
						break;
					case 't':
						token.type = TOKEN_CHARACTER;
						token.ch = '\t';
						break;
					case 'r':
						token.type = TOKEN_CHARACTER;
						token.ch = '\r';
						break;
					default:
						// Escaped literals (e.g. \. or \*)
						token.type = TOKEN_ESCAPE;
						token.ch = next_character;
				}
			}
			case '\0': token.type = TOKEN_EOF;
			// We're treating everything else as a character, including numbers and so on.
			default: token.type = TOKEN_CHARACTER; token.ch = c;
		}
		tokens[token_index++] = token;
	}
	return tokens[:token_index];
}

fn Token[] start_lex(Allocator allocator, String pattern)
{
	Lexer lexer = {
		.input = pattern,
		.input_length = pattern.len,
		.position = 0
	};
	return lexer.lex(allocator);
}

// === PARSER ===

enum NodeType {
	NODE_CHARACTER,
	NODE_DOT,
	NODE_CONCAT,
	NODE_OR,
	NODE_STAR,
	NODE_PLUS,
	NODE_CHAR_CLASS,
	NODE_QUESTION,
	NODE_GROUP,
	NODE_ANCHOR_START,
	NODE_ANCHOR_END,
	NODE_REPEAT
}

// Grammar:
//		Expression → Sequence ("|" Sequence)*
//		Sequence   → Factor+
//		Factor     → Atom Quantifier?
//		Atom       → CHAR | "." | "(" Expression ")"

struct Node {
	NodeType type;
	char ch; 		// Only used for NODE_CHARACTER
	int minimum;
	int maximum;
	int group_id; // For capturing groups, if needed
	bool lazy;
	Node* left;
	Node* right; 
}

fn Node* create_node(NodeType type, char ch, Node* left, Node* right) {
	Node* node = mem::alloc(Node);
	node.type = type;
	node.ch = ch;
	node.left = left;
	node.right = right;
	return node;
}

fn Node* create_repeat_node(Node* child, int minimum, int maximum) {
	Node* node = mem::alloc(Node);
	node.type = NODE_REPEAT;
	node.left = child;
	node.minimum = minimum;
	node.maximum = maximum;
	return node;
}

struct Parser {
	Token[] tokens;
	int position;
	Flags flags;
	int group_count; // For assigning group IDs to capturing groups
}

struct Flags {
	bool global;			// g
	bool case_insensitive;	// i
	bool multiline;			// m
	bool dot_all;			// s
	bool unicode;			// u
	bool unicode_sets;		// v
	bool sticky;			// y
	bool has_indices;		// d
}

fn Flags? parse_flags(String flag_str) {
	Flags flags = {};
	foreach (char ch : flag_str) {
		switch (ch) {
			case 'g': flags.global 				= true;
			case 'i': flags.case_insensitive 	= true;
			case 'm': flags.multiline 			= true;
			case 's': flags.dot_all 			= true;
			case 'u': flags.unicode 			= true;
			case 'v': flags.unicode_sets 		= true;
			case 'y': flags.sticky 				= true;
			case 'd': flags.has_indices 		= true;
			default:
				//TODO: better error handling
				io::printfn("Error: Invalid flag '%c'", ch);
				return io::FILE_NOT_FOUND~;
		}
	}
	return flags;
}


fn Node* parse(Token[] tokens) {
	//TODO: Pass flags from input, and use them during parsing and later stages.
	Flags flags = {};
	Parser parser = { .tokens = tokens, .position = 0, .flags = flags };
	return parse_expression(&parser);
}


fn Token Parser.peek(Parser* self) {
	if (self.position >= self.tokens.len) {
		return create_token(TOKEN_EOF, '\0');
	}
	return self.tokens[self.position];
}

fn Token Parser.advance(Parser* self) {
	if (self.position >= self.tokens.len) {
		return create_token(TOKEN_EOF, '\0');
	}
	Token token = self.tokens[self.position];
	self.position += 1;
	return token;
}

fn bool Parser.match(Parser* self, TokenType type) {
	if (self.peek().type == type) {
		self.advance();
		return true;
	}
	return false;
}

fn Node* parse_expression(Parser* self) {
	Node* left = parse_sequence(self);

	while (self.match(TOKEN_PIPE)) {
		Node* right = parse_sequence(self);
		left = create_node(NODE_OR, '\0', left, right);
	}
	return left;
}

fn Node* parse_sequence(Parser* p) {
    Node* left = parse_factor(p);

    while (is_sequence_start(Parser.peek(p))) {
        Node* right = parse_factor(p);
        left = create_node(NODE_CONCAT, '\0', left, right);
    }

    return left;
}

fn bool is_sequence_start(Token t) {
    switch (t.type) {
        case TOKEN_CHARACTER:
        case TOKEN_DOT:
        case TOKEN_LPAREN:
            return true;

        // TODO: add more when extending:
        // case TOKEN_LBRACKET:
        // case TOKEN_CARET:
        // case TOKEN_BACKREFERENCE:
        default:
            return false;
    }
}

// Parsing of factor (*, +, ?)
fn Node* parse_factor(Parser* p) {
    Node* node = parse_atom(p);

    while (true) {

		// (a)* or (a)*? <- lazy star
        if (Parser.match(p, TOKEN_STAR)) {
			Node* star_node = create_node(NODE_STAR, 0, node, null);

			if (Parser.match(p, TOKEN_QUESTION)) {
				star_node.lazy = true;
			}
			node = star_node;
			// (a)+ or (a)+? <- lazy plus
        } else if (Parser.match(p, TOKEN_PLUS)) {
			Node* plus_node = create_node(NODE_PLUS, 0, node, null);
			if (Parser.match(p, TOKEN_QUESTION)) {
				plus_node.lazy = true;
			}
			node = plus_node;
			// (a)? or (a)?? <- lazy optional
        } else if (Parser.match(p, TOKEN_QUESTION)) {
			Node* question_node = create_node(NODE_QUESTION, 0, node, null);
			if (Parser.match(p, TOKEN_QUESTION)) {
				question_node.lazy = true;
			}
			node = question_node;
			// {m} or {m,n}
		} else if (Parser.match(p, TOKEN_LBRACE)) {
			int minimum = parse_number(p);
			int maximum = minimum;

			if (Parser.match(p, TOKEN_COMMA)) {
				if (Parser.peek(p).type == TOKEN_RBRACE) {
					maximum = -1; // No upper limit {m,}
				} else {
					maximum = parse_number(p);
				}
			}

			if (!Parser.match(p, TOKEN_RBRACE)) {
				io::printfn("Error: Expected closing brace '}'");
				return null;
			}

			Node* repeat_node = create_repeat_node(node, minimum, maximum);

			if (Parser.match(p, TOKEN_QUESTION)) {
				repeat_node.lazy = true;
			}
			node = repeat_node;

        } else {
            break;
        }
    }

    return node;
}

fn Node* parse_atom(Parser* p) {

	Token token = Parser.peek(p);

	switch (token.type) {
		case TOKEN_CHARACTER:
			Parser.advance(p);
			return create_node(NODE_CHARACTER, token.ch, null, null);
		case TOKEN_DOT:
			Parser.advance(p);
			return create_node(NODE_DOT, 0, null, null);
		case TOKEN_LPAREN:
			Parser.advance(p);
			int group_id = p.group_count++;

			Node* node = parse_expression(p);

			if (!Parser.match(p, TOKEN_RPAREN)) {
				// TODO: better error handling
				io::printfn("Error: Expected closing parenthesis: ')'");
				return null;
			}
			Node* group_node = create_node(NODE_GROUP, 0, node, null);
			group_node.group_id = group_id;
			return group_node;
		case TOKEN_CARET:
			Parser.advance(p);
			return create_node(NODE_ANCHOR_START, 0, null, null);
		case TOKEN_DOLLAR:
			Parser.advance(p);
			return create_node(NODE_ANCHOR_END, 0, null, null);
		case TOKEN_CHAR_CLASS:
			Parser.advance(p);
			return create_node(NODE_CHAR_CLASS, token.ch, null, null);
		//TODO: backreferences, etc.
		default:
			// TODO: better error handling
			io::printfn("Error: Unexpected token at location: %d", p.position);
			io::printfn("Token type: %d", token.type.ordinal);
			io::printfn("Error: Unexpected token");
			return null;
	}
}

fn int parse_number(Parser* p) {
    int value = 0;

    while (Parser.peek(p).type == TOKEN_CHARACTER &&
           Parser.peek(p).ch >= '0' &&
           Parser.peek(p).ch <= '9') {

        value = value * 10 + (Parser.advance(p).ch - '0');
    }

    return value;
}


fn void print_ast(Node* node, int depth) {
    if (node == null) {
        io::printfn("null");
        return;
    }

    // indentation
    for (int i = 0; i < depth; i++) {
        io::print("  ");
    }

    switch (node.type) {
        case NODE_CHARACTER:
            io::printfn("CHAR('%c')", node.ch);
        case NODE_DOT:
            io::printfn("DOT");
        case NODE_CONCAT:
            io::printfn("CONCAT");
            print_ast(node.left, depth + 1);
            print_ast(node.right, depth + 1);
        case NODE_OR:
            io::printfn("OR");
            print_ast(node.left, depth + 1);
            print_ast(node.right, depth + 1);
        case NODE_STAR:
            io::printfn("STAR (lazy=%d)", node.lazy);
            print_ast(node.left, depth + 1);
        case NODE_PLUS:
            io::printfn("PLUS (lazy=%d)", node.lazy);
            print_ast(node.left, depth + 1);
        case NODE_QUESTION:
            io::printfn("QUESTION (lazy=%d)", node.lazy);
            print_ast(node.left, depth + 1);
		case NODE_REPEAT:
			io::printfn("REPEAT {min=%d, max=%d, lazy=%d}", node.minimum, node.maximum, node.lazy);
			print_ast(node.left, depth + 1);
		case NODE_ANCHOR_START:
			io::printfn("ANCHOR_START (^)");
		case NODE_ANCHOR_END:
			io::printfn("ANCHOR_END ($)");
		
		case NODE_CHAR_CLASS:
			io::printfn("CHAR_CLASS (%c)", node.ch);
        case NODE_GROUP:
            io::printfn("GROUP");
            print_ast(node.left, depth + 1);
        default:
            io::printfn("UNKNOWN");
    }
}


// === Compiler (PCRE Style) ===
enum OpCode {
	OP_CHAR,			// Match a specific character
	OP_ANY,				// Match any character (dot)
	OP_MATCH,			// Successful match
	OP_JUMP,			// Unconditional jump
	OP_SPLIT,			// Split execution
	OP_SAVE,			// Capture ground boundaries
	OP_ASSERT_START,	// Assert start of string (^)
	OP_ASSERT_END		// Assert end of string ($)
}


struct Instruction {
	OpCode opcode;
	int position;		// Position in the original pattern, for error reporting and debugging
	int first_target;
	int second_target;
	char ch;
	int group_num;		// For SAVE instruction, indicates which capture group to save
}

struct Program {
	Instruction* data;
	int len;
	int capacity;
}

fn Program create_program(Allocator allocator) {
	Program program = {};
	program.data = alloc::new_array(allocator, Instruction, 64);
	program.len = 0;
	program.capacity = 64;
	return program;
}

fn Program grow_program(Program program) {
	int new_capacity = program.capacity * 2;
	Instruction* new_data = alloc::new_array(tmem, Instruction, new_capacity);
	for (int i = 0; i < program.len; i++) {
		new_data[i] = program.data[i];
	}
	//TODO: Free capacity with the allocator when we have a proper allocator implementation
	program.data = new_data;
	program.capacity = new_capacity;
	return program;
}

struct Thread {
	int instruction_index;		// Index of the next instruction to execute
	int input_index;			// Index in the input string
	int* captures;				// Array of capture group boundaries (start and end indices)
}

fn int compile(Node* node, Program* program) {

	switch (node.type) {
		case NODE_CHARACTER:
			int index = emit(&*program, OP_CHAR);
			program.data[program.len - 1].ch = node.ch;
			return index;
		case NODE_DOT:
			return emit(&*program, OP_ANY);
		case NODE_CONCAT:
			int start = compile(node.left, program);
			compile(node.right, program);

			return start;
		case NODE_OR:
			int split = emit(&*program, OP_SPLIT);
			int left_start = program.len;
			compile(node.left, program);

			int jump = emit(&*program, OP_JUMP);
			int right_start = program.len;
			compile(node.right, program);

			int end = program.len;

            program.data[split].first_target = left_start;
            program.data[split].second_target = right_start;

            program.data[jump].first_target = end;

            return split;
		case NODE_STAR:
			int start = program.len;
			int split = emit(&*program, OP_SPLIT);
            int loop = program.len;
            compile(node.left, program);

            int jmp = emit(&*program, OP_JUMP);
            program.data[jmp].first_target = start;

            int end = program.len;

            if (!node.lazy) {
                // greedy
                program.data[split].first_target = loop;
                program.data[split].second_target = end;
            } else {
                // lazy
                program.data[split].first_target = end;
                program.data[split].second_target = loop;
            }

            return start;
		case NODE_PLUS:
            int start = program.len;

            compile(node.left, &*program);

            // simulate A*
            Node fake = {};
            fake.type = NODE_STAR;
            fake.left = node.left;
            fake.lazy = node.lazy;

            compile(&fake, &*program);

            return start;
		case NODE_QUESTION:
            int split = emit(&*program, OP_SPLIT);

            int body = program.len;
            compile(node.left, &*program);

            int end = program.len;

            if (!node.lazy) {
                program.data[split].first_target = body;
                program.data[split].second_target = end;
            } else {
                program.data[split].first_target = end;
                program.data[split].second_target = body;
            }

            return split;
		case NODE_GROUP:
            int start_save = emit(&*program, OP_SAVE);
            program.data[start_save].group_num = node.group_id * 2;

            compile(node.left, &*program);

            int end_save = emit(&*program, OP_SAVE);
            program.data[end_save].group_num = node.group_id * 2 + 1;

            return start_save;
		case NODE_ANCHOR_START:
			return emit(&*program, OP_ASSERT_START);
		case NODE_ANCHOR_END:
			return emit(&*program, OP_ASSERT_END);
		case NODE_CHAR_CLASS:
			int i = emit(&*program, OP_CHAR); // TEMP (upgrade later)
            program.data[i].ch = node.ch;
            return i;
		case NODE_REPEAT:
			int start = program.len;

            // emit min times
            for (int i = 0; i < node.minimum; i++) {
                compile(node.left, &*program);
            }

            // optional part
            if (node.maximum == -1) {
                // {m,} → infinite
                Node fake = {};
                fake.type = NODE_STAR;
                fake.left = node.left;
                fake.lazy = node.lazy;

                compile(&fake, &*program);
            } else {
                for (int i = node.minimum; i < node.maximum; i++) {
                    Node opt = {};
                    opt.type = NODE_QUESTION;
                    opt.left = node.left;
                    opt.lazy = node.lazy;

                    compile(&opt, &*program);
                }
            }

            return start;
		default:
			io::printfn("Error: Unknown node type during compilation");
			return -1;
	}
}

fn int emit(Program* program, OpCode opcode) {
	if (program.len >= program.capacity) {
		*program = grow_program(*program);
	}
	Instruction instruction = { .opcode = opcode };
	program.data[program.len++] = instruction;
	program.len++;
	return program.len - 1;
}

fn void print_program(Program* program) {
	for (int i = 0; i < program.len; i++) {
		Instruction inst = program.data[i];

		io::printf("%d: ", i);

		switch (inst.opcode) {
			case OP_CHAR:
				io::printfn("CHAR '%c'", inst.ch);
				break;

			case OP_ANY:
				io::printfn("ANY");
				break;

			case OP_MATCH:
				io::printfn("MATCH");
				break;

			case OP_JUMP:
				io::printfn("JMP %d", inst.first_target);
				break;

			case OP_SPLIT:
				io::printfn("SPLIT %d, %d", inst.first_target, inst.second_target);
				break;

			case OP_SAVE:
				io::printfn("SAVE %d", inst.group_num);
				break;

			case OP_ASSERT_START:
				io::printfn("ASSERT_START");
				break;

			case OP_ASSERT_END:
				io::printfn("ASSERT_END");
				break;

			default:
				io::printfn("UNKNOWN");
		}
	}
}



fn void main()
{
	String pattern = "^(ab|cd)+[xyz]?$";
	io::printn("== Regex pipeline test ==");
	io::printn("=== Lexer and Parser Tests ===");
	io::printn("");
	test_simple_char();
	test_concatenation();
	test_alternation();
	test_quantifier_star();
	test_precedence();
	test_grouping();
	test_combined();
	test_lazy();
	test_lazy_plus();
	test_lazy_optional();
	test_lazy_range();

}

fn void run_test(String title, String pattern) {
	io::printfn("=== %s ===", title);
	io::printfn("Regex pattern: '%s'", pattern);

	//1. Lexing
	Token[] tokens = start_lex(tmem, pattern);

	//2. Parsing
	Node* ast = parse(tokens);
	io::printn("--- AST ---");
	print_ast(ast, 0);
	//3. Compile to bytecode
	Program program = create_program(tmem);
    compile(ast, &program);
    emit(&program, OP_MATCH);

	io::printn("--- Bytecode ---");
	print_program(&program);
	io::printn("");
}


fn void test_simple_char()
{
	run_test("Test 1: Simple character", "a");
}

fn void test_concatenation()
{
	run_test("Test 2: Concatenation", "ab");
}

fn void test_alternation()
{
	run_test("Test 3: Alternation", "a|b");
}

fn void test_quantifier_star()
{
	run_test("Test 4: Quantifier *", "a*");
}

fn void test_precedence()
{
	run_test("Test 5: Precedence", "ab|cd");
}

fn void test_grouping()
{
	run_test("Test 6: Grouping", "(ab)+");
}

fn void test_combined()
{
	run_test("Test 7: Combined features", "^(ab|cd)+[xyz]?$");
}
fn void test_lazy()
{
    run_test("Test 8: Lazy quantifier (a*?)", "a*?");
}

fn void test_lazy_plus()
{
    run_test("Test 9: Lazy quantifier (a+?)", "a+?");
}

fn void test_lazy_optional()
{
    run_test("Test 10: Lazy quantifier (a??)", "a??");
}

fn void test_lazy_range()
{
	run_test("Test 11: Lazy quantifier with range (a{2,5}?)", "a{2,5}?");
}