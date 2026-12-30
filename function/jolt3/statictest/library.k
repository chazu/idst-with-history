;; library.k -- entries for program.c

(entry gcd (lambda (a b) (while b (let ((r (% a b))) (set a b) (set b r))) a))

(define next-prime
  (lambda (n)
    (let ((i 2))
      (set n (+ n 1))
      (while (<= (* i i) n)
	(if (% n i)
	    (set i (+ i 1))
	    (let () (set i 2) (set n (+ n 1)))))
      n)))

(entry primes 2 3 5 7 (next-prime 7))
(entry greeting "gcd and primes:")
