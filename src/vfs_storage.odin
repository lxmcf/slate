package slate

import "base:runtime"
import "core:encoding/json"
import "core:fmt"
import "core:mem"
import "core:os"
import "core:path/filepath"
import "core:path/slashpath"
import "core:strings"
import "log"

// =============================================================================
// Constants & Configuration
// =============================================================================

@(private = "file")
DEFAULT_STORAGE_APPLICATION_NAME :: #config(STORAGE_APPLICATION_NAME, "slate")

// =============================================================================
// Types & Errors
// =============================================================================

Path_Traversal_Error :: enum {
    Escaped_Root,
    Invalid_Path,
    Not_Initialised,
}

Storage_Error :: union #shared_nil {
    Path_Traversal_Error,
    json.Marshal_Error,
    json.Unmarshal_Error,
    runtime.Allocator_Error,
    os.Error,
}

// =============================================================================
// State
// =============================================================================

@(private = "file")
_storage_manager: struct {
    is_initialised:   bool,
    root_path:        string,
    allocator:        mem.Allocator,
    application_name: string,
}

// =============================================================================
// Lifecycle & Subsystem Descriptor
// =============================================================================

@(private)
STORAGE_SUBSYSTEM :: Subsystem {
    label      = "Storage",
    init       = storage_subsystem_init,
    register   = nil,
    fixed_step = nil,
    step       = nil,
    shutdown   = storage_shutdown,
}

@(private)
is_valid_application_name :: proc(application_name: string) -> bool {
    trimmed_name := strings.trim_space(application_name)
    if len(trimmed_name) == 0 || trimmed_name == "." || trimmed_name == ".." {
        return false
    }

    for byte_value in transmute([]u8)trimmed_name {
        switch byte_value {
        case 0, '/', '\\', ':', '<', '>', '"', '|', '?', '*':
            return false
        }
    }

    return true
}

@(private = "file")
storage_subsystem_init :: proc() -> bool {
    storage_error := storage_init(get_application_name())

    return storage_error == nil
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
storage_init :: proc(application_name: string, custom_directory: string = "", allocator: mem.Allocator = context.allocator) -> Storage_Error {
    if _storage_manager.is_initialised {
        return nil
    }

    trimmed_application_name := strings.trim_space(application_name)
    if !is_valid_application_name(trimmed_application_name) {
        log.errorf("Invalid storage application name '%s'", application_name)
        return Path_Traversal_Error.Invalid_Path
    }

    _storage_manager.allocator = allocator
    target_directory := custom_directory

    if len(target_directory) == 0 {
        resolved_directory, resolution_error := resolve_default_os_storage_directory(trimmed_application_name, context.temp_allocator)
        if resolution_error != nil {
            return resolution_error
        }

        target_directory = resolved_directory
    }

    cleaned_directory, clean_error := filepath.clean(target_directory, context.temp_allocator)
    if clean_error != nil {
        return clean_error
    }

    _storage_manager.root_path = strings.clone(cleaned_directory, allocator)
    _storage_manager.application_name = strings.clone(trimmed_application_name, allocator)

    if !os.exists(_storage_manager.root_path) {
        if make_directory_error := os.make_directory_all(_storage_manager.root_path); make_directory_error != nil {
            log.errorf("Failed to create storage root directory '%s': %v", _storage_manager.root_path, make_directory_error)
            delete(_storage_manager.root_path, allocator)
            delete(_storage_manager.application_name, allocator)
            _storage_manager.root_path = ""
            _storage_manager.application_name = ""

            return make_directory_error
        }
    }

    _storage_manager.is_initialised = true
    log.infof("Persistent storage initialised at '%s'", _storage_manager.root_path)

    return nil
}

storage_get_root_path :: #force_inline proc() -> string {
    return _storage_manager.root_path
}

// =============================================================================
// Binary & Text I/O
// =============================================================================

storage_write_bytes :: proc(relative_path: string, bytes: []u8) -> Storage_Error {
    full_path, path_error := storage_resolve_path(relative_path)
    if path_error != nil {
        return path_error
    }

    parent_directory := filepath.dir(full_path)
    if !os.exists(parent_directory) {
        if make_directory_error := os.make_directory_all(parent_directory); make_directory_error != nil {
            log.errorf("Failed to create directories for '%s': %v", full_path, make_directory_error)

            return make_directory_error
        }
    }

    return os.write_entire_file(full_path, bytes)
}

storage_write_bytes_atomic :: proc(relative_path: string, bytes: []u8) -> Storage_Error {
    full_path, path_error := storage_resolve_path(relative_path)
    if path_error != nil {
        return path_error
    }

    parent_directory := filepath.dir(full_path)
    if !os.exists(parent_directory) {
        if make_directory_error := os.make_directory_all(parent_directory); make_directory_error != nil {
            log.errorf("Failed to create directories for '%s': %v", full_path, make_directory_error)
            return make_directory_error
        }
    }

    temporary_path := fmt.tprintf("%s.tmp", full_path)
    if write_error := os.write_entire_file(temporary_path, bytes); write_error != nil {
        return write_error
    }

    if rename_error := os.rename(temporary_path, full_path); rename_error != nil {
        _ = os.remove(temporary_path)
        return rename_error
    }

    return nil
}

storage_write_text :: proc(relative_path: string, content: string) -> Storage_Error {
    return storage_write_bytes(relative_path, transmute([]u8)content)
}

storage_write_text_atomic :: proc(relative_path: string, content: string) -> Storage_Error {
    return storage_write_bytes_atomic(relative_path, transmute([]u8)content)
}

storage_read_bytes :: proc(relative_path: string, allocator := context.allocator) -> ([]u8, Storage_Error) {
    full_path, path_error := storage_resolve_path(relative_path)
    if path_error != nil {
        return nil, path_error
    }

    bytes, read_error := os.read_entire_file(full_path, allocator)
    if read_error != nil {
        return nil, read_error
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

// =============================================================================
// JSON Serialisation
// =============================================================================

storage_write_json :: proc(relative_path: string, value: any, pretty: bool = true) -> Storage_Error {
    marshal_options := json.Marshal_Options {
        pretty = pretty,
    }

    json_bytes, marshal_error := json.marshal(value, marshal_options, context.temp_allocator)
    if marshal_error != nil {
        log.errorf("JSON serialisation failed for '%s': %v", relative_path, marshal_error)

        return marshal_error
    }

    return storage_write_bytes(relative_path, json_bytes)
}

storage_write_json_atomic :: proc(relative_path: string, value: any, pretty: bool = true) -> Storage_Error {
    marshal_options := json.Marshal_Options {
        pretty = pretty,
    }

    json_bytes, marshal_error := json.marshal(value, marshal_options, context.temp_allocator)
    if marshal_error != nil {
        log.errorf("JSON serialisation failed for '%s': %v", relative_path, marshal_error)
        return marshal_error
    }

    return storage_write_bytes_atomic(relative_path, json_bytes)
}

storage_read_json :: proc(relative_path: string, target_pointer: ^$T, allocator := context.allocator) -> Storage_Error {
    json_bytes, read_error := storage_read_bytes(relative_path, context.temp_allocator)
    if read_error != nil {
        return read_error
    }

    if unmarshal_error := json.unmarshal(json_bytes, target_pointer, allocator = allocator); unmarshal_error != nil {
        log.errorf("JSON parse failed for '%s': %v", relative_path, unmarshal_error)

        return unmarshal_error
    }

    return nil
}

// =============================================================================
// File & Directory Management
// =============================================================================

storage_exists :: proc(relative_path: string) -> bool {
    full_path, path_error := storage_resolve_path(relative_path)
    if path_error != nil {
        return false
    }

    return os.exists(full_path)
}

storage_is_directory :: proc(relative_path: string) -> bool {
    full_path, path_error := storage_resolve_path(relative_path)
    if path_error != nil {
        return false
    }

    return os.is_dir(full_path)
}

storage_rename :: proc(old_relative_path: string, new_relative_path: string) -> Storage_Error {
    old_full_path, old_error := storage_resolve_path(old_relative_path)
    if old_error != nil {
        return old_error
    }

    new_full_path, new_error := storage_resolve_path(new_relative_path)
    if new_error != nil {
        return new_error
    }

    parent_directory := filepath.dir(new_full_path)
    if !os.exists(parent_directory) {
        if make_directory_error := os.make_directory_all(parent_directory); make_directory_error != nil {
            return make_directory_error
        }
    }

    return os.rename(old_full_path, new_full_path)
}

storage_delete :: proc(relative_path: string) -> Storage_Error {
    full_path, path_error := storage_resolve_path(relative_path)
    if path_error != nil {
        return path_error
    }

    return os.remove(full_path)
}

storage_delete_directory :: proc(relative_path: string) -> Storage_Error {
    full_path, path_error := storage_resolve_path(relative_path)
    if path_error != nil {
        return path_error
    }

    if full_path == _storage_manager.root_path {
        log.error("Refused to delete persistent storage root directory")
        return Path_Traversal_Error.Invalid_Path
    }

    if !os.exists(full_path) {
        return nil
    }

    return os.remove_all(full_path)
}

storage_list :: proc(subfolder_path: string = "", filter_extension: string = "", allocator: mem.Allocator = context.temp_allocator) -> (files: []string, error: Storage_Error) {
    full_path, path_error := storage_resolve_path(subfolder_path)
    if path_error != nil {
        return nil, path_error
    }

    if !os.exists(full_path) {
        return nil, nil
    }

    pattern_tail := len(filter_extension) > 0 ? fmt.tprintf("*%s", filter_extension) : "*"
    pattern, join_error := filepath.join({full_path, pattern_tail}, context.temp_allocator)
    if join_error != nil {
        return nil, join_error
    }

    matches, glob_error := filepath.glob(pattern, context.temp_allocator)
    if glob_error != nil {
        return nil, glob_error
    }

    results := make([dynamic]string, 0, len(matches), allocator)
    root_length := len(_storage_manager.root_path)

    for match in matches {
        if len(match) > root_length && strings.has_prefix(match, _storage_manager.root_path) {
            relative_match := strings.trim_left(match[root_length:], "/\\")
            clean_relative_match, _ := strings.replace_all(relative_match, "\\", "/", context.temp_allocator)
            append(&results, strings.clone(clean_relative_match, allocator))
        } else {
            append(&results, strings.clone(match, allocator))
        }
    }

    return results[:], nil
}

storage_list_directories :: proc(subfolder_path: string = "", allocator: mem.Allocator = context.temp_allocator) -> (directories: []string, error: Storage_Error) {
    full_path, path_error := storage_resolve_path(subfolder_path)
    if path_error != nil {
        return nil, path_error
    }

    if !os.exists(full_path) || !os.is_dir(full_path) {
        return nil, nil
    }

    directory_handle, open_error := os.open(full_path)
    if open_error != nil {
        return nil, open_error
    }
    defer os.close(directory_handle)

    entries, read_error := os.read_dir(directory_handle, -1, context.temp_allocator)
    if read_error != nil {
        return nil, read_error
    }

    results := make([dynamic]string, 0, len(entries), allocator)
    for entry in entries {
        if entry.type == .Directory {
            append(&results, strings.clone(entry.name, allocator))
        }
    }

    return results[:], nil
}

// =============================================================================
// Internal Path Resolution
// =============================================================================

@(private = "file")
resolve_default_os_storage_directory :: proc(application_name: string, allocator := context.temp_allocator) -> (string, Storage_Error) {
    when ODIN_OS == .Windows {
        if appdata_path := os.get_env("APPDATA", allocator); len(appdata_path) > 0 {
            return filepath.join({appdata_path, application_name}, allocator)
        }
    } else when ODIN_OS == .Darwin {
        if home_path := os.get_env("HOME", allocator); len(home_path) > 0 {
            return filepath.join({home_path, "Library", "Application Support", application_name}, allocator)
        }
    } else {
        if xdg_data_home := os.get_env("XDG_DATA_HOME", allocator); len(xdg_data_home) > 0 {
            return filepath.join({xdg_data_home, application_name}, allocator)
        }
        if home_path := os.get_env("HOME", allocator); len(home_path) > 0 {
            return filepath.join({home_path, ".local", "share", application_name}, allocator)
        }
    }

    return filepath.join({".", "saves"}, allocator)
}

@(private = "file")
storage_resolve_path :: proc(relative_path: string, allocator := context.temp_allocator) -> (string, Storage_Error) {
    if !_storage_manager.is_initialised {
        return "", Path_Traversal_Error.Not_Initialised
    }

    normalised_path, _ := strings.replace_all(strings.trim_space(relative_path), "\\", "/", context.temp_allocator)
    clean_relative_path := slashpath.clean(normalised_path, context.temp_allocator)

    if len(clean_relative_path) == 0 || clean_relative_path == "." {
        return strings.clone(_storage_manager.root_path, allocator), nil
    }

    if filepath.is_abs(clean_relative_path) || strings.index_byte(clean_relative_path, ':') != -1 || strings.has_prefix(clean_relative_path, "..") || strings.contains(clean_relative_path, "/../") || strings.has_prefix(clean_relative_path, "/") {
        log.errorf("Access denied; directory traversal attempted with '%s'", relative_path)
        return "", Path_Traversal_Error.Escaped_Root
    }

    full_path, join_error := filepath.join({_storage_manager.root_path, clean_relative_path}, allocator)
    if join_error != nil {
        return "", join_error
    }

    return full_path, nil
}
