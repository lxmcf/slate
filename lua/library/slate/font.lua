---@meta
---@diagnostic disable: duplicate-set-field, unused-local

-- =============================================================================
-- Rich Text Layout Handle Metatable
-- =============================================================================

---Handle to a pre-baked rich text layout suitable for repeated drawing without re-parsing markup.
---@class slate.Rich_Text_Layout_Handle : userdata
local Rich_Text_Layout_Handle = {}

---Returns whether this rich text layout handle is currently valid.
---@return boolean is_valid
function Rich_Text_Layout_Handle:is_valid() end

---Draws this pre-baked rich text layout at a screen or world position.
---@param position_x number
---@param position_y number
---@param tint? slate.Colour Default is white.
---@param time? number Time parameter for wave/shake/rainbow animations (default is -1.0 for engine clock).
function Rich_Text_Layout_Handle:draw(position_x, position_y, tint, time) end

---Retrieves the computed bounding dimensions of this rich text layout.
---@return number width, number height
function Rich_Text_Layout_Handle:get_size() end

---Destroys this rich text layout immediately and releases its memory.
function Rich_Text_Layout_Handle:destroy() end

-- =============================================================================
-- Font Handle Metatable
-- =============================================================================

---Handle to a loaded font asset.
---@class slate.Font_Handle : userdata
local Font_Handle = {}

---Returns whether this font handle is loaded and valid.
---@return boolean is_valid
function Font_Handle:is_valid() end

---Draws text using this font with optional wrapping and alignment.
---@param text string | number | boolean
---@param position_x number
---@param position_y number
---@param size? number Font size (default is 30).
---@param tint? slate.Colour Default is white.
---@param spacing? number Character spacing (default is -1.0 for default spacing).
---@param maximum_width? number Maximum line width before word-wrapping (default is 0.0 for disabled).
---@param alignment? slate.Text_Alignment Default is left.
function Font_Handle:draw(text, position_x, position_y, size, tint, spacing, maximum_width, alignment) end

---Resolves a localisation key inside Odin and draws it using this font without allocating a Lua string.
---@param locale_key string
---@param position_x number
---@param position_y number
---@param size? number Font size (default is 30).
---@param tint? slate.Colour Default is white.
---@param spacing? number Character spacing (default is -1.0 for default spacing).
---@param maximum_width? number Maximum line width before word-wrapping (default is 0.0 for disabled).
---@param alignment? slate.Text_Alignment Default is left.
function Font_Handle:draw_locale(locale_key, position_x, position_y, size, tint, spacing, maximum_width, alignment) end

---Draws formatted text directly from an Odin stack buffer without allocating intermediate Lua strings.
---@overload fun(self: slate.Font_Handle, position_x: number, position_y: number, size: number, tint: slate.Colour, spacing: number, maximum_width: number, alignment: integer, format_string: string, ...: any)
---@param position_x number
---@param position_y number
---@param size number Font size.
---@param tint slate.Colour
---@param format_string string Format pattern supporting `%%`, `%s`, `%v`, `%d`, `%i`, `%u`, `%x`, `%X`, `%f`, `%g`, width/zero-padding, and precision.
---@param ... any
function Font_Handle:draw_formatted(position_x, position_y, size, tint, format_string, ...) end

---Resolves a localised format pattern inside Odin and draws formatted text directly from an Odin stack buffer.
---@overload fun(self: slate.Font_Handle, position_x: number, position_y: number, size: number, tint: slate.Colour, spacing: number, maximum_width: number, alignment: integer, locale_key: string, ...: any)
---@param position_x number
---@param position_y number
---@param size number Font size.
---@param tint slate.Colour
---@param locale_key string Localisation key resolving to a format pattern.
---@param ... any
function Font_Handle:draw_formatted_locale(position_x, position_y, size, tint, locale_key, ...) end

---Draws rich formatted text with markup effects, wrapping, and alignment.
---@param text string | number | boolean
---@param position_x number
---@param position_y number
---@param size? number Font size.
---@param tint? slate.Colour Default is white.
---@param spacing? number Character spacing.
---@param maximum_width? number Maximum line width before word-wrapping (default is 0.0).
---@param alignment? slate.Text_Alignment Default is left.
---@param time? number Time parameter for wave/shake animations (default is -1.0 for engine clock).
function Font_Handle:draw_rich(text, position_x, position_y, size, tint, spacing, maximum_width, alignment, time) end

---Resolves a localisation key inside Odin and draws it as rich markup text without allocating a Lua string.
---@param locale_key string
---@param position_x number
---@param position_y number
---@param size? number Font size.
---@param tint? slate.Colour Default is white.
---@param spacing? number Character spacing.
---@param maximum_width? number Maximum line width before word-wrapping (default is 0.0).
---@param alignment? slate.Text_Alignment Default is left.
---@param time? number Time parameter for wave/shake animations (default is -1.0 for engine clock).
function Font_Handle:draw_rich_locale(locale_key, position_x, position_y, size, tint, spacing, maximum_width, alignment,
                                      time)
end

---Draws animated rich markup text formatted directly into an Odin stack buffer without allocating intermediate Lua strings.
---@overload fun(self: slate.Font_Handle, position_x: number, position_y: number, size: number, tint: slate.Colour, time: number, format_string: string, ...: any)
---@param position_x number
---@param position_y number
---@param size number Font size.
---@param tint slate.Colour
---@param format_string string Format pattern supporting `%%`, `%s`, `%v`, `%d`, `%i`, `%u`, `%x`, `%X`, `%f`, `%g`, width/zero-padding, and precision.
---@param ... any
function Font_Handle:draw_rich_formatted(position_x, position_y, size, tint, format_string, ...) end

---Resolves a localised format pattern inside Odin and draws animated rich markup text directly from an Odin stack buffer.
---@overload fun(self: slate.Font_Handle, position_x: number, position_y: number, size: number, tint: slate.Colour, time: number, locale_key: string, ...: any)
---@param position_x number
---@param position_y number
---@param size number Font size.
---@param tint slate.Colour
---@param locale_key string Localisation key resolving to a rich markup format pattern.
---@param ... any
function Font_Handle:draw_rich_locale_formatted(position_x, position_y, size, tint, locale_key, ...) end

---Pre-bakes a rich markup string into a reusable layout handle.
---@param text string | number | boolean
---@param size? number Font size (default is 30).
---@param tint? slate.Colour Default is white.
---@param spacing? number Character spacing (default is -1.0 for default spacing).
---@param maximum_width? number Maximum line width before word-wrapping (default is 0.0).
---@param alignment? slate.Text_Alignment Default is left.
---@return slate.Rich_Text_Layout_Handle? layout_handle
function Font_Handle:layout_rich(text, size, tint, spacing, maximum_width, alignment) end

---Resolves a localisation key inside Odin and pre-bakes it into a reusable rich text layout handle.
---@param locale_key string
---@param size? number Font size (default is 30).
---@param tint? slate.Colour Default is white.
---@param spacing? number Character spacing (default is -1.0 for default spacing).
---@param maximum_width? number Maximum line width before word-wrapping (default is 0.0).
---@param alignment? slate.Text_Alignment Default is left.
---@return slate.Rich_Text_Layout_Handle? layout_handle
function Font_Handle:layout_rich_locale(locale_key, size, tint, spacing, maximum_width, alignment) end

---Measures the dimensions of a text string with optional wrapping.
---@param text string | number | boolean
---@param size? number Font size.
---@param spacing? number Character spacing.
---@param maximum_width? number Maximum box width.
---@return number width, number height
function Font_Handle:measure(text, size, spacing, maximum_width) end

---Measures the dimensions of a localised text string resolved directly inside Odin.
---@param locale_key string
---@param size? number Font size.
---@param spacing? number Character spacing.
---@param maximum_width? number Maximum box width.
---@return number width, number height
function Font_Handle:measure_locale(locale_key, size, spacing, maximum_width) end

---Measures the dimensions of rich formatted text with optional wrapping.
---@param text string | number | boolean
---@param size? number Font size.
---@param spacing? number Character spacing.
---@param maximum_width? number Maximum box width.
---@return number width, number height
function Font_Handle:measure_rich(text, size, spacing, maximum_width) end

---Measures the dimensions of localised rich markup text resolved directly inside Odin.
---@param locale_key string
---@param size? number Font size.
---@param spacing? number Character spacing.
---@param maximum_width? number Maximum box width.
---@return number width, number height
function Font_Handle:measure_rich_locale(locale_key, size, spacing, maximum_width) end

---Retrieves the native base font size.
---@return integer base_size
function Font_Handle:get_base_size() end

---Retrieves the line height for a given font size.
---@param size? number
---@return number line_height
function Font_Handle:get_line_height(size) end

---Retrieves default character spacing.
---@return number spacing
function Font_Handle:get_spacing() end

---Checks whether this font contains a glyph for a given character or codepoint.
---@param character string | integer
---@return boolean has_glyph
function Font_Handle:has_glyph(character) end

---Unregisters this font from the font registry.
---@return boolean removed
function Font_Handle:unregister() end

-- =============================================================================
-- Slate Font Subsystem
-- =============================================================================

---Font loading and text rendering module.
---@class slate.font
slate.font = {}

---Retrieves a font handle by resource identifier (falls back to default font if missing).
---@param resource_identifier string
---@return slate.Font_Handle font_handle
function slate.font.get(resource_identifier) end

---Retrieves the fallback default font handle.
---@return slate.Font_Handle font_handle
function slate.font.get_default() end

---Checks whether a font handle or resource identifier is valid.
---@param font slate.Font_Handle | string
---@return boolean is_valid
function slate.font.is_valid(font) end

---Unregisters a font from the font registry.
---@param font slate.Font_Handle | string
---@return boolean removed
function slate.font.unregister(font) end

---Draws text on screen using the designated or default font with wrapping and alignment.
---@overload fun(text: string | number | boolean, position_x: number, position_y: number, size?: number, tint?: slate.Colour, spacing?: number, maximum_width?: number, alignment?: slate.Text_Alignment)
---@param font slate.Font_Handle | string
---@param text string | number | boolean
---@param position_x number
---@param position_y number
---@param size? number
---@param tint? slate.Colour
---@param spacing? number
---@param maximum_width? number
---@param alignment? slate.Text_Alignment
function slate.font.draw(font, text, position_x, position_y, size, tint, spacing, maximum_width, alignment) end

---Resolves a localisation key inside Odin and draws it using the designated or default font without allocating a Lua string.
---@overload fun(locale_key: string, position_x: number, position_y: number, size?: number, tint?: slate.Colour, spacing?: number, maximum_width?: number, alignment?: slate.Text_Alignment)
---@param font slate.Font_Handle | string
---@param locale_key string
---@param position_x number
---@param position_y number
---@param size? number
---@param tint? slate.Colour
---@param spacing? number
---@param maximum_width? number
---@param alignment? slate.Text_Alignment
function slate.font.draw_locale(font, locale_key, position_x, position_y, size, tint, spacing, maximum_width, alignment) end

---Draws formatted text directly from an Odin stack buffer without allocating intermediate Lua strings.
---@overload fun(position_x: number, position_y: number, size: number, tint: slate.Colour, format_string: string, ...: any)
---@overload fun(position_x: number, position_y: number, size: number, tint: slate.Colour, spacing: number, maximum_width: number, alignment: integer, format_string: string, ...: any)
---@overload fun(font: slate.Font_Handle | string, position_x: number, position_y: number, size: number, tint: slate.Colour, spacing: number, maximum_width: number, alignment: integer, format_string: string, ...: any)
---@param font slate.Font_Handle | string
---@param position_x number
---@param position_y number
---@param size number
---@param tint slate.Colour
---@param format_string string Format pattern supporting `%%`, `%s`, `%v`, `%d`, `%i`, `%u`, `%x`, `%X`, `%f`, `%g`, width/zero-padding, and precision.
---@param ... any
function slate.font.draw_formatted(font, position_x, position_y, size, tint, format_string, ...) end

---Resolves a localised format pattern inside Odin and draws formatted text directly from an Odin stack buffer.
---@overload fun(position_x: number, position_y: number, size: number, tint: slate.Colour, locale_key: string, ...: any)
---@overload fun(position_x: number, position_y: number, size: number, tint: slate.Colour, spacing: number, maximum_width: number, alignment: integer, locale_key: string, ...: any)
---@overload fun(font: slate.Font_Handle | string, position_x: number, position_y: number, size: number, tint: slate.Colour, spacing: number, maximum_width: number, alignment: integer, locale_key: string, ...: any)
---@param font slate.Font_Handle | string
---@param position_x number
---@param position_y number
---@param size number
---@param tint slate.Colour
---@param locale_key string Localisation key resolving to a format pattern.
---@param ... any
function slate.font.draw_formatted_locale(font, position_x, position_y, size, tint, locale_key, ...) end

---Draws animated rich markup text on screen with wrapping and alignment.
---@overload fun(text: string | number | boolean, position_x: number, position_y: number, size?: number, tint?: slate.Colour, spacing?: number, maximum_width?: number, alignment?: slate.Text_Alignment, time?: number)
---@param font slate.Font_Handle | string
---@param text string | number | boolean
---@param position_x number
---@param position_y number
---@param size? number
---@param tint? slate.Colour
---@param spacing? number
---@param maximum_width? number
---@param alignment? slate.Text_Alignment
---@param time? number
function slate.font.draw_rich(font, text, position_x, position_y, size, tint, spacing, maximum_width, alignment, time) end

---Resolves a localisation key inside Odin and draws it as rich markup text without allocating a Lua string.
---@overload fun(locale_key: string, position_x: number, position_y: number, size?: number, tint?: slate.Colour, spacing?: number, maximum_width?: number, alignment?: slate.Text_Alignment, time?: number)
---@param font slate.Font_Handle | string
---@param locale_key string
---@param position_x number
---@param position_y number
---@param size? number
---@param tint? slate.Colour
---@param spacing? number
---@param maximum_width? number
---@param alignment? slate.Text_Alignment
---@param time? number
function slate.font.draw_rich_locale(font, locale_key, position_x, position_y, size, tint, spacing, maximum_width,
                                     alignment, time)
end

---Draws animated rich markup text formatted directly into an Odin stack buffer without allocating intermediate Lua strings.
---@overload fun(position_x: number, position_y: number, size: number, tint: slate.Colour, format_string: string, ...: any)
---@overload fun(position_x: number, position_y: number, size: number, tint: slate.Colour, time: number, format_string: string, ...: any)
---@overload fun(font: slate.Font_Handle | string, position_x: number, position_y: number, size: number, tint: slate.Colour, time: number, format_string: string, ...: any)
---@param font slate.Font_Handle | string
---@param position_x number
---@param position_y number
---@param size number
---@param tint slate.Colour
---@param format_string string Format pattern supporting `%%`, `%s`, `%v`, `%d`, `%i`, `%u`, `%x`, `%X`, `%f`, `%g`, width/zero-padding, and precision.
---@param ... any
function slate.font.draw_rich_formatted(font, position_x, position_y, size, tint, format_string, ...) end

---Resolves a localised format pattern inside Odin and draws animated rich markup text directly from an Odin stack buffer.
---@overload fun(position_x: number, position_y: number, size: number, tint: slate.Colour, locale_key: string, ...: any)
---@overload fun(position_x: number, position_y: number, size: number, tint: slate.Colour, time: number, locale_key: string, ...: any)
---@overload fun(font: slate.Font_Handle | string, position_x: number, position_y: number, size: number, tint: slate.Colour, time: number, locale_key: string, ...: any)
---@param font slate.Font_Handle | string
---@param position_x number
---@param position_y number
---@param size number
---@param tint slate.Colour
---@param locale_key string Localisation key resolving to a rich markup format pattern.
---@param ... any
function slate.font.draw_rich_locale_formatted(font, position_x, position_y, size, tint, locale_key, ...) end

---Pre-bakes a rich markup string into a reusable layout handle.
---@overload fun(text: string | number | boolean, size?: number, tint?: slate.Colour, spacing?: number, maximum_width?: number, alignment?: slate.Text_Alignment): slate.Rich_Text_Layout_Handle?
---@param font slate.Font_Handle | string
---@param text string | number | boolean
---@param size? number
---@param tint? slate.Colour
---@param spacing? number
---@param maximum_width? number
---@param alignment? slate.Text_Alignment
---@return slate.Rich_Text_Layout_Handle? layout_handle
function slate.font.layout_rich(font, text, size, tint, spacing, maximum_width, alignment) end

---Resolves a localisation key inside Odin and pre-bakes it into a reusable rich text layout handle.
---@overload fun(locale_key: string, size?: number, tint?: slate.Colour, spacing?: number, maximum_width?: number, alignment?: slate.Text_Alignment): slate.Rich_Text_Layout_Handle?
---@param font slate.Font_Handle | string
---@param locale_key string
---@param size? number
---@param tint? slate.Colour
---@param spacing? number
---@param maximum_width? number
---@param alignment? slate.Text_Alignment
---@return slate.Rich_Text_Layout_Handle? layout_handle
function slate.font.layout_rich_locale(font, locale_key, size, tint, spacing, maximum_width, alignment) end

---Calculates bounding width and height for text with optional wrapping width.
---@overload fun(text: string | number | boolean, size?: number, spacing?: number, maximum_width?: number): number, number
---@param font slate.Font_Handle | string
---@param text string | number | boolean
---@param size? number
---@param spacing? number
---@param maximum_width? number
---@return number width, number height
function slate.font.measure(font, text, size, spacing, maximum_width) end

---Calculates bounding width and height for a localised string resolved directly inside Odin.
---@overload fun(locale_key: string, size?: number, spacing?: number, maximum_width?: number): number, number
---@param font slate.Font_Handle | string
---@param locale_key string
---@param size? number
---@param spacing? number
---@param maximum_width? number
---@return number width, number height
function slate.font.measure_locale(font, locale_key, size, spacing, maximum_width) end

---Calculates bounding width and height for rich markup text with optional wrapping width.
---@overload fun(text: string | number | boolean, size?: number, spacing?: number, maximum_width?: number): number, number
---@param font slate.Font_Handle | string
---@param text string | number | boolean
---@param size? number
---@param spacing? number
---@param maximum_width? number
---@return number width, number height
function slate.font.measure_rich(font, text, size, spacing, maximum_width) end

---Calculates bounding width and height for localised rich markup text resolved directly inside Odin.
---@overload fun(locale_key: string, size?: number, spacing?: number, maximum_width?: number): number, number
---@param font slate.Font_Handle | string
---@param locale_key string
---@param size? number
---@param spacing? number
---@param maximum_width? number
---@return number width, number height
function slate.font.measure_rich_locale(font, locale_key, size, spacing, maximum_width) end

---Retrieves the native base font size.
---@param font? slate.Font_Handle | string
---@return integer base_size
function slate.font.get_base_size(font) end

---Retrieves the line height for a font size.
---@overload fun(size?: number): number
---@param font? slate.Font_Handle | string
---@param size? number
---@return number line_height
function slate.font.get_line_height(font, size) end

---Retrieves default glyph spacing for a font.
---@param font? slate.Font_Handle | string
---@return number spacing
function slate.font.get_spacing(font) end

---Checks whether a font contains a glyph for a given character or codepoint.
---@overload fun(character: string | integer): boolean
---@param font slate.Font_Handle | string
---@param character string | integer
---@return boolean has_glyph
function slate.font.has_glyph(font, character) end

return slate.font
