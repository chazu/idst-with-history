;; hello.k -- a program that is only Jolt

(entry main
  (lambda (argc argv)
    (let ((i 1))
      (while (< i argc)
	(printf "hello, %s\n" (long@ argv i))
	(set i (+ i 1))))
    0))
