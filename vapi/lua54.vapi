/*
 * Minimal Vala binding for the subset of the Lua 5.4 C API used by Carol.
 * Lua sources are vendored in libs/lua.
 */
[CCode (cheader_filename = "lua.h,lualib.h,lauxlib.h", lower_case_cprefix = "lua_", cprefix = "LUA_")]
namespace Lua {

    [CCode (cname = "LUA_REGISTRYINDEX")]
    public const int REGISTRYINDEX;
    [CCode (cname = "LUA_NOREF")]
    public const int NOREF;
    [CCode (cname = "LUA_MULTRET")]
    public const int MULTRET;

    [CCode (cname = "int", cprefix = "LUA_", has_type_id = false)]
    public enum Status {
        OK,
        YIELD,
        ERRRUN,
        ERRSYNTAX,
        ERRMEM,
        ERRERR
    }

    [CCode (cname = "int", cprefix = "LUA_T", has_type_id = false)]
    public enum Type {
        NONE,
        NIL,
        BOOLEAN,
        LIGHTUSERDATA,
        NUMBER,
        STRING,
        TABLE,
        FUNCTION,
        USERDATA,
        THREAD
    }

    [CCode (cname = "lua_CFunction", has_target = false)]
    public delegate int CFunction (State L);

    [CCode (cname = "lua_State", free_function = "lua_close", has_type_id = false)]
    [Compact]
    public class State {
        [CCode (cname = "luaL_newstate")]
        public State ();

        // Stack
        [CCode (cname = "lua_gettop")]
        public int get_top ();
        [CCode (cname = "lua_settop")]
        public void set_top (int idx);
        [CCode (cname = "lua_pop")]
        public void pop (int n);
        [CCode (cname = "lua_pushvalue")]
        public void push_value (int idx);
        [CCode (cname = "lua_xmove")]
        public void xmove (State to, int n);
        [CCode (cname = "lua_type")]
        public Type type (int idx);

        // Push
        [CCode (cname = "lua_pushnil")]
        public void push_nil ();
        [CCode (cname = "lua_pushnumber")]
        public void push_number (double n);
        [CCode (cname = "lua_pushinteger")]
        public void push_integer (int64 n);
        [CCode (cname = "lua_pushstring")]
        public unowned string push_string (string s);
        [CCode (cname = "lua_pushboolean")]
        public void push_boolean (bool b);
        [CCode (cname = "lua_pushcfunction")]
        public void push_cfunction (CFunction f);

        // Read
        [CCode (cname = "lua_tolstring")]
        public unowned string? to_lstring (int idx, out size_t len);
        [CCode (cname = "lua_tostring")]
        public unowned string? to_string (int idx);
        [CCode (cname = "lua_tonumberx")]
        public double to_numberx (int idx, out bool isnum);
        [CCode (cname = "lua_tonumber")]
        public double to_number (int idx);
        [CCode (cname = "lua_toboolean")]
        public bool to_boolean (int idx);
        [CCode (cname = "lua_rawlen")]
        public uint64 raw_len (int idx);
        [CCode (cname = "lua_rawgeti")]
        public Type raw_geti (int idx, int64 n);

        // Tables / globals
        [CCode (cname = "lua_setglobal")]
        public void set_global (string name);
        [CCode (cname = "lua_getglobal")]
        public Type get_global (string name);
        [CCode (cname = "lua_setfield")]
        public void set_field (int idx, string k);
        [CCode (cname = "lua_getfield")]
        public Type get_field (int idx, string k);

        // Threads
        [CCode (cname = "lua_newthread")]
        public unowned State new_thread ();
        [CCode (cname = "lua_resume")]
        public Status resume (State? from, int narg, out int nres);
        [CCode (cname = "lua_yield")]
        public int yield (int nresults);
        [CCode (cname = "lua_pcall")]
        public Status pcall (int nargs, int nresults, int msgh);
        [CCode (cname = "lua_status")]
        public Status status ();
        [CCode (cname = "lua_closethread")]
        public Status close_thread (State? from);

        // Errors
        [CCode (cname = "lua_error")]
        public int error ();

        // Auxiliary library
        [CCode (cname = "luaL_ref")]
        public int ref (int t);
        [CCode (cname = "luaL_unref")]
        public void unref (int t, int r);
        [CCode (cname = "luaL_loadbufferx")]
        public Status load_bufferx ([CCode (array_length_type = "size_t")] uint8[] buff, string name, string? mode);
        [CCode (cname = "luaL_loadfilex")]
        public Status load_filex (string filename, string? mode);
        [CCode (cname = "luaL_traceback")]
        public void traceback (State L1, string? msg, int level);
        [CCode (cname = "luaL_requiref")]
        public void requiref (string modname, CFunction openf, bool glb);
        [CCode (cname = "luaL_checkinteger")]
        public int64 check_integer (int arg);
        [CCode (cname = "luaL_optinteger")]
        public int64 opt_integer (int arg, int64 def);
        [CCode (cname = "luaL_checknumber")]
        public double check_number (int arg);
        [CCode (cname = "luaL_optnumber")]
        public double opt_number (int arg, double def);
        [CCode (cname = "luaL_checkstring")]
        public unowned string check_string (int arg);
        [CCode (cname = "luaL_optstring")]
        public unowned string? opt_string (int arg, string? def);
        [CCode (cname = "luaL_checktype")]
        public void check_type (int arg, Type t);
        [CCode (cname = "luaL_argerror")]
        public int arg_error (int arg, string extramsg);
    }

    [CCode (cname = "luaopen_base")]
    public int open_base (State L);
    [CCode (cname = "luaopen_table")]
    public int open_table (State L);
    [CCode (cname = "luaopen_string")]
    public int open_string (State L);
    [CCode (cname = "luaopen_math")]
    public int open_math (State L);
    [CCode (cname = "luaopen_utf8")]
    public int open_utf8 (State L);
}
