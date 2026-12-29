/* jolt.h -- glue to jolt runtime compiler
 *
 * Copyright (c) 2006, 2007 Ian Piumarta
 * All rights reserved.
 *
 * Permission is hereby granted, free of charge, to any person obtaining a
 * copy of this software and associated documentation files (the 'Software'),
 * to deal in the Software without restriction, including without limitation
 * the rights to use, copy, modify, merge, publish, distribute, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, provided that the above copyright notice(s) and this
 * permission notice appear in all copies or substantial portions of the
 * Software.
 *
 * THE SOFTWARE IS PROVIDED 'AS IS'.  USE ENTIRELY AT YOUR OWN RISK.
 *
 * If you use this software in a product, an acknowledgment in the product
 * documentation would be appreciated but is not required.
 *
 * Last edited: 2007-07-11 10:49:14 by piumarta on emilia
 */

#ifndef __jolt_h
#define __jolt_h

/* Start the Id runtime and the Jolt compiler.  The value is a function that
 * takes a string of Jolt source, and evaluates each expression in it.  It
 * answers the value of the last expression.  Cast it to the type that you need:
 *
 *   typedef long (*eval_t)(const char *);
 *   eval_t eval= (eval_t)libjolt_init(&argc, &argv, &envp);
 */

extern void *libjolt_init(int *argcp, char ***argvp, char ***envpp);

#endif
