package slate

import "base:runtime"
import lua "vendor:lua/5.5"

// =============================================================================
// Implementation Helpers
// =============================================================================

@(private = "file")
push_module_information_table :: proc(L: ^lua.State, module_information: ^Module_Info) {
    lua.newtable(L)

    // Identifier
    lua_push_string(L, module_information.id)
    lua.setfield(L, -2, "id")

    // Display Name
    lua_push_string(L, module_information.display_name)
    lua.setfield(L, -2, "display_name")

    // Author
    lua_push_string(L, module_information.author)
    lua.setfield(L, -2, "author")

    // Description
    lua_push_string(L, module_information.description)
    lua.setfield(L, -2, "description")

    // Version String
    lua_push_string(L, module_information.version)
    lua.setfield(L, -2, "version")

    // Loaded Status
    lua.pushboolean(L, b32(module_information.is_loaded))
    lua.setfield(L, -2, "is_loaded")

    // Tag List
    lua.newtable(L)
    for tag_item, tag_index in module_information.tags {
        lua_push_string(L, tag_item)
        lua.rawseti(L, -2, lua.Integer(tag_index + 1))
    }
    lua.setfield(L, -2, "tags")

    // Hard Dependencies
    lua.newtable(L)
    for dependency_item, dependency_index in module_information.dependencies {
        lua.newtable(L)

        lua_push_string(L, dependency_item.id)
        lua.setfield(L, -2, "id")

        lua_push_string(L, dependency_item.version)
        lua.setfield(L, -2, "version")

        lua.rawseti(L, -2, lua.Integer(dependency_index + 1))
    }
    lua.setfield(L, -2, "dependencies")

    // Soft Dependencies
    lua.newtable(L)
    for dependency_item, dependency_index in module_information.soft_dependencies {
        lua.newtable(L)

        lua_push_string(L, dependency_item.id)
        lua.setfield(L, -2, "id")

        lua_push_string(L, dependency_item.version)
        lua.setfield(L, -2, "version")

        lua.rawseti(L, -2, lua.Integer(dependency_index + 1))
    }
    lua.setfield(L, -2, "soft_dependencies")

    // Module Icon Texture Handle
    script_push_handle(L, module_information.icon, TEXTURE_METATABLE)
    lua.setfield(L, -2, "icon")
}

// =============================================================================
// Lua Procedures
// =============================================================================

@(private = "file")
lua_modules_get_loaded :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    module_identifiers := get_loaded_module_ids(context.temp_allocator)

    lua.newtable(L)
    for module_identifier, index in module_identifiers {
        lua_push_string(L, module_identifier)
        lua.rawseti(L, -2, lua.Integer(index + 1))
    }

    return 1
}

@(private = "file")
lua_modules_is_loaded :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    module_identifier := lua_argument_string(L, 1)

    return lua_return_boolean(L, module_is_loaded(module_identifier))
}

@(private = "file")
lua_modules_get_info :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    module_identifier := lua_argument_string(L, 1)

    module_information, found := get_module_info(module_identifier, context.temp_allocator)
    if !found {
        return lua_return_nil(L)
    }

    push_module_information_table(L, &module_information)
    return 1
}

@(private = "file")
lua_modules_get_all :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    all_modules := get_all_modules(context.temp_allocator)

    lua.newtable(L)
    for &module_information, index in all_modules {
        push_module_information_table(L, &module_information)
        lua.rawseti(L, -2, lua.Integer(index + 1))
    }

    return 1
}

@(private = "file")
lua_modules_get_dependencies :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    module_identifier := lua_argument_string(L, 1)

    dependencies, soft_dependencies, found := get_module_dependencies(module_identifier, context.temp_allocator)
    if !found {
        return lua_return_nil(L)
    }

    // Return value 1: Hard dependencies
    lua.newtable(L)
    for dependency_item, index in dependencies {
        lua.newtable(L)
        lua_push_string(L, dependency_item.id)
        lua.setfield(L, -2, "id")
        lua_push_string(L, dependency_item.version)
        lua.setfield(L, -2, "version")
        lua.rawseti(L, -2, lua.Integer(index + 1))
    }

    // Return value 2: Soft dependencies
    lua.newtable(L)
    for dependency_item, index in soft_dependencies {
        lua.newtable(L)
        lua_push_string(L, dependency_item.id)
        lua.setfield(L, -2, "id")
        lua_push_string(L, dependency_item.version)
        lua.setfield(L, -2, "version")
        lua.rawseti(L, -2, lua.Integer(index + 1))
    }

    return 2
}

// =============================================================================
// Function Table & Registration
// =============================================================================

@(private = "file")
MODULE_MODULES_FUNCTIONS := [?]Lua_Function{{"get_loaded", lua_modules_get_loaded}, {"is_loaded", lua_modules_is_loaded}, {"get_info", lua_modules_get_info}, {"get_all", lua_modules_get_all}, {"get_dependencies", lua_modules_get_dependencies}}

@(private = "file")
module_modules := Lua_Module{"slate.modules", MODULE_MODULES_FUNCTIONS[:]}

@(private)
script_register_module_modules :: proc() {
    script_register_module(&module_modules)
}
