package slate

import "base:runtime"
import "core:encoding/json"

import lua "vendor:lua/5.5"

// =============================================================================
// Lua Procedures
// =============================================================================

@(private = "file")
lua_storage_read_text :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    text, error := storage_read_text(lua_argument_string(L, 1), context.temp_allocator)
    if error != nil {
        lua.pushnil(L)
        lua.pushboolean(L, false)

        return 2
    }

    lua_push_string(L, text)
    lua.pushboolean(L, true)

    return 2
}

@(private = "file")
lua_storage_write_text :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    error := storage_write_text(lua_argument_string(L, 1), lua_argument_string(L, 2))

    return lua_return_boolean(L, error == nil)
}

@(private = "file")
lua_storage_write_text_atomic :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    error := storage_write_text_atomic(lua_argument_string(L, 1), lua_argument_string(L, 2))

    return lua_return_boolean(L, error == nil)
}

@(private = "file")
lua_storage_exists :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, storage_exists(lua_argument_string(L, 1)))
}

@(private = "file")
lua_storage_delete :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, storage_delete(lua_argument_string(L, 1)) == nil)
}

@(private = "file")
lua_storage_list :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    subfolder := lua_argument_string(L, 1, "")
    extension := lua_argument_string(L, 2, "")

    files, error := storage_list(subfolder, extension, context.temp_allocator)
    if error != nil {
        return lua_return_nil(L)
    }

    lua.newtable(L)
    for file, index in files {
        lua_push_string(L, file)
        lua.rawseti(L, -2, lua.Integer(index + 1))
    }

    return 1
}

@(private = "file")
lua_storage_list_directories :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    subfolder := lua_argument_string(L, 1, "")

    directories, error := storage_list_directories(subfolder, context.temp_allocator)
    if error != nil {
        return lua_return_nil(L)
    }

    lua.newtable(L)
    for directory, index in directories {
        lua_push_string(L, directory)
        lua.rawseti(L, -2, lua.Integer(index + 1))
    }

    return 1
}

@(private = "file")
lua_storage_is_directory :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, storage_is_directory(lua_argument_string(L, 1)))
}

@(private = "file")
lua_storage_delete_directory :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, storage_delete_directory(lua_argument_string(L, 1)) == nil)
}

@(private = "file")
lua_storage_rename :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, storage_rename(lua_argument_string(L, 1), lua_argument_string(L, 2)) == nil)
}

@(private = "file")
lua_storage_read_json :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    raw_bytes, read_error := storage_read_bytes(lua_argument_string(L, 1), context.temp_allocator)
    if read_error != nil {
        lua.pushnil(L)
        lua.pushboolean(L, false)
        return 2
    }

    parsed_value, parse_error := json.parse(raw_bytes, allocator = context.temp_allocator)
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
lua_storage_write_json :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    relative_path := lua_argument_string(L, 1)
    pretty := lua_argument_boolean(L, 3, true)

    json_value := lua_value_to_json_value(L, 2, 0, context.temp_allocator)
    write_error := storage_write_json(relative_path, json_value, pretty)

    return lua_return_boolean(L, write_error == nil)
}

@(private = "file")
lua_storage_write_json_atomic :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    relative_path := lua_argument_string(L, 1)
    pretty := lua_argument_boolean(L, 3, true)

    json_value := lua_value_to_json_value(L, 2, 0, context.temp_allocator)
    write_error := storage_write_json_atomic(relative_path, json_value, pretty)

    return lua_return_boolean(L, write_error == nil)
}

// =============================================================================
// Function Table & Registration
// =============================================================================

@(private = "file")
MODULE_STORAGE_FUNCTIONS := [?]Lua_Function {
    {"read_text", lua_storage_read_text},
    {"write_text", lua_storage_write_text},
    {"write_text_atomic", lua_storage_write_text_atomic},
    {"exists", lua_storage_exists},
    {"delete", lua_storage_delete},
    {"list", lua_storage_list},
    {"list_directories", lua_storage_list_directories},
    {"is_directory", lua_storage_is_directory},
    {"delete_directory", lua_storage_delete_directory},
    {"rename", lua_storage_rename},
    {"read_json", lua_storage_read_json},
    {"write_json", lua_storage_write_json},
    {"write_json_atomic", lua_storage_write_json_atomic},
}

@(private = "file")
module_storage := Lua_Module{"slate.storage", MODULE_STORAGE_FUNCTIONS[:]}

@(private)
script_register_module_storage :: proc() {
    script_register_module(&module_storage)
}
