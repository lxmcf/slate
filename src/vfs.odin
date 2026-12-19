package slate

import "base:runtime"
import arc "core:archive"
import _ "core:archive/sevenz"
import _ "core:archive/tar"
import _ "core:archive/zip"
import "core:encoding/json"
import "core:fmt"
import "core:mem"
import vmem "core:mem/virtual"
import "core:os"
import "core:path/filepath"
import "core:path/slashpath"
import "core:slice"
import "core:strings"

import rl "vendor:raylib"

import "log"

// =============================================================================
// Constants
// =============================================================================

@(private = "file")
MAX_VFS_PATH_LENGTH :: #config(MAX_VFS_PATH_LENGTH, 512)

@(private = "file")
VFS_ALLOW_HOST_FALLBACK :: #config(VFS_ALLOW_HOST_FALLBACK, false)

@(private = "file")
MAX_RAYLIB_CONTEXT_DEPTH :: 8

@(private = "file")
MAX_INITIAL_EXTRACT_CAPACITY :: 16 * 1024 * 1024

// =============================================================================
// Types
// =============================================================================

VFS_Domain :: enum u8 {
    Files,
    Assets,
    Data,
    Scripts,
}

VFS_File :: distinct u32

@(private = "file")
VFS_Record :: struct {
    is_disk_file:   bool,
    disk_path:      string,
    archive:        ^arc.Archive,
    archive_handle: arc.Handle,
    file_size:      int,
    domain:         VFS_Domain,
    category:       string,
    namespace:      string,
    name:           string,
    extension:      string,
}

@(private = "file")
VFS_Key :: struct #packed {
    category_hash: Resource_Hash,
    id_hash:       Resource_Hash,
    domain:        VFS_Domain,
}

@(private = "file")
Category_Key :: struct #packed {
    category_hash: Resource_Hash,
    domain:        VFS_Domain,
}

@(private = "file")
Parsed_Virtual_Path :: struct {
    domain:    VFS_Domain,
    category:  string,
    namespace: string,
    name:      string,
    item_path: string,
    extension: string,
}

@(private = "file")
VFS_Raylib_Context :: struct {
    namespace_buffer:      [128]u8,
    namespace_length:      int,
    category_buffer:       [128]u8,
    category_length:       int,
    base_directory_buffer: [MAX_VFS_PATH_LENGTH]u8,
    base_directory_length: int,
}

// =============================================================================
// State
// =============================================================================

@(private = "file")
_vfs_manager: struct {
    is_initialised:        bool,
    arena:                 vmem.Arena,
    arena_allocator:       mem.Allocator,
    archives:              [dynamic]^arc.Archive,
    records:               [dynamic]VFS_Record,
    key_to_id:             map[VFS_Key]u32,
    fallback_key_to_id:    map[VFS_Key]u32,
    category_buckets:      map[Category_Key][dynamic]VFS_File,
    registered_namespaces: map[string]bool,
    raylib_contexts:       [MAX_RAYLIB_CONTEXT_DEPTH]VFS_Raylib_Context,
    raylib_context_depth:  int,
    allocator:             mem.Allocator,
}

// =============================================================================
// Lifecycle
// =============================================================================

@(private)
vfs_init :: proc(allocator := context.allocator) {
    if _vfs_manager.is_initialised {
        return
    }

    _vfs_manager.allocator = allocator

    if arena_error := vmem.arena_init_growing(&_vfs_manager.arena); arena_error != .None {
        log.errorf("Failed to initialise arena: %v", arena_error)
    }
    _vfs_manager.arena_allocator = vmem.arena_allocator(&_vfs_manager.arena)

    _vfs_manager.archives = make([dynamic]^arc.Archive, allocator)
    _vfs_manager.records = make([dynamic]VFS_Record, allocator)
    _vfs_manager.key_to_id = make(map[VFS_Key]u32, 1024, allocator)
    _vfs_manager.fallback_key_to_id = make(map[VFS_Key]u32, 1024, allocator)
    _vfs_manager.category_buckets = make(map[Category_Key][dynamic]VFS_File, 32, allocator)

    _vfs_manager.registered_namespaces = make(map[string]bool, 16, allocator)
    vfs_register_namespace(ENGINE_NAMESPACE)

    _vfs_manager.raylib_context_depth = 0
    rl.SetLoadFileDataCallback(vfs_raylib_load_file_data_callback)
    rl.SetLoadFileTextCallback(vfs_raylib_load_file_text_callback)

    _vfs_manager.is_initialised = true
}

@(private)
vfs_shutdown :: proc() {
    if !_vfs_manager.is_initialised {
        return
    }

    rl.SetLoadFileDataCallback(nil)
    rl.SetLoadFileTextCallback(nil)
    _vfs_manager.raylib_context_depth = 0

    for loaded_archive in _vfs_manager.archives {
        arc.close(loaded_archive)
        free(loaded_archive, _vfs_manager.allocator)
    }
    delete(_vfs_manager.archives)
    delete(_vfs_manager.records)
    delete(_vfs_manager.key_to_id)
    delete(_vfs_manager.fallback_key_to_id)

    for _, &bucket in _vfs_manager.category_buckets {
        delete(bucket)
    }
    delete(_vfs_manager.category_buckets)

    for registered_namespace in _vfs_manager.registered_namespaces {
        delete(registered_namespace, _vfs_manager.allocator)
    }
    delete(_vfs_manager.registered_namespaces)

    vmem.arena_destroy(&_vfs_manager.arena)
    _vfs_manager.is_initialised = false
}

// =============================================================================
// Archive Mounting & Indexing
// =============================================================================

vfs_mount_archive :: proc(archive_path: string) -> bool {
    loaded_archive, load_error := arc.open(archive_path, allocator = _vfs_manager.allocator)
    if load_error != nil {
        log.errorf("Failed to open archive '%s': %v", archive_path, load_error)
        return false
    }

    heap_archive := new(arc.Archive, _vfs_manager.allocator)
    heap_archive^ = loaded_archive
    append(&_vfs_manager.archives, heap_archive)

    iterator := arc.iterator_create(heap_archive)
    defer arc.iterator_destroy(&iterator)

    for member in arc.iterate(&iterator) {
        if member.type != .Regular {
            continue
        }

        if !member.supported || member.encrypted {
            log.warnf("Skipping unsupported or encrypted entry '%s' in '%s'", member.path, archive_path)
            continue
        }

        member_size := member.size > 0 ? int(min(member.size, i64(max(int)))) : 0
        vfs_index_entry(heap_archive, member.handle, member.path, member_size)
    }

    if error_path, iterator_err := arc.iterator_error(&iterator); iterator_err != nil {
        log.errorf("Failed to index archive '%s' (%s): %v", archive_path, error_path, iterator_err)
        return false
    }

    return true
}

vfs_mount_directory :: proc(directory_path: string, fallback_namespace: string = "") -> bool {
    if !os.exists(directory_path) || !os.is_dir(directory_path) {
        log.errorf("Directory '%s' does not exist or is not a directory", directory_path)
        return false
    }

    scan_directory_recursive :: proc(root_folder, current_subfolder, fallback_namespace: string) {
        current_full_path, join_error := filepath.join({root_folder, current_subfolder}, context.temp_allocator)
        if join_error != nil {
            return
        }

        directory_handle, open_error := os.open(current_full_path)
        if open_error != nil {
            return
        }
        defer os.close(directory_handle)

        entries, read_error := os.read_dir(directory_handle, -1, context.temp_allocator)
        if read_error != nil {
            return
        }

        for entry in entries {
            relative_entry_path := len(current_subfolder) > 0 ? fmt.tprintf("%s/%s", current_subfolder, entry.name) : entry.name

            if entry.type == .Directory {
                scan_directory_recursive(root_folder, relative_entry_path, fallback_namespace)
            } else {
                full_disk_path, disk_join_error := filepath.join({root_folder, relative_entry_path}, context.temp_allocator)
                if disk_join_error == nil {
                    vfs_index_disk_file(full_disk_path, relative_entry_path, int(entry.size), fallback_namespace)
                }
            }
        }
    }

    scan_directory_recursive(directory_path, "", fallback_namespace)
    log.infof("Mounted loose directory '%s'", directory_path)
    return true
}

@(private = "file")
vfs_parse_virtual_path :: proc(raw_path: string, path_buffer: ^[MAX_VFS_PATH_LENGTH]u8, namespace_buffer: ^[MAX_VFS_PATH_LENGTH]u8, fallback_namespace: string = "", allow_reserved_namespace: bool = true) -> (parsed: Parsed_Virtual_Path, valid: bool) {
    clean_path := normalise_path_to_stack(raw_path, path_buffer)

    slash_root := strings.index_byte(clean_path, '/')
    if slash_root == -1 {
        return {}, false
    }

    root_directory := clean_path[:slash_root]
    remaining_path := clean_path[slash_root + 1:]

    namespace := normalise_path_to_stack(fallback_namespace, namespace_buffer)
    item_path := remaining_path

    if len(namespace) == 0 {
        slash_namespace := strings.index_byte(remaining_path, '/')
        if slash_namespace == -1 {
            return {}, false
        }

        namespace = remaining_path[:slash_namespace]
        item_path = remaining_path[slash_namespace + 1:]
    }

    if len(namespace) == 0 || len(item_path) == 0 {
        return {}, false
    }

    if !allow_reserved_namespace && namespace == ENGINE_NAMESPACE {
        log.warnf("Ignoring archive entry '%s' targeting reserved namespace '%s'", raw_path, ENGINE_NAMESPACE)
        return {}, false
    }

    domain: VFS_Domain
    category: string

    switch root_directory {
    case "files":
        domain = .Files
        category = "files"

    case "assets", "data":
        domain = root_directory == "assets" ? .Assets : .Data
        slash_category := strings.index_byte(item_path, '/')
        if slash_category == -1 {
            return {}, false
        }

        category = item_path[:slash_category]
        item_path = item_path[slash_category + 1:]

    case "scripts":
        domain = .Scripts
        category = "scripts"

    case:
        return {}, false
    }

    if len(item_path) == 0 {
        return {}, false
    }

    extension := filepath.ext(item_path)
    name := len(extension) > 0 ? item_path[:len(item_path) - len(extension)] : item_path

    return Parsed_Virtual_Path{domain = domain, category = category, namespace = namespace, name = name, item_path = item_path, extension = extension}, true
}

@(private = "file")
vfs_commit_parsed_record :: proc(parsed: Parsed_Virtual_Path, file_size: int, is_disk_file: bool, full_disk_path: string, loaded_archive: ^arc.Archive, archive_handle: arc.Handle) {
    arena := _vfs_manager.arena_allocator
    record := VFS_Record {
        is_disk_file   = is_disk_file,
        disk_path      = is_disk_file ? strings.clone(full_disk_path, arena) : "",
        archive        = loaded_archive,
        archive_handle = archive_handle,
        file_size      = file_size,
        domain         = parsed.domain,
        category       = strings.clone(parsed.category, arena),
        namespace      = strings.clone(parsed.namespace, arena),
        name           = strings.clone(parsed.name, arena),
        extension      = strings.clone(parsed.extension, arena),
    }

    vfs_register_record(parsed.domain, parsed.category, parsed.namespace, parsed.name, parsed.item_path, parsed.extension, record)
}

@(private = "file")
is_manifest_extension :: #force_inline proc(extension: string) -> bool {
    return extension == ".json" || extension == ".jsonc"
}

@(private = "file")
vfs_register_record :: proc(domain: VFS_Domain, category, namespace, name, item_path, extension: string, record: VFS_Record) {
    category_hash := resource_hash(category)
    exact_key := VFS_Key {
        domain        = domain,
        category_hash = category_hash,
        id_hash       = resource_hash(namespace, item_path),
    }

    file_identifier: u32
    if existing_identifier, exists := _vfs_manager.key_to_id[exact_key]; exists {
        file_identifier = existing_identifier
        _vfs_manager.records[file_identifier] = record
    } else {
        file_identifier = u32(len(_vfs_manager.records))
        append(&_vfs_manager.records, record)
        _vfs_manager.key_to_id[exact_key] = file_identifier

        category_key := Category_Key {
            domain        = domain,
            category_hash = category_hash,
        }

        if category_key not_in _vfs_manager.category_buckets {
            _vfs_manager.category_buckets[category_key] = make([dynamic]VFS_File, _vfs_manager.allocator)
        }
        append(&_vfs_manager.category_buckets[category_key], VFS_File(file_identifier))
    }

    if domain != .Files {
        fallback_key := VFS_Key {
            domain        = domain,
            category_hash = category_hash,
            id_hash       = resource_hash(namespace, name),
        }

        if existing_fallback_identifier, fallback_exists := _vfs_manager.fallback_key_to_id[fallback_key]; !fallback_exists {
            _vfs_manager.fallback_key_to_id[fallback_key] = file_identifier
        } else {
            existing_extension := _vfs_manager.records[existing_fallback_identifier].extension
            existing_is_manifest := is_manifest_extension(existing_extension)
            incoming_is_manifest := is_manifest_extension(extension)

            // Allow later mods to override across formats (e.g. .png -> .qoi, .wav -> .ogg),
            // while preventing sidecar .json/.jsonc manifests from shadowing binary assets with the same stem.
            if !incoming_is_manifest || existing_is_manifest {
                _vfs_manager.fallback_key_to_id[fallback_key] = file_identifier
            }
        }
    }

    vfs_register_namespace(namespace)
}

@(private = "file")
vfs_index_disk_file :: proc(full_disk_path, relative_path: string, file_size: int, fallback_namespace: string) {
    path_buffer: [MAX_VFS_PATH_LENGTH]u8
    namespace_buffer: [MAX_VFS_PATH_LENGTH]u8

    parsed, valid := vfs_parse_virtual_path(relative_path, &path_buffer, &namespace_buffer, fallback_namespace, allow_reserved_namespace = true)
    if !valid {
        return
    }

    vfs_commit_parsed_record(parsed, file_size, is_disk_file = true, full_disk_path = full_disk_path, loaded_archive = nil, archive_handle = {})
}

@(private = "file")
vfs_index_entry :: proc(loaded_archive: ^arc.Archive, archive_handle: arc.Handle, raw_path: string, file_size: int) {
    path_buffer: [MAX_VFS_PATH_LENGTH]u8
    namespace_buffer: [MAX_VFS_PATH_LENGTH]u8

    parsed, valid := vfs_parse_virtual_path(raw_path, &path_buffer, &namespace_buffer, allow_reserved_namespace = false)
    if !valid {
        return
    }

    vfs_commit_parsed_record(parsed, file_size, is_disk_file = false, full_disk_path = "", loaded_archive = loaded_archive, archive_handle = archive_handle)
}

@(private = "file")
lookup_exact_vfs_file :: #force_inline proc(domain: VFS_Domain, category_hash: Resource_Hash, id_hash: Resource_Hash) -> (VFS_File, bool) {
    key := VFS_Key {
        domain        = domain,
        category_hash = category_hash,
        id_hash       = id_hash,
    }

    if file_id, exists := _vfs_manager.key_to_id[key]; exists {
        return VFS_File(file_id), true
    }

    return 0, false
}

@(private = "file")
lookup_fallback_vfs_file :: #force_inline proc(domain: VFS_Domain, category_hash: Resource_Hash, stripped_hash: Resource_Hash) -> (VFS_File, bool) {
    key := VFS_Key {
        domain        = domain,
        category_hash = category_hash,
        id_hash       = stripped_hash,
    }

    if file_id, exists := _vfs_manager.fallback_key_to_id[key]; exists {
        return VFS_File(file_id), true
    }

    return 0, false
}

@(private = "file")
vfs_lookup_file :: proc(resource_id: string) -> (VFS_File, bool) {
    buffer: [MAX_VFS_PATH_LENGTH]u8
    namespace, path, parse_success := parse_resource_id(resource_id, &buffer)
    if !parse_success {
        return 0, false
    }

    if file, found := lookup_exact_vfs_file(.Files, resource_hash("files"), resource_hash(namespace, path)); found {
        return file, true
    }

    if slash_index := strings.index_byte(path, '/'); slash_index != -1 {
        category := path[:slash_index]
        item_path := path[slash_index + 1:]
        category_hash := resource_hash(category)
        exact_hash := resource_hash(namespace, item_path)

        domains := [?]VFS_Domain{.Assets, .Data, .Scripts}

        for domain in domains {
            if file, found := lookup_exact_vfs_file(domain, category_hash, exact_hash); found {
                return file, true
            }
        }

        extension := filepath.ext(item_path)
        name := len(extension) > 0 ? item_path[:len(item_path) - len(extension)] : item_path
        stripped_hash := resource_hash(namespace, name)

        for domain in domains {
            if file, found := lookup_fallback_vfs_file(domain, category_hash, stripped_hash); found {
                return file, true
            }
        }
    }

    return 0, false
}

// =============================================================================
// Pipeline Asset & Resource ID Helpers
// =============================================================================

vfs_resolve_relative_id :: proc(file: VFS_File, relative_path: string, buffer: ^[$N]u8) -> string {
    trimmed_path := strings.trim_space(relative_path)
    if strings.index_byte(trimmed_path, ':') != -1 {
        return trimmed_path
    }

    return buffer_format_string(buffer, "%s:%s", vfs_file_namespace(file), trimmed_path)
}

vfs_resolve_asset_file_id :: proc(file: VFS_File, raw_path: string, buffer: ^[$N]u8, domain: VFS_Domain = .Assets) -> (resource_id: string, found: bool) {
    trimmed_path := strings.trim_space(raw_path)
    if len(trimmed_path) == 0 {
        return "", false
    }

    if strings.index_byte(trimmed_path, ':') != -1 {
        return buffer_write_string(buffer, trimmed_path), vfs_exists(trimmed_path, domain) || vfs_exists(trimmed_path)
    }

    normalised_buffer: [MAX_VFS_PATH_LENGTH]u8
    normalised_relative := normalise_path_to_stack(trimmed_path, &normalised_buffer)
    namespace := vfs_file_namespace(file)
    category := vfs_file_category(file)

    manifest_directory := slashpath.dir(vfs_file_name(file), context.temp_allocator)
    if manifest_directory == "." {
        manifest_directory = ""
    }

    // 1. Relative to the manifest file's directory inside its category (e.g. "knight.glb" beside "models/knight/knight.json")
    if len(category) > 0 {
        joined_relative := len(manifest_directory) > 0 ? fmt.tprintf("%s/%s", manifest_directory, normalised_relative) : normalised_relative
        cleaned_relative := slashpath.clean(joined_relative, context.temp_allocator)
        if len(cleaned_relative) > 0 && cleaned_relative != "." && !strings.has_prefix(cleaned_relative, "..") {
            candidate := buffer_format_string(buffer, "%s:%s/%s", namespace, category, cleaned_relative)
            if vfs_exists(candidate, domain) {
                return candidate, true
            }
        }
    }

    cleaned_direct := slashpath.clean(normalised_relative, context.temp_allocator)

    // 2. Relative to the namespace root (e.g. "models/knight.glb", "meshes/knight.glb", "textures/knight.png")
    if len(cleaned_direct) > 0 && cleaned_direct != "." && !strings.has_prefix(cleaned_direct, "..") {
        candidate := buffer_format_string(buffer, "%s:%s", namespace, cleaned_direct)
        if vfs_exists(candidate, domain) || vfs_exists(candidate) {
            return candidate, true
        }
    }

    // 3. Relative to the manifest's category root (e.g. "characters/knight.glb" inside "models/")
    if len(category) > 0 && len(cleaned_direct) > 0 && cleaned_direct != "." && !strings.has_prefix(cleaned_direct, "..") {
        candidate := buffer_format_string(buffer, "%s:%s/%s", namespace, category, cleaned_direct)
        if vfs_exists(candidate, domain) {
            return candidate, true
        }
    }

    // Fallback: return namespace-prefixed string for descriptive error logging
    return buffer_format_string(buffer, "%s:%s", namespace, normalised_relative), false
}

vfs_build_asset_id_string :: proc(file: VFS_File, name_override: string, buffer: ^[$N]u8) -> string {
    trimmed_name := strings.trim_space(name_override)
    target_name := len(trimmed_name) > 0 ? trimmed_name : vfs_file_name(file)

    if strings.index_byte(target_name, ':') != -1 {
        return target_name
    }

    return buffer_format_string(buffer, "%s:%s", vfs_file_namespace(file), target_name)
}

vfs_build_asset_id_maybe :: proc(file: VFS_File, name_override: Maybe(string), buffer: ^[$N]u8) -> string {
    return vfs_build_asset_id_string(file, name_override.? or_else "", buffer)
}

vfs_build_asset_id :: proc {
    vfs_build_asset_id_string,
    vfs_build_asset_id_maybe,
}

// =============================================================================
// Namespace Registry
// =============================================================================

@(private = "file")
normalise_namespace_to_lower :: #force_inline proc(namespace: string, buffer: ^[MAX_VFS_PATH_LENGTH]u8) -> (lower_namespace: string, valid: bool) {
    trimmed_namespace := strings.trim_space(namespace)
    if len(trimmed_namespace) == 0 {
        return "", false
    }

    lower_namespace = len(trimmed_namespace) <= len(buffer) ? buffer_write_string_lower(buffer, trimmed_namespace) : strings.to_lower(trimmed_namespace, context.temp_allocator)
    return lower_namespace, true
}

vfs_register_namespace :: proc(namespace: string) -> bool {
    buffer: [MAX_VFS_PATH_LENGTH]u8
    lower_namespace, valid := normalise_namespace_to_lower(namespace, &buffer)
    if !valid {
        return false
    }

    if lower_namespace in _vfs_manager.registered_namespaces {
        return true
    }

    persisted_namespace := strings.clone(lower_namespace, _vfs_manager.allocator)
    _vfs_manager.registered_namespaces[persisted_namespace] = true

    return true
}

vfs_is_namespace_registered :: proc(namespace: string) -> bool {
    buffer: [MAX_VFS_PATH_LENGTH]u8
    lower_namespace, valid := normalise_namespace_to_lower(namespace, &buffer)
    if !valid {
        return false
    }

    return lower_namespace in _vfs_manager.registered_namespaces
}

vfs_get_namespaces :: proc(allocator := context.temp_allocator) -> []string {
    results := make([dynamic]string, 0, len(_vfs_manager.registered_namespaces), allocator)
    for registered_namespace in _vfs_manager.registered_namespaces {
        append(&results, registered_namespace)
    }

    slice.sort(results[:])

    return results[:]
}

// =============================================================================
// File Inspection
// =============================================================================

vfs_file_name :: #force_inline proc(file: VFS_File) -> string {
    return _vfs_manager.records[file].name
}

vfs_file_namespace :: #force_inline proc(file: VFS_File) -> string {
    return _vfs_manager.records[file].namespace
}

vfs_file_category :: #force_inline proc(file: VFS_File) -> string {
    return _vfs_manager.records[file].category
}

vfs_file_extension :: #force_inline proc(file: VFS_File) -> string {
    return _vfs_manager.records[file].extension
}

vfs_file_size :: #force_inline proc(file: VFS_File) -> int {
    return _vfs_manager.records[file].file_size
}

vfs_file_domain :: #force_inline proc(file: VFS_File) -> VFS_Domain {
    return _vfs_manager.records[file].domain
}

vfs_file_filename :: proc(file: VFS_File, allocator := context.temp_allocator) -> string {
    record := &_vfs_manager.records[file]
    return strings.concatenate({filepath.base(record.name), record.extension}, allocator)
}

vfs_file_identifier :: proc(file: VFS_File, allocator := context.temp_allocator) -> string {
    return strings.concatenate({vfs_file_namespace(file), ":", vfs_file_name(file)}, allocator)
}

vfs_get_file_count :: proc() -> int {
    return len(_vfs_manager.records)
}

vfs_get_file_by_index :: proc(index: int) -> (file: VFS_File, exists: bool) {
    if index >= 0 && index < len(_vfs_manager.records) {
        return VFS_File(u32(index)), true
    }
    return 0, false
}

// =============================================================================
// Reading, JSON Unmarshalling & Existence
// =============================================================================

vfs_file_read_bytes :: proc(file: VFS_File, allocator := context.temp_allocator) -> ([]u8, bool) {
    if int(file) >= len(_vfs_manager.records) {
        return nil, false
    }

    record := &_vfs_manager.records[file]

    // Read directly from disk if mounted via directory
    if record.is_disk_file {
        disk_bytes, read_error := os.read_entire_file(record.disk_path, allocator)
        if read_error != nil {
            log.errorf("Failed to read loose file '%s': %v", record.disk_path, read_error)
            return nil, false
        }
        return disk_bytes, true
    }

    if record.archive == nil {
        return nil, false
    }

    initial_capacity := clamp(record.file_size, 0, MAX_INITIAL_EXTRACT_CAPACITY)
    buffer := make([dynamic]u8, 0, initial_capacity, allocator)

    if extract_error := arc.extract(record.archive, record.archive_handle, &buffer); extract_error != nil {
        delete(buffer)
        log.errorf("Failed to extract VFS entry '%s': %v", vfs_file_identifier(file, context.temp_allocator), extract_error)
        return nil, false
    }

    if cap(buffer) != len(buffer) && allocator != context.temp_allocator {
        exact_bytes := slice.clone(buffer[:], allocator)
        delete(buffer)
        return exact_bytes, true
    }

    return buffer[:], true
}

vfs_read_bytes_in_domain :: proc(resource_id: string, domain: VFS_Domain, allocator := context.temp_allocator) -> ([]u8, bool) {
    file, found := vfs_lookup_file_in_domain(resource_id, domain)
    if !found {
        return nil, false
    }

    return vfs_file_read_bytes(file, allocator)
}

vfs_file_read_text :: proc(file: VFS_File, allocator := context.temp_allocator) -> (string, bool) {
    bytes, success := vfs_file_read_bytes(file, allocator)
    if !success {
        return "", false
    }

    return string(bytes), true
}

vfs_read_text_in_domain :: proc(resource_id: string, domain: VFS_Domain, allocator := context.temp_allocator) -> (string, bool) {
    bytes, success := vfs_read_bytes_in_domain(resource_id, domain, allocator)
    if !success {
        return "", false
    }

    return string(bytes), true
}

vfs_read_bytes_by_id :: proc(resource_id: string, allocator := context.temp_allocator) -> ([]u8, bool) {
    file, found := vfs_lookup_file(resource_id)
    if !found {
        return nil, false
    }

    return vfs_file_read_bytes(file, allocator)
}

vfs_read_text_by_id :: proc(resource_id: string, allocator := context.temp_allocator) -> (string, bool) {
    bytes, success := vfs_read_bytes_by_id(resource_id, allocator)
    if !success {
        return "", false
    }

    return string(bytes), true
}

vfs_read_bytes :: proc {
    vfs_read_bytes_by_id,
    vfs_read_bytes_in_domain,
    vfs_file_read_bytes,
}

vfs_read_text :: proc {
    vfs_read_text_by_id,
    vfs_read_text_in_domain,
    vfs_file_read_text,
}

vfs_unmarshal_json_bytes :: proc(raw_bytes: []u8, target: ^$T, allocator := context.temp_allocator) -> bool {
    if len(raw_bytes) == 0 || target == nil {
        return false
    }

    unmarshal_error := json.unmarshal(raw_bytes, target, spec = .JSON5, allocator = allocator)
    return unmarshal_error == nil
}

vfs_unmarshal_json_file :: proc(file: VFS_File, target: ^$T, allocator := context.temp_allocator) -> bool {
    raw_bytes, read_success := vfs_read_bytes(file, context.temp_allocator)
    if !read_success {
        return false
    }

    return vfs_unmarshal_json_bytes(raw_bytes, target, allocator)
}

vfs_unmarshal_json :: proc {
    vfs_unmarshal_json_bytes,
    vfs_unmarshal_json_file,
}

vfs_exists_by_id :: proc(resource_id: string) -> bool {
    _, found := vfs_lookup_file(resource_id)

    return found
}

vfs_exists_in_domain :: proc(resource_id: string, domain: VFS_Domain) -> bool {
    _, found := vfs_lookup_file_in_domain(resource_id, domain)

    return found
}

vfs_exists :: proc {
    vfs_exists_by_id,
    vfs_exists_in_domain,
}

// =============================================================================
// Global Raylib VFS Context & File Callbacks
// =============================================================================

@(private)
vfs_push_raylib_context :: proc(namespace: string, category: string, base_directory: string = "") {
    if !_vfs_manager.is_initialised || _vfs_manager.raylib_context_depth >= MAX_RAYLIB_CONTEXT_DEPTH {
        return
    }

    slot := &_vfs_manager.raylib_contexts[_vfs_manager.raylib_context_depth]
    _vfs_manager.raylib_context_depth += 1

    namespace_length := min(len(namespace), len(slot.namespace_buffer))
    copy(slot.namespace_buffer[:namespace_length], namespace[:namespace_length])
    slot.namespace_length = namespace_length

    category_length := min(len(category), len(slot.category_buffer))
    copy(slot.category_buffer[:category_length], category[:category_length])
    slot.category_length = category_length

    directory_length := min(len(base_directory), len(slot.base_directory_buffer))
    copy(slot.base_directory_buffer[:directory_length], base_directory[:directory_length])
    slot.base_directory_length = directory_length
}

@(private)
vfs_push_raylib_resource_context :: proc(resource_id: string) {
    buffer: [MAX_VFS_PATH_LENGTH]u8
    namespace, path, parsed := parse_resource_id(resource_id, &buffer)
    if !parsed {
        return
    }

    if slash_index := strings.index_byte(path, '/'); slash_index != -1 {
        category := path[:slash_index]
        item_path := path[slash_index + 1:]
        base_directory := slashpath.dir(item_path, context.temp_allocator)
        if base_directory == "." {
            base_directory = ""
        }

        vfs_push_raylib_context(namespace, category, base_directory)
    } else {
        vfs_push_raylib_context(namespace, "", "")
    }
}

@(private)
vfs_push_raylib_file_context :: proc(file: VFS_File) {
    if int(file) >= len(_vfs_manager.records) {
        return
    }

    base_directory := slashpath.dir(vfs_file_name(file), context.temp_allocator)
    if base_directory == "." {
        base_directory = ""
    }

    vfs_push_raylib_context(vfs_file_namespace(file), vfs_file_category(file), base_directory)
}

@(private)
vfs_pop_raylib_context :: proc() {
    if _vfs_manager.raylib_context_depth > 0 {
        _vfs_manager.raylib_context_depth -= 1
    }
}

@(private = "file")
vfs_resolve_raylib_file :: proc(raw_path: string) -> (file: VFS_File, found: bool) {
    if !_vfs_manager.is_initialised || len(raw_path) == 0 {
        return 0, false
    }

    stack_buffer: [MAX_VFS_PATH_LENGTH]u8
    path_buffer: [MAX_VFS_PATH_LENGTH]u8
    normalised := normalise_path_to_stack(raw_path, &stack_buffer)

    if colon_index := strings.index_byte(normalised, ':'); colon_index != -1 {
        namespace := normalised[:colon_index]
        relative_part := strings.trim_left(normalised[colon_index + 1:], "/")
        cleaned_part := slashpath.clean(relative_part, context.temp_allocator)

        if len(cleaned_part) > 0 && cleaned_part != "." && !strings.has_prefix(cleaned_part, "..") {
            candidate := buffer_format_string(&path_buffer, "%s:%s", namespace, cleaned_part)
            if resolved_file, resolved := vfs_lookup_file(candidate); resolved {
                return resolved_file, true
            }

            // Fallback: external relative texture path resolved under "<namespace>:textures/<filename>"
            base_filename := slashpath.base(cleaned_part)
            if len(base_filename) > 0 {
                texture_candidate := buffer_format_string(&path_buffer, "%s:textures/%s", namespace, base_filename)
                if resolved_file, resolved := vfs_lookup_file(texture_candidate); resolved {
                    return resolved_file, true
                }
            }
        }
    }

    if _vfs_manager.raylib_context_depth > 0 {
        active_context := &_vfs_manager.raylib_contexts[_vfs_manager.raylib_context_depth - 1]
        namespace := string(active_context.namespace_buffer[:active_context.namespace_length])
        category := string(active_context.category_buffer[:active_context.category_length])
        base_directory := string(active_context.base_directory_buffer[:active_context.base_directory_length])

        if len(category) > 0 {
            joined_path := len(base_directory) > 0 ? fmt.tprintf("%s/%s", base_directory, normalised) : normalised
            cleaned_relative := slashpath.clean(joined_path, context.temp_allocator)

            if len(cleaned_relative) > 0 && cleaned_relative != "." && !strings.has_prefix(cleaned_relative, "..") {
                candidate := buffer_format_string(&path_buffer, "%s:%s/%s", namespace, category, cleaned_relative)
                if resolved_file, resolved := vfs_lookup_file(candidate); resolved {
                    return resolved_file, true
                }
            }
        }

        cleaned_direct := slashpath.clean(normalised, context.temp_allocator)
        if len(cleaned_direct) > 0 && cleaned_direct != "." && !strings.has_prefix(cleaned_direct, "..") {
            if len(category) > 0 {
                category_candidate := buffer_format_string(&path_buffer, "%s:%s/%s", namespace, category, cleaned_direct)
                if resolved_file, resolved := vfs_lookup_file(category_candidate); resolved {
                    return resolved_file, true
                }
            }

            namespace_candidate := buffer_format_string(&path_buffer, "%s:%s", namespace, cleaned_direct)
            if resolved_file, resolved := vfs_lookup_file(namespace_candidate); resolved {
                return resolved_file, true
            }

            textures_candidate := buffer_format_string(&path_buffer, "%s:textures/%s", namespace, cleaned_direct)
            if resolved_file, resolved := vfs_lookup_file(textures_candidate); resolved {
                return resolved_file, true
            }
        }

        // Fallback: resolve base filename under the active category or textures directory
        // (supports paths using "../" or external absolute paths embedded in model/material files)
        base_filename := slashpath.base(normalised)
        if len(base_filename) > 0 && base_filename != "." && base_filename != ".." {
            if len(category) > 0 {
                base_category_candidate := buffer_format_string(&path_buffer, "%s:%s/%s", namespace, category, base_filename)
                if resolved_file, resolved := vfs_lookup_file(base_category_candidate); resolved {
                    return resolved_file, true
                }
            }

            base_textures_candidate := buffer_format_string(&path_buffer, "%s:textures/%s", namespace, base_filename)
            if resolved_file, resolved := vfs_lookup_file(base_textures_candidate); resolved {
                return resolved_file, true
            }
        }
    }

    return 0, false
}

@(private = "file")
vfs_raylib_read_source_bytes :: proc(raw_path: string) -> (bytes: []u8, owns_bytes: bool, success: bool) {
    if file, found := vfs_resolve_raylib_file(raw_path); found {
        if resolved_bytes, read_success := vfs_file_read_bytes(file, context.allocator); read_success {
            return resolved_bytes, true, true
        }
    }

    when VFS_ALLOW_HOST_FALLBACK {
        if _vfs_manager.raylib_context_depth == 0 {
            if disk_bytes, disk_error := os.read_entire_file(raw_path, context.allocator); disk_error == nil {
                return disk_bytes, true, true
            }
        }
    }

    return nil, false, false
}

@(private = "file")
vfs_raylib_load_file_data_callback :: proc "c" (file_name: cstring, data_size: ^i32) -> [^]u8 {
    context = runtime.default_context()
    if file_name == nil {
        if data_size != nil {
            data_size^ = 0
        }
        return nil
    }

    bytes, owns_bytes, read_success := vfs_raylib_read_source_bytes(string(file_name))
    defer if owns_bytes && bytes != nil {
        delete(bytes, context.allocator)
    }

    if !read_success || len(bytes) == 0 {
        if data_size != nil {
            data_size^ = 0
        }
        return nil
    }

    c_buffer := ([^]u8)(rl.MemAlloc(u32(len(bytes))))
    if c_buffer == nil {
        if data_size != nil {
            data_size^ = 0
        }
        return nil
    }

    copy(slice.from_ptr(c_buffer, len(bytes)), bytes)

    if data_size != nil {
        data_size^ = i32(len(bytes))
    }

    return c_buffer
}

@(private = "file")
vfs_raylib_load_file_text_callback :: proc "c" (file_name: cstring) -> [^]u8 {
    context = runtime.default_context()
    if file_name == nil {
        return nil
    }

    bytes, owns_bytes, read_success := vfs_raylib_read_source_bytes(string(file_name))
    defer if owns_bytes && bytes != nil {
        delete(bytes, context.allocator)
    }

    if !read_success {
        return nil
    }

    byte_length := len(bytes)
    c_buffer := ([^]u8)(rl.MemAlloc(u32(byte_length + 1)))
    if c_buffer == nil {
        return nil
    }

    if byte_length > 0 {
        copy(slice.from_ptr(c_buffer, byte_length), bytes)
    }
    c_buffer[byte_length] = 0

    return c_buffer
}

// =============================================================================
// Querying & Pattern Matching
// =============================================================================

vfs_query_category_multiple :: proc(domain: VFS_Domain, category: string, file_patterns: []string, allocator: mem.Allocator = context.temp_allocator) -> []VFS_File {
    category_key := Category_Key {
        domain        = domain,
        category_hash = resource_hash(category),
    }

    bucket, exists := _vfs_manager.category_buckets[category_key]
    if !exists || len(bucket) == 0 {
        return nil
    }

    if len(file_patterns) == 0 || (len(file_patterns) == 1 && file_patterns[0] == "*") {
        return slice.clone(bucket[:], allocator)
    }

    stack_buffer: [MAX_VFS_PATH_LENGTH]u8
    results := make([dynamic]VFS_File, 0, len(bucket), allocator)

    for file in bucket {
        record := &_vfs_manager.records[file]
        base_name := filepath.base(record.name)
        total_length := len(base_name) + len(record.extension)

        filename: string
        if total_length <= len(stack_buffer) {
            copy(stack_buffer[:], base_name)
            copy(stack_buffer[len(base_name):], record.extension)
            filename = string(stack_buffer[:total_length])
        } else {
            filename = vfs_file_filename(file, context.temp_allocator)
        }

        if file_matches_any_pattern(filename, record.extension, file_patterns) {
            append(&results, file)
        }
    }

    return results[:]
}

vfs_query_category_single :: #force_inline proc(domain: VFS_Domain, category: string, file_pattern: string = "*", allocator: mem.Allocator = context.temp_allocator) -> []VFS_File {
    single_pattern_array := [1]string{file_pattern}

    return vfs_query_category_multiple(domain, category, single_pattern_array[:], allocator)
}

vfs_query_category :: proc {
    vfs_query_category_single,
    vfs_query_category_multiple,
}

// =============================================================================
// Internal Helpers
// =============================================================================

@(private = "file")
vfs_lookup_file_in_domain :: proc(resource_id: string, domain: VFS_Domain) -> (VFS_File, bool) {
    buffer: [MAX_VFS_PATH_LENGTH]u8
    namespace, path, parse_success := parse_resource_id(resource_id, &buffer)
    if !parse_success {
        return 0, false
    }

    if domain == .Files {
        return lookup_exact_vfs_file(.Files, resource_hash("files"), resource_hash(namespace, path))
    }

    if slash_index := strings.index_byte(path, '/'); slash_index != -1 {
        category := path[:slash_index]
        item_path := path[slash_index + 1:]
        category_hash := resource_hash(category)

        if file, found := lookup_exact_vfs_file(domain, category_hash, resource_hash(namespace, item_path)); found {
            return file, true
        }

        extension := filepath.ext(item_path)
        name := len(extension) > 0 ? item_path[:len(item_path) - len(extension)] : item_path
        return lookup_fallback_vfs_file(domain, category_hash, resource_hash(namespace, name))
    }

    return 0, false
}

@(private = "file")
normalise_path_to_stack :: proc(raw_path: string, buffer: ^[MAX_VFS_PATH_LENGTH]u8) -> string {
    trimmed := strings.trim_space(raw_path)

    for len(trimmed) > 0 {
        if trimmed[0] == '/' || trimmed[0] == '\\' {
            trimmed = trimmed[1:]
        } else if strings.has_prefix(trimmed, "./") || strings.has_prefix(trimmed, ".\\") {
            trimmed = trimmed[2:]
        } else {
            break
        }
    }

    path_length := min(len(trimmed), len(buffer))

    for index in 0 ..< path_length {
        character := trimmed[index]
        if character == '\\' {
            buffer[index] = '/'
        } else if character >= 'A' && character <= 'Z' {
            buffer[index] = character + 32
        } else {
            buffer[index] = character
        }
    }

    return string(buffer[:path_length])
}

@(private = "file")
parse_resource_id :: proc(resource_id: string, buffer: ^[MAX_VFS_PATH_LENGTH]u8) -> (namespace: string, path: string, success: bool) {
    clean_path := normalise_path_to_stack(resource_id, buffer)

    colon_index := strings.index_byte(clean_path, ':')
    if colon_index <= 0 || colon_index >= len(clean_path) - 1 {
        return "", "", false
    }

    namespace = clean_path[:colon_index]
    path = clean_path[colon_index + 1:]

    for len(path) > 0 && path[0] == '/' {
        path = path[1:]
    }

    if len(path) == 0 {
        return "", "", false
    }

    return namespace, path, true
}

@(private = "file")
file_matches_pattern :: proc(filename: string, extension: string, pattern: string) -> bool {
    if pattern == "*" {
        return true
    }

    if strings.has_prefix(pattern, "*.") {
        target_extension := pattern[1:]
        return strings.equal_fold(extension, target_extension)
    }

    pattern_buffer: [MAX_VFS_PATH_LENGTH]u8
    lower_pattern := len(pattern) <= len(pattern_buffer) ? buffer_write_string_lower(&pattern_buffer, pattern) : strings.to_lower(pattern, context.temp_allocator)

    return slashpath.match(lower_pattern, filename) or_else false
}

@(private = "file")
file_matches_any_pattern :: proc(filename: string, extension: string, patterns: []string) -> bool {
    if len(patterns) == 0 {
        return true
    }

    for pattern in patterns {
        if file_matches_pattern(filename, extension, pattern) {
            return true
        }
    }

    return false
}
