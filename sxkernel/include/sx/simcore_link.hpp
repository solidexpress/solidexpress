#pragma once
// Desktop builds include the real simcore FFI. The slim WASM/customizer
// target compiles the same call sites against wasm_simcore_stub.hpp.

#if defined(SX_WASM_SLIM)
#include "sx/wasm_simcore_stub.hpp"
#else
#include <simcore.h>
#endif
