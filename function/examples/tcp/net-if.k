;;; net-if.k -- network pseudo interface

(define NetworkPseudoInterface (import "NetworkPseudoInterface"))

;; <arpa/inet.h> can define ntohl and htonl as macros only, and then dlsym does not find them.
;; This function reads the bytes of the integer in network order, on each type of processor.

(define %net-long (malloc 4))

(define ntohl
  (lambda (x)
    (set (int@ %net-long) x)
    (| (<< (& 255 (char@ %net-long 0)) 24)
       (<< (& 255 (char@ %net-long 1)) 16)
       (<< (& 255 (char@ %net-long 2))  8)
	   (& 255 (char@ %net-long 3)))))

(define htonl ntohl)

(define ifconfig
  (lambda (deviceNode localAddress remoteAddress protocol)
    (let ((if [NetworkPseudoInterface tunnel: deviceNode from: localAddress to: remoteAddress])
	  (bytes 0))
      [StdOut nextPutAll: '"; "]
      [StdOut nextPutAll: deviceNode]
      [StdOut nextPutAll: '" inet "]
      [StdOut nextPutAll: localAddress]
      [StdOut nextPutAll: '" --> "]
      [StdOut nextPutAll: remoteAddress]
      [StdOut nextPutAll: '" running\n"]
      (while (set bytes [if next])
	(protocol if [bytes _bytes]))
      [if close])))
