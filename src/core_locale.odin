package slate

import "core:fmt"
import "core:mem"
import vmem "core:mem/virtual"
import "core:strings"
import "log"

// =============================================================================
// Constants & Configuration
// =============================================================================

DEFAULT_LOCALE :: #config(DEFAULT_LOCALE, "en")

// =============================================================================
// Types
// =============================================================================

Locale_Argument :: struct {
    key:   string,
    value: any,
}

@(private = "file")
Locale_Data :: struct {
    code:    string,
    strings: map[Resource_Hash]string,
}

// =============================================================================
// State
// =============================================================================

@(private = "file")
_locale_manager: struct {
    is_initialised:    bool,
    active_locale:     string,
    fallback_locale:   string,
    cached_active:     ^Locale_Data,
    cached_base:       ^Locale_Data,
    cached_fallback:   ^Locale_Data,
    locales:           map[string]^Locale_Data,
    available_locales: [dynamic]string,
    arena:             vmem.Arena,
    arena_allocator:   mem.Allocator,
    system_allocator:  mem.Allocator,
    generation:        u64,
}

// =============================================================================
// Lifecycle & Subsystem Descriptor
// =============================================================================

@(private)
LOCALE_SUBSYSTEM :: Subsystem {
    label      = "Locale",
    init       = locale_subsystem_init,
    register   = locale_subsystem_register,
    fixed_step = nil,
    step       = nil,
    shutdown   = locale_subsystem_shutdown,
}

@(private = "file")
locale_subsystem_init :: proc() -> bool {
    return locale_init()
}

@(private = "file")
locale_subsystem_register :: proc() {
    register_asset_loader("locales", DEFAULT_INI_PIPELINE_FORMAT, locale_loader, "Locales")
}

@(private = "file")
locale_subsystem_shutdown :: proc() {
    locale_shutdown()
}

@(private)
locale_init :: proc(default_locale := DEFAULT_LOCALE, allocator := context.allocator) -> bool {
    if _locale_manager.is_initialised {
        return true
    }

    _locale_manager.system_allocator = allocator

    if allocation_error := vmem.arena_init_growing(&_locale_manager.arena); allocation_error != .None {
        log.errorf("Failed to initialise localisation memory arena: %v", allocation_error)
        return false
    }
    _locale_manager.arena_allocator = vmem.arena_allocator(&_locale_manager.arena)

    _locale_manager.locales = make(map[string]^Locale_Data, 16, allocator)
    _locale_manager.available_locales = make([dynamic]string, allocator)

    _locale_manager.active_locale = strings.clone(default_locale, allocator)
    _locale_manager.fallback_locale = strings.clone(default_locale, allocator)
    _locale_manager.generation = 1

    _locale_manager.is_initialised = true
    locale_update_cached_locales()

    return true
}

@(private)
locale_shutdown :: proc() {
    if !_locale_manager.is_initialised {
        return
    }

    _locale_manager.cached_active = nil
    _locale_manager.cached_base = nil
    _locale_manager.cached_fallback = nil

    for _, locale_data in _locale_manager.locales {
        delete(locale_data.strings)
        free(locale_data, _locale_manager.system_allocator)
    }
    delete(_locale_manager.locales)

    for locale_code in _locale_manager.available_locales {
        delete(locale_code, _locale_manager.system_allocator)
    }
    delete(_locale_manager.available_locales)

    delete(_locale_manager.active_locale, _locale_manager.system_allocator)
    delete(_locale_manager.fallback_locale, _locale_manager.system_allocator)

    vmem.arena_destroy(&_locale_manager.arena)
    _locale_manager.generation = 0
    _locale_manager.is_initialised = false
}

@(private)
locale_get_generation :: #force_inline proc() -> u64 {
    return _locale_manager.generation
}

// =============================================================================
// Locale Configuration & Queries
// =============================================================================

set_locale :: proc(locale_code: string) -> bool {
    clean_code := strings.trim_space(locale_code)
    if len(clean_code) == 0 {
        return false
    }

    matched_code := clean_code
    for available_code in _locale_manager.available_locales {
        if strings.equal_fold(available_code, clean_code) {
            matched_code = available_code
            break
        }
    }

    if matched_code == _locale_manager.active_locale {
        return true
    }

    delete(_locale_manager.active_locale, _locale_manager.system_allocator)
    _locale_manager.active_locale = strings.clone(matched_code, _locale_manager.system_allocator)
    _locale_manager.generation += 1

    locale_update_cached_locales()
    log.infof("Active locale changed to '%s'", _locale_manager.active_locale)

    event_emit(EVENT_LOCALE_CHANGED, _locale_manager.active_locale)

    return true
}

get_locale :: #force_inline proc() -> string {
    return _locale_manager.active_locale
}

set_default_locale :: proc(locale_code: string) {
    clean_code := strings.trim_space(locale_code)
    if len(clean_code) == 0 {
        return
    }

    if clean_code == _locale_manager.fallback_locale {
        return
    }

    delete(_locale_manager.fallback_locale, _locale_manager.system_allocator)
    _locale_manager.fallback_locale = strings.clone(clean_code, _locale_manager.system_allocator)
    _locale_manager.generation += 1

    locale_update_cached_locales()
}

get_default_locale :: #force_inline proc() -> string {
    return _locale_manager.fallback_locale
}

get_available_locales :: proc(allocator := context.temp_allocator) -> []string {
    result_list := make([]string, len(_locale_manager.available_locales), allocator)
    copy(result_list, _locale_manager.available_locales[:])

    return result_list
}

locale_is_available :: proc(locale_code: string) -> bool {
    clean_code := strings.trim_space(locale_code)

    for available_code in _locale_manager.available_locales {
        if strings.equal_fold(available_code, clean_code) {
            return true
        }
    }

    return false
}

// =============================================================================
// Fallback Resolution Logic
// =============================================================================

locale_resolve_by_hash :: #force_inline proc(hash: Resource_Hash) -> (string, bool) #optional_ok {
    if !_locale_manager.is_initialised {
        return "", false
    }

    if _locale_manager.cached_active != nil {
        if value, found := _locale_manager.cached_active.strings[hash]; found {
            return value, true
        }
    }

    if _locale_manager.cached_base != nil && _locale_manager.cached_base != _locale_manager.cached_active {
        if value, found := _locale_manager.cached_base.strings[hash]; found {
            return value, true
        }
    }

    if _locale_manager.cached_fallback != nil && _locale_manager.cached_fallback != _locale_manager.cached_base && _locale_manager.cached_fallback != _locale_manager.cached_active {
        if value, found := _locale_manager.cached_fallback.strings[hash]; found {
            return value, true
        }
    }

    return "", false
}

locale_resolve_by_resource_id :: #force_inline proc(resource_id: string) -> (value: string, found: bool) #optional_ok {
    return locale_resolve_by_hash(resource_hash(resource_id))
}

locale_resolve_by_namespace_and_name :: #force_inline proc(namespace, name: string) -> (value: string, found: bool) #optional_ok {
    return locale_resolve_by_hash(resource_hash(namespace, name))
}

locale_resolve :: proc {
    locale_resolve_by_hash,
    locale_resolve_by_resource_id,
    locale_resolve_by_namespace_and_name,
}

lr :: locale_resolve

// =============================================================================
// Existence Queries
// =============================================================================

locale_exists_by_hash :: #force_inline proc(hash: Resource_Hash) -> bool {
    _, found := locale_resolve_by_hash(hash)

    return found
}

locale_exists_by_resource_id :: #force_inline proc(resource_id: string) -> bool {
    _, found := locale_resolve_by_resource_id(resource_id)

    return found
}

locale_exists_by_namespace_and_name :: #force_inline proc(namespace, name: string) -> bool {
    _, found := locale_resolve_by_namespace_and_name(namespace, name)

    return found
}

locale_exists :: proc {
    locale_exists_by_hash,
    locale_exists_by_resource_id,
    locale_exists_by_namespace_and_name,
}

// =============================================================================
// Locale Text Retrieval API
// =============================================================================

locale_get_by_resource_id :: #force_inline proc(resource_id: string) -> string {
    if value, found := locale_resolve_by_resource_id(resource_id); found {
        return value
    }

    return resource_id
}

locale_get_by_hash :: proc(hash: Resource_Hash) -> string {
    if value, found := locale_resolve_by_hash(hash); found {
        return value
    }

    if identifier, identifier_found := get_resource_id(hash); identifier_found {
        return identifier
    }

    return fmt.tprintf("0x%16X", u64(hash))
}

locale_get_by_namespace_and_name :: #force_inline proc(namespace, name: string) -> string {
    if value, found := locale_resolve_by_namespace_and_name(namespace, name); found {
        return value
    }

    return fmt.tprintf("%s:%s", namespace, name)
}

locale_get :: proc {
    locale_get_by_resource_id,
    locale_get_by_hash,
    locale_get_by_namespace_and_name,
}

// =============================================================================
// Formatted Retrieval APIs
// =============================================================================

locale_format_by_resource_id :: proc(resource_id: string, arguments: ..any) -> string {
    template := locale_get_by_resource_id(resource_id)

    return fmt.tprintf(template, ..arguments)
}

locale_format_by_hash :: proc(hash: Resource_Hash, arguments: ..any) -> string {
    template := locale_get_by_hash(hash)

    return fmt.tprintf(template, ..arguments)
}

locale_format :: proc {
    locale_format_by_resource_id,
    locale_format_by_hash,
}

lf :: locale_format

locale_tokens_by_resource_id :: proc(resource_id: string, arguments: []Locale_Argument, allocator := context.temp_allocator) -> string {
    template := locale_get_by_resource_id(resource_id)

    return format_tokens(template, arguments, allocator)
}

locale_tokens_by_hash :: proc(hash: Resource_Hash, arguments: []Locale_Argument, allocator := context.temp_allocator) -> string {
    template := locale_get_by_hash(hash)

    return format_tokens(template, arguments, allocator)
}

locale_tokens :: proc {
    locale_tokens_by_resource_id,
    locale_tokens_by_hash,
}

lt :: locale_tokens

// =============================================================================
// Pipeline Asset Loader
// =============================================================================

@(private = "file")
locale_loader :: proc(files: []VFS_File) {
    section_buffer: [256]u8
    scratch_buffer: [512]u8
    loaded_any := false

    for file in files {
        raw_bytes, read_success := vfs_read_bytes(file, context.temp_allocator)
        if !read_success {
            log.errorf("Failed to read file '%s'", vfs_file_identifier(file))
            continue
        }

        file_name := vfs_file_name(file)
        file_namespace := vfs_file_namespace(file)

        locale_code := file_name
        subfolder_prefix := ""

        if slash_index := strings.index_byte(file_name, '/'); slash_index != -1 {
            locale_code = file_name[:slash_index]
            subfolder_prefix = file_name[slash_index + 1:]
        }

        locale_data := get_or_create_locale(locale_code)

        current_section := ""
        if len(subfolder_prefix) > 0 {
            current_section = buffer_write_string(&section_buffer, subfolder_prefix)
        }

        file_content := string(raw_bytes)
        iterator := file_content

        for raw_line in strings.split_lines_iterator(&iterator) {
            line := strings.trim_space(raw_line)

            if len(line) == 0 || line[0] == ';' || line[0] == '#' {
                continue
            }

            if line[0] == '[' && strings.ends_with(line, "]") {
                section := strings.trim_space(line[1:len(line) - 1])
                section = strings.trim(section, "/")

                if len(subfolder_prefix) > 0 && len(section) > 0 {
                    current_section = buffer_format_string(&section_buffer, "%s/%s", subfolder_prefix, section)
                } else if len(section) > 0 {
                    current_section = buffer_write_string(&section_buffer, section)
                } else {
                    current_section = buffer_write_string(&section_buffer, subfolder_prefix)
                }

                continue
            }

            equals_index := strings.index_byte(line, '=')
            if equals_index == -1 {
                equals_index = strings.index_byte(line, ':')
            }

            if equals_index == -1 {
                continue
            }

            raw_key := strings.trim_space(line[:equals_index])
            raw_value := strings.trim_space(line[equals_index + 1:])
            if len(raw_key) == 0 {
                continue
            }

            unescaped_value := unescape_ini_string(raw_value, context.temp_allocator)

            target_namespace := file_namespace
            section_path := current_section

            if section_colon_index := strings.index_byte(current_section, ':'); section_colon_index > 0 {
                target_namespace = current_section[:section_colon_index]
                section_path = strings.trim_left(current_section[section_colon_index + 1:], "/")
            }

            key_path := raw_key
            if key_colon_index := strings.index_byte(raw_key, ':'); key_colon_index > 0 {
                target_namespace = raw_key[:key_colon_index]
                key_path = strings.trim_left(raw_key[key_colon_index + 1:], "/")
            }

            if len(key_path) == 0 {
                continue
            }

            resource_id: string
            if len(section_path) > 0 {
                resource_id = buffer_format_string(&scratch_buffer, "%s:%s/%s", target_namespace, section_path, key_path)
            } else {
                resource_id = buffer_format_string(&scratch_buffer, "%s:%s", target_namespace, key_path)
            }

            hash := register_resource_id(resource_id)
            locale_data.strings[hash] = strings.clone(unescaped_value, _locale_manager.arena_allocator)
            loaded_any = true
        }
    }

    if loaded_any {
        _locale_manager.generation += 1
    }
}

// =============================================================================
// Private Implementation Helpers
// =============================================================================

@(private = "file")
get_or_create_locale :: proc(locale_code: string) -> ^Locale_Data {
    for registered_code, existing_data in _locale_manager.locales {
        if strings.equal_fold(registered_code, locale_code) {
            return existing_data
        }
    }

    new_data := new(Locale_Data, _locale_manager.system_allocator)
    new_data.code = strings.clone(locale_code, _locale_manager.arena_allocator)
    new_data.strings = make(map[Resource_Hash]string, 64, _locale_manager.system_allocator)

    persisted_code := strings.clone(locale_code, _locale_manager.system_allocator)
    _locale_manager.locales[persisted_code] = new_data

    append(&_locale_manager.available_locales, persisted_code)

    locale_update_cached_locales()

    return new_data
}

@(private = "file")
find_locale_data :: proc(locale_code: string) -> ^Locale_Data {
    clean_code := strings.trim_space(locale_code)
    if len(clean_code) == 0 {
        return nil
    }

    for registered_code, existing_data in _locale_manager.locales {
        if strings.equal_fold(registered_code, clean_code) {
            return existing_data
        }
    }

    return nil
}

@(private = "file")
locale_update_cached_locales :: proc() {
    _locale_manager.cached_active = find_locale_data(_locale_manager.active_locale)

    _locale_manager.cached_base = nil
    if hyphen_index := strings.index_byte(_locale_manager.active_locale, '-'); hyphen_index != -1 {
        base_code := _locale_manager.active_locale[:hyphen_index]
        _locale_manager.cached_base = find_locale_data(base_code)
    }

    _locale_manager.cached_fallback = nil
    if !strings.equal_fold(_locale_manager.fallback_locale, _locale_manager.active_locale) {
        _locale_manager.cached_fallback = find_locale_data(_locale_manager.fallback_locale)
    }
}

@(private = "file")
unescape_ini_string :: proc(raw_string: string, allocator := context.temp_allocator) -> string {
    trimmed := strings.trim_space(raw_string)

    if len(trimmed) >= 2 {
        if (trimmed[0] == '"' && trimmed[len(trimmed) - 1] == '"') || (trimmed[0] == '\'' && trimmed[len(trimmed) - 1] == '\'') {
            trimmed = trimmed[1:len(trimmed) - 1]
        }
    }

    if !strings.contains_any(trimmed, "\\") {
        return trimmed
    }

    builder := strings.builder_make_none(allocator)
    strings.builder_grow(&builder, len(trimmed))

    character_index := 0
    total_characters := len(trimmed)

    for character_index < total_characters {
        if trimmed[character_index] == '\\' && character_index + 1 < total_characters {
            switch trimmed[character_index + 1] {
            case 'n':
                strings.write_byte(&builder, '\n')
                character_index += 2

            case 'r':
                strings.write_byte(&builder, '\r')
                character_index += 2

            case 't':
                strings.write_byte(&builder, '\t')
                character_index += 2

            case '\\':
                strings.write_byte(&builder, '\\')
                character_index += 2

            case '"':
                strings.write_byte(&builder, '"')
                character_index += 2

            case '\'':
                strings.write_byte(&builder, '\'')
                character_index += 2

            case:
                strings.write_byte(&builder, trimmed[character_index])
                character_index += 1
            }
        } else {
            strings.write_byte(&builder, trimmed[character_index])
            character_index += 1
        }
    }

    return strings.to_string(builder)
}

@(private = "file")
format_tokens :: proc(template: string, arguments: []Locale_Argument, allocator := context.temp_allocator) -> string {
    if len(arguments) == 0 || len(template) == 0 {
        return template
    }

    builder := strings.builder_make_none(allocator)
    strings.builder_grow(&builder, len(template) + 64)
    iterator := template

    for len(iterator) > 0 {
        open_bracket_index := strings.index_byte(iterator, '{')
        if open_bracket_index == -1 {
            strings.write_string(&builder, iterator)
            break
        }

        strings.write_string(&builder, iterator[:open_bracket_index])
        iterator = iterator[open_bracket_index:]

        close_bracket_index := strings.index_byte(iterator, '}')
        if close_bracket_index == -1 {
            strings.write_string(&builder, iterator)
            break
        }

        token := iterator[1:close_bracket_index]
        argument_found := false

        for argument in arguments {
            if argument.key == token {
                fmt.sbprint(&builder, argument.value)
                argument_found = true

                break
            }
        }

        if !argument_found {
            strings.write_string(&builder, iterator[:close_bracket_index + 1])
        }

        iterator = iterator[close_bracket_index + 1:]
    }

    return strings.to_string(builder)
}
