#+build !js
package slate

import "core:fmt"
import "core:os"
import "core:path/filepath"
import "log"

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

@(private)
platform_file_exists :: proc(path: string) -> bool {
    return os.exists(path)
}

@(private)
platform_read_entire_file :: proc(path: string, allocator := context.allocator) -> (data: []u8, ok: bool) {
    bytes, read_error := os.read_entire_file(path, allocator)
    return bytes, read_error == nil
}

@(private)
platform_glob :: proc(pattern: string) -> (matches: []string, ok: bool) {
    found, glob_error := filepath.glob(pattern)
    return found, glob_error == nil
}
