% RuleParser -- parser for grammars inside Jolt expressions	-*- fundamental -*-
%
% The syntax is the same as in ../jolt2/ColaGrammar.st, not the same as in the
% .g files:
%
%	{ name = expression ;  ...  start-expression }
%
%	'abc' "abc" . [a-z]		characters
%	#name #'name' #( e )		a symbol, a list
%	name  grammar-name		a rule here or in another grammar
%	!e  e?  e*  e+  e e  e | e  ( e )
%	e $				the result is the text of e
%	e ->N				store the result (all results of e* e+ e?) in N
%	<- form				the result is the value of the Jolt expression
%
% The result is a Grammar (see Grammar.st).  FunctionParser defines Form.

RuleParser : COLAParser ()

Blank		= ( Space | '//' (!EndOfLine .)* )*

RuleSet		= '{' Blank					-> { self newGrammar } :g
		  ( RuleName:n '=' Blank Choice:e (';' Blank)?	{ g at: n put: e } )*
		  ( Choice:e					{ g startWith: e } )?
		  '}'						-> g

RuleName	= IdentifierName:n Blank			-> n

Choice		= Series:h ( '|' Blank Series )*:t		-> `(alternatives ,h ,@t)
Series		= Item+:i					-> `(sequence ,@i)

Item		= Operand:e	( '?' Blank			-> `(zeroOne  ,e) :e
				| '*' Blank			-> `(zeroMany ,e) :e
				| '+' Blank			-> `(oneMany  ,e) :e
				| '$' Blank			-> `(text     ,e) :e
				)*
				( Slot:n			-> `(store ,n ,e) :e
				)?				-> e

Operand		= '!' Blank Operand:e				-> `(not ,e)
		| RuleName:g '-' RuleName:n			-> `(invoke ,g ,n)
		| RuleName:n !'='				-> `(invoke ,n)
		| Quoted:s					-> `(string ,s)
		| '[' (!']' Character)*:c ']' Blank		-> { c asString asCharacterClass } :c
								-> `(class ,c)
		| '#' Blank '(' Blank Choice:e ')' Blank	-> `(structure ,e)
		| '#' Blank ( RuleName | Quoted ):s		-> `(literal ,#s)
		| Slot:n					-> `(store ,n)
		| '<-' Blank Spacing Form:f Blank		-> `(action ,f)
		| '.' Blank					-> `(dot)
		| '(' Blank Choice:e ')' Blank			-> e

Slot		= '->' Blank DecimalDigit+ $:n Blank		-> `,=n

Quoted		= ['] (!['] Character)*:s ['] Blank		-> `,$s
		| ["] (!["] Character)*:s ["] Blank		-> `,$s
