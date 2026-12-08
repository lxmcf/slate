package slate

import "core:hash/xxhash"
import "core:mem"
import "core:strings"
import "log"

// =============================================================================
// Types
// =============================================================================

Resource_Hash :: distinct u64

// =============================================================================
// State
// =============================================================================

@(private = "file")
_resource_id_manager: struct {
    is_initialised:        bool,
    resource_ids:          map[Resource_Hash]string,
    resource_id_arena:     Platform_Arena,
    resource_id_allocator: mem.Allocator,
}

// =============================================================================
// Lifecycle
// =============================================================================

@(private)
resource_id_init :: proc() {
    if _resource_id_manager.is_initialised {
        return
    }

    if !platform_arena_init(&_resource_id_manager.resource_id_arena) {
        log.error("Resource ID: Failed to initialise arena")
    }

    _resource_id_manager.resource_id_allocator = platform_arena_allocator(&_resource_id_manager.resource_id_arena)
    _resource_id_manager.resource_ids = make(map[Resource_Hash]string)
    _resource_id_manager.is_initialised = true
}

@(private)
resource_id_shutdown :: proc() {
    if !_resource_id_manager.is_initialised {
        return
    }

    delete(_resource_id_manager.resource_ids)
    platform_arena_destroy(&_resource_id_manager.resource_id_arena)
    _resource_id_manager.is_initialised = false
}

// =============================================================================
// Resource Hashing
// =============================================================================

resource_hash_from_resource_id :: proc(resource_identifier: string) -> Resource_Hash {
    total_length := len(resource_identifier)
    if total_length == 0 {
        return Resource_Hash(0)
    }

    stack_buffer: [512]u8
    buffer := total_length <= len(stack_buffer) ? stack_buffer[:total_length] : make([]u8, total_length, context.temp_allocator)
    ascii_to_lower_bytes(buffer, resource_identifier)

    return Resource_Hash(xxhash.XXH3_64(buffer))
}

resource_hash_from_namespace_and_name :: proc(namespace, name: string) -> Resource_Hash {
    if len(namespace) == 0 {
        return resource_hash_from_resource_id(name)
    }

    total_length := len(namespace) + 1 + len(name)
    stack_buffer: [512]u8
    buffer := total_length <= len(stack_buffer) ? stack_buffer[:total_length] : make([]u8, total_length, context.temp_allocator)

    ascii_to_lower_bytes(buffer[:len(namespace)], namespace)
    buffer[len(namespace)] = ':'
    ascii_to_lower_bytes(buffer[len(namespace) + 1:], name)

    return Resource_Hash(xxhash.XXH3_64(buffer))
}

resource_hash :: proc {
    resource_hash_from_resource_id,
    resource_hash_from_namespace_and_name,
}

// =============================================================================
// Registration & Retrieval
// =============================================================================

register_resource_id_with_hash :: proc(resource_identifier: string, hash: Resource_Hash) -> Resource_Hash {
    if !(hash in _resource_id_manager.resource_ids) {
        _resource_id_manager.resource_ids[hash] = strings.clone(resource_identifier, _resource_id_manager.resource_id_allocator)
    }

    return hash
}

register_resource_id_without_hash :: proc(resource_identifier: string) -> Resource_Hash {
    return register_resource_id_with_hash(resource_identifier, resource_hash(resource_identifier))
}

register_resource_id_from_parts :: proc(namespace, name: string) -> Resource_Hash {
    if len(namespace) == 0 {
        return register_resource_id_without_hash(name)
    }

    total_length := len(namespace) + 1 + len(name)
    stack_buffer: [512]byte
    buffer := total_length <= len(stack_buffer) ? stack_buffer[:total_length] : make([]byte, total_length, context.temp_allocator)

    copy(buffer, namespace)
    buffer[len(namespace)] = ':'
    copy(buffer[len(namespace) + 1:], name)

    resource_identifier := string(buffer)
    hash := resource_hash(namespace, name)

    return register_resource_id_with_hash(resource_identifier, hash)
}

register_resource_id :: proc {
    register_resource_id_with_hash,
    register_resource_id_without_hash,
    register_resource_id_from_parts,
}

get_resource_id :: #force_inline proc(hash: Resource_Hash) -> (string, bool) #optional_ok {
    value, exists := _resource_id_manager.resource_ids[hash]

    return value, exists
}
