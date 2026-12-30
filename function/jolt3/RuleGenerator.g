% RuleGenerator -- Jolt generator for the rules of a Grammar	-*- fundamental -*-
%
% The input is an expression from RuleParser.  The result is a lambda.  Its
% argument self is a Matcher (see Grammar.st).  The code for an expression
% answers 0 if the expression does not match.

RuleGenerator : Parser ( grammar slots )

start		= { slots := 0 } expression:e			-> `(lambda (_closure _self self) ,e)

expression	= #( #alternatives expression*:e )		-> `(or ,@e)
		| #( #sequence .:e !. ) <expression e>
		| #( #sequence expression*:e )			-> `(let ((start (send (quote position) self)))
								      (or (and ,@e)
									  (send (quote reset) self start)))
		| #( #not expression:e )			-> `(let ((start (send (quote position) self)))
								      (if ,e (send (quote reset) self start) self))
		| #( #text expression:e )			-> `(let ((start (send (quote position) self)))
								      (and ,e (send (quote text) self start)))
		| #( #zeroOne  expression:e )			-> `(let () ,e self)
		| #( #zeroMany expression:e )			-> `(let () (while ,e) self)
		| #( #oneMany  expression:e )			-> { 0 } :none
								-> `(let ((some ,none))
								      (while ,e (set some self))
								      some)
		| #( #store slot:n !. )				-> `(send (quote store) self (quote ,n))
		| #( #store slot:n #( #dot ) )			-> `(send (quote storeNext) self (quote ,n))
		| #( #store slot:n #( #zeroOne  expression:e ) )
								-> `(let ()
								      (send (quote collect) self (quote ,n))
								      (if ,e (send (quote add) self (quote ,n)))
								      self)
		| #( #store slot:n #( #zeroMany expression:e ) )
								-> `(let ()
								      (send (quote collect) self (quote ,n))
								      (while ,e (send (quote add) self (quote ,n)))
								      self)
		| #( #store slot:n #( #oneMany  expression:e ) )
								-> { 0 } :none
								-> `(let ((some ,none))
								      (send (quote collect) self (quote ,n))
								      (while ,e
									(send (quote add) self (quote ,n))
									(set some self))
								      some)
		| #( #store slot:n expression:e )		-> `(and ,e (send (quote store) self (quote ,n)))
		| #( #dot )					-> `(send (quote next) self)
		| #( #literal .:x )				-> `(send (quote literal) self (quote ,x))
		| #( #string  .:s )				-> `(send (quote string)  self (quote ,s))
		| #( #class   .:c )				-> `(send (quote class)   self (quote ,c))
		| #( #structure expression:e )			-> `(let ((outer (send (quote enter) self)))
								      (and outer
									   (send (quote leave) self outer
										 (and ,e (send (quote atEnd) self)))))
		| #( #invoke .:n !. )				-> { grammar at: n } :r
								-> `(send (quote apply) self (quote ,r))
		| #( #invoke .:g .:n )				-> { (grammar named: g) at: n } :r
								-> `(send (quote apply) self (quote ,r))
		| #( #action .:f )				-> `(send (quote setResult) self
								      ((lambda (_send _state self result) ,f)
								       self self self (send (quote result) self)))
		| .:x						{ self error: 'unknown rule expression: ', x printString }

% The number of slots is the size of the array for the results of a rule

slot		= .:n { slots := slots max: n + 1 }		-> n
