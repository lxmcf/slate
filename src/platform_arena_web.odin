#+build js
package slate

import "core:mem"

// On the web, linear memory belongs to Emscripten's malloc, so the arena is a
// plain dynamic arena on top of context.allocator (never core:mem/virtual,
// whose wasm backend would grow memory behind Emscripten's back).
@(private)
Platform_Arena :: mem.Dynamic_Arena

@(private)
platform_arena_init :: proc(arena: ^Platform_Arena) -> bool {
    mem.dynamic_arena_init(arena, context.allocator, context.allocator)
    return true
}

@(private)
platform_arena_allocator :: proc(arena: ^Platform_Arena) -> mem.Allocator {
    return mem.dynamic_arena_allocator(arena)
}

@(private)
platform_arena_destroy :: proc(arena: ^Platform_Arena) {
    mem.dynamic_arena_destroy(arena)
}
