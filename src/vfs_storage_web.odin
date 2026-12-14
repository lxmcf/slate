#+build js
package slate

import "base:runtime"
import "core:encoding/json"
import "core:mem"
import "core:path/slashpath"
import "core:strings"
import "log"

// Web implementation of persistent storage. Files live under '/persistent',
// an Emscripten IDBFS mount (IndexedDB) that the page syncs after writes.

@(private = "file")
DEFAULT_STORAGE_APPLICATION_NAME :: #config(STORAGE_APPLICATION_NAME, "slate")

Path_Traversal_Error :: enum {
    Escaped_Root,
    Invalid_Path,
    Not_Initialised,
}

Web_Storage_Error :: enum {
    None,
    Not_Found,
    Write_Failed,
}

Storage_Error :: union #shared_nil {
    Path_Traversal_Error,
    json.Marshal_Error,
    json.Unmarshal_Error,
    runtime.Allocator_Error,
    Web_Storage_Error,
}

@(private = "file")
_storage_manager: struct {
    is_initialised:   bool,
    root_path:        string,
    allocator:        mem.Allocator,
    application_name: string,
}

@(private)
STORAGE_SUBSYSTEM :: Subsystem {
    label    = "Storage",
    init     = storage_subsystem_init,
    shutdown = storage_shutdown,
}

@(private = "file")
storage_subsystem_init :: proc() -> bool {
    return storage_init(DEFAULT_STORAGE_APPLICATION_NAME) == nil
}

@(private = "file")
storage_shutdown :: proc() {
    if !_storage_manager.is_initialised {
        return
    }
    delete(_storage_manager.root_path, _storage_manager.allocator)
    delete(_storage_manager.application_name, _storage_manager.allocator)
    _storage_manager.is_initialised = false
}

@(private)
storage_init :: proc(application_name: string = DEFAULT_STORAGE_APPLICATION_NAME, custom_directory: string = "", allocator: mem.Allocator = context.allocator) -> Storage_Error {
    if _storage_manager.is_initialised {
        return nil
    }
    _storage_manager.allocator = allocator
    root := len(custom_directory) > 0 ? custom_directory : strings.concatenate({"/persistent/", application_name}, context.temp_allocator)
    _storage_manager.root_path = strings.clone(root, allocator)
    _storage_manager.application_name = strings.clone(application_name, allocator)
    web_make_directory("/persistent")
    web_make_directory(_storage_manager.root_path)
    _storage_manager.is_initialised = true
    log.infof("Persistent storage initialised at '%s' (IndexedDB)", _storage_manager.root_path)
    return nil
}

storage_get_root_path :: #force_inline proc() -> string {
    return _storage_manager.root_path
}

storage_write_bytes :: proc(relative_path: string, bytes: []u8) -> Storage_Error {
    full_path := storage_resolve_path(relative_path) or_return
    web_make_directory(slashpath.dir(full_path, context.temp_allocator))
    return web_write_entire_file(full_path, bytes) ? nil : Web_Storage_Error.Write_Failed
}

storage_write_text :: proc(relative_path: string, content: string) -> Storage_Error {
    return storage_write_bytes(relative_path, transmute([]u8)content)
}

storage_read_bytes :: proc(relative_path: string, allocator := context.allocator) -> ([]u8, Storage_Error) {
    full_path, path_error := storage_resolve_path(relative_path)
    if path_error != nil {
        return nil, path_error
    }
    bytes, ok := web_read_entire_file(full_path, allocator)
    if !ok {
        return nil, Web_Storage_Error.Not_Found
    }
    return bytes, nil
}

storage_read_text :: proc(relative_path: string, allocator := context.allocator) -> (string, Storage_Error) {
    bytes, read_error := storage_read_bytes(relative_path, allocator)
    if read_error != nil {
        return "", read_error
    }
    return string(bytes), nil
}

storage_write_json :: proc(relative_path: string, value: any, pretty: bool = true) -> Storage_Error {
    json_bytes, marshal_error := json.marshal(value, json.Marshal_Options{pretty = pretty}, context.temp_allocator)
    if marshal_error != nil {
        return marshal_error
    }
    return storage_write_bytes(relative_path, json_bytes)
}

storage_read_json :: proc(relative_path: string, target_pointer: ^$T, allocator := context.allocator) -> Storage_Error {
    json_bytes := storage_read_bytes(relative_path, context.temp_allocator) or_return
    if unmarshal_error := json.unmarshal(json_bytes, target_pointer, allocator = allocator); unmarshal_error != nil {
        return unmarshal_error
    }
    return nil
}

storage_exists :: proc(relative_path: string) -> bool {
    full_path, path_error := storage_resolve_path(relative_path)
    if path_error != nil {
        return false
    }
    return web_file_exists(full_path)
}

storage_delete :: proc(relative_path: string) -> Storage_Error {
    full_path := storage_resolve_path(relative_path) or_return
    return web_write_entire_file(full_path, nil) ? nil : Web_Storage_Error.Write_Failed
}

storage_list :: proc(subfolder_path: string = "", filter_extension: string = "", allocator: mem.Allocator = context.temp_allocator) -> (files: []string, error: Storage_Error) {
    // Directory listing is not supported on the web
    return nil, nil
}

@(private = "file")
storage_resolve_path :: proc(relative_path: string, allocator := context.temp_allocator) -> (string, Storage_Error) {
    if !_storage_manager.is_initialised {
        return "", Path_Traversal_Error.Not_Initialised
    }
    normalised, _ := strings.replace_all(strings.trim_space(relative_path), "\\", "/", context.temp_allocator)
    if len(normalised) == 0 || strings.has_prefix(normalised, "/") || strings.contains(normalised, "..") {
        return "", Path_Traversal_Error.Invalid_Path
    }
    return strings.concatenate({_storage_manager.root_path, "/", normalised}, allocator), nil
}
