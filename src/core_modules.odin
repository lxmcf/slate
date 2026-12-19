package slate

import arc "core:archive"
import "core:encoding/json"
import "core:path/filepath"
import "core:slice"
import "core:strconv"
import "core:strings"
import "log"

// =============================================================================
// Constants
// =============================================================================

@(private)
MODULE_DIRECTORY :: #config(MODULE_DIRECTORY, "mods")

@(private)
MODULE_PATTERN :: #config(MODULE_PATTERN, "*.smod")

@(private)
MANIFEST_FILENAME :: "manifest.json"

@(private)
ICON_FILENAME :: "icon.png"

@(private)
MAX_MOD_ICON_SIZE :: 256

ENGINE_NAMESPACE :: "slate"

// =============================================================================
// Types
// =============================================================================

@(private = "file")
Module_Dependency_JSON :: struct {
    id:      string,
    version: string,
}

@(private = "file")
Module_Manifest_JSON :: struct {
    id:                string,
    author:            string,
    display_name:      string,
    description:       string,
    version:           string,
    tags:              []string,
    dependencies:      []Module_Dependency_JSON,
    soft_dependencies: []Module_Dependency_JSON,
}

@(private = "file")
Module_Dependency :: struct {
    id:        string,
    version:   string,
    semantic:  Version,
    operation: Version_Comparison_Operation,
}

@(private = "file")
Module :: struct {
    id:                   string,
    archive_path:         string,
    author:               string,
    display_name:         string,
    description:          string,
    version:              string,
    tags:                 []string,
    dependencies:         []Module_Dependency,
    soft_dependencies:    []Module_Dependency,
    semantic:             Version,
    loaded:               bool,
    has_invalid_manifest: bool,
    raw_icon_bytes:       []u8,
    icon:                 Texture_Handle,
}

Module_Dependency_Info :: struct {
    id:      string,
    version: string,
}

Module_Info :: struct {
    id:                string,
    display_name:      string,
    author:            string,
    description:       string,
    version:           string,
    tags:              []string,
    dependencies:      []Module_Dependency_Info,
    soft_dependencies: []Module_Dependency_Info,
    is_loaded:         bool,
    icon:              Texture_Handle,
}

@(private = "file")
Version :: struct {
    major: int,
    minor: int,
    patch: int,
}

@(private = "file")
Version_Comparison_Operation :: enum {
    Equal = 0,
    Greater,
    Greater_Equal,
    Less,
    Less_Equal,
}

// =============================================================================
// State
// =============================================================================

@(private = "file")
_module_manager: struct {
    active_namespaces:   map[string]bool,
    disabled_module_ids: map[string]bool,
    indexed_modules:     [dynamic]Module,
}

// =============================================================================
// Lifecycle
// =============================================================================

@(private)
modules_init :: proc() {
    _module_manager.active_namespaces = make(map[string]bool)
    if _module_manager.disabled_module_ids == nil {
        _module_manager.disabled_module_ids = make(map[string]bool)
    }
    _module_manager.indexed_modules = make([dynamic]Module)

    if !index_modules() {
        return
    }

    if !sort_modules() {
        return
    }

    scratch_buffer: [512]u8

    for &module in _module_manager.indexed_modules {
        defer if len(module.raw_icon_bytes) > 0 {
            delete(module.raw_icon_bytes)
            module.raw_icon_bytes = nil
        }

        if !module.loaded {
            module.icon = get_default_texture_handle()
            continue
        }

        missing_mounted_dependency := ""
        for dependency in module.dependencies {
            if !(normalise_module_identifier(dependency.id) in _module_manager.active_namespaces) {
                missing_mounted_dependency = dependency.id
                break
            }
        }

        if len(missing_mounted_dependency) > 0 {
            log.errorf("Module '%s' disabled because dependency '%s' failed to mount", module.id, missing_mounted_dependency)
            module.loaded = false
            module.icon = get_default_texture_handle()
            continue
        }

        if !vfs_mount_archive(module.archive_path) {
            log.errorf("Failed to mount archive '%s' into VFS", module.archive_path)
            module.loaded = false
            module.icon = get_default_texture_handle()
            continue
        }

        if len(module.raw_icon_bytes) > 0 {
            icon_resource_id := buffer_format_string(&scratch_buffer, ENGINE_NAMESPACE + ":%s/icon", module.id)
            if icon_handle, icon_success := texture_create_icon_from_bytes(icon_resource_id, module.raw_icon_bytes, MAX_MOD_ICON_SIZE); icon_success {
                module.icon = icon_handle
            } else {
                log.warnf("Failed to load icon texture for '%s'", module.id)
                module.icon = get_default_texture_handle()
            }
        } else {
            module.icon = get_default_texture_handle()
        }

        lower_id := strings.to_lower(module.id, context.allocator)
        _module_manager.active_namespaces[lower_id] = true
        log.infof("Successfully loaded '%s' v%s", module.id, module.version)
    }
}

@(private)
modules_shutdown :: proc() {
    for namespace in _module_manager.active_namespaces {
        delete(namespace)
    }
    delete(_module_manager.active_namespaces)
    _module_manager.active_namespaces = nil

    if _module_manager.disabled_module_ids != nil {
        for identifier in _module_manager.disabled_module_ids {
            delete(identifier)
        }
        delete(_module_manager.disabled_module_ids)
        _module_manager.disabled_module_ids = nil
    }

    for &module in _module_manager.indexed_modules {
        unload_module(&module)
    }

    delete(_module_manager.indexed_modules)
    _module_manager.indexed_modules = nil
}

// =============================================================================
// Indexing & Topological Sorting
// =============================================================================

@(private = "file")
index_modules :: proc() -> (success: bool) {
    when ODIN_OS == .Windows {
        GLOB_PATTERN :: MODULE_DIRECTORY + "\\" + MODULE_PATTERN
    } else {
        GLOB_PATTERN :: MODULE_DIRECTORY + "/" + MODULE_PATTERN
    }

    matches, matches_error := filepath.glob(GLOB_PATTERN)
    if matches_error != nil {
        log.error("Failed to search for modules:", matches_error)
        return false
    }
    defer delete(matches)

    seen_module_ids := make(map[string]bool, len(matches), context.temp_allocator)

    for match in matches {
        defer delete(match)

        loaded_archive, archive_error := arc.open(match, allocator = context.temp_allocator)
        if archive_error != nil {
            log.errorf("Failed to inspect '%s': %v", match, archive_error)
            continue
        }
        defer arc.close(&loaded_archive)

        manifest_bytes := make([dynamic]u8, context.temp_allocator)
        icon_bytes := make([dynamic]u8, context.temp_allocator)
        has_manifest := false
        has_icon := false
        manifest_read_failed := false

        iterator := arc.iterator_create(&loaded_archive)
        defer arc.iterator_destroy(&iterator)

        for member in arc.iterate(&iterator) {
            if member.type != .Regular {
                continue
            }

            if !has_manifest && member.path == MANIFEST_FILENAME {
                if extract_error := arc.extract_current(&iterator, &manifest_bytes); extract_error != nil {
                    log.errorf("Failed to read manifest in '%s': %v", match, extract_error)
                    manifest_read_failed = true
                    break
                }
                has_manifest = true
            } else if !has_icon && member.path == ICON_FILENAME {
                if extract_error := arc.extract_current(&iterator, &icon_bytes); extract_error != nil {
                    log.warnf("Failed to read icon entry in '%s': %v", match, extract_error)
                } else {
                    has_icon = true
                }
            }

            if has_manifest && has_icon {
                break
            }
        }

        if manifest_read_failed {
            continue
        }

        if error_path, iterator_err := arc.iterator_error(&iterator); iterator_err != nil {
            log.errorf("Failed to scan '%s' (%s): %v", match, error_path, iterator_err)
            continue
        }

        if !has_manifest {
            log.errorf("Missing '%s' in '%s'", MANIFEST_FILENAME, match)
            continue
        }

        manifest: Module_Manifest_JSON
        if json.unmarshal(manifest_bytes[:], &manifest, allocator = context.temp_allocator) != nil {
            log.errorf("Failed to unmarshal manifest in '%s'", match)
            continue
        }

        trimmed_id := strings.trim_space(manifest.id)
        if len(trimmed_id) == 0 {
            log.errorf("Module manifest in '%s' has an empty 'id'", match)
            continue
        }

        if strings.equal_fold(trimmed_id, ENGINE_NAMESPACE) {
            log.errorf("Module ID '%s' is reserved for the engine", manifest.id)
            continue
        }

        normalised_id := strings.to_lower(trimmed_id, context.temp_allocator)
        if normalised_id in seen_module_ids {
            log.errorf("Duplicate module ID '%s' found in '%s'; ignoring duplicate", manifest.id, match)
            continue
        }
        seen_module_ids[normalised_id] = true

        raw_icon_bytes: []u8 = nil
        if has_icon && len(icon_bytes) > 0 {
            raw_icon_bytes = slice.clone(icon_bytes[:], context.allocator)
        }

        semantic_version, parsed_success := parse_version(manifest.version)
        if !parsed_success {
            log.errorf("Invalid version in '%s': %s", trimmed_id, manifest.version)
        }

        dependencies, hard_valid := build_module_dependencies(trimmed_id, manifest.dependencies, "hard", context.allocator)
        soft_dependencies, _ := build_module_dependencies(trimmed_id, manifest.soft_dependencies, "soft", context.allocator)

        module := Module {
            id                   = strings.clone(trimmed_id, context.allocator),
            archive_path         = strings.clone(match, context.allocator),
            author               = strings.clone(manifest.author, context.allocator),
            display_name         = strings.clone(manifest.display_name, context.allocator),
            description          = strings.clone(manifest.description, context.allocator),
            version              = strings.clone(manifest.version, context.allocator),
            tags                 = clone_string_slice(manifest.tags, context.allocator),
            dependencies         = dependencies,
            soft_dependencies    = soft_dependencies,
            semantic             = semantic_version,
            has_invalid_manifest = !parsed_success || !hard_valid,
            raw_icon_bytes       = raw_icon_bytes,
            icon                 = get_default_texture_handle(),
        }

        append(&_module_manager.indexed_modules, module)
    }

    return true
}

@(private = "file")
normalise_module_identifier :: #force_inline proc(identifier: string, allocator := context.temp_allocator) -> string {
    return strings.to_lower(strings.trim_space(identifier), allocator)
}

@(private = "file")
sort_modules :: proc() -> bool {
    module_count := len(_module_manager.indexed_modules)
    if module_count == 0 {
        return true
    }

    module_index_map := make(map[string]int, module_count, context.temp_allocator)
    for &module, index in _module_manager.indexed_modules {
        module.loaded = true
        module_index_map[normalise_module_identifier(module.id)] = index
    }

    is_valid := make([]bool, module_count, context.temp_allocator)
    in_degrees := make([]int, module_count, context.temp_allocator)
    dependents := make([][dynamic]int, module_count, context.temp_allocator)

    for index in 0 ..< module_count {
        module := &_module_manager.indexed_modules[index]
        is_disabled := modules_is_disabled(module.id)
        if is_disabled {
            log.infof("Module '%s' skipped because it is disabled by configuration", module.id)
        }

        is_valid[index] = !module.has_invalid_manifest && !is_disabled
        dependents[index] = make([dynamic]int, context.temp_allocator)
    }

    for &module, module_index in _module_manager.indexed_modules {
        if !is_valid[module_index] {
            continue
        }

        for dependency in module.dependencies {
            target_index, exists := module_index_map[normalise_module_identifier(dependency.id)]
            if !exists {
                log.errorf("Module '%s' requires missing module '%s'", module.id, dependency.id)
                is_valid[module_index] = false
                break
            }

            target := &_module_manager.indexed_modules[target_index]
            if !is_version_compatible(target.semantic, dependency.semantic, dependency.operation) {
                log.errorf("Module '%s' requires '%s' (%s), but found %s", module.id, dependency.id, dependency.version, target.version)
                is_valid[module_index] = false
                break
            }
        }
    }

    has_changed := true
    for has_changed {
        has_changed = false

        for &module, index in _module_manager.indexed_modules {
            if !is_valid[index] {
                continue
            }

            for dependency in module.dependencies {
                target_index, exists := module_index_map[normalise_module_identifier(dependency.id)]

                if !exists || !is_valid[target_index] {
                    log.errorf("Module '%s' disabled because dependency '%s' failed validation", module.id, dependency.id)
                    is_valid[index] = false
                    has_changed = true
                    break
                }
            }
        }
    }

    for &module, index in _module_manager.indexed_modules {
        if !is_valid[index] {
            module.loaded = false
            continue
        }

        for dependency in module.dependencies {
            target_index, exists := module_index_map[normalise_module_identifier(dependency.id)]
            if !exists {
                continue
            }

            in_degrees[index] += 1
            append(&dependents[target_index], index)
        }
    }

    has_path :: proc(source, destination: int, adjacent: [][dynamic]int, visited: []bool) -> bool {
        if source == destination {
            return true
        }

        visited[source] = true

        for next_node in adjacent[source] {
            if !visited[next_node] {
                if has_path(next_node, destination, adjacent, visited) {
                    return true
                }
            }
        }

        return false
    }

    path_visited := make([]bool, module_count, context.temp_allocator)
    for &module, index in _module_manager.indexed_modules {
        if !is_valid[index] {
            continue
        }

        for dependency in module.soft_dependencies {
            target_index, exists := module_index_map[normalise_module_identifier(dependency.id)]
            if !exists || !is_valid[target_index] {
                continue
            }

            target := &_module_manager.indexed_modules[target_index]
            if !is_version_compatible(target.semantic, dependency.semantic, dependency.operation) {
                continue
            }

            slice.fill(path_visited, false)
            if has_path(index, target_index, dependents, path_visited) {
                log.warnf("Ignoring soft dependency '%s' -> '%s' to avoid circular order", module.id, target.id)
                continue
            }

            in_degrees[index] += 1
            append(&dependents[target_index], index)
        }
    }

    sort_ready_queue :: proc(queue_slice: []int, modules: []Module) {
        if len(queue_slice) <= 1 {
            return
        }

        slice_reference := modules
        slice.sort_by_with_data(queue_slice, proc(first_index, second_index: int, user_data: rawptr) -> bool {
                modules := (^[]Module)(user_data)
                return modules^[first_index].id < modules^[second_index].id
            }, rawptr(&slice_reference))
    }

    queue := make([dynamic]int, context.temp_allocator)
    for index in 0 ..< module_count {
        if is_valid[index] && in_degrees[index] == 0 {
            append(&queue, index)
        }
    }

    sort_ready_queue(queue[:], _module_manager.indexed_modules[:])

    sorted := make([dynamic]Module, 0, module_count)
    head := 0

    for head < len(queue) {
        current := queue[head]
        head += 1

        append(&sorted, _module_manager.indexed_modules[current])

        newly_ready := false
        for dependency_index in dependents[current] {
            if !is_valid[dependency_index] {
                continue
            }

            in_degrees[dependency_index] -= 1
            if in_degrees[dependency_index] == 0 {
                append(&queue, dependency_index)
                newly_ready = true
            }
        }

        if newly_ready && head < len(queue) {
            sort_ready_queue(queue[head:], _module_manager.indexed_modules[:])
        }
    }

    for &module, index in _module_manager.indexed_modules {
        if !is_valid[index] {
            append(&sorted, module)
            continue
        }

        if in_degrees[index] > 0 {
            log.errorf("Cyclic dependency detected involving '%s'", module.id)
            module.loaded = false

            append(&sorted, module)
        }
    }

    delete(_module_manager.indexed_modules)
    _module_manager.indexed_modules = sorted

    return true
}

@(private = "file")
free_module_dependencies :: proc(dependencies: []Module_Dependency) {
    for dependency in dependencies {
        delete(dependency.id)
        delete(dependency.version)
    }
    delete(dependencies)
}

@(private = "file")
unload_module :: proc(module: ^Module) {
    module.loaded = false

    if len(module.raw_icon_bytes) > 0 {
        delete(module.raw_icon_bytes)
        module.raw_icon_bytes = nil
    }

    delete(module.archive_path)
    delete(module.id)
    delete(module.author)
    delete(module.display_name)
    delete(module.description)
    delete(module.version)

    for tag in module.tags {
        delete(tag)
    }
    delete(module.tags)

    free_module_dependencies(module.dependencies)
    free_module_dependencies(module.soft_dependencies)
}

// =============================================================================
// Public Module Queries & Filtering
// =============================================================================

modules_set_disabled_ids :: proc(module_ids: []string) {
    if _module_manager.disabled_module_ids == nil {
        _module_manager.disabled_module_ids = make(map[string]bool)
    } else {
        for identifier in _module_manager.disabled_module_ids {
            delete(identifier)
        }
        clear(&_module_manager.disabled_module_ids)
    }

    for module_id in module_ids {
        normalised := normalise_module_identifier(module_id, context.temp_allocator)
        if len(normalised) > 0 && !(normalised in _module_manager.disabled_module_ids) {
            _module_manager.disabled_module_ids[strings.clone(normalised, context.allocator)] = true
        }
    }
}

modules_is_disabled :: proc(module_id: string) -> bool {
    if _module_manager.disabled_module_ids == nil {
        return false
    }

    normalised := normalise_module_identifier(module_id, context.temp_allocator)
    return _module_manager.disabled_module_ids[normalised] or_else false
}

get_loaded_module_ids :: proc(allocator := context.temp_allocator) -> []string {
    identifiers := make([dynamic]string, 0, len(_module_manager.indexed_modules), allocator)

    for &module in _module_manager.indexed_modules {
        if module.loaded {
            append(&identifiers, module.id)
        }
    }

    return identifiers[:]
}

get_module_info :: proc(module_id: string, allocator := context.temp_allocator) -> (information: Module_Info, found: bool) {
    if module, exists := find_module_by_id(module_id); exists {
        return module_to_public_info(module, allocator), true
    }

    return {}, false
}

get_all_modules :: proc(allocator := context.temp_allocator) -> []Module_Info {
    results := make([]Module_Info, len(_module_manager.indexed_modules), allocator)

    for &module, index in _module_manager.indexed_modules {
        results[index] = module_to_public_info(&module, allocator)
    }

    return results
}

module_is_loaded :: proc(module_id: string) -> bool {
    identifier_buffer: [256]u8
    trimmed_id := strings.trim_space(module_id)
    lower_id := len(trimmed_id) <= len(identifier_buffer) ? buffer_write_string_lower(&identifier_buffer, trimmed_id) : strings.to_lower(trimmed_id, context.temp_allocator)

    return _module_manager.active_namespaces[lower_id] or_else false
}

get_module_dependencies :: proc(module_id: string, allocator := context.temp_allocator) -> (dependencies: []Module_Dependency_Info, soft_dependencies: []Module_Dependency_Info, found: bool) {
    if module, exists := find_module_by_id(module_id); exists {
        mapped_dependencies := map_dependency_info(module.dependencies, allocator)
        mapped_soft_dependencies := map_dependency_info(module.soft_dependencies, allocator)

        return mapped_dependencies, mapped_soft_dependencies, true
    }

    return nil, nil, false
}

// =============================================================================
// Internal Helpers
// =============================================================================

@(private = "file")
find_module_by_id :: proc(module_id: string) -> (^Module, bool) {
    for &module in _module_manager.indexed_modules {
        if strings.equal_fold(module.id, module_id) {
            return &module, true
        }
    }

    return nil, false
}

@(private = "file")
clone_string_slice :: proc(items: []string, allocator := context.allocator) -> []string {
    if len(items) == 0 {
        return nil
    }

    cloned := make([]string, len(items), allocator)
    for item, index in items {
        cloned[index] = strings.clone(item, allocator)
    }

    return cloned
}

@(private = "file")
parse_dependency_operation :: proc(version_string: string) -> (version: Version, operation: Version_Comparison_Operation, success: bool) {
    Operator_Entry :: struct {
        prefix:    string,
        operation: Version_Comparison_Operation,
        length:    int,
    }

    OPERATOR_ENTRIES :: [?]Operator_Entry{{"==", .Equal, 2}, {">=", .Greater_Equal, 2}, {"<=", .Less_Equal, 2}, {">", .Greater, 1}, {"<", .Less, 1}, {"=", .Equal, 1}}

    trimmed_version := strings.trim_space(version_string)
    prefix_length := 0
    operation = .Equal

    for entry in OPERATOR_ENTRIES {
        if strings.has_prefix(trimmed_version, entry.prefix) {
            prefix_length = entry.length
            operation = entry.operation

            break
        }
    }

    version, success = parse_version(trimmed_version[prefix_length:])

    return
}

@(private = "file")
build_module_dependencies :: proc(module_id: string, source: []Module_Dependency_JSON, label: string, allocator := context.allocator) -> (result: []Module_Dependency, all_valid: bool) {
    all_valid = true
    if len(source) == 0 {
        return nil, true
    }

    result = make([]Module_Dependency, len(source), allocator)
    for entry, index in source {
        version, operation, success := parse_dependency_operation(entry.version)
        if !success {
            log.errorf("Failed to parse %s dependency semver for '%s' -> '%s': %s", label, module_id, entry.id, entry.version)
            all_valid = false
        }

        result[index] = Module_Dependency {
            id        = strings.clone(entry.id, allocator),
            version   = strings.clone(entry.version, allocator),
            semantic  = version,
            operation = operation,
        }
    }

    return result, all_valid
}

@(private = "file")
parse_version :: proc(raw_version_string: string) -> (version: Version, success: bool) {
    clean_version_string := strings.trim_space(raw_version_string)
    if len(clean_version_string) > 0 && (clean_version_string[0] == 'v' || clean_version_string[0] == 'V') {
        clean_version_string = strings.trim_space(clean_version_string[1:])
    }

    first_dot_index := strings.index_byte(clean_version_string, '.')
    if first_dot_index == -1 {
        return {}, false
    }

    second_dot_relative := strings.index_byte(clean_version_string[first_dot_index + 1:], '.')
    if second_dot_relative == -1 {
        return {}, false
    }
    second_dot_index := first_dot_index + 1 + second_dot_relative

    major_string := clean_version_string[:first_dot_index]
    minor_string := clean_version_string[first_dot_index + 1:second_dot_index]
    patch_string := clean_version_string[second_dot_index + 1:]

    // Strip optional pre-release ('-') or build metadata ('+') suffix
    if suffix_index := strings.index_any(patch_string, "-+"); suffix_index != -1 {
        patch_string = patch_string[:suffix_index]
    }

    major_value, major_parsed := strconv.parse_int(major_string)
    minor_value, minor_parsed := strconv.parse_int(minor_string)
    patch_value, patch_parsed := strconv.parse_int(patch_string)

    if !major_parsed || !minor_parsed || !patch_parsed || major_value < 0 || minor_value < 0 || patch_value < 0 {
        return {}, false
    }

    version.major = major_value
    version.minor = minor_value
    version.patch = patch_value

    return version, true
}

@(private = "file")
compare_version :: #force_inline proc(first_version: Version, second_version: Version) -> int {
    if first_version.major != second_version.major {
        return first_version.major > second_version.major ? 1 : -1
    }

    if first_version.minor != second_version.minor {
        return first_version.minor > second_version.minor ? 1 : -1
    }

    if first_version.patch != second_version.patch {
        return first_version.patch > second_version.patch ? 1 : -1
    }

    return 0
}

@(private = "file")
is_version_compatible :: #force_inline proc(left_version: Version, right_version: Version, operation: Version_Comparison_Operation) -> bool {
    comparison_result := compare_version(left_version, right_version)

    switch operation {
    case .Equal:
        return comparison_result == 0
    case .Greater:
        return comparison_result > 0
    case .Greater_Equal:
        return comparison_result >= 0
    case .Less:
        return comparison_result < 0
    case .Less_Equal:
        return comparison_result <= 0
    }

    return false
}

@(private = "file")
map_dependency_info :: proc(dependencies: []Module_Dependency, allocator := context.temp_allocator) -> []Module_Dependency_Info {
    if len(dependencies) == 0 {
        return nil
    }

    results := make([]Module_Dependency_Info, len(dependencies), allocator)
    for dependency, index in dependencies {
        results[index] = Module_Dependency_Info {
            id      = dependency.id,
            version = dependency.version,
        }
    }

    return results
}

@(private = "file")
module_to_public_info :: proc(module: ^Module, allocator := context.temp_allocator) -> Module_Info {
    return Module_Info {
        id = module.id,
        display_name = module.display_name,
        author = module.author,
        description = module.description,
        version = module.version,
        tags = module.tags,
        dependencies = map_dependency_info(module.dependencies, allocator),
        soft_dependencies = map_dependency_info(module.soft_dependencies, allocator),
        is_loaded = module.loaded,
        icon = module.icon,
    }
}
