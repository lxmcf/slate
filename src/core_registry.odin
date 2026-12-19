package slate

// =============================================================================
// Types
// =============================================================================

Slot :: struct($T: typeid) {
    hash:       Resource_Hash,
    generation: u32,
    occupied:   bool,
    value:      T,
}

Registry :: struct($T: typeid) {
    slots:         [dynamic]Slot(T),
    free_indices:  [dynamic]u32,
    hash_to_index: map[Resource_Hash]u32,
    destroy_entry: proc(entry: ^T),
}

Handle :: struct($T: typeid) {
    index:      u32,
    generation: u32,
}

// =============================================================================
// Lifecycle
// =============================================================================

registry_init :: proc(registry: ^Registry($T), destroy_entry: proc(entry: ^T) = nil) {
    registry.slots = make([dynamic]Slot(T))
    registry.free_indices = make([dynamic]u32)
    registry.hash_to_index = make(map[Resource_Hash]u32)
    registry.destroy_entry = destroy_entry
}

registry_destroy :: proc(registry: ^Registry($T)) {
    if registry == nil {
        return
    }

    destroy_occupied_slots(registry)

    delete(registry.slots)
    delete(registry.free_indices)
    delete(registry.hash_to_index)

    registry.slots = nil
    registry.free_indices = nil
    registry.hash_to_index = nil
}

registry_clear :: proc(registry: ^Registry($T)) {
    if registry == nil {
        return
    }

    destroy_occupied_slots(registry)

    clear(&registry.free_indices)
    clear(&registry.hash_to_index)

    for &slot, index in registry.slots {
        slot.occupied = false
        bump_slot_generation(&slot)
        append(&registry.free_indices, u32(index))
    }
}

registry_len :: #force_inline proc(registry: ^Registry($T)) -> int {
    return len(registry.slots) - len(registry.free_indices)
}

// =============================================================================
// Registration
// =============================================================================

registry_register_by_hash :: proc(registry: ^Registry($T), hash: Resource_Hash, value: T) -> Handle(T) {
    if index, exists := registry.hash_to_index[hash]; exists {
        slot := &registry.slots[index]

        if registry.destroy_entry != nil {
            registry.destroy_entry(&slot.value)
        }

        generation := bump_slot_generation(slot)
        slot.value = value

        return Handle(T){index = index, generation = generation}
    }

    index: u32
    generation: u32 = 1

    if len(registry.free_indices) > 0 {
        index = pop(&registry.free_indices)

        slot := &registry.slots[index]
        generation = slot.generation

        slot.occupied = true
        slot.hash = hash
        slot.value = value
    } else {
        index = u32(len(registry.slots))
        append(&registry.slots, Slot(T){hash = hash, generation = 1, occupied = true, value = value})
    }

    registry.hash_to_index[hash] = index

    return Handle(T){index = index, generation = generation}
}

registry_register_by_namespace_and_name :: proc(registry: ^Registry($T), namespace, name: string, value: T) -> Handle(T) {
    hash := register_resource_id(namespace, name)
    return registry_register_by_hash(registry, hash, value)
}

registry_register_by_resource_id :: proc(registry: ^Registry($T), resource_id: string, value: T) -> Handle(T) {
    hash := register_resource_id(resource_id)
    return registry_register_by_hash(registry, hash, value)
}

registry_register :: proc {
    registry_register_by_hash,
    registry_register_by_namespace_and_name,
    registry_register_by_resource_id,
}

registry_register_anonymous :: proc(registry: ^Registry($T), value: T) -> Handle(T) {
    index: u32
    generation: u32 = 1

    if len(registry.free_indices) > 0 {
        index = pop(&registry.free_indices)

        slot := &registry.slots[index]
        generation = slot.generation

        slot.occupied = true
        slot.hash = 0
        slot.value = value
    } else {
        index = u32(len(registry.slots))
        append(&registry.slots, Slot(T){hash = 0, generation = 1, occupied = true, value = value})
    }

    return Handle(T){index = index, generation = generation}
}

// =============================================================================
// Retrieval
// =============================================================================

registry_get_by_handle :: #force_inline proc(registry: ^Registry($T), handle: Handle(T)) -> (^T, bool) #optional_ok {
    if registry == nil || handle.generation == 0 || int(handle.index) >= len(registry.slots) {
        return nil, false
    }

    slot := &registry.slots[handle.index]
    if !slot.occupied || slot.generation != handle.generation {
        return nil, false
    }

    return &slot.value, true
}

registry_get_by_hash :: #force_inline proc(registry: ^Registry($T), hash: Resource_Hash) -> (^T, bool) #optional_ok {
    if registry == nil {
        return nil, false
    }

    index, exists := registry.hash_to_index[hash]
    if !exists {
        return nil, false
    }

    slot := &registry.slots[index]
    if !slot.occupied {
        return nil, false
    }

    return &slot.value, true
}

registry_get_by_resource_id :: #force_inline proc(registry: ^Registry($T), resource_id: string) -> (^T, bool) #optional_ok {
    return registry_get_by_hash(registry, resource_hash(resource_id))
}

registry_get :: proc {
    registry_get_by_handle,
    registry_get_by_hash,
    registry_get_by_resource_id,
}

registry_get_hash_by_handle :: #force_inline proc(registry: ^Registry($T), handle: Handle(T)) -> (Resource_Hash, bool) #optional_ok {
    if registry == nil || handle.generation == 0 || int(handle.index) >= len(registry.slots) {
        return 0, false
    }

    slot := &registry.slots[handle.index]
    if !slot.occupied || slot.generation != handle.generation {
        return 0, false
    }

    return slot.hash, true
}

registry_get_handle_by_hash :: #force_inline proc(registry: ^Registry($T), hash: Resource_Hash) -> (Handle(T), bool) #optional_ok {
    if registry == nil {
        return {}, false
    }

    index, exists := registry.hash_to_index[hash]
    if !exists {
        return {}, false
    }

    slot := &registry.slots[index]
    if !slot.occupied {
        return {}, false
    }

    return Handle(T){index = index, generation = slot.generation}, true
}

registry_get_handle_by_resource_id :: #force_inline proc(registry: ^Registry($T), resource_id: string) -> (Handle(T), bool) #optional_ok {
    return registry_get_handle_by_hash(registry, resource_hash(resource_id))
}

registry_get_handle :: proc {
    registry_get_handle_by_hash,
    registry_get_handle_by_resource_id,
}

// =============================================================================
// Removal
// =============================================================================

registry_remove_by_handle :: proc(registry: ^Registry($T), handle: Handle(T)) -> bool {
    if registry == nil || handle.generation == 0 || int(handle.index) >= len(registry.slots) {
        return false
    }

    slot := &registry.slots[handle.index]
    if !slot.occupied || slot.generation != handle.generation {
        return false
    }

    if registry.destroy_entry != nil {
        registry.destroy_entry(&slot.value)
    }

    slot.occupied = false
    bump_slot_generation(slot)

    if slot.hash != 0 {
        delete_key(&registry.hash_to_index, slot.hash)
    }
    append(&registry.free_indices, handle.index)

    return true
}

registry_remove_by_hash :: proc(registry: ^Registry($T), hash: Resource_Hash) -> bool {
    if registry == nil {
        return false
    }

    index, exists := registry.hash_to_index[hash]
    if !exists {
        return false
    }

    slot := &registry.slots[index]

    return registry_remove_by_handle(registry, Handle(T){index = index, generation = slot.generation})
}

registry_remove :: proc {
    registry_remove_by_handle,
    registry_remove_by_hash,
}

// =============================================================================
// Inspection & Queries
// =============================================================================

registry_list_resource_ids :: proc(registry: ^Registry($T), allocator := context.allocator) -> []string {
    identifiers := make([dynamic]string, 0, registry_len(registry), allocator)

    for &slot in registry.slots {
        if slot.occupied {
            if identifier, exists := get_resource_id(slot.hash); exists {
                append(&identifiers, identifier)
            }
        }
    }

    return identifiers[:]
}

registry_keys :: proc(registry: ^Registry($T), allocator := context.temp_allocator) -> []Resource_Hash {
    keys := make([dynamic]Resource_Hash, 0, registry_len(registry), allocator)

    for &slot in registry.slots {
        if slot.occupied {
            append(&keys, slot.hash)
        }
    }

    return keys[:]
}

handle_is_valid :: #force_inline proc(handle: Handle($T)) -> bool {
    return handle.generation > 0
}

// =============================================================================
// Private Helpers
// =============================================================================

@(private = "file")
bump_slot_generation :: #force_inline proc(slot: ^Slot($T)) -> u32 {
    slot.generation += 1
    if slot.generation == 0 {
        slot.generation = 1
    }

    return slot.generation
}

@(private = "file")
destroy_occupied_slots :: proc(registry: ^Registry($T)) {
    if registry.destroy_entry == nil {
        return
    }

    for &slot in registry.slots {
        if slot.occupied {
            registry.destroy_entry(&slot.value)
        }
    }
}
