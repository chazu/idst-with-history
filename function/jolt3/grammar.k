;; grammar.k -- check the grammars inside expressions ("make test" runs this file)

(define Integer (import "Integer"))
(define failures 0)

(define check
  (lambda (name expected actual)
    (let ((want [expected printString])
	  (have [actual   printString]))
      (or [want = have]
	  (let ()
	    (set failures (+ failures 1))
	    (printf "FAIL %s: expected %s, got %s\n" name [want _stringValue] [have _stringValue]))))))

(check "choice"		'2	['{ 'ab' | 'ac' <- '2 } match: '"ac"])
(check "no match"	0	['{ a = 'x' ; b = a a } match: '"xy"])
(check "end of input"	'3	['{ 'x' 'y'? 'z'* !. <- '3 } match: '"x"])
(check "slots"		'34
  ['{ number = [0-9]+ $ <- [Integer fromString: result base: '10] ;
      ( number ->0 ','? <- [self @ '0] )* ->1
	<- [[self @ '1] second]
    } match: '"12,34,5"])
(check "list"		'2	['{ #( #foo . ->2 .* ) <- [self @ '2] } match: '((foo 2 3) 4)])
(check "string in list"	0	['{ #( #foo ) } match: '("foo")])
(check "recursion"	'98
  ['{ list = '(' (list ->0 | !')' . ->0)* ->1 ')' <- [self @ '1] ; list <- [[result second] first] } match: '"(a(b)c)"])
(check "expression"	'(a (unquote b))
  ['{ form = COLA-expression ->0 ' '* <- [self @ '0] ; form ->0 '!' <- [self @ '0] } match: '"(a ,b) !"])

;; a rule in another grammar

['{ digit = [0-9] ; digits = digit+ $ } name: 'numbers]
(check "other grammar"	'"42"	['{ '<' numbers-digits ->0 '>' <- [self @ '0] } match: '"<42>"])

;; a grammar without a quote reads the text after it

(define seen 0)
{ (!'.' .)* $ ->0 '.' <- `(set seen ',[self @ '0]) } any text.
(check "text after"	'" any text"	seen)

(if failures (exit 1))
(printf "the grammars work\n")
