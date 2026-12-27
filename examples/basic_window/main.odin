package main

import slate "../../src"

APPLICATION_NAME :: "slate"

EXAMPLE_STRING :: "Hello from a simple window!"
EXAMPLE_FONT_SIZE :: 60.0

main :: proc() {
    window_config := slate.DEFAULT_WINDOW_CONFIG
    window_config.title = "Slate Demo | Basic Window"
    window_config.flags |= {.Resizable}

    callbacks := slate.Callbacks {
        init = init,
    }

    slate.run(APPLICATION_NAME, callbacks, window_config)
}

init :: proc() {
    slate.event_on(slate.EVENT_DRAW, proc() {
        font := slate.get_default_font_handle()

        window_width, window_height := slate.get_window_size()
        text_width, text_height := slate.measure_text(font, EXAMPLE_STRING, EXAMPLE_FONT_SIZE)

        position := slate.Vector2{(window_width - text_width) * 0.5, (window_height - text_height) * 0.5}

        slate.draw_text(font, EXAMPLE_STRING, position, EXAMPLE_FONT_SIZE)
    })
}
