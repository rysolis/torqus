// A user's own names at global scope, declared before any torqus header, do
// not clash with the names the headers use for their internals.
namespace classical {
int gadget_digit = 0;
}
namespace balanced {
int gadget_digit = 0;
}
template <typename T>
concept power_of_two_concept = true;

#include "tfhe/math/modswitch.hpp"
#include "tfhe/operation/bootstrap/gate_bootstrap.hpp"
#include "tfhe/operation/leveled/key_switch.hpp"
#include "tfhe/structure/gadget/gadget_repr.hpp"
