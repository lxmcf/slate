package slate

import "base:runtime"
import "core:encoding/json"
import "core:math"
import "core:strconv"
import "core:strings"

import lua "vendor:lua/5.5"

// =============================================================================
// Constants
// =============================================================================

@(private = "file")
MAXIMUM_JSON_DEPTH :: 64

// =============================================================================
// Package-Private JSON <-> Lua Conversion Helpers
// =============================================================================

@(private)
json_value_to_lua :: proc(L: ^lua.State, value: json.Value, depth: int = 0) {
    if depth >= MAXIMUM_JSON_DEPTH || !bool(lua.checkstack(L, 4)) {
        lua.pushnil(L)
        return
    }

    switch variant in value {
    case json.Null:
        lua.pushnil(L)

    case json.Boolean:
        lua.pushboolean(L, b32(variant))

    case json.Integer:
        lua.pushinteger(L, lua.Integer(variant))

    case json.Float:
        lua.pushnumber(L, lua.Number(variant))

    case json.String:
        lua_push_string(L, variant)

    case json.Array:
        lua.newtable(L)
        for element, index in variant {
            json_value_to_lua(L, element, depth + 1)
            lua.rawseti(L, -2, lua.Integer(index + 1))
        }

    case json.Object:
        lua.newtable(L)
        for key, element in variant {
            lua_push_string(L, key)
            json_value_to_lua(L, element, depth + 1)
            lua.rawset(L, -3)
        }
    }
}

@(private)
lua_value_to_json_value :: proc(L: ^lua.State, index: i32, depth: int = 0, allocator := context.temp_allocator) -> json.Value {
    if depth >= MAXIMUM_JSON_DEPTH {
        return json.Null{}
    }

    absolute_index := lua.absindex(L, index)

    switch lua.type(L, absolute_index) {
    case .NONE, .NIL, .FUNCTION, .USERDATA, .THREAD, .LIGHTUSERDATA:
        return json.Null{}

    case .BOOLEAN:
        return json.Boolean(bool(lua.toboolean(L, absolute_index)))

    case .NUMBER:
        if lua.isinteger(L, absolute_index) {
            return json.Integer(lua.tointeger(L, absolute_index))
        }

        float_value := f64(lua.tonumber(L, absolute_index))
        if math.is_nan(float_value) || math.is_inf(float_value, 0) {
            return json.Null{}
        }

        return json.Float(float_value)

    case .STRING:
        return json.String(strings.clone(lua_argument_string(L, absolute_index), allocator))

    case .TABLE:
        array_length := int(lua.rawlen(L, absolute_index))
        entry_count := 0
        is_sequential_array := array_length > 0

        lua.pushnil(L)
        for lua.next(L, absolute_index) != 0 {
            entry_count += 1
            if is_sequential_array {
                if lua.type(L, -2) != .NUMBER || !lua.isinteger(L, -2) {
                    is_sequential_array = false
                } else {
                    integer_key := int(lua.tointeger(L, -2))
                    if integer_key < 1 || integer_key > array_length {
                        is_sequential_array = false
                    }
                }
            }
            lua.pop(L, 1)
        }

        if is_sequential_array && entry_count == array_length {
            result_array := make(json.Array, array_length, allocator)
            for item_index in 1 ..= array_length {
                lua.rawgeti(L, absolute_index, lua.Integer(item_index))
                result_array[item_index - 1] = lua_value_to_json_value(L, -1, depth + 1, allocator)
                lua.pop(L, 1)
            }

            return result_array
        }

        result_object := make(json.Object, entry_count, allocator)
        key_buffer: [64]u8

        lua.pushnil(L)
        for lua.next(L, absolute_index) != 0 {
            key_string := ""
            #partial switch lua.type(L, -2) {
            case .STRING:
                key_string = strings.clone(lua_argument_string(L, -2), allocator)

            case .NUMBER:
                if lua.isinteger(L, -2) {
                    key_string = strings.clone(strconv.write_int(key_buffer[:], i64(lua.tointeger(L, -2)), 10), allocator)
                } else {
                    key_string = strings.clone(strconv.write_float(key_buffer[:], f64(lua.tonumber(L, -2)), 'g', -1, 64), allocator)
                }
            }

            if len(key_string) > 0 {
                result_object[key_string] = lua_value_to_json_value(L, -1, depth + 1, allocator)
            }

            lua.pop(L, 1)
        }

        return result_object
    }

    return json.Null{}
}

// =============================================================================
// Lua Procedures
// =============================================================================

@(private = "file")
lua_json_decode :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    raw_text := lua_argument_string(L, 1)
    if len(raw_text) == 0 {
        lua.pushnil(L)
        lua.pushboolean(L, false)
        return 2
    }

    parsed_value, parse_error := json.parse(transmute([]u8)raw_text, spec = .JSON5, allocator = context.temp_allocator)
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
lua_json_encode :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    pretty := lua_argument_boolean(L, 2, true)

    json_value := lua_value_to_json_value(L, 1, 0, context.temp_allocator)
    marshal_options := json.Marshal_Options {
        pretty = pretty,
    }

    encoded_bytes, marshal_error := json.marshal(json_value, marshal_options, context.temp_allocator)
    if marshal_error != nil {
        lua.pushnil(L)
        lua.pushboolean(L, false)
        return 2
    }

    lua_push_string(L, string(encoded_bytes))
    lua.pushboolean(L, true)
    return 2
}

// =============================================================================
// Function Table & Registration
// =============================================================================

@(private = "file")
MODULE_JSON_FUNCTIONS := [?]Lua_Function{{"decode", lua_json_decode}, {"encode", lua_json_encode}}

@(private = "file")
module_json := Lua_Module{"slate.json", MODULE_JSON_FUNCTIONS[:]}

@(private)
script_register_module_json :: proc() {
    script_register_module(&module_json)
}
