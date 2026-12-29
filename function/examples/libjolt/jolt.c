/* jolt.c -- start the jolt runtime compiler from C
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

#include <id/id.h>
#include "jolt.h"

extern struct __libid *_libid_init(int *argcp, char ***argvp, char ***envpp);
extern void __id__init__libjolt(struct __libid *_libid);

void *libjolt_init(int *argcp, char ***argvp, char ***envpp)
{
  static void *eval= 0;
  if (!eval)
    {
      struct __libid *_libid= _libid_init(argcp, argvp, envpp);
      struct __send send= { 0, 1, 0 };
      __id__init__libjolt(_libid);
      send.selector= _libid->intern("initialise");
      send.receiver= _libid->import("Jolt");
      eval= ((oop (*)(struct __send *, oop, oop))_libid->bindv(&send))(&send, send.receiver, send.receiver);
    }
  return eval;
}
