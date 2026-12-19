package slate

import "base:runtime"
import "core:encoding/json"
import lua "vendor:lua/5.5"

// =============================================================================
// Implementation Helpers
// =============================================================================

@(private = "file")
parse_lua_vfs_domain :: proc(name: string) -> (VFS_Domain, bool) {
    buffer: [16]u8
    if len(name) == 0 || len(name) > len(buffer) {
        return .Files, false
    }

    switch buffer_write_string_lower(&buffer, name) {
    case "files", "file":
        return .Files, true
    case "assets", "asset":
        return .Assets, true
    case "data":
        return .Data, true
    case "scripts", "script":
        return .Scripts, true
    }

    return .Files, false
}

// =============================================================================
// Lua Procedures
// =============================================================================

@(private = "file")
lua_vfs_read_text :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    resource_id := lua_argument_string(L, 1)

    text, success := vfs_read_text(resource_id, context.temp_allocator)
    if !success {
        lua.pushnil(L)
        lua.pushboolean(L, false)

        return 2
    }

    lua_return_string(L, text)
    lua.pushboolean(L, true)

    return 2
}

@(private = "file")
lua_vfs_read_json :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    resource_id := lua_argument_string(L, 1)

    raw_bytes: []u8
    read_success := false

    if lua.type(L, 2) == .STRING {
        if domain, valid_domain := parse_lua_vfs_domain(lua_argument_string(L, 2)); valid_domain {
            raw_bytes, read_success = vfs_read_bytes(resource_id, domain, context.temp_allocator)
        }
    } else {
        raw_bytes, read_success = vfs_read_bytes(resource_id, context.temp_allocator)
    }

    if !read_success {
        lua.pushnil(L)
        lua.pushboolean(L, false)
        return 2
    }

    parsed_value, parse_error := json.parse(raw_bytes, spec = .JSON5, allocator = context.temp_allocator)
    if parse_error != .None {
        lua.pushnil(L)
        lua.pushboolean(L, false)
        return 2
    }

    json_value_to_lua(L, parsed_value)
    lua.pushboolean(L, true)
    return 2
}

@(private = "file")
lua_vfs_exists :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    resource_id := lua_argument_string(L, 1)

    return lua_return_boolean(L, vfs_exists(resource_id))
}

@(private = "file")
lua_vfs_query_category :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    domain, valid_domain := parse_lua_vfs_domain(lua_argument_string(L, 1))
    if !valid_domain {
        lua.newtable(L)
        return 1
    }

    category := lua_argument_string(L, 2)
    pattern := lua_argument_string(L, 3, "*")

    files := vfs_query_category(domain, category, pattern, context.temp_allocator)
    lua.newtable(L)
    for file, index in files {
        lua_push_string(L, vfs_file_identifier(file, context.temp_allocator))
        lua.rawseti(L, -2, lua.Integer(index + 1))
    }

    return 1
}

@(private = "file")
lua_vfs_get_namespaces :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    namespaces := vfs_get_namespaces(context.temp_allocator)

    lua.newtable(L)
    for namespace, index in namespaces {
        lua_push_string(L, namespace)
        lua.rawseti(L, -2, lua.Integer(index + 1))
    }

    return 1
}

@(private = "file")
lua_vfs_is_namespace_registered :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, vfs_is_namespace_registered(lua_argument_string(L, 1)))
}

// =============================================================================
// Function Table & Registration
// =============================================================================

@(private = "file")
MODULE_VFS_FUNCTIONS := [?]Lua_Function {
    {"read_text", lua_vfs_read_text},
    {"read_json", lua_vfs_read_json},
    {"exists", lua_vfs_exists},
    {"query_category", lua_vfs_query_category},
    {"get_namespaces", lua_vfs_get_namespaces},
    {"is_namespace_registered", lua_vfs_is_namespace_registered},
}

@(private = "file")
module_vfs := Lua_Module{"slate.vfs", MODULE_VFS_FUNCTIONS[:]}

@(private)
script_register_module_vfs :: proc() {
    script_register_module(&module_vfs)
}
