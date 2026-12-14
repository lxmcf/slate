#+build js
package slate

import "core:c"
import "core:strings"

// File access on the web goes through Emscripten's libc and virtual file
// system (MEMFS for preloaded content, IDBFS for persistent storage).

@(private = "file")
FILE :: struct {}

@(private = "file", default_calling_convention = "c")
foreign {
    fopen :: proc(path: cstring, mode: cstring) -> ^FILE ---
    fclose :: proc(stream: ^FILE) -> c.int ---
    fread :: proc(ptr: rawptr, size, count: c.size_t, stream: ^FILE) -> c.size_t ---
    fwrite :: proc(ptr: rawptr, size, count: c.size_t, stream: ^FILE) -> c.size_t ---
    fseek :: proc(stream: ^FILE, offset: c.long, origin: c.int) -> c.int ---
    ftell :: proc(stream: ^FILE) -> c.long ---
    mkdir :: proc(path: cstring, mode: c.uint) -> c.int ---
}

@(private = "file")
SEEK_SET :: 0
@(private = "file")
SEEK_END :: 2

@(private)
web_read_entire_file :: proc(path: string, allocator := context.allocator) -> (data: []u8, ok: bool) {
    cpath := strings.clone_to_cstring(path, context.temp_allocator)
    file := fopen(cpath, "rb")
    if file == nil {
        return nil, false
    }
    defer fclose(file)

    fseek(file, 0, SEEK_END)
    size := int(ftell(file))
    fseek(file, 0, SEEK_SET)
    if size < 0 {
        return nil, false
    }

    data = make([]u8, size, allocator)
    if size > 0 && int(fread(raw_data(data), 1, c.size_t(size), file)) != size {
        delete(data, allocator)
        return nil, false
    }
    return data, true
}

@(private)
web_write_entire_file :: proc(path: string, data: []u8) -> bool {
    cpath := strings.clone_to_cstring(path, context.temp_allocator)
    file := fopen(cpath, "wb")
    if file == nil {
        return false
    }
    defer fclose(file)
    if len(data) == 0 {
        return true
    }
    return int(fwrite(raw_data(data), 1, c.size_t(len(data)), file)) == len(data)
}

@(private)
web_file_exists :: proc(path: string) -> bool {
    cpath := strings.clone_to_cstring(path, context.temp_allocator)
    file := fopen(cpath, "rb")
    if file == nil {
        return false
    }
    fclose(file)
    return true
}

@(private)
web_make_directory :: proc(path: string) {
    cpath := strings.clone_to_cstring(path, context.temp_allocator)
    mkdir(cpath, 0o777)
}
