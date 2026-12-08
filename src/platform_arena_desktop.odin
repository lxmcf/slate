#+build !js
package slate

import "core:mem"
import vmem "core:mem/virtual"

// Growing arena used by core systems. Virtual-memory backed on desktop.
@(private)
Platform_Arena :: vmem.Arena

@(private)
platform_arena_init :: proc(arena: ^Platform_Arena) -> bool {
    return vmem.arena_init_growing(arena) == .None
}

@(private)
platform_arena_allocator :: proc(arena: ^Platform_Arena) -> mem.Allocator {
    return vmem.arena_allocator(arena)
}

@(private)
platform_arena_destroy :: proc(arena: ^Platform_Arena) {
    vmem.arena_destroy(arena)
}
