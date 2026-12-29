" CodeMemory.st -- memory for generated machine code

  All code generators get their memory here, because current systems do not
  execute code in memory from malloc().
"

{ import: Objects }

{ include "code-memory.h" }

CodeMemory : Object ()

CodeMemory allocate_: _size			{ _return (oop)code_allocate((size_t)v__size); }
CodeMemory write_: _code from_: _buffer size_: _size	{ code_write((void *)v__code, (void *)v__buffer, (size_t)v__size); }
CodeMemory free_: _code				{ code_free((void *)v__code); }
