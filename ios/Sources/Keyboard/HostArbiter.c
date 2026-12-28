// Copied, with changes, from Dictus (https://github.com/getdictus/dictus-ios), DictusKeyboard/HostArbiterActivation.m,
// commit caae337. MIT License, Copyright (c) 2026 PIVI Solutions (see NOTICE).
//
// UIKit's _UIKeyboardArbiterClient knows which app a keyboard is in, but is off in a third-party keyboard: its class
// method +enabled says NO. This makes it say YES. UIKit asks once, early, so it is done while the keyboard is loaded,
// before any other code of ours. A crash here would mean a keyboard that never shows: every step is checked, nothing
// private is linked, and it does no more than this. HostFinder.swift reads what the arbiter then says.
#include <objc/runtime.h>
#include <stddef.h>

static signed char say_yes(id self, SEL command) { return 1; }

__attribute__((constructor)) static void turn_on_arbiter(void) {
  Class type = objc_getClass("_UIKeyboardArbiterClient");
  if (!type) return;
  Method enabled = class_getClassMethod(type, sel_registerName("enabled"));
  if (!enabled || method_getNumberOfArguments(enabled) != 2) return;
  char result[8] = {0};
  method_getReturnType(enabled, result, sizeof result);
  if (result[0] == 'B' || result[0] == 'c') method_setImplementation(enabled, (IMP)say_yes);
}
