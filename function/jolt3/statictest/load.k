;; load.k -- load the modules that were compiled to C, as idst does it for "import:"

(define import-module (lambda (name) (send '_import: Object name "__id__init__static")))

(import-module "./module")
(import-module "./sanaras")
