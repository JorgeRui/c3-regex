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
	TOKEN_RBRACKET,		// ]
	TOKEN_LBRACE,		// {
	TOKEN_RBRACE,		// }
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
			case ']': token.type = TOKEN_RBRACKET;
			case '{': token.type = TOKEN_LBRACE;
			case '}': token.type = TOKEN_RBRACE;
			case '*': token.type = TOKEN_STAR;
			case '+': token.type = TOKEN_PLUS;
			case '?': token.type = TOKEN_QUESTION;
			case '^': token.type = TOKEN_CARET;
			case '$': token.type = TOKEN_DOLLAR;
			case '\\': io::printfn("NOT IMPLEMENTED: '\\'");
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
	NODE_QUESTION,
	NODE_GROUP,
	NODE_ANCHOR_START,
	NODE_ANCHOR_END
}

// Grammar:
//		Expression → Sequence ("|" Sequence)*
//		Sequence   → Factor+
//		Factor     → Atom Quantifier?
//		Atom       → CHAR | "." | "(" Expression ")"

struct Node {
	NodeType type;
	char ch; 		// Only used for NODE_CHARACTER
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

struct Parser {
	Token[] tokens;
	int position;
	Flags flags;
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
        if (Parser.match(p, TOKEN_STAR)) {
            node = create_node(NODE_STAR, 0, node, null);
        } else if (Parser.match(p, TOKEN_PLUS)) {
            node = create_node(NODE_PLUS, 0, node, null);
        } else if (Parser.match(p, TOKEN_QUESTION)) {
            node = create_node(NODE_QUESTION, 0, node, null);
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
			Node* node = parse_expression(p);
			if (!Parser.match(p, TOKEN_RPAREN)) {
				// TODO: better error handling
				io::printfn("Error: Expected closing parenthesis: ')'");
				return null;
			}
			return create_node(NODE_GROUP, 0, node, null);
		case TOKEN_CARET:
			Parser.advance(p);
			return create_node(NODE_ANCHOR_START, 0, null, null);
		case TOKEN_DOLLAR:
			Parser.advance(p);
			return create_node(NODE_ANCHOR_END, 0, null, null);
		//TODO: Character classes, anchors, backreferences, etc.
		default:
			// TODO: better error handling
			io::printfn("Error: Unexpected token at location: %d", p.position);
			io::printfn("Token type: %d", token.type.ordinal);
			io::printfn("Error: Unexpected token");
			return null;
	}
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
            break;

        case NODE_DOT:
            io::printfn("DOT");
            break;

        case NODE_CONCAT:
            io::printfn("CONCAT");
            print_ast(node.left, depth + 1);
            print_ast(node.right, depth + 1);
            break;

        case NODE_OR:
            io::printfn("OR");
            print_ast(node.left, depth + 1);
            print_ast(node.right, depth + 1);
            break;

        case NODE_STAR:
            io::printfn("STAR");
            print_ast(node.left, depth + 1);
            break;

        case NODE_PLUS:
            io::printfn("PLUS");
            print_ast(node.left, depth + 1);
            break;

        case NODE_QUESTION:
            io::printfn("QUESTION");
            print_ast(node.left, depth + 1);
            break;

        case NODE_GROUP:
            io::printfn("GROUP");
            print_ast(node.left, depth + 1);
            break;

        default:
            io::printfn("UNKNOWN");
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
}


fn void test_simple_char()
{
	String pattern = "a";
	Token[] tokens = start_lex(tmem, pattern);
	Node* ast = parse(tokens);
	io::printn("Test 1: Simple char");
	io::printfn("Regex pattern: '%s'", pattern);
	print_ast(ast, 0);
	io::printn("");
}

fn void test_concatenation()
{
	String pattern = "ab";
	Token[] tokens = start_lex(tmem, pattern);
	Node* ast = parse(tokens);
	io::printn("Test 2: Concatenation");
	io::printfn("Regex pattern: '%s'", pattern);
	print_ast(ast, 0);
	io::printn("");
}

fn void test_alternation()
{
	String pattern = "a|b";
	Token[] tokens = start_lex(tmem, pattern);
	Node* ast = parse(tokens);
	io::printn("Test 3: Alternation");
	io::printfn("Regex pattern: '%s'", pattern);
	print_ast(ast, 0);
	io::printn("");
}

fn void test_quantifier_star()
{
	String pattern = "a*";
	Token[] tokens = start_lex(tmem, pattern);
	Node* ast = parse(tokens);
	io::printn("Test 4: Quantifier (star)");
	io::printfn("Regex pattern: '%s'", pattern);
	print_ast(ast, 0);
	io::printn("");
}

fn void test_precedence()
{
	String pattern = "a|b*";
	Token[] tokens = start_lex(tmem, pattern);
	Node* ast = parse(tokens);
	io::printn("Test 5: Precedence (a|b*)");
	io::printfn("Regex pattern: '%s'", pattern);
	print_ast(ast, 0);
	io::printn("");
}

fn void test_grouping()
{
	String pattern = "(a|b)";
	Token[] tokens = start_lex(tmem, pattern);
	Node* ast = parse(tokens);
	io::printn("Test 6: Grouping");
	io::printfn("Regex pattern: '%s'", pattern);
	print_ast(ast, 0);
	io::printn("");
}

fn void test_combined()
{
	String pattern = "(ab)+";
	Token[] tokens = start_lex(tmem, pattern);
	Node* ast = parse(tokens);
	io::printn("Test 7: Combined (ab)+");
	io::printfn("Regex pattern: '%s'", pattern);
	print_ast(ast, 0);
	io::printn("");
}