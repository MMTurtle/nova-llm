/* Lua 5.1 host for llm/lowmem_test.sh: caps the Lua heap like a calculator with little memory
   left, and runs the calculator's event loop. usage: caphost CAP_KB file.lua ...
   The cap applies only inside the event handlers, since the calculator's own code isn't on the Lua heap. */
#include <stdio.h>
#include <stdlib.h>
#include <lua.h>
#include <lauxlib.h>
#include <lualib.h>
static size_t used = 0, peak = 0, cap = 0;
static void *alloc(void *ud, void *p, size_t osize, size_t nsize) {
  (void)ud;
  if (nsize == 0) { free(p); used -= osize; return NULL; }
  if (used - osize + nsize > cap) return NULL;
  void *q = realloc(p, nsize);
  if (q) { used = used - osize + nsize; if (used > peak) peak = used; }
  return q;
}
static int setcap(lua_State *L) { cap = (size_t)(luaL_checknumber(L, 1) * 1024); peak = used; return 0; }
/* __event(name [, arg]): calls on[name] like the calculator would. If an error escapes the
   handler (which would stop the script on a calculator), the cap is lifted so the driver can
   report it, and it returns false plus the message. */
static int event(lua_State *L) {
  int n = lua_gettop(L);
  lua_getglobal(L, "on");
  lua_getfield(L, -1, luaL_checkstring(L, 1));
  if (n > 1) lua_pushvalue(L, 2);
  if (lua_pcall(L, n > 1 ? 1 : 0, 0, 0)) { cap = (size_t)-1 / 2; lua_pushboolean(L, 0); lua_insert(L, -2); return 2; }
  lua_pushboolean(L, 1); return 1;
}
static int gbool(lua_State *L, const char *g) { lua_getglobal(L, g); int b = lua_toboolean(L, -1); lua_pop(L, 1); return b; }
/* __run(max, readyfn): the calculator's event loop: timer ticks and paints until readyfn() and the
   timer has stopped. Returns ticks, and the handler + message if an error escaped one. */
static int run(lua_State *L) {
  int max = luaL_checkint(L, 1), t;
  size_t lim = cap, big = (size_t)-1 / 2;
  cap = big;
  for (t = 1; t <= max; t++) {
    if (gbool(L, "TIMER_ON")) {
      lua_getglobal(L, "on"); lua_getfield(L, -1, "timer"); lua_remove(L, -2);
      cap = lim; int e1 = lua_pcall(L, 0, 0, 0); cap = big;
      if (e1) { cap = (size_t)-1 / 2; lua_pushinteger(L, t); lua_pushstring(L, "timer"); lua_pushvalue(L, -3); return 3; }
    }
    if (gbool(L, "INVALID")) {
      lua_pushboolean(L, 0); lua_setglobal(L, "INVALID");
      lua_getglobal(L, "on"); lua_getfield(L, -1, "paint"); lua_remove(L, -2); lua_getglobal(L, "GC");
      cap = lim; int e2 = lua_pcall(L, 1, 0, 0); cap = big;
      if (e2) { cap = (size_t)-1 / 2; lua_pushinteger(L, t); lua_pushstring(L, "paint"); lua_pushvalue(L, -3); return 3; }
    }
    lua_pushvalue(L, 2); lua_call(L, 0, 1);
    int ready = lua_toboolean(L, -1); lua_pop(L, 1);
    if (ready && !gbool(L, "TIMER_ON")) break;
  }
  lua_pushinteger(L, t); return 1;
}
static int peakkb(lua_State *L) { lua_pushnumber(L, peak / 1024.0); return 1; }
int main(int argc, char **argv) {
  cap = (size_t)atol(argv[1]) * 1024;
  lua_State *L = lua_newstate(alloc, NULL);
  luaL_openlibs(L);
  lua_register(L, "__peakkb", peakkb);
  lua_register(L, "__setcap", setcap);
  lua_register(L, "__event", event);
  lua_register(L, "__run", run);
  for (int i = 2; i < argc; i++)
    if (luaL_dofile(L, argv[i])) { printf("ERROR in %s: %s\n", argv[i], lua_tostring(L, -1)); break; }
  printf("peak heap %.0f KB (cap %ld KB)\n", peak / 1024.0, atol(argv[1]));
  return 0;
}
