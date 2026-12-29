;;; test.k -- check the header structures, without a network
;;; "make test" runs this file.  Only tcp.k needs a tunnel device (see 00_README).

(load "structure.k")

(load "net-if.k")
(load "net-ip.k")
(load "net-tcp.k")

(define failures 0)

(define check
  (lambda (name expected actual)
    (if (!= expected actual)
	(let ()
	  (set failures (+ failures 1))
	  (printf "FAIL %s: expected %ld, got %ld\n" name expected actual)))))

(define packet (calloc 1 64))

(define bytes
  (lambda (addr string)		; string holds pairs of hexadecimal digits
    (let ((i 0))
      (while (char@ string (* 2 i))
	(let ((hi (char@ string (* 2 i)))
	      (lo (char@ string (+ 1 (* 2 i)))))
	  (set (char@ addr i) (+ (* 16 (if (< hi 58) (- hi 48) (- hi 87)))
				 (if (< lo 58) (- lo 48) (- lo 87)))))
	(set i (+ i 1))))))

;; an IP header with a correct checksum, then a TCP header

(bytes packet "450000281c4640004006b1faac100a63ac100a0c")
(bytes (+ packet 20) "d4310050fedcba980123456750127fff12345678")

(check "ip-version"		4		(ip-version		packet))
(check "ip-headerSize"		5		(ip-headerSize		packet))
(check "ip-length"		40		(ip-length		packet))
(check "ip-identification"	7238		(ip-identification	packet))
(check "ip-timeToLive"		64		(ip-timeToLive		packet))
(check "ip-protocol"		6		(ip-protocol		packet))
(check "ip-sourceAddress"	(+ (<< 172 24) 1051235) (ip-sourceAddress packet))
(check "ip-destinationAddress"	(+ (<< 172 24) 1051148) (ip-destinationAddress packet))
(check "checksum"		65535		(compute-ip-checksum	packet))

(let ((tcp (ip-payload packet)))
  (check "payload"		20		(- tcp packet))
  (check "tcp-sourcePort"	54321		(tcp-sourcePort		tcp))
  (check "tcp-destinationPort"	80		(tcp-destinationPort	tcp))
  (check "tcp-sequenceNumber"	(+ (<< 65244 16) 47768) (tcp-sequenceNumber tcp))
  (check "tcp-offset"		5		(tcp-offset		tcp))
  (check "tcp-controlBits"	18		(tcp-controlBits	tcp))
  (check "tcp-window"		32767		(tcp-window		tcp))
  (check "tcp-checksum"		4660		(tcp-checksum		tcp)))

(set (ip-sourceAddress packet) 16909060)
(check "set source"		16909060	(ip-sourceAddress	packet))
(check "destination after set"	(+ (<< 172 24) 1051148) (ip-destinationAddress packet))
(check "protocol after set"	6		(ip-protocol		packet))
(set (ip-timeToLive packet) 7)
(check "set time to live"	7		(ip-timeToLive		packet))
(check "protocol after set"	6		(ip-protocol		packet))

(if failures
    (exit 1)
    (printf "header structures: no failures\n"))
