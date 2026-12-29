/* Send with delegation.  If the receiver does not understand the message, bind2()
 * sends _delegate to it, and looks in the answer.  The method then has the state
 * of the object that understood the message, but "self" is still the receiver.
 *
 * The compiler writes _sendv(), which uses this macro. */

#undef _sendx
#define _sendx(ARGS, MSG, N, RCV, ARG...) ({					\
  struct __send _s= { (MSG), (N), (RCV), 0, 0, (ARGS) };			\
  struct __lookup _l= _libid->bind2(_s.selector, _s.receiver);			\
  _s.state= _l.state;								\
  _s.closure= _l.closure;							\
  ((_imp##N##_t)_l.closure->method)((oop)&_s, _l.state, _s.receiver, ##ARG);	\
})
