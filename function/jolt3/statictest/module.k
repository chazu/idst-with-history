;; module.k -- check static code (../Makefile: "make statictest")
;;
;; This file runs as Jolt and as C code.  The two runs must print the same text.

(define println (lambda (x) [StdOut println: x]))

;; quoted objects

(println 'symbol)
(println '"string \"with\" quotes, \\ and \t tab")
(println '(a (b "c" 'd) -3 () ,e))
(println '42)
(println '-4611686018427387904)
(println '123456789012345678901234567890)
(println '-123456789012345678901234567890)
(println '(0.1 -2.5 0.00000000012345678901 3.0))
(println [1.5 + 2.25])
(println [(== 'symbol 'symbol) == '0])
(println ''quoted)

;; syntax: a syntax function can use a name that is defined here

(define twice (lambda (form) `(+ ,form ,form)))
(syntax double (lambda (form) (twice [form second])))
(printf "%ld\n" (double 21))

;; expressions with several values

(define choose (lambda (a b) (+ (if a 1 2) (* 10 (if (and a b) 3 (if (or a b) 4 5))))))
(printf "%ld %ld %ld %ld\n" (choose 0 0) (choose 0 1) (choose 1 0) (choose 1 1))

(define count
  (lambda (limit)
    (let ((i 0) (sum 0))
      (while 1
	(set i (+ i 1))
	(if (> i limit) (break))
	(if (% i 2) (continue))
	(set sum (+ sum i)))
      sum)))
(printf "%ld\n" (count 10))

;; the operands are evaluated from left to right, and a load is not delayed

(define trace (lambda (n) (printf "[%ld]" n) n))
(printf " %ld\n" (- (trace 5) (trace 3) (trace 1)))
(define cell 1)
(printf "%ld\n" (+ cell (let () (set cell 10) cell) cell))
(printf "%ld\n" (let ((x 1)) (+ x (set x 5) x)))

;; words

(printf "%ld %ld %ld\n" (/ -7 2) (% -7 2) (>> -16 2))
(printf "%d\n" (== (<< 1 (- (* 8 _WORD_SIZE) 1)) (- (<< 1 (- (* 8 _WORD_SIZE) 1)))))
(define buffer (malloc 64))
(set (char@  buffer 3) 200)	(printf "%ld\n" (char@  buffer 3))
(set (short@ buffer 3) 40000)	(printf "%ld\n" (short@ buffer 3))
(set (int@   buffer 3) -5)	(printf "%ld\n" (int@   buffer 3))
(set (long@  buffer 3) buffer)	(printf "%ld\n" (== buffer (long@ (+ buffer (* 3 _WORD_SIZE)))))

;; calls: many arguments, no arguments, a function that is a value

(define many (lambda (a b c d e f g h i j) (- (* a b) (+ c d e f g h i j))))
(printf "%ld %ld\n" (many 10 9 8 7 6 5 4 3 2 1) ((lambda () 7)))
(printf "%ld %ld %ld %ld %ld %ld %ld %ld %ld %ld\n" 1 2 3 4 5 6 7 8 9 10)
(define compose (lambda (f g x) (f (g x))))
(printf "%ld\n" (compose (lambda (x) (+ x 1)) (lambda (x) (* x 2)) 20))
(extern labs)
(printf "%ld\n" (labs -9))

;; a new definition does not change the calls before it

(define value (lambda () 1))	(printf "%ld " (value))
(define value (lambda () 2))	(printf "%ld\n" (value))

;; methods

(define X [Object _delegated])
(define-send 'answer X 42)
(define-send 'twice: X n [n + n])
(printf "%ld\n" [X answer])
(println [X twice: '21])

;; entries

(entry jolt_factorial (lambda (n) (if (< n 2) 1 (* n (jolt_factorial (- n 1))))))
(entry jolt_table 10 -20 jolt_factorial "word" (count 10) 'symbol)
(entry jolt_text "some text")
(printf "%ld %ld %ld %s %ld %s\n" (jolt_factorial 10) (long@ jolt_table 1) ((long@ jolt_table 2) 5)
	(long@ jolt_table 3) (long@ jolt_table 4) jolt_text)
(println (long@ jolt_table 5))

((dlsym "fflush") 0)
