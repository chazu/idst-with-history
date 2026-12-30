% FunctionParser -- parser for the function language of Jolt	-*- fundamental -*-
%
% The syntax is the same as in ../jolt2/ColaGrammar.st.  The parser does not
% read the space after an expression: input from a terminal would have to wait
% for the next line before it could evaluate the expression.

FunctionParser : COLAParser ()

Comment		= ';' (!EndOfLine .)*

start		= Spacing Form:f				-> { f asExpression }
finish		= Spacing EndOfFile

Form		= Number | Name | String | List | Send | Quotation | Grammar

List		= '(' (Spacing Form)*:f Spacing ')'		-> `(,@f)

% Numbers

Number		= '-' Unsigned:n				-> { n negated }
		| '+'* Unsigned
Unsigned	= ( [0-9]+ '.' [0-9]+ )$:s			-> { Float fromString: s }
		| '0x' [0-9A-Fa-f]+$:s				-> { Integer fromString: s base: 16 }
		| '0b' [01]+$:s					-> { Integer fromString: s base: 2 }
		| [0-9]+$:s					-> { Integer fromString: s base: 10 }

% Names and strings

Name		= ( NameCharacter (NameCharacter | [0-9])* )$:s	-> `,#s
NameCharacter	= [-a-zA-Z_!#$%&*+./:<=>?@\\^|~]

String		= ["] (!["] Character)*:s ["]			-> `,$s

% Quotations

Quotation	= [']  Spacing Form:f				-> `(quote ,f)
		| '`'  Spacing Form:f				-> `(quasiquote ,f)
		| ',@' Spacing Form:f -> { #'unquote-splicing' }:n	-> `(,n ,f)
		| ','  Spacing Form:f				-> `(unquote ,f)

% Message sends: [receiver message] becomes (send 'selector receiver arguments...)

Send		= '[' Spacing Form:r Spacing <Message r>:m Spacing ']'	-> m

Message		= .:r ( Keyword:s Spacing Form:a		-> `(,a) :l
			( Spacing Keyword:k Spacing Form:a	{ s := s, k.  l add: a } )*
								-> `(send (quote ,#s) ,r ,@l)
		      | [-+!%&*,/<=>?@\\|~]+$:s Spacing Form:a	-> `(send (quote ,#s) ,r ,a)
		      | Word$:s					-> `(send (quote ,#s) ,r)
		      )
Keyword		= (Word ':')$
Word		= [a-zA-Z_] [a-zA-Z_0-9]*

Grammar		= '{' <error 'a grammar inside an expression is not supported'>
