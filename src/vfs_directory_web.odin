#+build js
package slate

import "log"

// Loose directories cannot be scanned on the web; mount a preloaded archive
// with vfs_mount_archive instead.
vfs_mount_directory :: proc(directory_path: string, fallback_namespace: string = "") -> bool {
    log.errorf("vfs_mount_directory('%s') is not supported on the web; use vfs_mount_archive", directory_path)
    return false
}

@(private)
platform_file_exists :: proc(path: string) -> bool {
    return web_file_exists(path)
}

@(private)
platform_read_entire_file :: proc(path: string, allocator := context.allocator) -> (data: []u8, ok: bool) {
    return web_read_entire_file(path, allocator)
}

@(private)
platform_glob :: proc(pattern: string) -> (matches: []string, ok: bool) {
    return nil, false
}
