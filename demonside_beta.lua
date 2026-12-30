--- @diagnostic disable
--- @name demonside
--- @author sqwat1337
--- @version 1.2.1
--- @description all-in-one visuals & misc

local ffi = require("ffi")
local f = string.format

local script = {
    name    = "demonside",
    user    = utils.user_name(),
    build   = "release",
    discord = "BNChrkdbW4",
}

local nightly_users = {
    ["sqwat1337"] = true,
    ["abobus1339"] = true,
    ["seizex"] = true,
}

if nightly_users[script.user] then
    script.build = "nightly"
end

if script.user == "sqwat1337" then
    script.user = "developer"
end

local function round(x)
    if x >= 0 then
        return math.floor(x + .5)
    end

    return math.ceil(x + .5)
end

local function clamp(x, min, max)
    if x > max then
        return max
    end

    if x < min then
        return min
    end

    return x
end

local screen = render.screen_size()

local pui = {}; do
    local _NAME
    local lua_tab

    local tab_list = {}
    local tab_selector
    local columns = {}

    local function generate_id(...)
        return f("%s_%s", _NAME, table.concat({ ... }, "_"))
    end

    local function get_column(side)
        if not columns[side] then
            columns[side] = lua_tab:section(generate_id("column", side), "Settings", side)
        end
        return columns[side]
    end

    local function index_of(list, value)
        for i, item in ipairs(list) do
            if item == value then return i end
        end
    end

    local function current_tab()
        return tab_selector and tab_list[tab_selector:get() + 1]
    end

    local function rebuild_selector()
        local value = tab_selector and tab_selector:get() or 0
        if tab_selector then tab_selector:remove() end

        tab_selector = columns[0]:list(generate_id("general", "tab_selector"), "Tab selector", tab_list, value)
        tab_selector:order(-1)
    end

    function pui.init(name)
        _NAME = name
        lua_tab = ui.tab(generate_id(name), name:sub(1, 1):upper() .. name:sub(2):lower())
        columns[0] = lua_tab:section(generate_id("general"), "General", 0)
    end

    local c_element = {}; do
        local methods = {}

        function methods:set_callback(fn, force_call)
            local callbacks = rawget(self, "__callbacks") or {}
            callbacks[#callbacks + 1] = fn
            self.__callbacks = callbacks

            self.__raw:on_change(function() fn(self:get()) end)

            if force_call then
                fn(self:get())
            end

            return self
        end

        c_element.methods = methods

        c_element.__index = function(self, key)
            local list = rawget(self, "__methods") or methods
            if list[key] then return list[key] end

            local raw = rawget(self, "__raw")
            local value = raw[key]
            if type(value) ~= "function" then return value end

            return function(_, ...)
                local result = value(raw, ...)
                if result == raw then return self end
                return result
            end
        end

        function c_element.__new(raw, _methods)
            return setmetatable({ __raw = raw, __methods = _methods, __control = true }, c_element)
        end
    end

    local c_choice = setmetatable({}, { __index = c_element.methods }); do
        function c_choice:is_selected(item)
            local index = index_of(self.__items, item)
            if not index then return false end

            if not self.__multi then return self.__raw:get() == index - 1 end
            return bit.band(self.__raw:get(), bit.lshift(1, index - 1)) ~= 0
        end

        function c_choice:get(query)
            if type(query) == "string" then return self:is_selected(query) end

            if type(query) == "table" then
                for _, item in ipairs(query) do
                    if self:is_selected(item) ~= self.__multi then return not self.__multi end
                end
                return self.__multi
            end

            local value = self.__raw:get()
            if not self.__multi then return self.__items[value + 1] end

            local selected = {}
            for i, item in ipairs(self.__items) do
                if bit.band(value, bit.lshift(1, i - 1)) ~= 0 then selected[#selected + 1] = item end
            end
            return selected
        end

        function c_choice:to_raw(value)
            if not self.__multi then return (index_of(self.__items, value) or 1) - 1 end

            local mask = 0
            for _, item in ipairs(value or {}) do
                local index = index_of(self.__items, item)
                if index then mask = bit.bor(mask, bit.lshift(1, index - 1)) end
            end
            return mask
        end

        function c_choice:set(value)
            self.__raw:set(self:to_raw(value))
        end

        function c_choice:required()
            local last = self.__raw:get()

            return self:set_callback(function()
                local value = self.__raw:get()

                if value ~= 0 then
                    last = value
                    return
                end

                self.__raw:set(last ~= 0 and last or 1)
            end)
        end

        function c_choice:update(items)
            local value = self:get()

            self.__raw:remove()
            self.__items = items
            self.__raw = self.__build()
            self.__raw:set(self:to_raw(value))

            for _, fn in ipairs(rawget(self, "__callbacks") or {}) do
                self.__raw:on_change(function() fn(self:get()) end)
            end

            return self
        end

        function c_choice.__new(raw, items, multi)
            local element = c_element.__new(raw, c_choice)
            element.__items = items
            element.__multi = multi
            return element
        end
    end

    local c_section = {}; do
        c_section.__index = c_section

        function c_section:id(name)
            return generate_id(self.__parent.__name, self.__name, name)
        end

        function c_section:attach(raw)
            if self.__visible then
                raw:visible_if(self.__visible)
            end

            return raw
        end

        function c_section:visible_if(fn)
            self.__condition = fn
            return self
        end

        function c_section:is_visible()
            return current_tab() == self.__parent.__name and (not self.__condition or self.__condition())
        end

        function c_section:remove()
            self.__raw:remove()
        end

        function c_section:disabled(flag)
            self.__raw = self.__raw:disabled_group(flag)
            return self
        end

        function c_section:checkbox(name, default, gear_fn)
            local raw = self:attach(self.__raw:checkbox(self:id(name), name, default))
            local element = c_element.__new(raw)
            if not gear_fn then return element end

            if type(gear_fn) ~= "function" then
                element.color = c_element.__new(raw:color_edit(self:id(name .. "_color"), name, gear_fn))
                return element
            end

            local gear = c_section.__new(f("%s_%s", self.__name, name), raw:context_group(self:id(name .. "_gear"), name))
            gear.__parent = self.__parent

            for key, child in pairs(gear_fn(gear, element) or {}) do
                element[key] = child
            end

            return element
        end

        function c_section:slider_int(name, default, min, max, id)
            return c_element.__new(self:attach(self.__raw:slider_int(self:id(id or name), name, default, min, max)))
        end

        function c_section:slider_float(name, default, min, max, id)
            return c_element.__new(self:attach(self.__raw:slider_float(self:id(id or name), name, default, min, max)))
        end

        function c_section:input_string(name, default)
            return c_element.__new(self:attach(self.__raw:input_string(self:id(name), name, default)))
        end

        function c_section:input_int(name, default)
            return c_element.__new(self:attach(self.__raw:input_int(self:id(name), name, default)))
        end

        function c_section:input_float(name, default)
            return c_element.__new(self:attach(self.__raw:input_float(self:id(name), name, default)))
        end

        function c_section:color_edit(name, default)
            return c_element.__new(self:attach(self.__raw:color_edit(self:id(name), name, default)))
        end

        function c_section:hotkey(name, mode)
            return c_element.__new(self:attach(self.__raw:hotkey(self:id(name), name, mode)))
        end

        function c_section:button(name, fn)
            return self:attach(self.__raw:button(self:id(name), name, fn))
        end

        function c_section:label(name, gear_fn)
            local raw = self:attach(self.__raw:label(name))

            local element = c_element.__new(raw)
            element.__control = false -- a label can own settings but has no value
            if not gear_fn then return element end

            if type(gear_fn) ~= "function" then
                element.color = c_element.__new(raw:color_edit(self:id(name .. "_color"), name, gear_fn))
                return element
            end

            local gear = c_section.__new(f("%s_%s", self.__name, name), raw:context_group(self:id(name .. "_gear"), name))
            gear.__parent = self.__parent

            for key, child in pairs(gear_fn(gear, element) or {}) do
                element[key] = child
            end

            return element
        end

        function c_section:separator()
            return self:attach(self.__raw:separator())
        end

        local function choice(self, method, multi, name, items, default, id, ...)
            local element   = c_choice.__new(nil, items, multi)
            local args      = { ... }

            element.__build = function()
                local raw = self.__raw[method](self.__raw, self:id(id or name), name, element.__items,
                    element:to_raw(default),
                    unpack(args))
                return self:attach(raw)
            end

            element.__raw   = element.__build()
            return element
        end

        function c_section:combo(name, items, default, color_default)
            local element = choice(self, "combo", false, name, items, default)

            if color_default then
                element.color = c_element.__new(element.__raw:color_edit(self:id(name .. "_color"), name, color_default))
            end

            return element
        end

        function c_section:multicombo(name, items, default, id)
            return choice(self, "multicombo", true, name, items, default, id)
        end

        function c_section:list(name, items, default, has_expand)
            return choice(self, "list", false, name, items, default, nil, has_expand)
        end

        function c_section:multilist(name, items, default, has_expand)
            return choice(self, "multilist", true, name, items, default, nil, has_expand)
        end

        function c_section.__new(name, raw)
            return setmetatable({
                __name = name,
                __raw = raw
            }, c_section)
        end
    end

    local c_tab = {}; do
        c_tab.__index = c_tab

        function c_tab:section(name, side, label)
            local column     = get_column(side)
            local card       = column:header(generate_id(self.__name, name, "card"), label or name)

            local section    = c_section.__new(name, card)
            section.__parent = self

            card:visible_if(function()
                return section:is_visible()
            end)

            return section
        end

        function c_tab:column(side)
            local section     = c_section.__new(f("column_%s", side), get_column(side))
            section.__parent  = self
            section.__visible = function()
                return section:is_visible()
            end

            return section
        end

        function c_tab.__new(name)
            return setmetatable({ __name = name }, c_tab)
        end
    end

    local c_reference = {}; do
        c_reference.__index = c_reference

        function c_reference:object()
            return ui.find_object(self.__path)
        end

        function c_reference:get()
            local object = self:object()
            return object and object:get()
        end

        function c_reference:set(value)
            local object = self:object()
            if object then
                object:set(value)
            end
        end

        function c_reference:override(value)
            if value == nil then
                if self.__original ~= nil then
                    self:set(self.__original)
                    self.__original = nil
                end
                return
            end

            if self.__original == nil then
                self.__original = self:get()
            end

            self:set(value)
        end

        function c_reference.__new(path)
            return setmetatable({ __path = path }, c_reference)
        end
    end

    function pui.find(...)
        return c_reference.__new({ locales.brand, ... })
    end

    function pui.create(name)
        local tab = c_tab.__new(name)
        tab_list[#tab_list + 1] = name
        rebuild_selector()

        return tab
    end
end

local motion = {}; do
    --- @private
    local abs, floor, ceil = math.abs, math.floor, math.ceil;
    local frametime = render.frame_time;

    local function linear(t, b, c, d)
        return c * t / d + b;
    end

    local function solve(easing_fn, prev, new, clock, duration)
        if not prev then
            color_print "cannot find preview value";
            return
        end

        if not new then
            color_print "cannot find new value";
            return
        end

        if type(new) == "boolean" then new = new and 1 or 0 end
        if type(prev) == "boolean" then prev = prev and 1 or 0 end

        prev = easing_fn(clock, prev, new - prev, duration);

        if type(prev) == "number" then
            if abs(new - prev) < .01 then
                return new;
            end

            local fmod = prev % 1;

            if fmod < .001 then
                return floor(prev);
            end

            if fmod > .999 then
                return ceil(prev);
            end
        end

        return prev;
    end

    --- @public
    function motion.interp(a, b, t, easing_fn)
        easing_fn = easing_fn or linear;

        if type(b) == "boolean" then
            b = b and 1 or 0;
        end

        return solve(easing_fn, a, b, frametime(), t);
    end
end

local easing = {}; do
    function easing.linear(t)
        return t
    end

    function easing.cubic_in(t)
        return t * t * t
    end

    function easing.cubic_out(t)
        return 1 - (1 - t) ^ 3
    end

    function easing.cubic_in_out(t)
        if t < .5 then
            return 4 * t * t * t
        end

        return 1 - (2 - 2 * t) ^ 3 * .5
    end
end

local base64 = {}; do
    local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

    function base64.encode(data)
        return ((data:gsub(".", function(char)
            local bits, byte = "", char:byte()
            for i = 8, 1, -1 do bits = bits .. (byte % 2 ^ i - byte % 2 ^ (i - 1) > 0 and "1" or "0") end
            return bits
        end) .. "0000"):gsub("%d%d%d?%d?%d?%d?", function(bits)
            if #bits < 6 then return "" end
            local index = 0
            for i = 1, 6 do index = index + (bits:sub(i, i) == "1" and 2 ^ (6 - i) or 0) end
            return ALPHABET:sub(index + 1, index + 1)
        end) .. ({ "", "==", "=" })[#data % 3 + 1])
    end

    function base64.decode(data)
        data = data:gsub("[^%w%+/=]", "")
        return (data:gsub(".", function(char)
            if char == "=" then return "" end
            local bits, index = "", ALPHABET:find(char, 1, true) - 1
            for i = 6, 1, -1 do bits = bits .. (index % 2 ^ i - index % 2 ^ (i - 1) > 0 and "1" or "0") end
            return bits
        end):gsub("%d%d%d?%d?%d?%d?%d?%d?", function(bits)
            if #bits ~= 8 then return "" end
            local byte = 0
            for i = 1, 8 do byte = byte + (bits:sub(i, i) == "1" and 2 ^ (8 - i) or 0) end
            return string.char(byte)
        end))
    end
end

local json = {}; do
    local stringify = panorama.loadstring("return JSON.stringify(arguments[0]);")
    local parse     = panorama.loadstring("return JSON.parse(arguments[0]);")
    local is_array  = panorama.loadstring("return Array.isArray(arguments[0]);")
    local keys      = panorama.loadstring("return Object.keys(arguments[0]);")

    local function to_lua(value)
        if type(value) ~= "userdata" then
            return value
        end

        local result = {}

        if is_array(value) then
            for i = 0, #value - 1 do
                result[i + 1] = to_lua(value[i])
            end
        else
            local list = keys(value)

            for i = 0, #list - 1 do
                result[list[i]] = to_lua(value[list[i]])
            end
        end

        return result
    end

    function json.encode(data)
        return stringify(data)
    end

    function json.decode(text)
        return to_lua(parse(text))
    end
end

local database = setmetatable({}, {
    __mode = "k",
    __index = function(self, key)
        local PATH = key .. ".json"

        if not fs.exists(PATH) then
            return
        end

        return json.decode(fs.read(PATH))
    end,
    __newindex = function(self, key, value)
        local PATH = key .. ".json"
        fs.write(PATH, json.encode(value))
    end,
})

local native = {}; do
    ffi.cdef [[
        int   VirtualProtect(void* address, size_t size, uint32_t protect, uint32_t* old);
        void* VirtualAlloc(void* address, size_t size, uint32_t type, uint32_t protect);
        void* GetModuleHandleA(const char* name);
    ]]

    local MEM_COMMIT_RESERVE     = 0x3000
    local PAGE_EXECUTE_READWRITE = 0x40
    local PAGE                   = 0x1000
    local GRANULARITY            = 0x10000
    local NEAR_ATTEMPTS          = 0x4000

    local function allocate(near)
        if not near then
            return ffi.C.VirtualAlloc(nil, PAGE, MEM_COMMIT_RESERVE, PAGE_EXECUTE_READWRITE)
        end

        local base = ffi.cast("uintptr_t", ffi.C.GetModuleHandleA(near))

        for i = 1, NEAR_ATTEMPTS do
            local address = ffi.C.VirtualAlloc(ffi.cast("void*", base - i * GRANULARITY), PAGE, MEM_COMMIT_RESERVE,
                PAGE_EXECUTE_READWRITE)

            if address ~= nil then
                return address
            end
        end
    end

    function native.address(value)
        return ffi.cast("uint64_t", value)
    end

    function native.write(target, value)
        local old = ffi.new("uint32_t[1]")

        ffi.C.VirtualProtect(target, 8, PAGE_EXECUTE_READWRITE, old)
        ffi.cast("volatile uint64_t*", target)[0] = native.address(value)
        ffi.C.VirtualProtect(target, 8, old[0], old)
    end

    function native.stub(bytes, near)
        local region = allocate(near)
        if region == nil then
            return
        end

        local stub = ffi.cast("uint8_t*", region)

        for i, byte in ipairs(bytes) do
            stub[i - 1] = byte
        end

        return stub
    end

    function native.put(stub, offset, value)
        ffi.cast("uint64_t*", stub + offset)[0] = native.address(value)
    end

    function native.patch(target, value)
        local slot  = ffi.cast("uint64_t*", target)
        local patch = { original = slot[0] }

        function patch.restore()
            if slot then
                native.write(slot, patch.original)
                slot = nil
            end
        end

        native.write(slot, value)
        return patch
    end

    function native.find_pointer(module, section, value)
        local base    = ffi.cast("uint8_t*", ffi.C.GetModuleHandleA(module))
        local nt      = base + ffi.cast("uint32_t*", base + 0x3C)[0]
        local count   = ffi.cast("uint16_t*", nt + 6)[0]
        local headers = nt + 24 + ffi.cast("uint16_t*", nt + 20)[0]
        local target  = native.address(value)

        for i = 0, count - 1 do
            local header = headers + i * 40

            if ffi.string(header, #section) == section then
                local from = ffi.cast("uint64_t*", base + ffi.cast("uint32_t*", header + 12)[0])

                for j = 0, ffi.cast("uint32_t*", header + 8)[0] / 8 - 1 do
                    if from[j] == target then
                        return from + j
                    end
                end
            end
        end
    end
end

local spew = {}; do
    local SEVERITY_MESSAGE = 2
    local UNSPECIFIED      = 0
    local STUB             = {
        0x48, 0xB8, 0, 0, 0, 0, 0, 0, 0, 0, -- mov rax, flags
        0x80, 0x38, 0x00,                   -- cmp byte [rax], 0
        0x74, 0x1D,                         -- je  original
        0x80, 0x78, 0x01, 0x00,             -- cmp byte [rax + 1], 0
        0x75, 0x17,                         -- jne original
        0x81, 0xFA, 0, 0, 0, 0,             -- cmp edx, LOG_GENERAL
        0x75, 0x0C,                         -- jne block
        0x4D, 0x85, 0xC9,                   -- test r9, r9
        0x74, 0x07,                         -- jz  block
        0x49, 0x83, 0x79, 0x20, 0x00,       -- cmp qword [r9 + 20h], 0
        0x75, 0x03,                         -- jne original
        -- block:
        0x31, 0xC0,                         -- xor eax, eax
        0xC3,                               -- ret
        -- original:
        --   mov [rsp + 20h], r9
        --   jmp [rip + 0]
    }

    local log_direct       = ffi.cast("int(__fastcall*)(int, int, uint32_t, const char*)",
        memory.export("tier0.dll",
            "?LoggingSystem_LogDirect@@YA?AW4LoggingResponse_t@@HW4LoggingSeverity_t@@VColor@@PEBD@Z"))
    local channel          = ffi.cast("int*", memory.export("tier0.dll", "LOG_GENERAL"))

    local address          = memory.pattern("tier0.dll", "4C 89 4C 24 20 44 89 44 24 ? 89 54 24 ? 55")

    local hook, flags

    spew.available         = address ~= nil and ffi.cast("uintptr_t", address) % 8 == 0

    local function pack(value)
        return value.r + value.g * 0x100 + value.b * 0x10000 + value.a * 0x1000000
    end

    local function install()
        local function_start = ffi.cast("uint8_t*", address)

        local stub = native.stub(STUB, "tier0.dll")
        if not stub then
            return
        end

        local relative = ffi.cast("int64_t", stub) - ffi.cast("int64_t", function_start + 5)
        if relative < -0x80000000 or relative > 0x7FFFFFFF then
            return
        end

        flags = stub + 0x80

        native.put(stub, 2, flags)
        ffi.cast("int32_t*", stub + 23)[0] = channel[0]
        ffi.copy(stub + #STUB, function_start, 5)
        stub[#STUB + 5], stub[#STUB + 6] = 0xFF, 0x25
        native.put(stub, #STUB + 11, function_start + 5)

        local jump = ffi.new("uint8_t[8]")
        ffi.copy(jump, function_start, 8)
        jump[0] = 0xE9
        ffi.cast("int32_t*", jump + 1)[0] = relative

        hook = native.patch(function_start, ffi.cast("uint64_t*", jump)[0])
    end

    function spew.print(text, value)
        if flags then
            flags[1] = 1
        end

        log_direct(channel[0], SEVERITY_MESSAGE, value and pack(value) or UNSPECIFIED, text)

        if flags then
            flags[1] = 0
        end
    end

    function spew.filter(enabled)
        if enabled and not hook then
            install()
        end

        if flags then
            flags[0] = enabled and 1 or 0
        end

        return not enabled or hook ~= nil
    end

    function spew.unload()
        if hook then
            hook.restore()
        end
    end
end

local logger = {}; do
    local PREFIX = "[demonside] "

    local levels = {
        warning = color(255, 165, 0, 255),
        error   = color(255, 70, 70, 255),
    }

    local accent

    local function parse_color(hex)
        local channel = function(i) return tonumber(hex:sub(i, i + 1), 16) end
        return color(channel(1), channel(3), channel(5), channel(7))
    end

    local function segments(text, default)
        local result, current, position = {}, default, 1

        while true do
            local start = text:find("\a", position, true)
            local chunk = text:sub(position, (start or 0) - 1)

            if chunk ~= "" then
                result[#result + 1] = { chunk, current }
            end

            if not start then
                return result
            end

            local hex = text:match("^%x%x%x%x%x%x%x%x", start + 1)

            if text:sub(start + 1, start + 7) == "default" then
                current, position = default, start + 8
            elseif hex then
                current, position = parse_color(hex), start + 9
            else
                position = start + 1
            end
        end
    end

    local function write(level, ...)
        local parts = {}

        for i = 1, select("#", ...) do
            parts[i] = tostring((select(i, ...)))
        end

        local list = segments(table.concat(parts, " "), levels[level])

        spew.print(PREFIX, accent or ui.style("accent"))

        for _, segment in ipairs(list) do
            spew.print(segment[1], segment[2])
        end

        spew.print("\n")
    end

    function logger.set_accent(value)
        accent = value
    end

    function logger.info(...)
        write("info", ...)
    end

    function logger.warning(...)
        write("warning", ...)
    end

    function logger.error(...)
        write("error", ...)
    end
end

local detour = {}; do
    local SIZE                   = 14
    local PAGE_EXECUTE_READWRITE = 0x40

    local hooks                  = {}

    local function write(address, bytes)
        local old = ffi.new("uint32_t[1]")

        ffi.C.VirtualProtect(address, SIZE, PAGE_EXECUTE_READWRITE, old)
        ffi.copy(address, bytes, SIZE)
        ffi.C.VirtualProtect(address, SIZE, old[0], old)
    end

    function detour.new(target, ctype, fn)
        local address  = ffi.cast("uint8_t*", target)
        local original = ffi.cast(ctype, target)
        local backup   = ffi.new("uint8_t[?]", SIZE)
        local patch    = ffi.new("uint8_t[?]", SIZE)

        ffi.fill(patch, SIZE)
        patch[0], patch[1] = 0xFF, 0x25

        ffi.copy(backup, address, SIZE)

        local hook = {}

        local function call(...)
            write(address, backup)
            local result = original(...)
            write(address, patch)

            return result
        end

        function hook.remove()
            write(address, backup)
        end

        hook.callback = ffi.cast(ctype, function(...)
            local ok, result = pcall(fn, call, ...)
            if ok then
                return result
            end

            logger.error("detour error:", result)
            hook.remove()

            return original(...)
        end)

        ffi.cast("uintptr_t*", patch + 6)[0] = ffi.cast("uintptr_t", hook.callback)
        write(address, patch)

        hooks[#hooks + 1] = hook
        return hook
    end

    function detour.unload()
        for i = #hooks, 1, -1 do
            hooks[i].remove()
        end

        hooks = {}
    end
end

local keyboard = {}; do
    ffi.cdef [[
        typedef struct {
            uint32_t  type;
            uint32_t  pad0;
            uint16_t  vk;
            uint16_t  scan;
            uint32_t  flags;
            uint32_t  time;
            uint32_t  pad1;
            uintptr_t extra;
            uint8_t   pad2[8];
        } keyboard_input_t;

        uint32_t SendInput(uint32_t count, keyboard_input_t* inputs, int size);
    ]]

    local INPUT_KEYBOARD     = 1
    local KEYEVENTF_KEYUP    = 0x2
    local KEYEVENTF_SCANCODE = 0x8
    local SIZE               = ffi.sizeof("keyboard_input_t")

    local VK_INSERT          = 0x2D
    local VK_MOUSE_LAST      = 0x06
    local LEARN_FRAMES       = 3

    local input              = ffi.new("keyboard_input_t[1]")
    local keys               = {}
    local taps               = {}

    local function send(key, flags)
        ffi.fill(input, SIZE)
        input[0].type = INPUT_KEYBOARD

        if key.vk then
            input[0].vk    = key.vk
            input[0].flags = flags
        else
            input[0].scan  = key.scan
            input[0].flags = bit.bor(KEYEVENTF_SCANCODE, flags)
        end

        ffi.C.SendInput(1, input, SIZE)
    end

    local c_key = {}; do
        c_key.__index = c_key

        function c_key:press()
            if self.pressed then
                return
            end

            send(self, 0)
            self.pressed = true
        end

        function c_key:release()
            if not self.pressed then
                return
            end

            send(self, KEYEVENTF_KEYUP)
            self.pressed = false
        end

        function c_key:tap()
            self:press()
            taps[#taps + 1] = self
        end

        function c_key.__new(scan, vk)
            local key = setmetatable({ scan = scan, vk = vk, pressed = false }, c_key)
            keys[#keys + 1] = key

            return key
        end
    end

    keyboard.space = c_key.__new(0x39)
    keyboard.menu  = c_key.__new(0, database.menu_key or VK_INSERT)

    local open     = ui.is_open()
    local last, age

    function keyboard.key(vk, pressed)
        if pressed and vk > VK_MOUSE_LAST then
            last, age = vk, 0
        end
    end

    function keyboard.update()
        for i = #taps, 1, -1 do
            taps[i]:release()
            taps[i] = nil
        end

        local now = ui.is_open()

        if now ~= open and last and age <= LEARN_FRAMES and keyboard.menu.vk ~= last then
            keyboard.menu.vk  = last
            database.menu_key = last
        end

        open = now
        age  = age and age + 1
    end

    function keyboard.unload()
        for _, key in ipairs(keys) do
            key:release()
        end
    end
end

local subtick = {}; do
    ffi.cdef [[
        typedef struct {
            float    when;
            uint32_t pad0;
            uint64_t button;
            bool     pressed;
            uint8_t  pad1[7];
            float    pitch;
            float    yaw;
        } subtick_event_t;

        typedef struct {
            uint8_t         pending;
            uint8_t         pad0[7];
            uint64_t        hold;
            uint64_t        block;
            uint64_t        pressed;
            uint64_t        released;
            uint32_t        count;
            uint32_t        pad1;
            subtick_event_t events[8];
        } subtick_state_t;
    ]]

    local POST_PROCESS_INPUT = 31
    local MAX_EVENTS         = 8
    local STATE              = 0x200
    local STUB               = {
        0x85, 0xD2,                                     -- test edx, edx
        0x74, 0x01,                                     -- jz   body
        0xC3,                                           -- ret
        -- body:
        0x48, 0xB8, 0, 0, 0, 0, 0, 0, 0, 0,             -- mov  rax, state
        0x49, 0x8B, 0x08,                               -- mov  rcx, [r8]
        0x48, 0x0B, 0x48, 0x08,                         -- or   rcx, [rax + 8]
        0x48, 0x8B, 0x50, 0x10,                         -- mov  rdx, [rax + 10h]
        0x48, 0xF7, 0xD2,                               -- not  rdx
        0x48, 0x21, 0xD1,                               -- and  rcx, rdx
        0x49, 0x89, 0x08,                               -- mov  [r8], rcx
        0x80, 0x38, 0x00,                               -- cmp  byte [rax], 0
        0x75, 0x01,                                     -- jne  events
        0xC3,                                           -- ret
        -- events:
        0x48, 0x8B, 0x48, 0x18,                         -- mov  rcx, [rax + 18h]
        0x49, 0x09, 0x48, 0x08,                         -- or   [r8 + 8], rcx
        0x48, 0x8B, 0x48, 0x20,                         -- mov  rcx, [rax + 20h]
        0x49, 0x09, 0x48, 0x10,                         -- or   [r8 + 10h], rcx
        0x45, 0x31, 0xC9,                               -- xor  r9d, r9d
        -- loop:
        0x44, 0x3B, 0x48, 0x28,                         -- cmp  r9d, [rax + 28h]
        0x0F, 0x83, 0x90, 0x00, 0x00, 0x00,             -- jae  finish
        0x45, 0x8B, 0x50, 0x2C,                         -- mov  r10d, [r8 + 2Ch]
        0x41, 0x83, 0xFA, 0x20,                         -- cmp  r10d, 32
        0x0F, 0x83, 0x82, 0x00, 0x00, 0x00,             -- jae  finish
        0x45, 0x89, 0xCB,                               -- mov  r11d, r9d
        0x49, 0xC1, 0xE3, 0x05,                         -- shl  r11, 5
        0x42, 0x0F, 0x10, 0x44, 0x18, 0x30,             -- movups xmm0, [rax + r11 + 30h]
        0x42, 0x0F, 0x10, 0x4C, 0x18, 0x40,             -- movups xmm1, [rax + r11 + 40h]
        0x44, 0x89, 0xD1,                               -- mov  ecx, r10d
        0x41, 0xFF, 0xC2,                               -- inc  r10d
        0x45, 0x89, 0x50, 0x2C,                         -- mov  [r8 + 2Ch], r10d
        -- sort:
        0x85, 0xC9,                                     -- test ecx, ecx
        0x74, 0x2F,                                     -- jz   place
        0x8D, 0x51, 0xFF,                               -- lea  edx, [rcx - 1]
        0x48, 0xC1, 0xE2, 0x05,                         -- shl  rdx, 5
        0xF3, 0x41, 0x0F, 0x10, 0x54, 0x10, 0x30,       -- movss xmm2, [r8 + rdx + 30h]
        0x0F, 0x2F, 0xD0,                               -- comiss xmm2, xmm0
        0x76, 0x1C,                                     -- jbe  place
        0x41, 0x0F, 0x10, 0x5C, 0x10, 0x30,             -- movups xmm3, [r8 + rdx + 30h]
        0x41, 0x0F, 0x10, 0x64, 0x10, 0x40,             -- movups xmm4, [r8 + rdx + 40h]
        0x41, 0x0F, 0x11, 0x5C, 0x10, 0x50,             -- movups [r8 + rdx + 50h], xmm3
        0x41, 0x0F, 0x11, 0x64, 0x10, 0x60,             -- movups [r8 + rdx + 60h], xmm4
        0xFF, 0xC9,                                     -- dec  ecx
        0xEB, 0xCD,                                     -- jmp  sort
        -- place:
        0x89, 0xCA,                                     -- mov  edx, ecx
        0x48, 0xC1, 0xE2, 0x05,                         -- shl  rdx, 5
        0x41, 0x0F, 0x11, 0x44, 0x10, 0x30,             -- movups [r8 + rdx + 30h], xmm0
        0x41, 0x0F, 0x11, 0x4C, 0x10, 0x40,             -- movups [r8 + rdx + 40h], xmm1
        0x45, 0x8B, 0x98, 0x30, 0x04, 0x00, 0x00,       -- mov  r11d, [r8 + 430h]
        0x45, 0x89, 0x5C, 0x10, 0x48,                   -- mov  [r8 + rdx + 48h], r11d
        0x45, 0x8B, 0x98, 0x34, 0x04, 0x00, 0x00,       -- mov  r11d, [r8 + 434h]
        0x45, 0x89, 0x5C, 0x10, 0x4C,                   -- mov  [r8 + rdx + 4Ch], r11d
        0x41, 0xFF, 0xC1,                               -- inc  r9d
        0xE9, 0x66, 0xFF, 0xFF, 0xFF,                   -- jmp  loop
        -- finish:
        0x41, 0x8B, 0x48, 0x2C,                         -- mov  ecx, [r8 + 2Ch]
        0x85, 0xC9,                                     -- test ecx, ecx
        0x74, 0x0B,                                     -- jz   clear
        0x41, 0x8B, 0x48, 0x30,                         -- mov  ecx, [r8 + 30h]
        0x41, 0x89, 0x88, 0x3C, 0x04, 0x00, 0x00,       -- mov  [r8 + 43Ch], ecx
        -- clear:
        0x48, 0xC7, 0x40, 0x18, 0x00, 0x00, 0x00, 0x00, -- mov  qword [rax + 18h], 0
        0x48, 0xC7, 0x40, 0x20, 0x00, 0x00, 0x00, 0x00, -- mov  qword [rax + 20h], 0
        0xC7, 0x40, 0x28, 0x00, 0x00, 0x00, 0x00,       -- mov  dword [rax + 28h], 0
        0xC6, 0x00, 0x00,                               -- mov  byte [rax], 0
        0xC3,                                           -- ret
    }

    local address            = memory.pattern("client.dll",
        "48 8D 0D ? ? ? ? E8 ? ? ? ? 33 C9 C7 05 ? ? ? ? FF FF FF FF 48 8D 05")

    local hook, state

    subtick.available        = address ~= nil

    local function install()
        local code   = ffi.cast("uint8_t*", address)
        local input  = code + 7 + ffi.cast("int32_t*", code + 3)[0]
        local vtable = ffi.cast("uint64_t**", input)[0]

        local stub   = native.stub(STUB)
        if not stub then
            return false
        end

        state = ffi.cast("subtick_state_t*", stub + STATE)
        native.put(stub, 7, state)

        hook = native.patch(vtable + POST_PROCESS_INPUT, stub)
        return true
    end

    local function ready()
        return state ~= nil or (subtick.available and install())
    end

    local function push(mask, pressed, when)
        if not ready() or state.count >= MAX_EVENTS then
            return false
        end

        local event   = state.events[state.count]
        event.when    = when or 0
        event.button  = mask
        event.pressed = pressed

        if pressed then
            state.pressed = bit.bor(state.pressed, mask)
        else
            state.released = bit.bor(state.released, mask)
        end

        state.count   = state.count + 1
        state.pending = 1

        return true
    end

    function subtick.press(mask, when)
        if not push(mask, true, when) then
            return false
        end

        state.hold = bit.bor(state.hold, mask)
        return true
    end

    function subtick.release(mask, when)
        if not push(mask, false, when) then
            return false
        end

        state.hold = bit.band(state.hold, bit.bnot(ffi.cast("uint64_t", mask)))
        return true
    end

    function subtick.hold(mask, enabled)
        if not ready() then
            return false
        end

        local value = ffi.cast("uint64_t", mask)
        state.hold  = enabled and bit.bor(state.hold, value) or bit.band(state.hold, bit.bnot(value))

        return true
    end

    function subtick.block(mask, enabled)
        if not ready() then
            return false
        end

        local value = ffi.cast("uint64_t", mask)
        state.block = enabled and bit.bor(state.block, value) or bit.band(state.block, bit.bnot(value))

        return true
    end

    function subtick.unload()
        if hook then
            hook.restore()
        end
    end
end

local ui_engine = {}; do
    local ENTRY_SIZE   = 16
    local ENTRY_NEXT   = 10
    local INVALID      = 0xFFFF

    local windows_code = memory.pattern("panorama.dll",
        "48 63 81 ? ? ? ? 45 33 C0 85 C0 7E ? 4C 8B 91 ? ? ? ? 4C 8B C8 49 8B C2")
    local panels_code  = memory.pattern("panorama.dll",
        "0F B7 81 ? ? ? ? 41 BC FF FF 00 00 C6 41 ? 00 48 8B E9 66 41 3B C4 0F 84 ? ? ? ? 48 89 5C 24 ? 48 89 74 24 ? " ..
        "48 89 7C 24 ? 4C 89 74 24 ? 4C 89 7C 24 ? 41 BF FF 7F 00 00 66 44 85 7D ? 75 ? 33 F6 EB ? 48 8B B5 ? ? ? ?")
    local id_code      = memory.pattern("panorama.dll", "48 83 C1 ? 48 FF 25 ? ? ? ?")
    local run_code     = memory.pattern("panorama.dll",
        "4C 89 4C 24 ? 4C 89 44 24 ? 48 89 54 24 ? 55 53 56 57 41 54 41 56")
    local set_string   = memory.export("tier0.dll", "?Set@CUtlString@@QEAAXPEBD@Z")

    local function read(code, offset, ctype)
        return ffi.cast(ctype, ffi.cast("uint8_t*", code) + offset)[0]
    end

    local function jump_target(code)
        local slot = ffi.cast("uint8_t*", code) + 11 + read(code, 7, "int32_t*")
        return ffi.cast("uintptr_t*", slot)[0]
    end

    ui_engine.available = windows_code ~= nil and panels_code ~= nil and id_code ~= nil and run_code ~= nil and
        set_string ~= nil and jump_target(id_code) == ffi.cast("uintptr_t", set_string)

    local WINDOW_COUNT, WINDOW_LIST, PANEL_HEAD, PANEL_FLAGS, PANEL_LIST, PANEL_ID
    local engine, run

    if ui_engine.available then
        WINDOW_COUNT = read(windows_code, 3, "int32_t*")
        WINDOW_LIST  = read(windows_code, 17, "int32_t*")
        PANEL_HEAD   = read(panels_code, 3, "int32_t*")
        PANEL_FLAGS  = read(panels_code, 65, "uint8_t*")
        PANEL_LIST   = read(panels_code, 75, "int32_t*")
        PANEL_ID     = read(id_code, 3, "uint8_t*")

        local access = memory.virtual_thunk(13, "uint8_t*(__thiscall*)(void*)")

        engine       = access(ffi.cast("void*", memory.interface("panorama.dll", "PanoramaUIEngine001")))
        run          = ffi.cast("void(__fastcall*)(void*, void*, const char*, const char*, uint64_t)", run_code)
    end

    function ui_engine.find(id)
        if not ui_engine.available then
            return
        end

        local count = ffi.cast("int*", engine + WINDOW_COUNT)[0]
        local windows = ffi.cast("uint8_t***", engine + WINDOW_LIST)[0]

        for i = 0, count - 1 do
            local window = windows[i]

            if window ~= nil and bit.band(ffi.cast("uint16_t*", window + PANEL_FLAGS)[0], 0x7FFF) ~= 0 then
                local entries = ffi.cast("uint8_t**", window + PANEL_LIST)[0]
                local index = ffi.cast("uint16_t*", window + PANEL_HEAD)[0]

                while entries ~= nil and index ~= INVALID do
                    local entry = entries + index * ENTRY_SIZE
                    local panel = ffi.cast("uint8_t**", entry)[0]

                    if panel ~= nil then
                        local name = ffi.cast("const char**", panel + PANEL_ID)[0]
                        if name ~= nil and ffi.string(name) == id then
                            return panel
                        end
                    end

                    index = ffi.cast("uint16_t*", entry + ENTRY_NEXT)[0]
                end
            end
        end
    end

    function ui_engine.run(panel, _script)
        run(engine, panel, _script, "console_color", 1)
    end
end

local windows = {}; do
    local window_list = {}
    local dragged_window = nil
    local hovered_window = nil
    local group = nil

    local background_alpha = 0

    local function is_colliding(point, pos, size)
        return point.x >= pos.x and point.x <= pos.x + size.x and
            point.y >= pos.y and point.y <= pos.y + size.y
    end

    local function clamp_position(pos, min, max)
        return vector2d(clamp(pos.x, min.x, max.x), clamp(pos.y, min.y, max.y))
    end

    local mouse = {}; do
        mouse.pos = vector2d(0, 0)
        mouse.prev_pos = vector2d(0, 0)
        mouse.delta = vector2d(0, 0)
        mouse.down = false
        mouse.clicked = false
        mouse.down_duration = 0

        function mouse.update()
            local cursor = input.mouse_position()
            local is_down = input.is_mouse_down(1)

            mouse.prev_pos = mouse.pos
            mouse.pos = cursor
            mouse.delta = mouse.pos - mouse.prev_pos
            mouse.down = is_down
            mouse.clicked = is_down and mouse.down_duration < 0
            mouse.down_duration = is_down and (mouse.down_duration < 0 and 0 or mouse.down_duration + 1) or -1
        end
    end

    local c_draggable = {}; do
        local ui_alpha = 0

        function c_draggable:get_pos(axis)
            local pos = vector2d(self.x:get(), self.y:get())

            if axis then
                return pos[axis]
            end

            return pos
        end

        function c_draggable:set_pos(pos, axis)
            if type(pos) == "number" then
                if axis == "x" then
                    self.pos = vector2d(pos, self.pos.y)
                elseif axis == "y" then
                    self.pos = vector2d(self.pos.x, pos)
                end
            else
                self.pos = pos
            end

            return self
        end

        function c_draggable:set_size(size, axis)
            if type(size) == "number" then
                if axis == "x" then
                    self.size = vector2d(size, self.size.y)
                elseif axis == "y" then
                    self.size = vector2d(self.size.x, size)
                end
            else
                self.size = size
            end

            return self
        end

        function c_draggable:set_min(pos)
            self.min = pos
            return self
        end

        function c_draggable:set_max(pos)
            self.max = pos
            return self
        end

        function c_draggable:set_rules(rules)
            self.rules = rules
            return self
        end

        function c_draggable:update(from_ui)
            if from_ui then
                local data = self:get_pos()

                if data.x > 0 then self:set_pos(data.x, "x") end
                if data.y > 0 then self:set_pos(data.y, "y") end

                return self
            end

            if not self.is_active then return end

            self.is_hovered = is_colliding(mouse.pos, self.pos, self.size)

            self.in_dragging = false

            if self.is_hovered then
                hovered_window = self
            end

            if self.is_hovered and mouse.clicked then
                dragged_window = self
                self.offset = self.pos - mouse.pos
            end

            local offset_pos = self.offset and mouse.pos + self.offset or self.pos
            local preferred = { x = nil, y = nil }

            local center = self.pos + self.size * 0.5
            local offset_center = offset_pos + self.size * 0.5

            local control_down = input.is_key_down(0x11)

            for i, rule in ipairs(self.rules) do
                local pos = rule.pos
                local end_pos = rule.end_pos
                local is_horizontal = rule.horizontal
                local animation = self.animations[i] or 0

                local axis = is_horizontal and "x" or "y"
                local dist = math.abs(offset_center[axis] - pos[axis])

                if dragged_window == self and not control_down then
                    if dist < 8 then
                        preferred[axis] = pos[axis] - self.size[axis] * 0.5
                    end
                end

                local align_dist = math.abs(center[axis] - pos[axis])
                self.animations[i] = motion.interp(animation,
                    (dragged_window == self and not control_down) and (align_dist < 10 and 120 / 255 or 60 / 255) or 0,
                    0.05)
                local alpha = animation

                local line_start = is_horizontal and vector2d(pos.x, end_pos and pos.y or 0) or
                    vector2d(end_pos and pos.x or 0, pos.y)
                local line_end = is_horizontal and vector2d(pos.x, end_pos and end_pos.y or screen.y) or
                    vector2d(end_pos and end_pos.x or screen.x, pos.y)

                render.line(line_start, line_end, color(255, 255, 255, 255 * alpha))
            end

            if dragged_window == self then
                local new_pos = vector2d(preferred.x or offset_pos.x, preferred.y or offset_pos.y)

                local min_pos = self.min
                local max_pos = self.max

                if self.is_centered then
                    min_pos = self.min - self.size * 0.5
                    max_pos = self.max - self.size * 0.5
                end

                min_pos = clamp_position(min_pos, vector2d(0, 0), screen - self.size)
                max_pos = clamp_position(max_pos, vector2d(0, 0), screen - self.size)

                local clamped_pos = clamp_position(new_pos, min_pos, max_pos)

                if self.on_dragging then
                    self:on_dragging()
                end

                self.in_dragging = true

                self:set_pos(clamped_pos)
            end

            self.x:set(math.floor(self.pos.x + 0.5))
            self.y:set(math.floor(self.pos.y + 0.5))

            return self
        end

        function c_draggable:render()
            local pos = self.pos

            ui_alpha = motion.interp(ui_alpha, ui.is_open(), .05)

            self.animations.hover = motion.interp(self.animations.hover,
                self.is_active and (self.is_hovered and (input.is_mouse_down(1) and 0.4 or 0.2) or 0) or 0, 0.05)
            local hover = self.animations.hover * ui_alpha

            if hover > 0 then
                render.rect_filled(pos - vector2d(1, 1), pos + self.size + vector2d(1, 1),
                    color(255, 255, 255, 170 * hover), self.rounding)
            end

            self.animations.border = motion.interp(self.animations.border,
                (self.is_active and self.render_border and dragged_window == self) and 1 or 0, 0.05)

            local border = self.animations.border * ui_alpha

            if border > 0 then
                render.rect_outline(self.min, self.max + self.size - self.min, color(255, 255, 255, 127 * border), 1, 4)
            end

            if self.pos.x < 0 or self.pos.y < 0 then
                self:set_pos(vector2d(0, 0))
            elseif self.pos.x > screen.x - self.size.x or self.pos.y > screen.y - self.size.y then
                self:set_pos(screen - self.size)
            end

            if self.render_callback then
                self.render_callback(self)
            end
        end

        c_draggable.__index = c_draggable
    end

    windows.list = window_list

    function windows.new(name)
        local key = name:lower()

        local instance = {
            name = name,
            x = group:slider_int(name .. " x", 0, 0, screen.x),
            y = group:slider_int(name .. " y", 0, 0, screen.y),

            offset = vector2d(0, 0),
            pos = vector2d(0, 0),
            size = vector2d(0, 0),
            min = vector2d(0, 0),
            max = vector2d(screen.x, screen.y),
            rules = {},
            rounding = 30,

            is_centered = true,
            is_active = true,
            is_hovered = false,
            is_dragging = false,

            render_border = false,
            render_callback = nil,
            on_release = nil,
            on_dragging = nil,

            animations = {
                rulers = {},
                border = 0,
                hover = 0
            }
        }

        group[key .. "_x"] = instance.x
        group[key .. "_y"] = instance.y

        setmetatable(instance, c_draggable)
        table.insert(window_list, instance)

        return instance
    end

    function windows:get_focus()
        return dragged_window
    end

    function windows:set_focus(window)
        dragged_window = window
    end

    function windows:set_group(value)
        group = value
    end

    function windows.render()
        screen = render.screen_size()

        mouse.update()

        if not mouse.down then
            if dragged_window and dragged_window.on_release then
                dragged_window:on_release()
            end
            dragged_window = nil
        end

        background_alpha = motion.interp(background_alpha, (dragged_window ~= nil and windows.background) and 1 or 0,
            0.075)

        if background_alpha > 0 then
            render.rect_filled(vector2d(0, 0), screen, color(0, 0, 0, 75 * background_alpha))
        end

        for i = #window_list, 1, -1 do
            local window = window_list[i]

            if ui.is_open() then
                window:update()
            end

            window:render()
        end
    end
end

local discord = {}; do
    ffi.cdef [[
        void* ShellExecuteA(void* hwnd, const char* operation, const char* file, const char* parameters, const char* directory, int show_cmd);
    ]]

    local SW_SHOWNORMAL = 1

    local shell32 = ffi.load("shell32")

    local function open_app(code)
        local result = shell32.ShellExecuteA(nil, "open", f("discord://-/invite/%s", code), nil, nil, SW_SHOWNORMAL)
        return tonumber(ffi.cast("intptr_t", result)) > 32
    end

    local function open_browser(code)
        panorama.SteamOverlayAPI.OpenExternalBrowserURL(f("https://discord.gg/%s", code))
    end

    function discord.join(code)
        if not open_app(code) then
            open_browser(code)
        end
    end
end

local config = {}; do
    local function control_of(value)
        if type(value) == "table" and rawget(value, "__control") then
            return rawget(value, "__raw")
        elseif type(value) == "userdata" then
            return value
        end
    end

    local function method(control, name)
        if not control then return end
        local ok, fn = pcall(function() return control[name] end)
        if ok and type(fn) == "function" then return fn end
    end

    local function for_each_control(node, path, fn)
        for key, value in pairs(node) do
            if type(key) == "string" and key:sub(1, 2) ~= "__" then
                local value_path = path and f("%s.%s", path, key) or key
                local control = control_of(value)
                if control then fn(value_path, control) end
                -- Labels and other non-value containers may still have children.
                if type(value) == "table" then
                    for_each_control(value, value_path, fn)
                end
            end
        end
    end

    function config.copy_value(source, target)
        local src, dst = control_of(source), control_of(target)
        local get, set = method(src, "get"), method(dst, "set")
        if get and set then
            pcall(function() set(dst, get(src)) end)
        end
    end

    local function to_json(value)
        if type(value) == "cdata" then
            return tonumber(value)
        end

        if type(value) == "table" or type(value) == "userdata" then
            return f("#%02x%02x%02x%02x", value.r, value.g, value.b, value.a)
        end

        return value
    end

    local function from_json(value)
        if type(value) == "string" and value:match("^#%x%x%x%x%x%x%x%x$") then
            local channel = function(i) return tonumber(value:sub(i, i + 1), 16) end
            return color(channel(2), channel(4), channel(6), channel(8))
        end

        return value
    end

    function config.export(menu)
        local data, count = { __ambience_version = 3 }, 0
        for_each_control(menu, nil, function(path, control)
            local get = method(control, "get")
            if not get then return end
            local ok, value = pcall(function() return to_json(get(control)) end)
            if ok and value ~= nil then
                data[path] = value
                count = count + 1
            end
        end)

        local ok = count > 0 and pcall(function()
            clipboard.set(base64.encode(json.encode(data)))
        end)
        notify.show(script.name, ok and f("Exported %d settings", count) or "Config export failed", 3)
    end

    function config.import(menu)
        local ok, data = pcall(function()
            return json.decode(base64.decode(clipboard.get() or ""))
        end)
        if not ok or type(data) ~= "table" then
            notify.show(script.name, "Invalid config in clipboard", 3)
            return
        end

        local count = 0
        local function apply(path, control)
            local value = data[path]
            if not data.__ambience_version and path:match("^ambience%.sections%..+%.weather%.wetness_intensity$") then
                local old = tonumber(data[(path:gsub("wetness_intensity$", "intensity"))])
                if old then value = old * 3 end
            end
            if value == nil then return end
            if data.__ambience_version == 2 and path:match("^ambience%.sections%..+%.removals$") and tonumber(value) then
                -- The fifth bit was removed, shifting the next three options down.
                value = bit.bor(bit.band(value, 15), bit.rshift(bit.band(value, 224), 1))
            end
            if not data.__ambience_version and path:match("^ambience%.sections%.") then
                if path:match("%.fog%.start$") or path:match("%.fog%.finish$") then
                    value = clamp((tonumber(value) or 0) * 0.0254, 0, path:match("%.start$") and 100 or 125)
                elseif path:match("%.removals$") and tonumber(value) then
                    value = bit.bor(bit.band(control:get(), bit.bnot(7ULL)), bit.band(tonumber(value), 7))
                end
            end
            local set = method(control, "set")
            if set and pcall(function() set(control, from_json(value)) end) then
                count = count + 1
            end
        end

        -- The saved-map callback rebuilds controls. Run it before walking them.
        if menu.ambience then
            apply("ambience.saved", control_of(menu.ambience.saved))
            menu.ambience.__sync()
        end
        for_each_control(menu, nil, function(path, control)
            if path ~= "ambience.saved" then apply(path, control) end
        end)
        if menu.ambience then
            for _, section in pairs(menu.ambience.sections) do section.__normalize() end
        end
        notify.show(script.name, f("Imported %d settings", count), 3)
    end
end

local svg = {}; do
    local SAMPLES = 4
    local CURVE_STEPS = 12
    local SHADOW_PADDING = 3

    local function read_numbers(args)
        local numbers = {}
        local position = 1

        while true do
            local _, finish, number = args:find("^[%s,]*([-+]?%d*%.?%d+[eE][-+]?%d+)", position)
            if not number then
                _, finish, number = args:find("^[%s,]*([-+]?%d*%.?%d+)", position)
            end
            if not number then
                return numbers
            end

            numbers[#numbers + 1] = tonumber(number)
            position = finish + 1
        end
    end

    local function parse_path(d, sx, sy)
        local edges = {}
        local x, y, start_x, start_y = 0, 0, 0, 0
        local control_x, control_y

        local function line_to(nx, ny)
            if y ~= ny then
                edges[#edges + 1] = { x * sx, y * sy, nx * sx, ny * sy }
            end
            x, y = nx, ny
        end

        local function cubic_to(x1, y1, x2, y2, nx, ny)
            local ox, oy = x, y

            for i = 1, CURVE_STEPS do
                local t = i / CURVE_STEPS
                local u = 1 - t

                line_to(
                    u * u * u * ox + 3 * u * u * t * x1 + 3 * u * t * t * x2 + t * t * t * nx,
                    u * u * u * oy + 3 * u * u * t * y1 + 3 * u * t * t * y2 + t * t * t * ny
                )
            end

            control_x, control_y = x2, y2
        end

        for command, args in d:gmatch("([MmLlHhVvCcSsZz])([^MmLlHhVvCcSsZz]*)") do
            local n = read_numbers(args)
            local relative = command == command:lower()
            local ox, oy = relative and x or 0, relative and y or 0
            command = command:upper()

            if command == "M" then
                line_to(start_x, start_y)
                x, y = ox + n[1], oy + n[2]
                start_x, start_y = x, y

                for i = 3, #n, 2 do
                    ox, oy = relative and x or 0, relative and y or 0
                    line_to(ox + n[i], oy + n[i + 1])
                end
            elseif command == "L" then
                for i = 1, #n, 2 do
                    ox, oy = relative and x or 0, relative and y or 0
                    line_to(ox + n[i], oy + n[i + 1])
                end
            elseif command == "H" then
                for i = 1, #n do
                    line_to((relative and x or 0) + n[i], y)
                end
            elseif command == "V" then
                for i = 1, #n do
                    line_to(x, (relative and y or 0) + n[i])
                end
            elseif command == "C" then
                for i = 1, #n, 6 do
                    ox, oy = relative and x or 0, relative and y or 0
                    cubic_to(ox + n[i], oy + n[i + 1], ox + n[i + 2], oy + n[i + 3], ox + n[i + 4], oy + n[i + 5])
                end
            elseif command == "S" then
                for i = 1, #n, 4 do
                    ox, oy = relative and x or 0, relative and y or 0
                    local x1, y1 = 2 * x - (control_x or x), 2 * y - (control_y or y)
                    cubic_to(x1, y1, ox + n[i], oy + n[i + 1], ox + n[i + 2], oy + n[i + 3])
                end
            elseif command == "Z" then
                line_to(start_x, start_y)
            end

            if command ~= "C" and command ~= "S" then
                control_x, control_y = nil, nil
            end
        end

        line_to(start_x, start_y)
        return edges
    end

    local function inside(path, winding)
        if path.evenodd then
            return winding % 2 ~= 0
        end

        return winding ~= 0
    end

    local function rasterize(paths, width, height, coverage)
        local crossings = {}

        for row = 0, height * SAMPLES - 1 do
            local sample_y = (row + 0.5) / SAMPLES
            local count = 0

            for index, path in ipairs(paths) do
                for _, edge in ipairs(path.edges) do
                    local x1, y1, x2, y2 = edge[1], edge[2], edge[3], edge[4]
                    local low, high = math.min(y1, y2), math.max(y1, y2)

                    if sample_y >= low and sample_y < high then
                        count = count + 1
                        crossings[count] = {
                            x1 + (sample_y - y1) / (y2 - y1) * (x2 - x1),
                            y2 > y1 and 1 or -1,
                            index
                        }
                    end
                end
            end

            for i = count + 1, #crossings do
                crossings[i] = nil
            end

            table.sort(crossings, function(a, b) return a[1] < b[1] end)

            local windings, filled, index = {}, 0, 1
            local pixel_row = math.floor(row / SAMPLES) * width

            for i = 1, #paths do
                windings[i] = 0
            end

            for column = 0, width * SAMPLES - 1 do
                local sample_x = (column + 0.5) / SAMPLES

                while crossings[index] and crossings[index][1] <= sample_x do
                    local crossing        = crossings[index]
                    local path            = paths[crossing[3]]
                    local was             = inside(path, windings[crossing[3]])

                    windings[crossing[3]] = windings[crossing[3]] + crossing[2]

                    local now             = inside(path, windings[crossing[3]])

                    filled                = filled + (now and 1 or 0) - (was and 1 or 0)
                    index                 = index + 1
                end

                if filled > 0 then
                    local pixel = pixel_row + math.floor(column / SAMPLES) + 1
                    coverage[pixel] = coverage[pixel] + 1 / (SAMPLES * SAMPLES)
                end
            end
        end
    end

    local function box_blur(source, width, height)
        local horizontal, result = {}, {}

        for y = 0, height - 1 do
            for x = 0, width - 1 do
                local sum = 0
                for offset = -1, 1 do
                    sum = sum + source[y * width + math.min(math.max(x + offset, 0), width - 1) + 1]
                end
                horizontal[y * width + x + 1] = sum / 3
            end
        end

        for y = 0, height - 1 do
            for x = 0, width - 1 do
                local sum = 0
                for offset = -1, 1 do
                    sum = sum + horizontal[math.min(math.max(y + offset, 0), height - 1) * width + x + 1]
                end
                result[y * width + x + 1] = sum / 3
            end
        end

        return result
    end

    local function to_texture(alpha, size)
        local pixels = {}
        for i = 1, size.x * size.y do
            pixels[i] = 0xFFFFFF + math.floor(alpha[i] * 255 + 0.5) * 0x1000000
        end

        return render.setup_texture_rgba(pixels, size)
    end

    function svg.load(source, size)
        local width, height = size.x, size.y
        local _, _, view_w, view_h = source:match('viewBox="([-%d%.]+)%s+([-%d%.]+)%s+([-%d%.]+)%s+([-%d%.]+)"')
        local sx, sy = width / tonumber(view_w), height / tonumber(view_h)

        local paths = {}
        for tag in source:gmatch("<path([^>]*)>") do
            local d = tag:match('%sd="([^"]+)"')
            if d then
                paths[#paths + 1] = {
                    edges   = parse_path(d, sx, sy),
                    evenodd = tag:find('fill%-rule="evenodd"') ~= nil,
                }
            end
        end

        local alpha = {}
        for i = 1, width * height do
            alpha[i] = 0
        end

        rasterize(paths, width, height, alpha)

        for i = 1, width * height do
            alpha[i] = math.min(alpha[i], 1)
        end

        local shadow_size = vector2d(width + SHADOW_PADDING * 2, height + SHADOW_PADDING * 2)

        local shadow = {}
        for i = 1, shadow_size.x * shadow_size.y do
            shadow[i] = 0
        end

        for y = 0, height - 1 do
            for x = 0, width - 1 do
                shadow[(y + SHADOW_PADDING) * shadow_size.x + x + SHADOW_PADDING + 1] = alpha[y * width + x + 1]
            end
        end

        for _ = 1, 2 do
            shadow = box_blur(shadow, shadow_size.x, shadow_size.y)
        end

        return {
            texture     = to_texture(alpha, size),
            size        = size,
            shadow      = to_texture(shadow, shadow_size),
            shadow_size = shadow_size,
        }
    end
end

local steam = {}; do
    ffi.cdef [[
        void*    SteamAPI_SteamUser_v023();
        void*    SteamAPI_SteamFriends_v018();
        void*    SteamAPI_SteamUtils_v010();
        uint64_t SteamAPI_ISteamUser_GetSteamID(void* self);
        int      SteamAPI_ISteamFriends_GetMediumFriendAvatar(void* self, uint64_t steam_id);
        bool     SteamAPI_ISteamUtils_GetImageSize(void* self, int image, uint32_t* width, uint32_t* height);
        bool     SteamAPI_ISteamUtils_GetImageRGBA(void* self, int image, uint8_t* buffer, int size);
    ]]

    local api = ffi.load("steam_api64")

    local STEAM_ID = engine.get_netvar_offset("client.dll", "CBasePlayerController", "m_steamID")

    function steam.xuid(controller)
        local steam_id = ffi.cast("uint64_t*", controller[STEAM_ID])[0]
        if steam_id == 0 then
            return
        end

        return (tostring(steam_id):gsub("ULL$", ""))
    end

    function steam.avatar()
        local utils = api.SteamAPI_SteamUtils_v010()
        local steam_id = api.SteamAPI_ISteamUser_GetSteamID(api.SteamAPI_SteamUser_v023())
        local image = api.SteamAPI_ISteamFriends_GetMediumFriendAvatar(api.SteamAPI_SteamFriends_v018(), steam_id)

        local width, height = ffi.new("uint32_t[1]"), ffi.new("uint32_t[1]")
        if image <= 0 or not api.SteamAPI_ISteamUtils_GetImageSize(utils, image, width, height) then
            return
        end

        local size = width[0] * height[0] * 4
        local buffer = ffi.new("uint8_t[?]", size)
        if not api.SteamAPI_ISteamUtils_GetImageRGBA(utils, image, buffer, size) then
            return
        end

        local pixels = {}
        for i = 0, width[0] * height[0] - 1 do
            local offset = i * 4
            pixels[i + 1] = buffer[offset] + buffer[offset + 1] * 0x100 + buffer[offset + 2] * 0x10000 +
                buffer[offset + 3] * 0x1000000
        end

        return render.setup_texture_rgba(pixels, vector2d(width[0], height[0]))
    end
end

local http = {}; do
    ffi.cdef [[
        typedef struct {
            uint32_t request;
            uint64_t context;
            bool     successful;
            int      status;
            uint32_t body_size;
        } http_completed_t;

        void*    SteamAPI_SteamHTTP_v003();
        uint32_t SteamAPI_ISteamHTTP_CreateHTTPRequest(void* self, int method, const char* url);
        bool     SteamAPI_ISteamHTTP_SetHTTPRequestAbsoluteTimeoutMS(void* self, uint32_t request, uint32_t timeout);
        bool     SteamAPI_ISteamHTTP_SendHTTPRequest(void* self, uint32_t request, uint64_t* call);
        bool     SteamAPI_ISteamHTTP_GetHTTPDownloadProgressPct(void* self, uint32_t request, float* percent);
        bool     SteamAPI_ISteamHTTP_GetHTTPResponseBodyData(void* self, uint32_t request, uint8_t* buffer, uint32_t size);
        bool     SteamAPI_ISteamHTTP_ReleaseHTTPRequest(void* self, uint32_t request);
        bool     SteamAPI_ISteamUtils_IsAPICallCompleted(void* self, uint64_t call, bool* failed);
        bool     SteamAPI_ISteamUtils_GetAPICallResult(void* self, uint64_t call, void* result, int size, int callback, bool* failed);
    ]]

    local METHOD_GET = 1
    local COMPLETED  = 2101
    local TIMEOUT    = 8000

    local api        = ffi.load("steam_api64")
    local client     = api.SteamAPI_SteamHTTP_v003()
    local utils      = api.SteamAPI_SteamUtils_v010()

    local result     = ffi.new("http_completed_t")
    local call       = ffi.new("uint64_t[1]")
    local failed     = ffi.new("bool[1]")
    local percent    = ffi.new("float[1]")
    local SIZE       = ffi.sizeof(result)

    local requests   = {}

    local function finish(entry)
        if not api.SteamAPI_ISteamUtils_GetAPICallResult(utils, entry.call, result, SIZE, COMPLETED, failed) or failed[0] or not result.successful then
            return nil, 0
        end

        local size = result.body_size
        if result.status ~= 200 or size == 0 then
            return nil, result.status
        end

        local buffer = ffi.new("uint8_t[?]", size)
        if not api.SteamAPI_ISteamHTTP_GetHTTPResponseBodyData(client, entry.request, buffer, size) then
            return nil, result.status
        end

        return ffi.string(buffer, size), result.status
    end

    function http.get(url, callback)
        local entry = { progress = 0, callback = callback }

        entry.request = api.SteamAPI_ISteamHTTP_CreateHTTPRequest(client, METHOD_GET, url)
        if entry.request == 0 then
            return callback(nil, 0)
        end

        api.SteamAPI_ISteamHTTP_SetHTTPRequestAbsoluteTimeoutMS(client, entry.request, TIMEOUT)

        if not api.SteamAPI_ISteamHTTP_SendHTTPRequest(client, entry.request, call) then
            api.SteamAPI_ISteamHTTP_ReleaseHTTPRequest(client, entry.request)
            return callback(nil, 0)
        end

        entry.call = call[0]
        requests[#requests + 1] = entry

        return entry
    end

    function http.update()
        for i = #requests, 1, -1 do
            local entry = requests[i]

            if api.SteamAPI_ISteamUtils_IsAPICallCompleted(utils, entry.call, failed) then
                table.remove(requests, i)

                local body, status = finish(entry)
                api.SteamAPI_ISteamHTTP_ReleaseHTTPRequest(client, entry.request)

                entry.progress = 1
                entry.callback(body, status)
            elseif api.SteamAPI_ISteamHTTP_GetHTTPDownloadProgressPct(client, entry.request, percent) then
                entry.progress = percent[0] / 100
            end
        end
    end

    function http.unload()
        for i = #requests, 1, -1 do
            api.SteamAPI_ISteamHTTP_ReleaseHTTPRequest(client, requests[i].request)
            requests[i] = nil
        end
    end
end

local fonts = {}; do
    function fonts.system(file, size, fallback)
        if not fs.exists(file) then
            local handle = io.open(f("%s/Fonts/%s", os.getenv("WINDIR"), file), "rb")

            if handle then
                fs.write(file, handle:read("*a"))
                handle:close()
            end
        end

        return render.load_font(file, size) or render.load_font(fallback, size)
    end
end

local c_render = {}; do
    local HAIR_SPACE = "\xE2\x80\x8A"
    local HAIR_WIDTH = 1
    local WHITE      = color(255, 255, 255, 255)

    local OUTLINE    = {
        vector2d(-1, -1), vector2d(0, -1), vector2d(1, -1), vector2d(-1, 0),
        vector2d(1, 0), vector2d(-1, 1), vector2d(0, 1), vector2d(1, 1),
    }

    local SHADOW     = { vector2d(1, 1) }

    local function parse(text, clr)
        local tokens  = {}
        local current = clr or WHITE
        local index   = 1

        while index <= #text do
            local color_start, color_end, value = text:find("\a(%x%x%x%x%x%x%x%x)", index)
            local space_start, space_end        = text:find(HAIR_SPACE, index, true)
            local start                         = math.min(color_start or math.huge, space_start or math.huge)

            if start == math.huge then
                tokens[#tokens + 1] = { text = text:sub(index), color = current }
                break
            end

            if start > index then
                tokens[#tokens + 1] = { text = text:sub(index, start - 1), color = current }
            end

            if start == color_start then
                current = color(tonumber(value:sub(1, 2), 16), tonumber(value:sub(3, 4), 16),
                    tonumber(value:sub(5, 6), 16), tonumber(value:sub(7, 8), 16) * (clr or WHITE).a / 255)
                index   = color_end + 1
            else
                tokens[#tokens + 1] = { space = HAIR_WIDTH }
                index               = space_end + 1
            end
        end

        return tokens
    end

    function c_render.strip(text)
        return (text:gsub("\a%x%x%x%x%x%x%x%x", ""))
    end

    function c_render.calc_text_size(text, size, font)
        local width, height = 0, 0

        for _, token in ipairs(parse(text)) do
            if token.space then
                width = width + token.space
            else
                local measure = render.calc_text_size(token.text, size, font)
                width         = width + measure.x
                height        = math.max(height, measure.y)
            end
        end

        return vector2d(width, height)
    end

    function c_render.text(text, position, clr, size, font, flags)
        local tokens = parse(text, clr)
        local shifts = flags and (flags:find("o", 1, true) and OUTLINE or flags:find("d", 1, true) and SHADOW)

        for pass = shifts and 1 or 2, 2 do
            local x = position.x

            for _, token in ipairs(tokens) do
                if token.space then
                    x = x + token.space
                else
                    local point = vector2d(x, position.y)

                    if pass == 1 then
                        local back = color(0, 0, 0, token.color.a)

                        for _, shift in ipairs(shifts) do
                            render.text(token.text, point + shift, back, size, font)
                        end
                    else
                        render.text(token.text, point, token.color, size, font)
                    end

                    x = x + render.calc_text_size(token.text, size, font).x
                end
            end
        end
    end
end

local icons = {}; do
    icons.logo = svg.load(
        [[<svg width="512" height="601" viewBox="0 0 512 601" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M207 17.7C211.14 21.06 213.48 24.75 214.5 30C214.89 35.7 212.94 40.2 209.34 44.52C208.65 45.3 207.99 46.05 207.3 46.8C205.62 48.75 203.97 50.67 202.35 52.65C200.73 54.63 199.05 56.55 197.4 58.5C196.5 59.61 195.6 60.69 194.7 61.8C192 65.1 192 65.1 190.74 66.66C189.3 68.43 187.86 70.17 186.42 71.94C185.76 72.78 185.1 73.59 184.41 74.4C182.43 76.83 180.48 79.32 178.56 81.84C177.63 83.07 176.64 84.3 175.65 85.5C173.64 87.96 171.72 90.48 169.8 93C169.41 93.51 169.02 93.99 168.63 94.53C162.27 102.84 156.03 111.27 150.3 120C150 120.45 149.73 120.87 149.43 121.32C136.74 140.55 128.7 163.11 132.81 186.33C135.6 199.38 141.33 216.39 152.1 225C154.26 225 154.68 224.55 156.36 223.23C163.89 217.5 171.96 212.61 180.3 208.2C180.84 207.9 181.41 207.6 181.98 207.3C220.02 187.71 269.16 186.06 309.6 198.9C325.53 204.06 339.63 212.85 353.22 222.48C357.66 225.63 357.66 225.63 360 225.3C373.11 212.7 379.71 191.61 380.1 173.91C380.22 143.19 361.2 117.72 343.2 94.5C342.57 93.69 341.94 92.85 341.34 92.04C339.27 89.34 337.2 86.67 335.1 84C334.56 83.28 333.99 82.59 333.42 81.87C331.92 79.95 330.39 78.06 328.86 76.17C327.42 74.4 326.01 72.6 324.6 70.8C322.41 68.1 320.22 65.4 318 62.7C317.58 62.19 317.16 61.68 316.74 61.17C316.5 60.87 316.5 60.87 315.3 59.4C314.97 59.01 314.64 58.62 314.31 58.2C312.09 55.47 309.81 52.77 307.5 50.1C306.6 48.99 305.7 47.91 304.8 46.8C304.23 46.17 303.69 45.51 303.12 44.85C299.01 39.9 297.3 35.22 297.9 28.8C299.13 23.91 301.38 20.37 305.52 17.46C309.69 15.06 313.59 14.28 318.42 14.97C328.56 17.73 338.55 24.06 347.94 28.74C348.84 29.19 349.77 29.64 350.67 30.09C354.96 32.25 359.22 34.41 363.42 36.75C365.25 37.74 367.08 38.7 368.94 39.63C372.09 41.28 375.21 42.96 378.3 44.7C378.87 45.03 379.44 45.33 380.01 45.66C400.68 57.18 421.65 69.18 439.53 84.78C440.64 85.74 441.72 86.67 442.83 87.6C444.96 89.46 447.03 91.38 449.1 93.3C449.49 93.63 449.88 93.99 450.27 94.32C453.87 97.47 457.29 100.83 460.65 104.22C461.04 104.61 461.43 105 461.85 105.39C463.65 107.22 465.45 109.05 467.1 111C467.52 111.45 467.94 111.93 468.36 112.38C491.43 138.48 498.75 170.79 496.8 204.9C495.3 223.44 488.85 241.02 480.9 257.7C480.57 258.42 480.21 259.14 479.88 259.89C477.75 264.33 475.53 268.71 473.1 273C472.8 273.54 472.47 274.11 472.17 274.68C468.66 280.92 464.97 287.07 461.1 293.1C460.77 293.61 460.44 294.15 460.11 294.69C455.43 302.1 450.42 309.27 445.26 316.38C444.63 317.25 443.97 318.15 443.34 319.05C441.69 321.36 439.98 323.64 438.21 325.86C434.82 330.21 433.14 333.69 433.11 339.24C433.11 340.08 433.11 340.92 433.11 341.79C433.11 342.24 433.11 342.24 433.11 344.55C433.08 345.48 433.08 346.41 433.08 347.37C433.08 350.37 433.05 353.37 433.05 356.37C433.05 360.33 433.02 364.26 432.99 368.19C432.99 368.64 432.99 368.64 432.99 370.95C432.96 379.56 432.03 386.88 428.4 394.8C428.16 395.34 427.89 395.91 427.62 396.48C426.69 398.52 425.76 400.56 424.8 402.6C423.45 405.51 422.1 408.45 420.75 411.39C419.91 413.22 419.04 415.02 418.17 416.85C417.81 417.63 417.45 418.41 417.06 419.22C416.76 419.88 416.43 420.54 416.1 421.23C414 426.69 413.04 432.6 411.87 438.3C411.57 439.68 411.3 441.06 411 442.41C410.85 443.13 410.7 443.82 410.55 444.54C409.95 447.39 409.35 450.24 408.75 453.06C408.15 455.91 407.55 458.73 406.95 461.58C406.65 463.02 406.35 464.46 406.02 465.9C405.57 468.03 405.12 470.16 404.67 472.29C404.55 472.95 404.4 473.58 404.28 474.24C403.56 477.66 402.9 481.05 402.3 484.5C398.28 500.49 389.01 508.38 375.81 516.87C374.16 517.95 372.48 519.03 370.83 520.14C370.26 520.5 369.69 520.86 369.12 521.22C368.04 521.94 366.99 522.66 365.91 523.41C364.38 524.49 362.76 525.48 361.17 526.47C358.68 528.03 356.25 529.65 353.82 531.24C352.2 532.32 350.55 533.37 348.87 534.39C347.1 535.5 345.36 536.67 343.68 537.9C341.37 539.55 339 540.96 336.57 542.4C334.74 543.51 333 544.77 331.26 546.03C329.52 547.23 327.72 548.31 325.89 549.42C323.13 551.1 320.46 552.96 317.76 554.82C315.09 556.65 312.36 558.39 309.6 560.1C307.68 561.33 305.76 562.53 303.93 563.85C302.7 564.69 301.44 565.47 300.18 566.22C298.23 567.42 296.43 568.65 294.6 570C293.46 570.72 292.29 571.44 291.15 572.16C289.65 573.09 288.21 574.05 286.74 574.98C286.23 575.31 285.72 575.64 285.21 576C284.07 576.72 282.93 577.47 281.82 578.19C269.7 585.21 255.45 586.29 241.98 583.05C238.38 582.06 235.17 580.8 231.9 579C231.33 578.7 230.73 578.4 230.13 578.07C228.54 577.17 227.1 576.15 225.6 575.1C224.01 574.11 222.39 573.09 220.8 572.1C219.3 571.11 217.8 570.09 216.3 569.1C215.31 568.5 214.29 567.9 213.3 567.3C212.1 566.49 210.9 565.71 209.7 564.9C200.79 558.93 200.79 558.93 197.97 557.19C195.93 555.93 193.98 554.58 192 553.2C189.69 551.7 187.38 550.23 185.07 548.76C182.58 547.2 180.09 545.61 177.63 543.99C176.46 543.24 175.29 542.46 174.09 541.71C171.84 540.27 169.59 538.77 167.34 537.27C164.79 535.56 162.21 533.85 159.6 532.2C155.64 529.68 151.65 527.16 147.81 524.46C146.37 523.5 144.93 522.57 143.46 521.67C140.52 519.93 137.7 518.01 134.88 516.12C133.26 515.04 131.67 513.99 130.05 512.97C118.23 505.29 111.96 495.24 108.9 481.5C108.63 479.94 108.36 478.35 108.09 476.79C107.22 471.9 106.17 467.07 105.18 462.24C104.94 461.07 104.7 459.9 104.46 458.73C104.1 456.96 103.74 455.16 103.38 453.39C102.69 450.12 102.03 446.82 101.34 443.52C101.07 442.11 100.77 440.67 100.47 439.26C100.14 437.52 99.7801 435.78 99.4201 434.07C99.2701 433.29 99.1201 432.51 98.9401 431.73C98.8201 431.04 98.6701 430.38 98.5501 429.69C97.6201 425.76 96.2102 422.22 94.5302 418.56C94.0801 417.54 93.6001 416.52 93.1501 415.5C92.9101 414.99 92.7001 414.48 92.4602 413.97C90.8102 410.28 89.1901 406.59 87.6002 402.9C87.3902 402.39 87.1501 401.88 86.9401 401.37C82.7101 391.77 78.8701 382.74 78.8701 372.09C78.8701 371.67 78.8701 371.67 78.8401 369.6C78.8401 368.73 78.8401 367.86 78.8401 366.96C78.8401 365.1 78.8401 363.24 78.8401 361.38C78.8101 358.44 78.8102 355.5 78.8102 352.59C78.8102 349.74 78.7802 346.92 78.7802 344.1C78.7802 343.65 78.7802 343.65 78.7802 341.43C78.7802 341.04 78.7802 341.04 78.7501 338.97C78.7501 338.25 78.7501 337.53 78.7501 336.78C78.3302 331.35 75.0302 327.72 71.8502 323.55C68.9402 319.77 66.1502 315.9 63.4501 312C62.7602 311.04 62.1002 310.08 61.4102 309.12C37.2602 275.04 14.7301 235.62 14.8801 192.81C14.8801 191.88 14.8801 190.95 14.8801 189.99C14.9101 171.06 18.5701 152.79 27.3001 135.9C27.6601 135.21 28.0201 134.52 28.3801 133.8C31.3201 128.49 34.5601 123.51 38.4001 118.8C38.7601 118.35 39.1201 117.9 39.4801 117.42C41.7001 114.57 44.0701 111.87 46.5001 109.2C46.7401 108.93 46.7401 108.93 48.0301 107.52C51.7201 103.5 55.5602 99.57 59.7001 96C60.5102 95.25 61.2901 94.5 62.1002 93.75C64.3201 91.65 66.6301 89.64 68.9701 87.63C70.2001 86.58 71.4302 85.5 72.6602 84.39C77.1902 80.34 82.0501 76.62 87.1201 73.23C88.1402 72.54 89.1301 71.85 90.1201 71.13C102.18 62.37 115.41 54.96 128.4 47.7C129.03 47.34 129.69 46.98 130.32 46.62C137.01 42.9 143.73 39.3 150.51 35.79C151.95 35.04 153.39 34.29 154.8 33.51C158.94 31.35 163.11 29.25 167.31 27.18C168.72 26.46 170.13 25.74 171.57 25.05C197.7 11.94 197.7 11.94 207 17.7ZM122.4 88.8C121.8 89.19 121.17 89.58 120.54 89.97C111.27 95.85 102.21 102 93.9001 109.2C93.1801 109.8 92.4901 110.4 91.7701 111.03C89.8501 112.68 87.9602 114.39 86.1002 116.1C85.7102 116.43 85.3202 116.79 84.9302 117.12C81.3002 120.3 77.8802 123.66 74.4602 127.08C74.0102 127.53 73.5602 127.98 73.0802 128.46C70.7702 130.74 68.6101 133.05 66.6002 135.6C66.1202 136.17 65.6402 136.71 65.1602 137.28C49.4102 156.66 45.8401 180.3 47.7001 204.6C49.4101 218.34 54.4501 231.15 60.3001 243.6C60.5401 244.14 60.7802 244.68 61.0501 245.22C62.8502 249.06 64.8302 252.78 66.9002 256.5C67.2602 257.13 67.5901 257.76 67.9501 258.42C75.0602 271.38 83.1901 283.8 91.8001 295.8C92.1001 296.25 92.4301 296.67 92.7301 297.12C94.9801 300.24 97.2601 303.27 99.6001 306.3C108.03 317.25 111.15 327.33 111.12 341.07C111.12 342.96 111.12 344.85 111.12 346.74C111.12 349.71 111.12 352.68 111.12 355.65C111.12 358.53 111.15 361.38 111.15 364.26C111.15 365.13 111.15 366.03 111.15 366.93C111.15 373.17 112.11 377.94 114.6 383.7C114.81 384.21 115.02 384.69 115.26 385.2C115.98 386.88 116.7 388.53 117.42 390.18C117.66 390.78 117.93 391.38 118.2 392.01C119.49 394.95 120.75 397.86 122.04 400.8C122.28 401.31 122.49 401.82 122.73 402.36C123.33 403.77 123.96 405.18 124.56 406.56C124.95 407.43 125.31 408.3 125.7 409.2C125.91 409.68 126.12 410.16 126.33 410.67C128.1 414.78 129.33 418.77 130.23 423.15C130.38 423.99 130.56 424.86 130.74 425.73C130.83 426.18 130.83 426.18 131.28 428.52C131.58 429.96 131.88 431.43 132.18 432.9C132.57 434.94 132.99 436.98 133.41 439.05C133.89 441.57 134.4 444.12 134.91 446.67C135.03 447.15 135.12 447.66 135.21 448.17C136.26 453.27 137.28 458.4 138.3 463.5C138.45 464.22 138.6 464.97 138.75 465.72C139.11 467.55 139.5 469.38 139.86 471.18C140.07 472.14 140.25 473.1 140.46 474.09C141.6 478.92 141.6 478.92 143.7 480.6C144.18 481.2 144.69 481.8 145.2 482.4C146.43 483.27 147.69 484.14 148.98 484.98C149.34 485.22 149.34 485.22 151.17 486.42C151.89 486.87 152.58 487.32 153.3 487.8C153.84 488.16 154.38 488.52 154.95 488.88C156.39 489.84 157.86 490.77 159.3 491.7C160.29 492.33 161.25 492.96 162.24 493.62C162.75 493.92 163.23 494.25 163.74 494.58C165.99 496.05 168.24 497.52 170.49 498.99C173.07 500.67 175.62 502.32 178.2 504C179.7 504.99 181.2 505.95 182.7 506.94C183.69 507.57 184.68 508.2 185.67 508.86C188.91 510.96 192.15 513.09 195.39 515.19C197.97 516.87 200.52 518.52 203.1 520.2C204.6 521.19 206.1 522.15 207.6 523.14C208.59 523.77 209.58 524.4 210.57 525.06C213.81 527.16 217.05 529.29 220.29 531.39C222.87 533.07 225.42 534.72 228 536.4C228.99 537.06 230.01 537.69 231 538.35C231.24 538.5 231.24 538.5 232.5 539.34C234 540.3 235.5 541.29 237 542.25C237.48 542.58 237.99 542.88 238.5 543.21C239.52 543.9 240.54 544.56 241.56 545.22C242.58 545.88 243.6 546.54 244.62 547.2C245.82 547.98 247.02 548.79 248.22 549.63C252.09 551.94 255.66 552.63 260.07 551.58C264.66 549.63 268.74 546.45 272.85 543.69C274.38 542.67 275.88 541.71 277.44 540.75C279.69 539.34 281.88 537.87 284.1 536.4C285.54 535.47 286.98 534.51 288.42 533.58C290.28 532.38 292.11 531.18 293.94 529.98C297.57 527.61 301.17 525.27 304.8 522.9C305.94 522.15 307.11 521.4 308.25 520.65C315.15 516.15 322.05 511.65 328.95 507.15C329.52 506.79 330.09 506.4 330.69 506.01C331.83 505.29 332.97 504.54 334.08 503.79C337.14 501.81 340.17 499.83 343.2 497.85C347.4 495.09 351.6 492.36 355.8 489.63C356.97 488.85 358.14 488.1 359.31 487.32C360.69 486.45 362.04 485.55 363.42 484.68C365.1 483.51 366.63 482.34 368.1 480.9C368.1 480.69 368.1 480.51 368.1 480.3C368.49 480.09 368.88 479.91 369.3 479.7C370.89 477.12 371.37 474.39 372 471.45C372.09 470.91 372.21 470.37 372.33 469.8C372.57 468.57 372.84 467.37 373.08 466.14C373.53 463.95 373.98 461.76 374.43 459.57C375.69 453.63 376.89 447.69 378.12 441.78C378.66 439.2 379.2 436.65 379.71 434.1C379.89 433.32 380.04 432.57 380.19 431.79C382.17 422.25 384.15 413.46 388.29 404.64C388.77 403.59 389.25 402.57 389.73 401.55C389.97 401.04 390.21 400.5 390.45 399.99C392.52 395.55 394.56 391.14 396.6 386.7C396.78 386.31 396.78 386.31 397.65 384.42C397.95 383.76 398.25 383.13 398.55 382.44C398.79 381.9 399.06 381.36 399.3 380.79C400.47 377.67 400.56 374.61 400.59 371.31C400.59 370.89 400.59 370.89 400.59 368.73C400.59 367.83 400.59 366.9 400.59 365.97C400.59 364.02 400.59 362.07 400.59 360.15C400.62 357.09 400.62 354.03 400.62 351C400.62 348.03 400.62 345.09 400.65 342.12C400.65 341.67 400.65 341.67 400.62 339.39C400.68 326.97 404.13 316.89 411.75 307.08C417.6 299.49 423.06 291.66 428.37 283.71C428.7 283.23 429.03 282.72 429.36 282.24C450.54 250.5 469.8 214.56 463.5 175.2C463.44 174.87 463.44 174.87 463.2 173.22C459.54 152.37 447.15 134.94 431.4 121.2C430.59 120.39 429.81 119.61 429 118.8C428.19 118.11 427.41 117.39 426.6 116.7C426.03 116.16 425.46 115.65 424.86 115.08C423.72 114.06 422.55 113.04 421.35 112.05C420.18 111.09 419.07 110.1 417.96 109.08C412.59 104.19 406.53 100.05 400.5 96C400.08 95.7 399.66 95.43 399.21 95.13C378.33 81.09 378.33 81.09 375.3 81.6C375.21 81.99 375.09 82.38 375 82.8C375.96 84.24 376.98 85.62 378 87C378.63 87.87 379.26 88.74 379.89 89.64C380.85 90.96 381.84 92.31 382.8 93.63C402.96 121.14 416.79 154.02 411.6 188.7C407.58 212.91 396.3 237.6 377.4 253.8C376.8 254.34 376.23 254.85 375.63 255.42C369.9 259.95 364.17 261.51 357 261.3C351.03 260.46 346.56 258.12 341.79 254.49C320.22 238.05 298.83 227.22 271.5 224.4C270.87 224.34 270.21 224.25 269.55 224.19C245.88 222.12 220.8 224.88 199.2 235.2C198.69 235.44 198.18 235.68 197.64 235.92C188.28 240.48 179.58 246.21 171.54 252.81C164.37 258.66 157.71 261.09 148.5 260.7C142.05 259.56 137.61 256.32 132.9 252C132.42 251.58 131.91 251.13 131.43 250.68C128.67 248.19 126.21 245.61 123.9 242.7C123.48 242.22 123.06 241.74 122.64 241.23C117.99 235.32 114.27 228.75 111 222C110.76 221.52 110.52 221.07 110.28 220.59C97.3201 194.1 96.2101 164.4 105.54 136.56C111.78 119.07 121.53 103.83 132.48 88.95C136.44 83.61 136.44 83.61 136.8 82.2C136.5 81.9 136.2 81.6 135.9 81.3C131.82 81.3 125.76 86.67 122.4 88.8Z" fill-rule="evenodd" clip-rule="evenodd" fill="white"/><path d="M159.881 336.825C163.931 339.675 167.921 342.615 171.911 345.585C173.231 346.575 174.581 347.535 175.901 348.495C178.301 350.205 180.641 351.945 183.011 353.685C183.941 354.405 184.901 355.095 185.861 355.785C187.271 356.865 188.711 357.915 190.121 358.965C192.461 360.675 194.771 362.355 197.111 364.065C199.901 366.075 202.721 368.145 205.511 370.185C206.441 370.905 207.401 371.595 208.361 372.285C209.771 373.365 211.211 374.415 212.621 375.465C214.961 377.175 217.271 378.855 219.611 380.565C222.401 382.575 225.221 384.615 228.011 386.685C228.461 387.045 228.941 387.405 229.421 387.735C234.671 391.665 234.671 391.665 235.811 394.485C235.811 397.215 235.001 398.745 233.261 400.815C222.281 411.615 208.301 416.295 193.091 416.175C178.841 415.725 166.181 408.735 156.311 398.685C146.291 386.895 144.911 372.795 145.961 357.885C146.861 350.265 148.421 341.205 154.511 335.985C156.551 335.475 158.081 335.835 159.881 336.825Z" fill="white"/><path d="M356.7 335.7C360.6 337.65 361.89 341.04 363.3 345C367.65 358.74 368.25 375.45 362.4 388.8C359.52 394.32 355.83 399.24 351 403.2C350.34 403.77 349.65 404.34 348.96 404.91C337.68 413.88 324.27 417.18 310.05 415.95C297.69 414.21 286.89 408.99 278.1 400.2C276.33 397.83 276.3 397.32 276.3 394.2C278.16 390.48 281.04 388.77 284.4 386.4C286.32 385.02 288.21 383.61 290.1 382.2C293.34 379.8 296.58 377.43 299.85 375.09C302.22 373.38 304.56 371.64 306.9 369.9C307.86 369.21 308.79 368.49 309.75 367.8C310.23 367.44 310.68 367.11 311.16 366.75C315.45 363.6 315.45 363.6 316.86 362.55C317.82 361.86 318.78 361.14 319.74 360.45C322.5 358.41 325.26 356.4 328.05 354.39C330.42 352.68 332.76 350.94 335.1 349.2C336.51 348.15 337.95 347.1 339.36 346.05C340.32 345.36 341.28 344.64 342.24 343.95C343.17 343.23 344.13 342.54 345.09 341.85C346.05 341.13 347.01 340.41 347.97 339.72C348.42 339.36 348.9 339.03 349.38 338.67C349.8 338.34 350.22 338.04 350.67 337.71C352.68 336.39 354.27 335.7 356.7 335.7Z" fill="white"/></svg>]],
        vector2d(264, 310))

    icons.watermark = {
        logo      = svg.load(
            [[<svg width="98" height="36" viewBox="0 0 98 36" fill="none" xmlns="http://www.w3.org/2000/svg">
        <path d="M39.3104 2.36132C40.0966 2.9994 40.541 3.70015 40.7347 4.69715C40.8087 5.77961 40.4384 6.63418 39.7548 7.45457C39.6237 7.6027 39.4984 7.74513 39.3674 7.88756C39.0483 8.25787 38.735 8.62249 38.4273 8.9985C38.1197 9.37451 37.8006 9.73913 37.4873 10.1094C37.3164 10.3202 37.1455 10.5253 36.9746 10.7361C36.4618 11.3628 36.4618 11.3628 36.2225 11.6591C35.9491 11.9952 35.6756 12.3256 35.4021 12.6618C35.2768 12.8213 35.1515 12.9751 35.0204 13.1289C34.6444 13.5904 34.2741 14.0633 33.9095 14.5418C33.7329 14.7754 33.5449 15.009 33.3569 15.2369C32.9752 15.704 32.6105 16.1826 32.2459 16.6612C32.1719 16.758 32.0978 16.8492 32.0237 16.9517C30.8159 18.5298 29.6309 20.1307 28.5428 21.7886C28.4858 21.8741 28.4345 21.9538 28.3776 22.0393C25.9677 25.6912 24.4408 29.9754 25.2213 34.385C25.7512 36.8633 26.8393 40.0935 28.8846 41.7286C29.2948 41.7286 29.3746 41.6432 29.6936 41.3925C31.1236 40.3043 32.6561 39.3757 34.2399 38.5382C34.3425 38.4813 34.4507 38.4243 34.559 38.3673C41.7829 34.6471 51.1149 34.3337 58.7946 36.7721C61.8198 37.752 64.4975 39.4213 67.0783 41.2501C67.9215 41.8483 67.9215 41.8483 68.3659 41.7856C70.8555 39.3928 72.1089 35.3877 72.183 32.0264C72.2057 26.1925 68.5937 21.3556 65.1754 16.946C65.0558 16.7922 64.9362 16.6327 64.8222 16.4789C64.4291 15.9661 64.036 15.4591 63.6372 14.952C63.5347 14.8153 63.4264 14.6843 63.3182 14.5475C63.0333 14.1829 62.7428 13.824 62.4522 13.4651C62.1788 13.1289 61.911 12.7871 61.6432 12.4453C61.2273 11.9325 60.8114 11.4198 60.3898 10.907C60.3101 10.8102 60.2303 10.7133 60.1506 10.6165C60.105 10.5595 60.105 10.5595 59.8771 10.2804C59.8144 10.2063 59.7518 10.1322 59.6891 10.0525C59.2675 9.53403 58.8345 9.02129 58.3958 8.51424C58.2249 8.30345 58.054 8.09835 57.8831 7.88756C57.7749 7.76792 57.6723 7.64258 57.5641 7.51724C56.7835 6.57721 56.4588 5.68846 56.5728 4.46926C56.8063 3.54063 57.2336 2.86837 58.0198 2.31574C58.8117 1.85997 59.5524 1.71184 60.4696 1.84288C62.3952 2.36702 64.2924 3.56911 66.0756 4.45787C66.2465 4.54333 66.4231 4.62879 66.594 4.71424C67.4087 5.12444 68.2177 5.53463 69.0153 5.97901C69.3629 6.16702 69.7104 6.34932 70.0636 6.52594C70.6618 6.83928 71.2543 7.15832 71.8411 7.48875C71.9494 7.55142 72.0576 7.60839 72.1659 7.67106C76.0912 9.85877 80.0735 12.1376 83.469 15.1001C83.6798 15.2825 83.8849 15.4591 84.0957 15.6357C84.5002 15.9889 84.8933 16.3535 85.2864 16.7181C85.3605 16.7808 85.4345 16.8492 85.5086 16.9118C86.1922 17.51 86.8417 18.1481 87.4798 18.7919C87.5539 18.866 87.6279 18.94 87.7077 19.0141C88.0495 19.3616 88.3913 19.7091 88.7047 20.0795C88.7844 20.1649 88.8642 20.2561 88.944 20.3415C93.3251 25.298 94.7152 31.4339 94.3449 37.9115C94.06 41.4324 92.8351 44.7709 91.3254 47.9385C91.2627 48.0753 91.1943 48.212 91.1317 48.3544C90.7272 49.1976 90.3056 50.0294 89.8441 50.8441C89.7871 50.9466 89.7245 51.0549 89.6675 51.1631C89.0009 52.3481 88.3002 53.516 87.5653 54.6612C87.5026 54.758 87.4399 54.8606 87.3773 54.9631C86.4885 56.3703 85.5371 57.7319 84.5572 59.0821C84.4375 59.2474 84.3122 59.4183 84.1926 59.5892C83.8792 60.0279 83.5545 60.4609 83.2183 60.8825C82.5746 61.7085 82.2555 62.3694 82.2498 63.4234C82.2498 63.5829 82.2498 63.7424 82.2498 63.9076C82.2498 63.9931 82.2498 63.9931 82.2498 64.4318C82.2441 64.6084 82.2441 64.785 82.2441 64.9673C82.2441 65.537 82.2384 66.1067 82.2384 66.6765C82.2384 67.4285 82.2327 68.1748 82.227 68.9211C82.227 69.0066 82.227 69.0066 82.227 69.4453C82.2213 71.0804 82.0447 72.4705 81.3554 73.9745C81.3098 74.0771 81.2585 74.1853 81.2072 74.2935C81.0306 74.681 80.854 75.0684 80.6717 75.4558C80.4153 76.0084 80.159 76.5667 79.9026 77.125C79.7431 77.4726 79.5779 77.8144 79.4126 78.1619C79.3443 78.31 79.2759 78.4582 79.2018 78.612C79.1449 78.7373 79.0822 78.8627 79.0195 78.9937C78.6207 80.0306 78.4384 81.1529 78.2162 82.2354C78.1593 82.4974 78.108 82.7595 78.051 83.0159C78.0225 83.1526 77.994 83.2836 77.9656 83.4204C77.8516 83.9616 77.7377 84.5028 77.6237 85.0384C77.5098 85.5796 77.3958 86.1151 77.2819 86.6564C77.2249 86.9298 77.168 87.2033 77.1053 87.4767C77.0198 87.8813 76.9344 88.2857 76.8489 88.6903C76.8261 88.8156 76.7976 88.9352 76.7749 89.0606C76.6381 89.71 76.5128 90.3538 76.3988 91.009C75.6354 94.0456 73.875 95.5439 71.3683 97.1562C71.0549 97.3613 70.7359 97.5664 70.4225 97.7772C70.3143 97.8456 70.206 97.9139 70.0978 97.9823C69.8927 98.119 69.6933 98.2558 69.4882 98.3982C69.1976 98.6033 68.89 98.7913 68.5881 98.9793C68.1152 99.2756 67.6537 99.5832 67.1922 99.8852C66.8846 100.09 66.5713 100.29 66.2522 100.483C65.9161 100.694 65.5857 100.916 65.2666 101.15C64.8279 101.463 64.3779 101.731 63.9164 102.004C63.5689 102.215 63.2384 102.455 62.908 102.694C62.5776 102.922 62.2357 103.127 61.8882 103.338C61.3641 103.657 60.857 104.01 60.3443 104.363C59.8372 104.711 59.3188 105.041 58.7946 105.366C58.43 105.599 58.0654 105.827 57.7179 106.078C57.4843 106.237 57.245 106.386 57.0057 106.528C56.6354 106.756 56.2936 106.989 55.9461 107.246C55.7296 107.383 55.5074 107.519 55.2909 107.656C55.006 107.833 54.7326 108.015 54.4534 108.192C54.3566 108.254 54.2597 108.317 54.1629 108.385C53.9464 108.522 53.7299 108.664 53.5191 108.801C51.2174 110.134 48.5113 110.339 45.9533 109.724C45.2696 109.536 44.66 109.297 44.039 108.955C43.9308 108.898 43.8168 108.841 43.7029 108.778C43.4009 108.607 43.1275 108.414 42.8426 108.214C42.5407 108.026 42.233 107.833 41.9311 107.645C41.6462 107.457 41.3614 107.263 41.0765 107.075C40.8885 106.961 40.6948 106.847 40.5068 106.733C40.2789 106.579 40.051 106.431 39.8231 106.277C38.1311 105.144 38.1311 105.144 37.5955 104.813C37.2081 104.574 36.8378 104.318 36.4618 104.055C36.0231 103.771 35.5844 103.491 35.1458 103.212C34.6729 102.916 34.2 102.614 33.7329 102.306C33.5107 102.164 33.2885 102.016 33.0606 101.873C32.6333 101.6 32.206 101.315 31.7787 101.03C31.2945 100.706 30.8045 100.381 30.3089 100.067C29.5569 99.5889 28.7991 99.1103 28.0699 98.5976C27.7964 98.4153 27.523 98.2387 27.2438 98.0678C26.6855 97.7373 26.15 97.3727 25.6144 97.0138C25.3068 96.8087 25.0048 96.6093 24.6972 96.4156C22.4525 94.9571 21.2618 93.0486 20.6807 90.4393C20.6294 90.143 20.5781 89.8411 20.5269 89.5448C20.3617 88.6162 20.1623 87.6989 19.9743 86.7817C19.9287 86.5595 19.8831 86.3373 19.8375 86.1151C19.7692 85.779 19.7008 85.4372 19.6324 85.101C19.5014 84.4801 19.3761 83.8534 19.245 83.2267C19.1937 82.9589 19.1368 82.6854 19.0798 82.4177C19.0171 82.0872 18.9488 81.7568 18.8804 81.4321C18.8519 81.2839 18.8234 81.1358 18.7892 80.9877C18.7665 80.8567 18.738 80.7313 18.7152 80.6003C18.5386 79.854 18.2708 79.1817 17.9518 78.4866C17.8663 78.2929 17.7752 78.0992 17.6897 77.9055C17.6441 77.8087 17.6042 77.7118 17.5587 77.615C17.2453 76.9142 16.9377 76.2135 16.6357 75.5127C16.5958 75.4159 16.5503 75.319 16.5104 75.2222C15.7071 73.3991 14.9779 71.6843 14.9779 69.6618C14.9779 69.582 14.9778 69.582 14.9722 69.1889C14.9722 69.0237 14.9722 68.8585 14.9722 68.6875C14.9722 68.3343 14.9722 67.9811 14.9722 67.6279C14.9665 67.0696 14.9665 66.5112 14.9665 65.9586C14.9665 65.4174 14.9608 64.8819 14.9608 64.3463C14.9608 64.2609 14.9608 64.2609 14.9608 63.8393C14.9608 63.7652 14.9608 63.7652 14.9551 63.3721C14.9551 63.2354 14.9551 63.0986 14.9551 62.9562C14.8753 61.925 14.2486 61.2357 13.6447 60.4438C13.0921 59.7259 12.5623 58.991 12.0495 58.2504C11.9185 58.0681 11.7931 57.8857 11.6621 57.7034C7.0759 51.2315 2.79734 43.7454 2.82583 35.6156C2.82583 35.439 2.82583 35.2624 2.82583 35.0801C2.83152 31.4852 3.52658 28.0156 5.18445 24.8081C5.25281 24.6771 5.32118 24.546 5.38954 24.4093C5.94786 23.4009 6.56316 22.4552 7.29239 21.5607C7.36076 21.4753 7.42912 21.3898 7.49749 21.2986C7.91908 20.7574 8.36915 20.2447 8.83062 19.7376C8.8762 19.6864 8.8762 19.6864 9.12118 19.4186C9.82193 18.6552 10.5512 17.9088 11.3374 17.2309C11.4912 17.0885 11.6393 16.946 11.7931 16.8036C12.2147 16.4048 12.6534 16.0231 13.0978 15.6414C13.3314 15.442 13.565 15.2369 13.7985 15.0261C14.6588 14.257 15.5817 13.5505 16.5446 12.9067C16.7383 12.7757 16.9263 12.6447 17.1143 12.5079C19.4045 10.8444 21.917 9.43718 24.3838 8.05847C24.5035 7.9901 24.6288 7.92174 24.7485 7.85337C26.0189 7.14693 27.2951 6.46327 28.5826 5.7967C28.8561 5.65427 29.1296 5.51184 29.3973 5.36372C30.1835 4.95352 30.9755 4.55472 31.7731 4.16162C32.0408 4.02489 32.3086 3.88816 32.582 3.75712C37.5443 1.26747 37.5443 1.26747 39.3104 2.36132ZM23.2444 15.8636C23.1305 15.9376 23.0108 16.0117 22.8912 16.0858C21.1308 17.2024 19.4102 18.3703 17.8321 19.7376C17.6954 19.8516 17.5644 19.9655 17.4276 20.0852C17.063 20.3985 16.7041 20.7232 16.3509 21.048C16.2768 21.1106 16.2027 21.179 16.1287 21.2417C15.4393 21.8456 14.7898 22.4837 14.1404 23.1331C14.0549 23.2186 13.9695 23.304 13.8783 23.3952C13.4396 23.8282 13.0294 24.2669 12.6477 24.7511C12.5566 24.8594 12.4654 24.9619 12.3743 25.0702C9.38325 28.7505 8.70529 33.2399 9.05851 37.8546C9.38325 40.4639 10.3404 42.8965 11.4513 45.2609C11.4969 45.3634 11.5425 45.466 11.5937 45.5685C11.9356 46.2977 12.3116 47.0042 12.7047 47.7106C12.7731 47.8303 12.8357 47.9499 12.9041 48.0753C14.2543 50.5364 15.7982 52.895 17.4333 55.1739C17.4903 55.2594 17.553 55.3391 17.6099 55.4246C18.0372 56.0171 18.4702 56.5925 18.9146 57.1679C20.5155 59.2474 21.108 61.1616 21.1023 63.7709C21.1023 64.1298 21.1023 64.4888 21.1023 64.8477C21.1023 65.4117 21.1023 65.9757 21.1023 66.5397C21.1023 67.0867 21.108 67.6279 21.108 68.1748C21.108 68.34 21.108 68.5109 21.108 68.6819C21.108 69.8669 21.2903 70.7727 21.7632 71.8666C21.803 71.9634 21.8429 72.0546 21.8885 72.1514C22.0252 72.4705 22.162 72.7838 22.2987 73.0971C22.3443 73.2111 22.3955 73.325 22.4468 73.4447C22.6918 74.003 22.9311 74.5556 23.1761 75.1139C23.2216 75.2108 23.2615 75.3076 23.3071 75.4102C23.421 75.678 23.5407 75.9457 23.6546 76.2078C23.7287 76.373 23.797 76.5382 23.8711 76.7091L23.8712 76.7094C23.9111 76.8005 23.9509 76.8915 23.9907 76.9883C24.3269 77.7688 24.5605 78.5265 24.7314 79.3583C24.7599 79.5178 24.794 79.683 24.8282 79.8483C24.8453 79.9337 24.8453 79.9337 24.9308 80.3781C24.9877 80.6515 25.0447 80.9306 25.1017 81.2097L25.1017 81.2099C25.1758 81.5973 25.2555 81.9847 25.3353 82.3778C25.4264 82.8564 25.5233 83.3406 25.6201 83.8249C25.6429 83.916 25.66 84.0129 25.6771 84.1097C25.8765 85.0783 26.0702 86.0525 26.2639 87.021C26.2924 87.1577 26.3209 87.3001 26.3494 87.4426C26.4177 87.7901 26.4918 88.1376 26.5602 88.4795C26.6 88.6618 26.6342 88.8441 26.6741 89.0321C26.8906 89.9493 26.8906 89.9493 27.2894 90.2684C27.3804 90.3821 27.4771 90.4959 27.5739 90.6097L27.5743 90.6102C27.8078 90.7754 28.0471 90.9406 28.2921 91.1001C28.3605 91.1457 28.3605 91.1457 28.708 91.3736C28.8447 91.4591 28.9758 91.5445 29.1125 91.6357C29.215 91.704 29.3176 91.7724 29.4258 91.8408C29.6993 92.0231 29.9785 92.1997 30.2519 92.3763C30.4399 92.4959 30.6222 92.6156 30.8102 92.7409C30.9071 92.7979 30.9982 92.8606 31.0951 92.9232C31.5224 93.2024 31.9497 93.4816 32.377 93.7607C32.8669 94.0798 33.3512 94.3931 33.8411 94.7121C34.126 94.9001 34.4108 95.0824 34.6957 95.2705C34.8837 95.3901 35.0717 95.5097 35.2597 95.6351C35.875 96.0339 36.4903 96.4384 37.1056 96.8372C37.5955 97.1562 38.0798 97.4696 38.5698 97.7886C38.8546 97.9766 39.1395 98.1589 39.4243 98.3469L39.4245 98.3471C39.6125 98.4667 39.8004 98.5862 39.9883 98.7115C40.6036 99.1103 41.2189 99.5148 41.8342 99.9136C42.3242 100.233 42.8084 100.546 43.2984 100.865C43.4864 100.99 43.6801 101.11 43.8681 101.235C43.9137 101.264 43.9137 101.264 44.153 101.423C44.4378 101.606 44.7227 101.794 45.0075 101.976C45.0987 102.039 45.1955 102.096 45.2924 102.158C45.4861 102.289 45.6798 102.415 45.8735 102.54C46.0672 102.665 46.2609 102.791 46.4546 102.916C46.6825 103.064 46.9104 103.218 47.1383 103.377C47.8732 103.816 48.5512 103.947 49.3886 103.748C50.2603 103.377 51.0351 102.774 51.8156 102.249C52.1062 102.056 52.391 101.873 52.6873 101.691C53.1146 101.423 53.5305 101.144 53.9521 100.865C54.2255 100.688 54.499 100.506 54.7725 100.33C55.1257 100.102 55.4732 99.8738 55.8207 99.6459C56.5101 99.1958 57.1937 98.7514 57.8831 98.3013C58.0996 98.1589 58.3218 98.0165 58.5383 97.8741C59.8486 97.0195 61.159 96.1649 62.4693 95.3103C62.5775 95.242 62.6858 95.1679 62.7997 95.0938C63.0162 94.9571 63.2327 94.8147 63.4435 94.6723C64.0246 94.2962 64.6 93.9202 65.1754 93.5442C65.9728 93.0203 66.7701 92.502 67.5674 91.9838L67.5683 91.9832C67.7904 91.8351 68.0126 91.6926 68.2348 91.5445C68.4969 91.3793 68.7533 91.2084 69.0153 91.0432C69.3344 90.821 69.6249 90.5988 69.9041 90.3253C69.9041 90.2854 69.9041 90.2513 69.9041 90.2114C69.9781 90.1715 70.0522 90.1373 70.132 90.0974C70.4339 89.6075 70.5251 89.089 70.6447 88.5307C70.6618 88.4282 70.6846 88.3256 70.7074 88.2174C70.753 87.9838 70.8042 87.7559 70.8498 87.5223C70.9353 87.1064 71.0207 86.6905 71.1062 86.2747C71.3455 85.1466 71.5734 84.0186 71.8069 82.8962C71.9095 82.4063 72.012 81.922 72.1089 81.4378C72.1431 81.2896 72.1716 81.1472 72.2 80.9991C72.576 79.1874 72.9521 77.5181 73.7383 75.8432C73.8294 75.6438 73.9206 75.4501 74.0117 75.2564C74.0573 75.1595 74.1029 75.057 74.1485 74.9601C74.5416 74.1169 74.929 73.2795 75.3164 72.4363C75.3166 72.4358 75.3168 72.4354 75.317 72.4349C75.3506 72.3622 75.3516 72.36 75.5158 72.0033C75.5728 71.878 75.6297 71.7583 75.6867 71.6273C75.7323 71.5247 75.7835 71.4222 75.8291 71.3139C76.0513 70.7214 76.0684 70.1403 76.0741 69.5136C76.0741 69.4339 76.0741 69.4339 76.0741 69.0237C76.0741 68.8528 76.0741 68.6762 76.0741 68.4995C76.0741 68.1292 76.0741 67.7589 76.0741 67.3943C76.0798 66.8138 76.0798 66.2333 76.0798 65.6584C76.0798 65.6578 76.0798 65.6572 76.0798 65.6567C76.0798 65.0926 76.0798 64.5343 76.0855 63.9703C76.0855 63.8849 76.0855 63.8849 76.0798 63.4519C76.0912 61.0933 76.7464 59.179 78.1934 57.316C79.3044 55.8747 80.3413 54.3877 81.3497 52.878C81.4123 52.7868 81.475 52.6899 81.5377 52.5988C85.5599 46.5712 89.2174 39.746 88.021 32.2714C88.0096 32.2087 88.0096 32.2087 87.9641 31.8954C87.269 27.9358 84.9161 24.6258 81.9251 22.0165C81.7713 21.8627 81.6231 21.7145 81.4693 21.5607C81.3155 21.4297 81.1674 21.2929 81.0135 21.1619C80.9053 21.0594 80.797 20.9625 80.6831 20.8543C80.4666 20.6606 80.2444 20.4669 80.0165 20.2789C79.7943 20.0965 79.5835 19.9085 79.3728 19.7148C78.353 18.7862 77.2021 18 76.057 17.2309C75.9772 17.1739 75.8975 17.1226 75.812 17.0657C71.8468 14.3994 71.8468 14.3994 71.2714 14.4962C71.2543 14.5703 71.2315 14.6444 71.2144 14.7241C71.3967 14.9975 71.5903 15.2595 71.784 15.5215L71.7841 15.5217C71.9038 15.687 72.0234 15.8522 72.1431 16.0231C72.3254 16.2738 72.5134 16.5301 72.6957 16.7808C76.5242 22.0051 79.1506 28.2492 78.165 34.8351C77.4015 39.4327 75.2594 44.1214 71.6702 47.1979C71.6607 47.2065 71.6512 47.215 71.6417 47.2235C71.5381 47.3167 71.4385 47.4063 71.3341 47.5055C70.2459 48.3658 69.1578 48.6621 67.7961 48.6222C66.6624 48.4627 65.8135 48.0183 64.9077 47.3289C60.8114 44.2069 56.7494 42.1502 51.5593 41.6147C51.4396 41.6033 51.3143 41.5862 51.1889 41.5748C46.6939 41.1817 41.9311 41.7058 37.8291 43.6657C37.7323 43.7112 37.6354 43.7568 37.5329 43.8024C35.7554 44.6684 34.1032 45.7565 32.5764 47.0099C31.2147 48.1208 29.95 48.5823 28.2009 48.5082C26.9761 48.2917 26.1329 47.6765 25.2384 46.8561C25.1473 46.7763 25.0504 46.6908 24.9593 46.6054C24.4351 46.1325 23.968 45.6426 23.5293 45.0899C23.4495 44.9988 23.3698 44.9076 23.29 44.8108C22.4069 43.6884 21.7005 42.4408 21.0795 41.1589C21.0339 41.0678 20.9883 40.9823 20.9428 40.8911C18.4816 35.8606 18.2708 30.2204 20.0426 24.9334C21.2276 21.612 23.0792 18.7178 25.1587 15.8921C25.9107 14.878 25.9107 14.878 25.979 14.6102C25.9221 14.5532 25.8651 14.4963 25.8081 14.4393C25.0333 14.4393 23.8825 15.4591 23.2444 15.8636Z" fill-rule="evenodd" clip-rule="evenodd" fill="white"/>
        <path d="M23.2444 15.8636C23.1305 15.9376 23.0108 16.0117 22.8912 16.0858C21.1308 17.2024 19.4102 18.3703 17.8321 19.7376C17.6954 19.8516 17.5644 19.9655 17.4276 20.0852C17.063 20.3985 16.7041 20.7232 16.3509 21.048C16.2768 21.1106 16.2027 21.179 16.1287 21.2417C15.4393 21.8456 14.7898 22.4837 14.1404 23.1331L13.8783 23.3952C13.4396 23.8282 13.0294 24.2669 12.6477 24.7511C12.5566 24.8594 12.4654 24.9619 12.3743 25.0702C9.38325 28.7505 8.70529 33.2399 9.05851 37.8546C9.38325 40.4639 10.3404 42.8965 11.4513 45.2609C11.4969 45.3634 11.5425 45.466 11.5937 45.5685C11.9356 46.2977 12.3116 47.0042 12.7047 47.7106C12.7731 47.8303 12.8357 47.9499 12.9041 48.0753C14.2543 50.5364 15.7982 52.895 17.4333 55.1739C17.4903 55.2594 17.553 55.3391 17.6099 55.4246C18.0372 56.0171 18.4702 56.5925 18.9146 57.1679C20.5155 59.2474 21.108 61.1616 21.1023 63.7709V64.8477V66.5397C21.1023 67.0867 21.108 67.6279 21.108 68.1748V68.6819C21.108 69.8669 21.2903 70.7727 21.7632 71.8666C21.803 71.9634 21.8429 72.0546 21.8885 72.1514C22.0252 72.4705 22.162 72.7838 22.2987 73.0971C22.3443 73.2111 22.3955 73.325 22.4468 73.4447C22.6918 74.003 22.9311 74.5556 23.1761 75.1139C23.2216 75.2108 23.2615 75.3076 23.3071 75.4102C23.421 75.678 23.5407 75.9457 23.6546 76.2078C23.7287 76.373 23.797 76.5382 23.8711 76.7091L23.8712 76.7094C23.9111 76.8005 23.9509 76.8915 23.9907 76.9883C24.3269 77.7688 24.5605 78.5265 24.7314 79.3583C24.7599 79.5178 24.794 79.683 24.8282 79.8483C24.8453 79.9336 24.8454 79.9339 24.9308 80.3781C24.9877 80.6515 25.0447 80.9306 25.1017 81.2097L25.1017 81.2099C25.1758 81.5973 25.2555 81.9847 25.3353 82.3778C25.4264 82.8564 25.5233 83.3406 25.6201 83.8249C25.6429 83.916 25.66 84.0129 25.6771 84.1097C25.8765 85.0783 26.0702 86.0525 26.2639 87.021C26.2924 87.1577 26.3209 87.3001 26.3494 87.4426C26.4177 87.7901 26.4918 88.1376 26.5602 88.4795C26.6 88.6618 26.6342 88.8441 26.6741 89.0321C26.8906 89.9493 26.8906 89.9493 27.2894 90.2684C27.3804 90.3821 27.4771 90.4959 27.5739 90.6097L27.5743 90.6102C27.8078 90.7754 28.0471 90.9406 28.2921 91.1001C28.3605 91.1457 28.3605 91.1457 28.708 91.3736C28.8447 91.4591 28.9758 91.5445 29.1125 91.6357C29.215 91.704 29.3176 91.7724 29.4258 91.8408C29.6993 92.0231 29.9785 92.1997 30.2519 92.3763C30.4399 92.4959 30.6222 92.6156 30.8102 92.7409C30.9071 92.7979 30.9982 92.8606 31.0951 92.9232L32.377 93.7607C32.8669 94.0798 33.3512 94.3931 33.8411 94.7121C34.126 94.9001 34.4108 95.0824 34.6957 95.2705C34.8837 95.3901 35.0717 95.5097 35.2597 95.6351C35.875 96.0339 36.4903 96.4384 37.1056 96.8372C37.5955 97.1562 38.0798 97.4696 38.5698 97.7886C38.8546 97.9766 39.1395 98.1589 39.4243 98.3469L39.4245 98.3471C39.6125 98.4667 39.8004 98.5862 39.9883 98.7115C40.6036 99.1103 41.2189 99.5148 41.8342 99.9136C42.3242 100.233 42.8084 100.546 43.2984 100.865C43.4864 100.99 43.6801 101.11 43.8681 101.235C43.9135 101.264 43.914 101.264 44.153 101.423C44.4378 101.606 44.7227 101.794 45.0075 101.976C45.0987 102.039 45.1955 102.096 45.2924 102.158C45.4861 102.289 45.6798 102.415 45.8735 102.54L46.4546 102.916C46.6825 103.064 46.9104 103.218 47.1383 103.377C47.8732 103.816 48.5512 103.947 49.3886 103.748C50.2603 103.377 51.0351 102.774 51.8156 102.249C52.1062 102.056 52.391 101.873 52.6873 101.691C53.1146 101.423 53.5305 101.144 53.9521 100.865C54.2255 100.688 54.499 100.506 54.7725 100.33C55.1257 100.102 55.4732 99.8738 55.8207 99.6459C56.5101 99.1958 57.1937 98.7514 57.8831 98.3013C58.0996 98.1589 58.3218 98.0165 58.5383 97.8741L62.4693 95.3103C62.5775 95.242 62.6858 95.1679 62.7997 95.0938C63.0162 94.9571 63.2327 94.8147 63.4435 94.6723C64.0246 94.2962 64.6 93.9202 65.1754 93.5442C65.9728 93.0203 66.7701 92.502 67.5674 91.9838L67.5683 91.9832C67.7904 91.8351 68.0126 91.6926 68.2348 91.5445C68.4969 91.3793 68.7533 91.2084 69.0153 91.0432C69.3344 90.821 69.6249 90.5988 69.9041 90.3253V90.2114C69.9781 90.1715 70.0522 90.1373 70.132 90.0974C70.4339 89.6075 70.5251 89.089 70.6447 88.5307C70.6618 88.4282 70.6846 88.3256 70.7074 88.2174C70.753 87.9838 70.8042 87.7559 70.8498 87.5223L71.1062 86.2747C71.3455 85.1466 71.5734 84.0186 71.8069 82.8962C71.9095 82.4063 72.012 81.922 72.1089 81.4378C72.1431 81.2896 72.1716 81.1472 72.2 80.9991C72.576 79.1874 72.9521 77.5181 73.7383 75.8432C73.8294 75.6438 73.9206 75.4501 74.0117 75.2564C74.0573 75.1595 74.1029 75.057 74.1485 74.9601C74.5416 74.1169 74.929 73.2795 75.3164 72.4363L75.317 72.4349C75.3506 72.3622 75.3516 72.36 75.5158 72.0033C75.5728 71.878 75.6297 71.7583 75.6867 71.6273C75.7323 71.5247 75.7835 71.4222 75.8291 71.3139C76.0513 70.7214 76.0684 70.1403 76.0741 69.5136V69.0237V68.4995V67.3943C76.0798 66.8138 76.0798 66.2333 76.0798 65.6584V65.6567C76.0798 65.0926 76.0798 64.5343 76.0855 63.9703C76.0855 63.8849 76.0855 63.8849 76.0798 63.4519C76.0912 61.0933 76.7464 59.179 78.1934 57.316C79.3044 55.8747 80.3413 54.3877 81.3497 52.878C81.4123 52.7868 81.475 52.6899 81.5377 52.5988C85.5599 46.5712 89.2174 39.746 88.021 32.2714C88.0096 32.2087 88.0096 32.2087 87.9641 31.8954C87.269 27.9358 84.9161 24.6258 81.9251 22.0165L81.4693 21.5607C81.3155 21.4297 81.1674 21.2929 81.0135 21.1619C80.9053 21.0594 80.797 20.9625 80.6831 20.8543C80.4666 20.6606 80.2444 20.4669 80.0165 20.2789C79.7943 20.0965 79.5835 19.9085 79.3728 19.7148C78.353 18.7862 77.2021 18 76.057 17.2309C75.9772 17.1739 75.8975 17.1226 75.812 17.0657C71.8468 14.3994 71.8468 14.3994 71.2714 14.4962C71.2543 14.5703 71.2315 14.6444 71.2144 14.7241C71.3967 14.9975 71.5903 15.2595 71.784 15.5215L71.7841 15.5217C71.9038 15.687 72.0234 15.8522 72.1431 16.0231C72.3254 16.2738 72.5134 16.5301 72.6957 16.7808C76.5242 22.0051 79.1506 28.2492 78.165 34.8351C77.4015 39.4327 75.2594 44.1214 71.6702 47.1979L71.6417 47.2235C71.5381 47.3167 71.4385 47.4063 71.3341 47.5055C70.2459 48.3658 69.1578 48.6621 67.7961 48.6222C66.6624 48.4627 65.8135 48.0183 64.9077 47.3289C60.8114 44.2069 56.7494 42.1502 51.5593 41.6147C51.4396 41.6033 51.3143 41.5862 51.1889 41.5748C46.6939 41.1817 41.9311 41.7058 37.8291 43.6657C37.7323 43.7112 37.6354 43.7568 37.5329 43.8024C35.7554 44.6684 34.1032 45.7565 32.5764 47.0099C31.2147 48.1208 29.95 48.5823 28.2009 48.5082C26.9761 48.2917 26.1329 47.6765 25.2384 46.8561C25.1473 46.7763 25.0504 46.6908 24.9593 46.6054C24.4351 46.1325 23.968 45.6426 23.5293 45.0899C23.4495 44.9988 23.3698 44.9076 23.29 44.8108C22.4069 43.6884 21.7005 42.4408 21.0795 41.1589C21.0339 41.0678 20.9883 40.9823 20.9428 40.8911C18.4816 35.8606 18.2708 30.2204 20.0426 24.9334C21.2276 21.612 23.0792 18.7178 25.1587 15.8921C25.9107 14.878 25.9107 14.878 25.979 14.6102L25.8081 14.4393C25.0333 14.4393 23.8825 15.4591 23.2444 15.8636Z" fill="white"/>
        </svg>]],
            vector2d(98, 34)),
        user      = svg.load(
            [[<svg width="416" height="504" viewBox="0 0 416 504" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M208 240C223.759 240 239.363 236.896 253.922 230.866C268.481 224.835 281.71 215.996 292.853 204.853C303.996 193.71 312.835 180.481 318.866 165.922C324.896 151.363 328 135.759 328 120C328 104.241 324.896 88.6371 318.866 74.078C312.835 59.5189 303.996 46.2902 292.853 35.1472C281.71 24.0042 268.481 15.165 253.922 9.13445C239.363 3.10389 223.759 -2.34822e-07 208 0C192.241 -2.34822e-07 176.637 3.10389 162.078 9.13445C147.519 15.165 134.29 24.0042 123.147 35.1472C112.004 46.2902 103.165 59.5189 97.1345 74.078C91.1039 88.6371 88 104.241 88 120C88 135.759 91.1039 151.363 97.1345 165.922C103.165 180.481 112.004 193.71 123.147 204.853C134.29 215.996 147.519 224.835 162.078 230.866C176.637 236.896 192.241 240 208 240ZM178.3 296C79.8 296 0 375.8 0 474.3C0 490.7 13.3 504 29.7 504H386.3C402.7 504 416 490.7 416 474.3C416 375.8 336.2 296 237.7 296H178.3Z" fill="white"/></svg>]],
            vector2d(12, 14)),
        clock     = svg.load(
            [[<svg width="18" height="18" viewBox="0 0 18 18" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M9 0.28125C4.18359 0.28125 0.28125 4.18359 0.28125 9C0.28125 13.8164 4.18359 17.7188 9 17.7188C13.8164 17.7188 17.7188 13.8164 17.7188 9C17.7188 4.18359 13.8164 0.28125 9 0.28125ZM11.0074 12.5895L7.90664 10.3359C7.79766 10.2551 7.73438 10.1285 7.73438 9.99492V4.07812C7.73438 3.84609 7.92422 3.65625 8.15625 3.65625H9.84375C10.0758 3.65625 10.2656 3.84609 10.2656 4.07812V8.91914L12.498 10.5434C12.6879 10.6805 12.7266 10.9441 12.5895 11.134L11.598 12.498C11.4609 12.6844 11.1973 12.7266 11.0074 12.5895Z" fill="white"/></svg>]],
            vector2d(14, 14)),
        framerate = svg.load(
            [[<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512"><path fill="currentColor" d="M192 80c0-26.5 21.5-48 48-48l32 0c26.5 0 48 21.5 48 48l0 352c0 26.5-21.5 48-48 48l-32 0c-26.5 0-48-21.5-48-48l0-352zM0 272c0-26.5 21.5-48 48-48l32 0c26.5 0 48 21.5 48 48l0 160c0 26.5-21.5 48-48 48l-32 0c-26.5 0-48-21.5-48-48L0 272zM432 96l32 0c26.5 0 48 21.5 48 48l0 288c0 26.5-21.5 48-48 48l-32 0c-26.5 0-48-21.5-48-48l0-288c0-26.5 21.5-48 48-48z"/></svg>]],
            vector2d(14, 14)),
        branch    = svg.load(
            [[<svg width="11" height="14" viewBox="0 0 11 14" fill="none" xmlns="http://www.w3.org/2000/svg">
            <path d="M5.90625 0.652439C5.90625 0.00165803 5.06816 -0.243615 4.69902 0.295877C1.3125 5.24592 6.125 5.46877 6.125 7.87502C6.125 8.84928 5.32902 9.6376 4.35176 9.62474C3.39008 9.61244 2.625 8.81072 2.625 7.84904V5.51088C2.625 4.91752 1.90121 4.62959 1.49215 5.0597C0.760156 5.82861 0 7.14576 0 8.75002C0 11.6449 2.35512 14 5.25 14C8.14488 14 10.5 11.6449 10.5 8.75002C10.5 4.09365 5.90625 3.47267 5.90625 0.652439Z" fill="#FFC888"/>
            </svg>]],
            vector2d(11, 14)),
    }

    icons.slowdown = {
        walk = svg.load(
            [[<svg width="9" height="14" viewBox="0 0 9 14" fill="none" xmlns="http://www.w3.org/2000/svg">
            <path d="M5.68682 2.625C6.41143 2.625 6.99932 2.03711 6.99932 1.3125C6.99932 0.587891 6.41143 0 5.68682 0C4.96221 0 4.37432 0.587891 4.37432 1.3125C4.37432 2.03711 4.96221 2.625 5.68682 2.625ZM8.2708 6.70195L7.63369 6.3793L7.36846 5.57539C6.9665 4.35586 5.84541 3.50273 4.57393 3.5C3.58955 3.49727 3.04541 3.77617 2.02275 4.18906C1.43213 4.42695 0.948145 4.87812 0.66377 5.45234L0.480566 5.82422C0.267285 6.25625 0.439551 6.78125 0.868848 6.99726C1.29541 7.21328 1.81494 7.03828 2.03096 6.60625L2.21416 6.23437C2.30986 6.04297 2.46846 5.89258 2.66533 5.81328L3.39814 5.51797L2.98252 7.17773C2.84033 7.74648 2.99346 8.35078 3.38994 8.78555L5.02783 10.5738C5.22471 10.7898 5.36416 11.0496 5.43525 11.3312L5.93565 13.3355C6.05322 13.8031 6.529 14.0902 6.99658 13.9727C7.46416 13.8551 7.75127 13.3793 7.63369 12.9117L7.02666 10.4781C6.95557 10.1965 6.81611 9.93398 6.61924 9.7207L5.3751 8.36172L5.84541 6.4832L5.9958 6.93437C6.14072 7.37461 6.45244 7.73828 6.8626 7.94609L7.49971 8.26875C7.92627 8.48477 8.4458 8.30976 8.66182 7.87773C8.87236 7.44844 8.7001 6.91797 8.2708 6.70195ZM2.01182 10.5492C1.92432 10.7707 1.79307 10.9703 1.62354 11.1371L0.256348 12.507C-0.0854492 12.8488 -0.0854492 13.4039 0.256348 13.7457C0.598145 14.0875 1.15049 14.0875 1.49229 13.7457L3.1165 12.1215C3.2833 11.9547 3.41455 11.7551 3.50479 11.5336L3.87393 10.6094C2.36182 8.96055 2.81572 9.4664 2.57783 9.14102L2.01182 10.5492Z" fill="white"/>
            </svg>]],
            vector2d(9, 14)),
    }
end

local assets = {}; do
    ffi.cdef [[
        int CreateDirectoryA(const char* path, void* attributes);
    ]]

    local LINK      = "https://github.com/emptyspotify/demonside-files/raw/refs/heads/main/"

    local root      = fs.game_dir():gsub("[\\/]+$", "")
    local game      = root:match("^(.-[\\/]game)[\\/]") or (root:match("[\\/]game$") and root) or root .. "\\game"
    local PARTICLES = game .. "\\csgo\\bin\\"

    local list      = {
        { name = "falling_ember1.vpcf_c", particle = true },
        { name = "falling_ember2.vpcf_c", particle = true },
        { name = "falling_snow1.vpcf_c",  particle = true },
        { name = "nomove_stars.vpcf_c",   particle = true },
        {
            name     = "smallest_pixel-7.ttf",
            on_ready = function()
                fonts.pixel = render.load_font("smallest_pixel-7.ttf", 10)
                return fonts.pixel ~= nil
            end,
        },
    }

    local pending   = {}

    assets.log      = {}
    assets.errors   = {}
    assets.failed   = false

    local function exists(asset)
        if not asset.particle then
            return fs.exists(asset.name)
        end

        local handle = io.open(PARTICLES .. asset.name, "rb")
        if handle then
            handle:close()
        end

        return handle ~= nil
    end

    local function write(asset, body)
        if not asset.particle then
            return fs.write(asset.name, body)
        end

        ffi.C.CreateDirectoryA(PARTICLES, nil)

        local handle = io.open(PARTICLES .. asset.name, "wb")
        if not handle then
            return false
        end

        handle:write(body)
        handle:close()

        return true
    end

    local function push(...)
        assets.log[#assets.log + 1] = { ... }
    end

    local function fail(asset, reason)
        asset.done = true

        logger.error(f("failed to load %s: %s", asset.name, reason))
        assets.errors[#assets.errors + 1] = { { "failed ", "error" }, { asset.name } }

        if not assets.failed then
            assets.failed = true
            console.execute("showconsole")
        end
    end

    local function ready(asset)
        if not exists(asset) then
            return fail(asset, "file is missing")
        end

        if asset.on_ready and not asset.on_ready() then
            return fail(asset, "file is broken")
        end

        asset.done = true
    end

    function assets.progress()
        local total = 0

        for _, asset in ipairs(list) do
            total = total + (asset.done and 1 or asset.request and asset.request.progress or 0)
        end

        return total / #list
    end

    function assets.load()
        push({ "initializing " }, { script.name, "accent" })

        for _, asset in ipairs(list) do
            if exists(asset) then
                ready(asset)
            else
                pending[#pending + 1] = asset
            end
        end

        if #pending > 0 then
            push({ f("downloading %d file%s", #pending, #pending == 1 and "" or "s") })
        else
            push({ "loading " }, { "assets", "accent" })
        end

        for _, asset in ipairs(pending) do
            asset.request = http.get(LINK .. asset.name, function(body, status)
                if not body then
                    return fail(asset, status == 0 and "no response" or f("http %d", status))
                end

                if not write(asset, body) then
                    return fail(asset, "write failed")
                end

                logger.info(f("downloaded %s", asset.name))
                ready(asset)
            end)
        end

        push({ "welcome back, " }, { script.user, "accent" })
        push({ "build " }, { script.build, "accent" })
    end
end

local maps = {}; do
    maps.list = {
        { "de_ancient",  "Ancient" },
        { "de_anubis",   "Anubis" },
        { "de_dust2",    "Dust II" },
        { "de_inferno",  "Inferno" },
        { "de_mirage",   "Mirage" },
        { "de_nuke",     "Nuke" },
        { "de_overpass", "Overpass" },
        { "de_train",    "Train" },
        { "de_vertigo",  "Vertigo" },
        { "cs_office",   "Office" },
        { "cs_italy",    "Italy" },
        { "de_basalt",   "Basalt" },
        { "de_edin",     "Edin" },
        { "de_palais",   "Palais" },
        { "de_whistle",  "Whistle" },
        { "de_thera",    "Thera" },
        { "de_mills",    "Mills" },
        { "de_assembly", "Assembly" },
        { "de_memento",  "Memento" },
        { "de_jura",     "Jura" },
        { "de_grail",    "Grail" },
        { "de_brewery",  "Brewery" },
        { "de_dogtown",  "Dogtown" },
        { "cs_agency",   "Agency" },
        { "ar_shoots",   "Shoots" },
        { "ar_baggage",  "Baggage" },
        { "ar_pool_day", "Pool Day" },
    }

    maps.names = {}
    maps.keys = {}

    for _, map in ipairs(maps.list) do
        maps.names[map[1]] = map[2]
        maps.keys[map[2]]  = map[1]
    end

    function maps.name(map)
        return maps.names[map] or map
    end

    function maps.current()
        local map = engine.level_name_short():lower()
        return map ~= "" and map or nil
    end
end

local environment = {}; do
    local function find(...)
        return pui.find(locales.visuals, locales.world, locales.environment, ...)
    end

    environment.SKYBOXES       = {
        "Default", "Cloudy", "Night", "Overcast", "Dust II", "Mirage", "Nuke", "Vertigo", "Italy", "Office", "Baggage"
    }

    environment.modulation     = find(locales.scene, "World Modulation")
    environment.world          = find("World Modulation", "World")
    environment.clouds         = find("World Modulation", "Clouds")
    environment.sun            = find("World Modulation", "Sun")
    environment.skybox         = find("World Modulation", "Skybox")
    environment.skybox_color   = find("World Modulation", "Skybox", "Color")
    environment.hide_effects   = find(locales.scene, "Hide Effects")

    environment.fog            = find(locales.atmosphere, "Fog")
    environment.fog_color      = find("Fog", "Color")
    environment.fog_strength   = find("Fog", "Strength")
    environment.fog_start      = find("Fog", "Start Distance")
    environment.fog_end        = find("Fog", "End Distance")

    environment.dof            = find(locales.post_processing, "Depth of Field")
    environment.dof_near       = find("Depth of Field", "Near Blur")
    environment.dof_far        = find("Depth of Field", "Far Blur")

    environment.lighting       = find(locales.atmosphere, "Lighting")
    environment.light_color    = find("Lighting", "Color")
    environment.brightness     = find("Lighting", "Brightness")
    environment.direction      = find("Lighting", "Direction")
    environment.pitch          = find("Lighting", "Pitch")
    environment.yaw            = find("Lighting", "Yaw")

    environment.wetness        = find(locales.atmosphere, "Wetness")
    environment.wetness_local  = find("Wetness", "Local Only")
    environment.wetness_power  = find("Wetness", "Intensity")
    environment.wetness_speed  = find("Wetness", "Speed")

    environment.bloom          = find(locales.post_processing, "Bloom")
    environment.bloom_strength = find("Bloom", "Strength")
    environment.bloom_area     = find("Bloom", "Area")
    environment.bloom_softness = find("Bloom", "Softness")

    environment.effects        = { "Fog", "Lighting", "Shadows", "Flash", "Decals", "Particles", "Model Occlusion" }
    environment.flags          = {
        Fog = 0x10ULL,
        Lighting = 0x08ULL,
        Shadows = 0x40ULL,
        Flash = 0x01ULL,
        Decals = 0x04ULL,
        Particles = 0x20ULL,
        ["Model Occlusion"] = 0x80ULL
    }
end

local menu = {}; do
    pui.init(script.name)

    local home = pui.create("Home"); do
        local welcome = home:section("Welcome", 0); do
            welcome:label(f("Welcome back, %s", script.user))
            welcome:label(f("Build: %s", script.build))
            welcome:button("Join Discord", function() discord.join(script.discord) end)
        end

        local configs = home:section("Configuration", 1); do
            configs:button("Export to clipboard", function() config.export(menu) end)
            configs:button("Import from clipboard", function() config.import(menu) end)
        end

        home.welcome = welcome
        home.configs = configs
    end

    local ambience = pui.create("Ambience"); do
        local column = ambience:column(0); do
            ambience.master        = column:checkbox("Ambience", true)
            ambience.map_selection = column:list("Map Selection", { "Global" }):max_count(8)
            ambience.saved         = column:input_string("Saved Maps", ""):visible_if(function() return false end)
        end

        local sections = {}

        local function selected()
            local item = ambience.map_selection:get()
            return maps.keys[item] or item
        end

        local function saved()
            local list = {}

            for map in ambience.saved:get():gmatch("[^,]+") do
                list[#list + 1] = map
            end

            return list
        end

        local function items(saved_maps)
            local list, added = { "Global" }, {}

            for _, map in ipairs(saved_maps) do
                added[map] = true
            end

            for _, map in ipairs(maps.list) do
                if added[map[1]] then
                    list[#list + 1] = map[2]
                    added[map[1]] = nil
                end
            end

            for _, map in ipairs(saved_maps) do
                if added[map] then
                    list[#list + 1] = map
                end
            end

            return list
        end

        local function defaults()
            local hidden = environment.hide_effects:get() or 0ULL
            local removals = {}

            for name, flag in pairs(environment.flags) do
                if bit.band(hidden, flag) ~= 0ULL then
                    removals[#removals + 1] = name
                end
            end

            return {
                modulation   = environment.modulation:get() or false,
                world        = environment.world:get() or color(29, 37, 48),
                clouds       = environment.clouds:get() or color(255, 255, 255, 0),
                sun          = environment.sun:get() or color(255, 255, 255),
                skybox       = environment.SKYBOXES[(environment.skybox:get() or 0) + 1],
                skybox_color = environment.skybox_color:get() or color(255, 255, 255),
                fog          = environment.fog:get() or false,
                fog_color    = environment.fog_color:get() or color(255, 255, 255),
                fog_strength = environment.fog_strength:get() or 50,
                fog_start    = environment.fog_start:get() or 11.43,
                fog_end      = environment.fog_end:get() or 125,
                dof          = environment.dof:get() or false,
                dof_near     = environment.dof_near:get() or -100,
                dof_far      = environment.dof_far:get() or 2000,
                lighting     = environment.lighting:get() or false,
                light_color  = environment.light_color:get() or color(255, 255, 255),
                brightness   = environment.brightness:get() or 1,
                direction    = environment.direction:get() or false,
                pitch        = environment.pitch:get() or 45,
                yaw          = environment.yaw:get() or 0,
                wetness      = environment.wetness:get() or false,
                local_only   = environment.wetness_local:get() ~= false,
                intensity    = environment.wetness_power:get() or 150,
                speed        = environment.wetness_speed:get() or 1,
                removals     = removals,
            }
        end

        local function copy(from, to)
            for key, value in pairs(from) do
                local target = type(key) == "string" and key:sub(1, 2) ~= "__" and rawget(to, key)

                if type(target) == "table" and type(value) == "table" then
                    config.copy_value(value, target)
                    copy(value, target)
                end
            end
        end

        local function fog_distance(gear, name, default, limit)
            -- Read the old integer control once. A separate ID keeps old saved
            -- values in game units from being clamped as metres on reload.
            local old = gear:slider_int(name, -1, -1, 5000)
            local units = old:get()
            old:remove()
            if units >= 0 then default = units * 0.0254 end
            return gear:slider_float(name, clamp(default, 0, limit), 0, limit, name .. "_m"):format("%.1f m")
        end

        local function add_removals(section, defaults)
            local old = section:multicombo("Removals", { "Fog", "Lighting", "Shadows" }, defaults)
            local initial = old:get()
            old:remove()
            for _, name in ipairs(defaults) do
                if name ~= "Fog" and name ~= "Lighting" and name ~= "Shadows" then
                    initial[#initial + 1] = name
                end
            end
            -- Read the previous layout by name, then discard its obsolete positions.
            local legacy = { unpack(environment.effects) }
            table.insert(legacy, 5, "Unused")
            local previous = section:multicombo("Removals", legacy, initial, "Removals_v2")
            initial = previous:get()
            previous:remove()
            local removals = section:multicombo("Removals", environment.effects, initial, "Removals_v3")
            section.removals = removals
            -- The last edit wins. An active override takes precedence on load.
            local function unhide(name)
                if not removals:get(name) then return end
                local selected = removals:get()
                for i, item in ipairs(selected) do
                    if item == name then
                        table.remove(selected, i); break
                    end
                end
                removals:set(selected)
            end
            local overrides = { Fog = section.fog, Lighting = section.lighting }
            function section.__normalize()
                for name, toggle in pairs(overrides) do
                    if toggle:get() then unhide(name) end
                end
            end

            section.__normalize()
            for name, toggle in pairs(overrides) do
                toggle:set_callback(function(on) if on then unhide(name) end end)
            end
            removals:set_callback(function()
                for name, toggle in pairs(overrides) do
                    if removals:get(name) and toggle:get() then toggle:set(false) end
                end
            end)
        end

        function ambience:add(map_name)
            local map = maps.name(map_name)
            local value = defaults()

            local section = ambience:section(map_name, 1, map):visible_if(function()
                return selected() == map_name
            end)

            section.enable = section:checkbox(map, map == "Global")

            section.override_dof = section:checkbox("Override DoF", value.dof, function(gear)
                return {
                    near_blurry = gear:slider_int("Near Blurry", value.dof_near, -300, 300),
                    far_blurry = gear:slider_int("Far Blurry", value.dof_far, -200, 2000)
                }
            end)

            section.sky = section:checkbox("Override Sky", value.modulation, function(gear)
                return {
                    clouds = gear:color_edit("Clouds", value.clouds),
                    sun    = gear:color_edit("Sun", value.sun),
                    skybox = gear:combo("Skybox", environment.SKYBOXES, value.skybox, value.skybox_color),
                }
            end)

            section.fog = section:checkbox("Override Fog", value.fog, function(gear)
                return {
                    color    = gear:color_edit("Color", value.fog_color),
                    strength = gear:slider_int("Strength", value.fog_strength, 0, 100):format("%d%%"),
                    start    = fog_distance(gear, "Start Distance", value.fog_start, 100),
                    finish   = fog_distance(gear, "End Distance", value.fog_end, 125),
                }
            end)

            section.lighting = section:checkbox("Override Lighting", value.lighting, function(gear)
                local light_color = gear:color_edit("Color", value.light_color)
                local brightness  = gear:slider_float("Brightness", value.brightness, 0.1, 8):format("%.1fx")
                local direction   = gear:checkbox("Direction", value.direction)
                local pitch       = gear:slider_float("Pitch", value.pitch, -90, 90):format("%.0f°")
                local yaw         = gear:slider_float("Yaw", value.yaw, 0, 360):format("%.0f°")

                pitch:visible_if(function() return direction:get() end)
                yaw:visible_if(function() return direction:get() end)

                return {
                    color      = light_color,
                    brightness = brightness,
                    direction  = direction,
                    pitch      = pitch,
                    yaw        = yaw,
                }
            end)

            section.nightmode = section:checkbox("Nightmode", value.modulation, value.world)

            section.weather = section:checkbox("Weather", value.wetness, function(gear)
                local effect  = gear:combo("Effect", { "None", "Ash", "Snow", "Rain", "Stars" }, "None")
                local density = gear:slider_int("Density", 10, 0, 100):format("%d%%")

                gear:separator()

                local surface           = gear:combo("Surface", { "None", "Frost", "Wetness" },
                    value.wetness and "Wetness" or "None")
                local intensity         = gear:slider_int("Intensity", 50, 0, 100):format("%d%%")
                local wetness_intensity = gear:slider_int("Intensity", value.intensity, 0, 300, "Wetness Intensity")
                    :format("%d%%")
                local speed             = gear:slider_float("Speed", value.speed, 0, 5):format("%.1fx")
                local local_only        = gear:checkbox("Local Only", value.local_only)

                density:visible_if(function() return effect:get() ~= "None" end)
                intensity:visible_if(function() return surface:get() == "Frost" end)
                wetness_intensity:visible_if(function() return surface:get() == "Wetness" end)
                local_only:visible_if(function() return surface:get() ~= "None" end)
                speed:visible_if(function() return surface:get() == "Wetness" end)

                return {
                    effect            = effect,
                    density           = density,
                    surface           = surface,
                    intensity         = intensity,
                    wetness_intensity = wetness_intensity,
                    local_only        = local_only,
                    speed             = speed,
                }
            end)

            section.bloom = section:checkbox("Bloom", environment.bloom:get() or false, function(gear)
                return {
                    strength = gear:slider_int("Strength", environment.bloom_strength:get() or 100, 0, 300):format(
                        "%d%%"),
                    area = gear:slider_int("Area", environment.bloom_area:get() or 50, 0, 100):format("%d%%"),
                    softness = gear:slider_int("Softness", environment.bloom_softness:get() or 50, 0, 100):format("%d%%"),
                }
            end)

            add_removals(section, value.removals)

            for key, item in pairs(section) do
                if type(item) == "table" and item.__control and key ~= "enable" then
                    item:disabled_if(function()
                        return not section.enable:get()
                    end)
                end
            end

            sections[map_name] = section
            return section
        end

        function ambience:remove(map_name)
            sections[map_name]:remove()
            sections[map_name] = nil
        end

        local function sync()
            local list, wanted = saved(), {}

            for _, map in ipairs(list) do
                wanted[map] = true

                if not sections[map] then
                    ambience:add(map)
                end
            end

            for map in pairs(sections) do
                if map ~= "Global" and not wanted[map] then
                    ambience:remove(map)
                end
            end

            ambience.map_selection:update(items(list))
        end

        local manage = ambience:section("Maps", 0); do
            manage:button("Add Current Map", function()
                local map = maps.current()
                if not map or sections[map] then
                    return
                end

                local list = saved()
                list[#list + 1] = map
                ambience.saved:set(table.concat(list, ","))

                sync()
                copy(sections.Global, sections[map])
                ambience.map_selection:set(maps.name(map))
            end)

            manage:button("Remove Selected Map", function()
                local map = selected()
                if map == "Global" or not sections[map] then
                    return
                end

                local list = {}

                for _, key in ipairs(saved()) do
                    if key ~= map then
                        list[#list + 1] = key
                    end
                end

                ambience.saved:set(table.concat(list, ","))
                sync()
            end)
        end

        ambience:add("Global")
        sync()

        ambience.__sync = sync
        ambience.saved:set_callback(sync)
        ambience.sections = sections
    end

    local visuals = pui.create("Visualization"); do
        local style = visuals:section("Style", 1); do
            style.accent = style:checkbox("Accent", true, color(255, 200, 136))
        end

        local in_game = visuals:section("In Game", 0); do
            in_game.crosshair      = in_game:checkbox("Crosshair Indicators")
            in_game.damage         = in_game:checkbox("Damage Indicator")
            in_game.scope          = in_game:checkbox("Transparency in Scope", false, function(gear)
                return {
                    alpha = gear:slider_int("Transparency", 50, 0, 100):format("%d%%"),
                }
            end)
            in_game.kill_effect    = in_game:checkbox("Kill Effect", false, function(gear)
                return {
                    effect = gear:list("Effect",
                        { "Molotov Explosion", "Explosion C4", "Explosion Falling", "Explosion Splash", "Taser" }),
                }
            end)
            in_game.hands_in_scope = in_game:checkbox("Hands in Scope")
        end

        local widgets = visuals:section("Widgets", 1); do
            widgets.watermark  = widgets:checkbox("Watermark", true, function(gear)
                local position = gear:combo("Position", { "Top", "Bottom" })
                local fields   = gear:multicombo("Fields", { "Branch", "Time", "Username", "Framerate" },
                    { "Branch", "Time", "Username" }):required()
                local username = gear:input_string("Username", "")

                username:visible_if(function()
                    return fields:get("Username")
                end)


                return {
                    position = position,
                    fields   = fields,
                    username = username,
                }
            end)
            widgets.hotkeys    = widgets:checkbox("Hotkeys", false):disabled(true)
            widgets.spectators = widgets:checkbox("Spectators", false):disabled(true)
            widgets.slowdown   = widgets:checkbox("Slowdown Warning", false)
        end

        local positions = visuals:section("Windows", 1):visible_if(function() return false end); do
            windows:set_group(positions)
        end

        visuals.style     = style
        visuals.in_game   = in_game
        visuals.widgets   = widgets
        visuals.positions = positions
    end

    local misc = pui.create("Miscellaneous"); do
        local main = misc:section("Main", 1); do
            main.removals          = main:multicombo("Removals", { "Team Intro" })
            main.auto_focus        = main:checkbox("Auto Focus"):tooltip("Automatically change window focus to CS2")
            main.console_modifiers = main:label("Console Modifiers", function(gear)
                return {
                    customization = gear:checkbox("Customization", false, function(c_gear)
                        return {
                            header = c_gear:color_edit("Header", color(52, 52, 52, 220)),
                            body = c_gear:color_edit("Body", color(35, 35, 35, 180)),
                            footer = c_gear:color_edit("Footer", color(20, 20, 20, 200)),
                            blur = c_gear:checkbox("Blur", true),
                            shadow = c_gear:checkbox("Shadow", true, function(s_gear)
                                return {
                                    color = s_gear:color_edit("Color", color(0, 0, 0, 192)),
                                    blur = s_gear:slider_int("Blur", 24, 0, 64):format("%d px"),
                                    size = s_gear:slider_int("Size", 3, 0, 24):format("%d px")
                                }
                            end)
                        }
                    end),
                    filter = gear:checkbox("Filter", true)
                }
            end)
            main.panorama          = main:multicombo("Panorama", { "Hide Advertisements", "Auto Unmute" })
            main.ragdolls          = main:checkbox("Ragdolls", false, function(gear)
                local mode     = gear:combo("Mode", { "Custom", "Remove" }, "Custom")
                local gravity  = gear:slider_int("Gravity", 100, -200, 150):format("%d%%")
                local friction = gear:slider_int("Friction", 60, 0, 100):format("%d%%")

                gravity:visible_if(function() return mode:get() == "Custom" end)
                friction:visible_if(function() return mode:get() == "Custom" end)

                return {
                    mode     = mode,
                    gravity  = gravity,
                    friction = friction,
                }
            end)
            main.unlock_fire       = main:checkbox("Unlock Fire on Reload", false, function(gear)
                return {
                    auto_fire = gear:checkbox("Auto Fire", true):tooltip(
                        "Fires immediately once the magazine is inserted, canceling the reload animation"),
                }
            end):tooltip("Works only when you have at least 1 bullet in the magazine")
        end

        local movement = misc:section("Movement", 0); do
            movement.ladder_dropper = movement:checkbox("Ladder Dropper"):tooltip(
                "Jump while descending a ladder to drop down instantly")
            movement.ladder_flying  = movement:checkbox("Prevent Ladder Flying"):tooltip(
                "Turn off fast ladder at the top so you don't fly up")
        end


        misc.main     = main
        misc.movement = movement
    end

    menu.home     = home
    menu.ambience = ambience
    menu.visuals  = visuals
    menu.misc     = misc
end

local ambience = {}; do
    local tab      = menu.ambience
    local sections = tab.sections

    local HIDDEN   = 0ULL
    for _, flag in pairs(environment.flags) do HIDDEN = bit.bor(HIDDEN, flag) end
    local WHITE   = color(255, 255, 255)

    local applied = {}

    local function pick(condition, value)
        if condition then
            return value
        end
    end

    local function enabled(element)
        if element and element:get() then
            return element
        end
    end

    local function signature(value)
        if value == nil then
            return
        end

        local kind = type(value)
        if kind == "boolean" or kind == "number" or kind == "string" or kind == "cdata" then
            return tostring(value)
        end

        return f("%d %d %d %d", value.r, value.g, value.b, value.a)
    end

    local function apply(reference, value)
        local id = signature(value)
        if applied[reference] == id then
            return
        end

        if value ~= nil and reference.__original == nil and not reference:object() then return end
        if type(value) == "table" then value = color(value.r, value.g, value.b, value.a) end
        reference:override(value)
        applied[reference] = id
    end

    -- Merge only the flags owned by Ambience, including when restoring them.
    local original_flags, last_flags
    local function apply_removals(profile)
        local flags
        if profile then
            flags = 0ULL
            for _, name in ipairs(profile.removals:get()) do
                flags = bit.bor(flags, environment.flags[name])
            end
        end
        if flags == last_flags then return end
        local current = environment.hide_effects:get()
        if current == nil then return end
        original_flags = original_flags or bit.band(current, HIDDEN)
        local mask = bit.bor(bit.band(current, bit.bnot(HIDDEN)), flags or original_flags)
        if current ~= mask then environment.hide_effects:set(mask) end
        last_flags = flags
        if not profile then original_flags = nil end
    end

    local function skybox(name)
        for i, item in ipairs(environment.SKYBOXES) do
            if item == name then
                return i - 1
            end
        end
    end

    function ambience.profile()
        if not tab.master:get() then
            return
        end

        local map = maps.current()
        local section = map and sections[map]
        if section and section.enable:get() then
            return section
        end

        local global = sections.Global
        return global.enable:get() and global or nil
    end

    function ambience.weather()
        local profile = ambience.profile()
        return enabled(profile and profile.weather)
    end

    function ambience.surface(effect)
        local weather = ambience.weather()
        return pick(weather and weather.surface:get() == effect, weather)
    end

    function ambience.update()
        local profile = ambience.profile()
        local sky     = enabled(profile and profile.sky)
        local fog     = enabled(profile and profile.fog)
        local light   = enabled(profile and profile.lighting)
        local night   = enabled(profile and profile.nightmode)
        local dof     = enabled(profile and profile.override_dof)
        local wetness = ambience.surface("Wetness")

        local function state(element)
            return pick(profile, element ~= nil)
        end

        local function either(element, value, neutral)
            if element then
                return value
            end

            return pick(profile, neutral)
        end

        local bloom = enabled(profile and profile.bloom)
        apply(environment.bloom, state(bloom))
        apply(environment.bloom_strength, bloom and bloom.strength:get())
        apply(environment.bloom_area, bloom and bloom.area:get())
        apply(environment.bloom_softness, bloom and bloom.softness:get())

        apply(environment.modulation, state(sky or night))
        apply(environment.skybox, either(sky, sky and skybox(sky.skybox:get()), 0))
        apply(environment.world, either(night, night and night.color:get(), WHITE))
        apply(environment.clouds, either(sky, sky and sky.clouds:get(), WHITE))
        apply(environment.sun, either(sky, sky and sky.sun:get(), WHITE))
        apply(environment.skybox_color, either(sky, sky and sky.skybox.color:get(), WHITE))

        apply(environment.dof, state(dof))
        apply(environment.dof_near, dof and dof.near_blurry:get())
        apply(environment.dof_far, dof and dof.far_blurry:get())

        apply(environment.fog, state(fog))
        apply(environment.fog_color, fog and fog.color:get())
        apply(environment.fog_strength, fog and fog.strength:get())
        apply(environment.fog_start, fog and fog.start:get())
        apply(environment.fog_end, fog and fog.finish:get())

        apply(environment.lighting, state(light))
        apply(environment.light_color, light and light.color:get())
        apply(environment.brightness, light and light.brightness:get())
        apply(environment.direction, pick(light, light and light.direction:get()))
        apply(environment.pitch, light and light.pitch:get())
        apply(environment.yaw, light and light.yaw:get())

        apply(environment.wetness, state(wetness))
        apply(environment.wetness_local, pick(wetness, wetness and wetness.local_only:get()))
        apply(environment.wetness_power, wetness and wetness.wetness_intensity:get())
        apply(environment.wetness_speed, wetness and wetness.speed:get())

        apply_removals(profile)
    end

    function ambience.shutdown()
        apply_removals(nil)
        for reference in pairs(applied) do
            reference:override()
        end

        applied = {}
    end
end

local visuals = {}; do
    local tab = menu.visuals
    local style = tab.style
    local in_game = tab.in_game
    local widgets = tab.widgets

    local accent = {}; do
        local master = style.accent

        function accent.update()
            logger.set_accent(master:get() and master.color:get() or nil)
        end

        function accent.get()
            return master:get() and master.color:get() or ui.style("accent")
        end

        master:set_callback(accent.update, true)
        master.color:set_callback(accent.update)
    end

    local scope_transparency = {}; do
        local master   = in_game.scope
        local header   = pui.find(locales.visuals, locales.player, locales.local_player, "Chams")
        local material = pui.find(locales.visuals, locales.player, locales.local_player, "Chams", "Material")
        local chams    = pui.find(locales.visuals, locales.player, locales.local_player, "Chams", "Material", "Color")

        local function restore()
            chams:override()
            material:override()
            header:override()
        end

        function scope_transparency.update()
            local me = entitylist.local_pawn()
            local active = master:get() and me and me:is_alive() and me.m_bIsScoped

            if not active then
                restore()
                return
            end

            local base = chams.__original or chams:get()
            local kind = material.__original or material:get()
            if type(header:get()) ~= "boolean" or type(kind) ~= "number" or not base or not base.a then
                restore()
                return
            end
            header:override(true)
            if kind == 0 then material:override(1) end
            chams:override(color(base.r, base.g, base.b, math.floor(base.a * (1 - master.alpha:get() / 100))))
        end

        function scope_transparency.unload()
            restore()
        end
    end

    local world_effects = {}; do
        local effect_map = {
            ["Ash"]   = { "bin/falling_ember1.vpcf", "bin/falling_ember2.vpcf" },
            ["Snow"]  = { "bin/falling_snow1.vpcf" },
            ["Rain"]  = {
                "particles/rain_fx/rain_single_800.vpcf",
                "particles/rain_fx/rain_single_800.vpcf",
                "particles/rain_fx/rain_single_800.vpcf",
                "particles/rain_fx/rain_single_800.vpcf",
            },
            ["Stars"] = { "bin/nomove_stars.vpcf" },
        }

        local handles = {}
        local last_effect, last_round

        local function clear()
            for i = #handles, 1, -1 do
                handles[i]:release()
                handles[i] = nil
            end
            last_effect = nil
        end

        function world_effects.update()
            local me = entitylist.local_pawn()
            local rules = entitylist.game_rules()
            local weather = ambience.weather()

            if not weather or weather.effect:get() == "None" or not me or not rules then
                clear()
                return
            end

            local effect = weather.effect:get()

            if effect ~= last_effect or rules.m_fRoundStartTime ~= last_round then
                clear()

                for _, path in ipairs(effect_map[effect]) do
                    handles[#handles + 1] = particles.create(path, particles.PATTACH_ABSORIGIN, me)
                end

                last_effect = effect
                last_round = rules.m_fRoundStartTime
            end

            local origin = me:origin()
            local position = effect == "Rain" and vector(origin.x, origin.y, origin.z + 120) or origin

            for _, handle in ipairs(handles) do
                handle:control_point(0, position)
                handle:control_point(2, vector(50 + weather.density:get() * 19.5, 0, 0))
            end
        end

        world_effects.unload = clear
    end

    local kill_effect = {}; do
        local master = in_game.kill_effect

        local effect_map = {
            ["Molotov Explosion"] = "particles/inferno_fx/molotov_explosion.vpcf",
            ["Explosion C4"]      = "particles/explosions_fx/explosion_c4_500.vpcf",
            ["Explosion Falling"] = "particles/inferno_fx/explosion_incend_air_falling.vpcf",
            ["Explosion Splash"]  = "particles/inferno_fx/explosion_incend_air_splash07a.vpcf",
            ["Taser"]             = "particles/blood_impact/impact_taser_bodyfx.vpcf",
        }

        function kill_effect.player_death(e)
            if not master:get() then
                return
            end

            local me = entitylist.local_controller()
            local attacker, victim = e.attacker, e.userid_pawn

            if not me or not attacker or not victim or attacker:index() ~= me:index() or (e.userid and e.userid:index() == attacker:index()) then
                return
            end

            particles.create(effect_map[master.effect:get()], particles.PATTACH_CUSTOMORIGIN_FOLLOW, victim)
        end
    end

    local frost = {}; do
        ffi.cdef [[
            typedef struct {
                float   amount;
                float   grown;
                float   drying;
                float   _0c;
                float   last_pos[3];
                bool    inited;
                char    _1d[3];
                float   indoor_accum;
                float   indoor_fade;
                float   map_key;
                int32_t mode;
            } frost_state_t;
        ]]

        local frost_offset; do
            local address = assert(memory.pattern("client.dll", "48 8D 8B ?? ?? ?? ?? 48 8B D3 4C 8B C0"),
                "C_CSPlayerPawn::m_FrostState not found")

            frost_offset = ffi.cast("int32_t*", ffi.cast("uint8_t*", address) + 3)[0]
        end

        local OFF_SCENE_ORIGIN = engine.get_netvar_offset("client.dll", "CGameSceneNode", "m_vecOrigin")
        local OFF_SCENE_OWNER  = engine.get_netvar_offset("client.dll", "CGameSceneNode", "m_pOwner")

        local function get_ptr(pawn)
            if not pawn or not (pawn:classname() or ""):find("PlayerPawn", 1, true) then
                return
            end

            local node = pawn.m_pGameSceneNode
            local origin = node and node.m_vecOrigin
            if origin == nil then
                return
            end

            local owner = ffi.cast("uint8_t**", ffi.cast("uint8_t*", origin) - OFF_SCENE_ORIGIN + OFF_SCENE_OWNER)[0]
            return owner ~= nil and owner or nil
        end

        local function set_state(ptr, value)
            local state       = ffi.cast("frost_state_t*", ptr + frost_offset)
            state.amount      = value
            state.grown       = value
            state.indoor_fade = value
            state.drying      = 0
            state.inited      = true
        end

        local fade = 0
        local intensity, local_only = 0, true

        function frost.update()
            local surface = ambience.surface("Frost")

            if surface then
                intensity, local_only = surface.intensity:get() / 50, surface.local_only:get()
            end

            fade = motion.interp(fade, surface ~= nil, surface and .05 or 0.25)

            if fade == 0 then
                return
            end

            local value = intensity * fade

            if local_only then
                local me = entitylist.local_pawn()
                local ptr = me and me:is_alive() and get_ptr(me)
                if ptr then
                    set_state(ptr, value)
                end
                return
            end

            for _, pawn in ipairs(entitylist.pawns(false, false)) do
                local ptr = get_ptr(pawn)
                if ptr then
                    set_state(ptr, value)
                end
            end
        end

        function frost.unload()
            local ptr = get_ptr(entitylist.local_pawn())
            if ptr then
                set_state(ptr, 0)
            end
        end
    end

    local theme = {}; do
        local palette = {
            outline    = color(26, 27, 30),
            background = color(12, 13, 16),
            text       = color(255, 255, 255),
            logo       = color(255, 255, 255),
        }

        function theme.get()
            return palette
        end
    end

    local hud = {}; do
        local SCRIPT = [[
            var panel = $.GetContextPanel().FindChildTraverse("jsHudHealthArmorAmmoMore");
            if (!panel) return false;
            panel.style.transform = arguments[0] ? "translateY(-" + arguments[0] / panel.actualuiscale_y + "px)" : null;
            return true;
        ]]

        local translate
        local current

        function hud.reset()
            translate, current = nil, nil
        end

        function hud.lift(value)
            local offset = round(value)
            if offset == current or not engine.is_in_game() then
                return
            end

            translate = translate or panorama.loadstring(SCRIPT, "CSGOHud")

            if translate and translate(offset) then
                current = offset
            end
        end
    end

    local hands_in_scope = {}; do
        local ARMS_PROLOGUE = 5
        local STUB          = {
            0x48, 0xB8, 0, 0, 0, 0, 0, 0, 0, 0, -- mov rax, flag
            0x80, 0x38, 0x00,                   -- cmp byte [rax], 0
            0x74, 0x13,                         -- je  original
            0x48, 0x89, 0x5C, 0x24, 0x08,       -- mov [rsp + 8], rbx
            0xFF, 0x25, 0x00, 0x00, 0x00, 0x00, -- jmp [rip + 0] -> function + 5
            0, 0, 0, 0, 0, 0, 0, 0,
            -- original:
            0xFF, 0x25, 0x00, 0x00, 0x00, 0x00, -- jmp [rip + 0] -> nixware
        }
        local FLAG          = 0x40
        local GAME          = 26

        local master        = in_game.hands_in_scope
        local arms          = memory.pattern("client.dll",
            "57 48 83 EC 20 48 8B F9 E8 ? ? ? ? 48 85 C0 0F 85 ? ? ? ? 8B 97 ? ? ? ? 83 FA FF 0F 84")

        local hook, flag

        local function install()
            local should_draw = native.address(arms) - ARMS_PROLOGUE
            local slot        = native.find_pointer("client.dll", ".rdata", should_draw)
            if not slot then
                return
            end

            local stub = native.stub(STUB)
            if not stub then
                return
            end

            flag = stub + FLAG

            native.put(stub, 2, flag)
            native.put(stub, GAME, should_draw + ARMS_PROLOGUE)
            native.put(stub, #STUB, slot[0])

            hook = native.patch(slot, stub)
        end

        if arms then
            install()
        end

        if hook then
            master:set_callback(function(value)
                flag[0] = value and 1 or 0
            end, true)
        else
            logger.warning("hands_in_scope hook failed")
            master:disabled(true)
        end

        function hands_in_scope.unload()
            if hook then
                hook.restore()
            end
        end
    end

    local function alpha_modulate(self, alpha)
        return color(self.r, self.g, self.b, alpha)
    end

    local animations = {
        [true] = .075,
        [false] = .05
    }

    local widget = {}; do
        widget.big = fonts.system("seguisb.ttf", 17, "Segoe UI Semibold")
        widget.medium = fonts.system("seguisb.ttf", 12, "Segoe UI Semibold")

        function widget.container(position, size, alpha, rounding, callback)
            local palette = theme.get()

            render.rect(position, size, alpha_modulate(palette.background, alpha), rounding or 30)
            if callback then
                callback()
            end
            render.rect_outline(position, size, alpha_modulate(palette.outline, alpha), 1, rounding or 30)
        end

        function widget.icon(icon, position, size, alpha)
            render.texture(icon.texture, position, position + size, alpha_modulate(accent.get(), alpha))
        end

        function widget.clip_rounded(position, size, rounding, callback) -- fuck niggers
            local x, y   = round(position.x), round(position.y)
            local width  = round(size.x)
            local height = round(size.y)
            local radius = math.min(rounding, width * 0.5, height * 0.5)

            for row = 0, height - 1 do
                local distance = math.max(radius - row - 0.5, row + 0.5 - (height - radius), 0)
                local inset    = radius - math.sqrt(math.max(radius * radius - distance * distance, 0))

                render.push_clip_rect(vector2d(x + inset, y + row), vector2d(x + width - inset, y + row + 1))
                callback()
                render.pop_clip_rect()
            end
        end
    end

    local watermark = {}; do
        local master        = widgets.watermark

        local OFFSET        = 10
        local HEIGHT        = 36
        local TEXT_OFFSET   = -1
        local ROLL_SPEED    = 4
        local FPS_INTERVAL  = .5

        local PADDING       = 5
        local ICON_SIZE     = 14
        local ICON_TEXT_GAP = 2
        local FIELD_GAP     = 8
        local AVATAR_SIZE   = vector2d(28, 28)

        local BRANCH_LEFT   = 10
        local BRANCH_RIGHT  = 12
        local BRANCH_HEIGHT = AVATAR_SIZE.y

        local icons_pack    = icons.watermark
        local avatar        = steam.avatar()

        local function username()
            local name = master.username:get():match("^%s*(.-)%s*$")
            return name ~= "" and name or script.user
        end

        local c_field = {}; do
            c_field.__index = c_field

            function c_field:update()
                local is_active = master.fields:get(self.name)

                if is_active then
                    self.alpha = motion.interp(self.alpha, self.width == 1, animations[true])
                    self.width = motion.interp(self.width, 1, animations[true])
                else
                    self.alpha = motion.interp(self.alpha, 0, animations[false])
                    self.width = motion.interp(self.width, self.alpha == 0 and 0 or 1, animations[false])
                end
            end

            function c_field.new(name, callback)
                return setmetatable({ name = name, width = 0, measure = 0, alpha = 0, render = callback }, c_field)
            end
        end

        local function roll_text(state, text, x, y, alpha)
            local text_size = render.calc_text_size(text, nil, widget.big)

            if state.text ~= text then
                state.previous = state.text or text
                state.text     = text
                state.roll     = state.previous == text and 1 or 0
            end

            state.roll = math.min(state.roll + render.frame_time() * ROLL_SPEED, 1)

            if state.roll == 1 then
                render.text(text, vector2d(x, y), color(255, 255, 255, 255 * alpha), nil, widget.big)
                return
            end

            local previous = state.previous
            local progress = easing.cubic_out(state.roll)
            local shift    = round(text_size.y * progress)

            local function draw(value, position, offset, value_alpha)
                render.text(value, vector2d(position, y + offset),
                    color(255, 255, 255, 255 * alpha * value_alpha), nil, widget.big)
            end

            local width = math.max(text_size.x, render.calc_text_size(previous, nil, widget.big).x)

            render.push_clip_rect(vector2d(x - 2, y), vector2d(x + width + 2, y + text_size.y), true)

            if #previous ~= #text then
                draw(previous, x, shift, 1 - progress)
                draw(text, x, shift - text_size.y, progress)
            else
                for i = 1, #text do
                    local char     = text:sub(i, i)
                    local old_char = previous:sub(i, i)
                    local new_x    = x + render.calc_text_size(text:sub(1, i - 1), nil, widget.big).x

                    if char == old_char then
                        draw(char, new_x, 0, 1)
                    else
                        local old_x = x + render.calc_text_size(previous:sub(1, i - 1), nil, widget.big).x

                        draw(old_char, old_x, shift, 1 - progress)
                        draw(char, new_x, shift - text_size.y, progress)
                    end
                end
            end

            render.pop_clip_rect()
        end

        local fields = {
            c_field.new("Branch", function(self, x, y, height, global_alpha)
                local icon = icons_pack.branch
                local text = script.build
                local text_size = render.calc_text_size(text, nil, widget.big)
                local icon_size = icon.size

                local alpha = self.alpha * global_alpha
                self.measure = BRANCH_LEFT + ICON_SIZE + ICON_TEXT_GAP + text_size.x + BRANCH_RIGHT

                if self.alpha == 0 or global_alpha == 0 then
                    return
                end

                render.rect(vector2d(x, y + (height - BRANCH_HEIGHT) * .5), vector2d(self.measure, BRANCH_HEIGHT),
                    color(23, 23, 23, 255 * alpha), BRANCH_HEIGHT * .5)

                x = x + BRANCH_LEFT

                widget.icon(icon, vector2d(x + (ICON_SIZE - icon_size.x) * .5, y + (height - icon_size.y) * .5),
                    icon_size, 255 * alpha)

                x = x + ICON_SIZE + ICON_TEXT_GAP

                render.text(text, vector2d(x, y + (height - text_size.y) * .5 + TEXT_OFFSET),
                    color(255, 255, 255, 255 * alpha),
                    nil,
                    widget.big)
            end),
            c_field.new("Time", function(self, x, y, height, global_alpha)
                local icon = icons_pack.clock
                local text = (os.date("%I:%M %p"):gsub("^0", ""):lower())
                local text_size = render.calc_text_size(text, nil, widget.big)
                local icon_size = icon.size

                local alpha = self.alpha * global_alpha
                self.measure = ICON_SIZE + ICON_TEXT_GAP + text_size.x

                if self.alpha == 0 or global_alpha == 0 then
                    return
                end

                widget.icon(icon, vector2d(x + (ICON_SIZE - icon_size.x) * .5, y + (height - icon_size.y) * .5),
                    icon_size, 255 * alpha)

                x = x + ICON_SIZE + ICON_TEXT_GAP

                roll_text(self, text, x, round(y + (height - text_size.y) * .5 + TEXT_OFFSET), alpha)
            end),
            c_field.new("Framerate", function(self, x, y, height, global_alpha)
                self.frames  = (self.frames or 0) + 1
                self.elapsed = (self.elapsed or 0) + render.frame_time()

                if not self.framerate or self.elapsed >= FPS_INTERVAL then
                    self.framerate = math.floor(self.frames / math.max(self.elapsed, 1e-6) + .5)
                    self.frames    = 0
                    self.elapsed   = 0
                end

                local icon      = icons_pack.framerate
                local text      = tostring(self.framerate)
                local text_size = render.calc_text_size(text, nil, widget.big)
                local slot_size = render.calc_text_size(("9"):rep(#text), nil, widget.big)
                local icon_size = icon.size

                self.slot       = motion.interp(self.slot or slot_size.x, slot_size.x, animations[true])

                local alpha     = self.alpha * global_alpha
                self.measure    = ICON_SIZE + ICON_TEXT_GAP + self.slot

                if self.alpha == 0 or global_alpha == 0 then
                    return
                end

                widget.icon(icon, vector2d(x + (ICON_SIZE - icon_size.x) * .5, y + (height - icon_size.y) * .5),
                    icon_size, 255 * alpha)

                x = x + ICON_SIZE + ICON_TEXT_GAP

                roll_text(self, text, x, round(y + (height - text_size.y) * .5 + TEXT_OFFSET), alpha)
            end),
            c_field.new("Username", function(self, x, y, height, global_alpha)
                local icon = icons_pack.user
                local text = username()
                local text_size = render.calc_text_size(text, nil, widget.big)
                local icon_size = icon.size

                local alpha = self.alpha * global_alpha
                self.measure = ICON_SIZE + ICON_TEXT_GAP + text_size.x + FIELD_GAP + AVATAR_SIZE.x

                if self.alpha == 0 or global_alpha == 0 then
                    return
                end

                widget.icon(icon, vector2d(x + (ICON_SIZE - icon_size.x) * .5, y + (height - icon_size.y) * .5),
                    icon_size, 255 * alpha)

                x = x + ICON_SIZE + ICON_TEXT_GAP

                render.text(text, vector2d(x, y + (height - text_size.y) * .5 + TEXT_OFFSET),
                    color(255, 255, 255, 255 * alpha),
                    nil,
                    widget.big)

                x = x + text_size.x + FIELD_GAP

                do
                    local avatar_pos = vector2d(x, y + (height - AVATAR_SIZE.y) * .5)
                    render.texture(avatar, avatar_pos, avatar_pos + AVATAR_SIZE, color(255, 255, 255, 255 * alpha),
                        AVATAR_SIZE.y * .5)
                end
            end)
        }

        local global_alpha = 0
        local width = 0

        function watermark.render()
            global_alpha = motion.interp(global_alpha, master:get(), animations[master:get()])

            -- lift the bottom HUD above the watermark, follows the fade so it slides back down
            local bottom = master.position:get() == "Bottom"
            hud.lift(bottom and (HEIGHT + OFFSET) * global_alpha or 0)

            if global_alpha == 0 then
                return
            end

            local width_value = PADDING * 2
            local seen        = 0

            for i = 1, #fields do
                local field = fields[i]
                field:update()

                field.gap   = math.floor(FIELD_GAP * math.min(field.width, seen) + .5)
                field.span  = math.floor(field.measure * field.width + .5)
                width_value = width_value + field.gap + field.span
                seen        = math.max(seen, field.width)
            end

            if width == 0 then
                width = width_value
            else
                width = clamp(motion.interp(width, width_value, .05), 0, width_value)
            end

            local full_size = vector2d(round(width), HEIGHT)
            local size      = full_size
            local center    = vector2d(screen.x - OFFSET - full_size.x * 0.5, OFFSET + full_size.y * 0.5)
            local position  = center - size * 0.5

            if bottom then
                position = vector2d(screen.x * .5 - size.x * .5, screen.y - size.y - OFFSET)
            end

            widget.container(position, size, clamp(255 * global_alpha, 0, 255))

            widget.clip_rounded(position, size - vector2d(0, 1), 30, function()
                widget.icon(icons_pack.logo, position + (size - icons_pack.logo.size) * .5 + vector(0, 1),
                    icons_pack.logo.size,
                    (255 * 0.14) * global_alpha)
            end)

            local x = position.x + PADDING

            for i = 1, #fields do
                local field = fields[i]

                x = x + field.gap
                field:render(x, position.y, size.y, global_alpha, size_multiplier)
                x = x + field.span
            end
        end
    end

    local crosshair_indicators = {}; do
        local master  = in_game.crosshair

        local RANGE   = 50
        local GAP     = 10
        local GRENADE = 9
        local SPEED   = 5

        local HSP     = "\xE2\x80\x8A"

        local function render_text(text, position, clr)
            c_render.text(text, position, clr, nil, fonts.pixel, "o")
        end

        local function bind(...)
            return pui.find(locales.ragebot, "Aimbot", ...)
        end

        local double_tap = bind("Aimbot", "Double Tap")
        local duck_peek  = bind("Aimbot", "Duck Peek Assist")
        local force_shot = bind(locales.target, "Force Shot")
        local min_damage = bind(locales.target, "Min Damage")
        local auto_peek  = pui.find(locales.ragebot, locales.movement, locales.main, "Auto Peek")

        local list       = {
            {
                pct = 0,
                pos = -1,
                time = 0,
                name = function() return "DTAP" end,
                active = function()
                    return
                        double_tap:get()
                end
            },
            {
                pct = 0,
                pos = -1,
                time = 0,
                name = function() return "DUCK" end,
                active = function()
                    return
                        duck_peek:get()
                end
            },
            {
                pct = 0,
                pos = -1,
                time = 0,
                name = function() return "FORCE" end,
                active = function()
                    return
                        force_shot:get()
                end
            },
            {
                pct = 0,
                pos = -1,
                time = 0,
                name = function() return "PEEK" end,
                active = function()
                    return
                        auto_peek:get()
                end
            },
        }

        local window     = windows.new("Crosshair")
            :set_pos(math.floor(screen.y * .5 + GAP), "y")
            :update(true)

        local alpha      = 0
        local offset     = 0
        local reversed   = 1

        local function is_weapon_grenade(weapon)
            local data = weapon:vdata()

            if not data then
                return
            end

            return data.m_WeaponType == GRENADE
        end

        local function get_alpha(me, weapon)
            local value = 1

            if not me or not me:is_alive() then
                value = 0
            end

            if value > 0 and is_weapon_grenade(weapon) then
                value = .35
            end

            if not master:get() then
                value = 0
            end

            return value
        end

        window.render_callback = function(self)
            local me       = entitylist.local_pawn()
            local weapon   = (me and me:is_alive()) and me:weapon()
            local scoped   = (me and me:is_alive()) and me.m_bIsScoped

            alpha          = motion.interp(alpha, get_alpha(me, weapon), animations[master:get()])
            offset         = motion.interp(offset, (not self.in_dragging and not self.is_hovered and scoped) and 1 or 0,
                0.05)

            self.is_active = alpha > 0

            if alpha == 0 then
                return
            end

            local up        = self.pos.y < screen.y * .5 - GAP
            reversed        = motion.interp(reversed, up and -1 or 1, 0.05)

            local accent    = accent.get()
            local blink     = (math.sin(globals.realtime * 5) + 1) * .5

            local logo_text = ("DEMON%s\a%sYAW"):format(HSP, alpha_modulate(accent, accent.a * blink):hex())
            local logo_size = c_render.calc_text_size(logo_text, nil, fonts.pixel)
            local position  = vector2d(self.pos.x + round((logo_size.x * .5 + GAP) * offset), self.pos.y)

            render_text(logo_text, position, color(255, 255, 255, 255 * alpha))

            local center  = position.x + logo_size.x * .5
            local step    = render.frame_time() * SPEED
            local visible = {}

            for _, item in ipairs(list) do
                local active = item.active()

                if active and item.pct == 0 then
                    item.time = globals.realtime
                end

                item.pct = clamp(item.pct + (active and step or -step), 0, 1)

                if item.pct > 0 then
                    visible[#visible + 1] = item
                else
                    item.pos = -1
                end
            end

            table.sort(visible, function(a, b) return a.time < b.time end)

            for index, item in ipairs(visible) do
                if item.pos == -1 then
                    item.pos = index
                end

                item.pos      = item.pos + clamp(index - item.pos, -step, step)

                local name    = item.name()
                local measure = c_render.calc_text_size(name, nil, fonts.pixel)
                local row     = math.floor(item.pos) + easing.cubic_in(item.pos % 1)
                local point   = vector2d(round(center - measure.x * .5), round(position.y + measure.y * row * reversed))
                local middle  = round(point.x + measure.x * .5)
                local width   = round((measure.x * .5 + 1) * easing.cubic_out(item.pct))

                render.push_clip_rect(vector2d(middle - width, point.y - 1),
                    vector2d(middle + width, point.y + measure.y + 1), true)
                render_text(name, point, color(255, 255, 255, 255 * alpha))
                render.pop_clip_rect()
            end

            self:set_min(vector2d(screen.x * .5, screen.y * .5 - RANGE))
            self:set_max(vector2d(screen.x * .5, screen.y * .5 + RANGE))
            self:set_rules {
                {
                    pos        = vector2d(screen.x * .5, screen.y * .5 - RANGE),
                    end_pos    = vector2d(screen.x * .5, screen.y * .5 + RANGE),
                    horizontal = true,
                },
            }
            self:set_size(logo_size)
            self:set_pos(round(screen.x * .5 - logo_size.x * .5), "x")
        end
    end

    local dmg_indicator = {}; do
        local master = in_game.damage
        local reference = pui.find(locales.ragebot, "Aimbot", locales.target, "Min Damage")
        local alpha = 0

        local OFFSET = 10
        local PADDING = 2

        local window = windows.new("damage")
            :set_pos(vector2d(screen.x * .5 + 8, screen.y * .5 - 8 - 12))
            :update(true)

        window.rounding = 5

        window.render_callback = function(self)
            local me = entitylist.local_pawn()

            alpha = motion.interp(alpha, me ~= nil and me:is_alive() and master:get(), animations[master:get()])

            self.is_active = ui.is_open() and alpha > 0

            if alpha == 0 then
                return
            end

            local damage = reference:get()
            if type(damage) ~= "number" then
                self.is_active = false
                return
            end
            local value = tostring(damage)

            if damage > 100 then
                value = f("HP+%d", damage - 100)
            end

            local measure = render.calc_text_size(value, nil, fonts.pixel)
            local position = self.pos + vector2d(PADDING, PADDING)

            for x = -1, 1 do
                for y = -1, 1 do
                    if x ~= 0 or y ~= 0 then
                        render.text(value, position + vector2d(x, y), color(0, 0, 0, 255 * alpha), nil, fonts.pixel)
                    end
                end
            end

            render.text(value, position, color(255, 255, 255, 255 * alpha), nil, fonts.pixel)

            self.render_border = true
            self:set_size(measure + vector2d(PADDING * 2, PADDING * 2))
            self:set_min(vector2d(screen.x / 2 - 100, screen.y / 2 - 100))
            self:set_max(vector2d(screen.x / 2 + 100, screen.y / 2 + 100) - self.size)
        end
    end

    local slowdown = {}; do
        local master = widgets.slowdown

        local SIZE = vector2d(128, 32)
        local PADDING = 8
        local OFFSET_Y = 30

        local BAR_OFFSET = vector2d(1, 1)
        local BAR_HEIGHT = 2

        local ICON_TEXT_GAP = 6
        local ICON_SIZE = 14

        local TEXT_OFFSET = -1

        local window = windows.new("slowdown")
            :set_pos(vector2d(screen.x * .5, screen.y * .15))
            :update(true)

        local alpha = 0

        local icon = icons.slowdown.walk

        local c_progress = {}; do
            local value = 0

            local function get_velocity_modifier()
                local me = entitylist.local_pawn()

                if not me or not me:is_alive() then
                    return 1
                end

                return me.m_flVelocityModifier
            end

            function c_progress:update()
                local velocity_modifier = get_velocity_modifier()

                if velocity_modifier == 1 and ui.is_open() then
                    value = (math.sin(os.clock() * 2) + 1) * 0.5
                    return
                end

                value = velocity_modifier
            end

            function c_progress:get()
                return value
            end

            function c_progress:render(g_position, g_size, alpha)
                local position = vector2d(g_position.x + PADDING, g_position.y + g_size.y - 1 - BAR_HEIGHT)
                local size = vector2d(g_size.x - PADDING * 2, BAR_HEIGHT)

                render.push_clip_rect(position, position + (size * vector2d(self:get(), 1)), true)
                render.rect(g_position + BAR_OFFSET, g_size - BAR_OFFSET * 2,
                    alpha_modulate(accent.get(), 255 * alpha), 30)
                render.pop_clip_rect()
            end
        end

        window.render_callback = function(self)
            c_progress:update()

            alpha = motion.interp(alpha, master:get() and (ui.is_open() and 1 or (c_progress:get() < 1 and 1 or 0)) or 0,
                animations[master:get()])

            self.is_active = alpha > 0 and ui.is_open()

            if alpha == 0 then
                return
            end

            local position = self.pos
            local size = vector2d(SIZE:unpack())

            widget.container(position, size, 255 * alpha, nil, function()
                c_progress:render(position, size, alpha)
            end)

            local x = position.x + PADDING
            widget.icon(icon, vector2d(x + (ICON_SIZE - icon.size.x) * .5, position.y + (size.y - icon.size.y) * .5),
                icon.size, 255 * alpha)
            x = x + ICON_SIZE + ICON_TEXT_GAP

            do
                local text = "slowed"
                local text_size = render.calc_text_size(text, nil, widget.big)
                render.text(text, vector2d(x, position.y + (size.y - text_size.y) * .5 + TEXT_OFFSET),
                    color(255, 255, 255, 255 * alpha), nil, widget.big)
            end

            do
                local text = f("%.0f%%", c_progress:get() * 100)
                local text_size = render.calc_text_size(text, nil, widget.big)

                render.text(text,
                    vector2d(position.x + size.x - text_size.x - PADDING,
                        position.y + (size.y - text_size.y) * .5 + TEXT_OFFSET),
                    color(255, 255, 255, (255 * 0.57) * alpha), nil, widget.big)
            end

            self:set_min(vector2d(screen.x * .5, screen.y * .1))
            self:set_max(vector2d(screen.x * .5, screen.y * .5 - OFFSET_Y))

            self:set_rules {
                {
                    pos = vector2d(screen.x * .5, screen.y * .1),
                    end_pos = vector2d(screen.x * .5, screen.y * .5 - OFFSET_Y),
                    horizontal = true
                }
            }
            self:set_size(size)
            self:set_pos(vector2d(round(screen.x * .5 - self.size.x * .5), self.pos.y))
        end
    end

    local loading = {}; do
        local DURATION     = 3
        local CLOSE_DELAY  = 1
        local FAIL_DELAY   = 4
        local ERROR        = color(255, 70, 70)
        local BAR          = vector2d(300, 25)
        local LOGO_SIZE    = vector2d(230, 270)
        local LOGO_GROW    = vector2d(34, 40)
        local LINE_OFFSET  = 15
        local TITLE        = script.name

        local logo         = icons.logo
        local title_font   = fonts.system("trebucbd.ttf", 80, "Trebuchet MS")
        local percent_font = fonts.system("trebucbd.ttf", 14, "Trebuchet MS")
        local log_font     = render.load_font("Trebuchet MS", 14)

        local OUTLINE      = {
            vector2d(0, 1), vector2d(1, 0), vector2d(0, -1), vector2d(-1, 0),
            vector2d(1, 1), vector2d(1, -1), vector2d(-1, 1), vector2d(-1, -1),
        }

        local values       = {
            background = 0,
            bar_offset = 55,
            border     = 0,
            fill       = 0,
            text       = 0,
            title      = 25,
            progress   = 0,
            alpha      = 255,
        }

        local clock        = 0
        local grow         = 0
        local shown        = 0
        local lines        = {}
        local reported     = 0
        local finished, failed, closing, closed, hidden

        local function approach(value, target, speed)
            local next = value + (target - value) * render.frame_time() * (speed or 14)
            return value < target and math.min(next, target) or math.max(next, target)
        end

        local function anim(key, target)
            values[key] = approach(values[key], target)
            return math.floor(values[key] + 0.5)
        end

        local function done(key, target)
            return math.floor(values[key] + 0.5) == target
        end

        local function fade(value, alpha)
            return color(value.r, value.g, value.b, value.a * alpha / 255)
        end

        local function add(pieces)
            lines[#lines + 1] = { pieces = pieces, alpha = 0, offset = 0, active = true }
        end

        local function clean()
            for _, line in ipairs(lines) do
                line.active = false
            end
        end

        local function tint(kind, accent)
            if kind == "accent" then
                return accent
            end

            return kind == "error" and ERROR or color(255, 255, 255)
        end

        local function draw_log(position, accent, master)
            local y = position.y

            for i = #lines, 1, -1 do
                local line   = lines[i]

                line.alpha   = approach(line.alpha, line.active and 255 or 0)
                line.offset  = approach(line.offset, (line.active or line.alpha >= 0.5) and LINE_OFFSET or 0)

                local alpha  = math.floor(line.alpha + 0.5) * master
                local offset = math.floor(line.offset + 0.5)

                if alpha > 0 then
                    local width = 0

                    for _, piece in ipairs(line.pieces) do
                        piece.size = piece.size or render.calc_text_size(piece[1], nil, log_font)
                        width      = width + piece.size.x
                    end

                    local x = math.floor(position.x - width * 0.5)

                    for _, piece in ipairs(line.pieces) do
                        local point = vector2d(x, y - offset)

                        render.text(piece[1], point + vector2d(1, 1), color(0, 0, 0, 150 * alpha / 255), nil, log_font)
                        render.text(piece[1], point, fade(tint(piece[2], accent), alpha), nil, log_font)

                        x = x + piece.size.x
                    end
                end

                if line.active or alpha > 0 then
                    y = y + offset
                end
            end
        end

        local function draw_percent(from, width, alpha)
            local label = f("%d%%", math.floor(values.progress + 0.5))
            local size  = render.calc_text_size(label, nil, percent_font)
            local x     = math.floor(math.min(math.max(from.x + width - (size.x + 5), from.x + 10),
                from.x + BAR.x - size.x) + 0.5)

            if x <= from.x + 10 then
                return
            end

            local position = vector2d(x, math.floor(from.y + (BAR.y - size.y) * 0.5))

            for _, offset in ipairs(OUTLINE) do
                render.text(label, position + offset, color(0, 0, 0, 100 * alpha / 255), nil, percent_font)
            end

            render.text(label, position, color(255, 255, 255, alpha), nil, percent_font)
        end

        local function stop()
            if not failed then
                failed = clock
                clean()
                add({ { "loading " }, { "failed", "error" } })
            end

            while reported < #assets.errors do
                reported = reported + 1
                add(assets.errors[reported])
            end

            closing = closing or clock - failed > FAIL_DELAY

            return math.floor(values.progress + 0.5)
        end

        local function progress()
            if assets.failed then
                return stop()
            end

            local target  = math.min(clock / DURATION, 1, assets.progress()) * 100
            local percent = anim("progress", target)

            while shown < #assets.log and percent >= shown * 75 / math.max(#assets.log - 1, 1) do
                shown = shown + 1
                add(assets.log[shown])
            end

            if percent >= 100 and not finished then
                finished = clock
                clean()
                add({ { "with " }, { script.name, "accent" }, { " by " }, { "sqwat", "accent" } })
                add({ { "have" }, { " fun!", "accent" } })
            end

            return percent
        end

        function loading.render()
            if closed then
                return
            end

            if clock == 0 and ui.is_open() then
                keyboard.menu:tap()
                hidden = true
            end

            clock = clock + render.frame_time()

            local center = vector2d(math.floor(screen.x * 0.5), math.floor(screen.y * 0.5))
            local accent = accent.get()
            local master = 1

            if closing then
                master = anim("alpha", 0) / 255
                closed = master == 0

                if closed and hidden and not ui.is_open() then
                    keyboard.menu:tap()
                end
            end

            render.rect(vector2d(0, 0), screen, color(0, 0, 0, 150 * anim("background", 255) / 255 * master))

            if done("background", 255) then
                local from   = vector2d(center.x - BAR.x * 0.5, center.y + anim("bar_offset", 35))
                local border = anim("border", finished and 0 or 255) * master

                render.rect_outline(from, BAR, color(255, 255, 255, border), 1, 3)
                render.rect_outline(from - vector2d(1, 1), BAR + vector2d(2, 2), color(255, 255, 255, border * 75 / 255),
                    1, 4)

                if done("bar_offset", 35) then
                    local percent = progress()
                    local fill    = anim("fill", finished and 0 or 255) * master
                    local width   = math.max(10, BAR.x * values.progress / 100)

                    if percent > 0 then
                        local tone = failed and ERROR or accent

                        render.rect_filled(from + vector2d(4, 4),
                            vector2d(from.x + width, from.y + BAR.y) - vector2d(3, 3),
                            color(tone.r, tone.g, tone.b, fill), 2)
                    end

                    local text     = anim("text", 255) * master
                    local size     = LOGO_SIZE + LOGO_GROW * (1 - (1 - grow) ^ 4)
                    local position = center - size * 0.5

                    render.texture(logo.texture, position, position + size,
                        color(accent.r, accent.g, accent.b, values.background * master / 15))

                    local title_size = render.calc_text_size(TITLE, nil, title_font)
                    local title      = vector2d(math.floor(center.x - title_size.x * 0.5),
                        math.floor(center.y - title_size.y * 0.5) - anim("title", finished and 0 or 25))

                    render.text(TITLE, title + vector2d(3, 3), color(0, 0, 0, 150 * text / 255), nil, title_font)
                    render.text(TITLE, title, color(255, 255, 255, text), nil, title_font)

                    draw_percent(from, width, math.min(text, fill))

                    if finished then
                        grow    = math.min(grow + render.frame_time() * 1.5, 1)
                        closing = closing or clock - finished > CLOSE_DELAY
                    end
                end
            end

            draw_log(vector2d(center.x, center.y + 50 + BAR.y), accent, master)
        end
    end

    function visuals.frame_stage(stage)
        scope_transparency.update()
        frost.update()
    end

    function visuals.render()
        if engine.is_in_game() then
            world_effects.update()
        end

        watermark.render()
        windows.render()
        loading.render()
    end

    function visuals.player_death(e)
        kill_effect.player_death(e)
    end

    function visuals.level_init()
        hud.reset()
    end

    function visuals.level_shutdown()
        world_effects.unload()
    end

    function visuals.shutdown()
        scope_transparency.unload()
        hands_in_scope.unload()
        world_effects.unload()
        frost.unload()
        hud.lift(0)
    end
end

local misc = {}; do
    local tab      = menu.misc
    local main     = tab.main
    local movement = tab.movement

    local removals = {}; do
        local master = main.removals

        local team_intro = memory.pattern("client.dll", "48 83 EC ? ? ? ? ? 44 38 89")

        if not team_intro then -- anti daun system
            logger.warning("team_intro pattern outdated.")
            master:disabled(true)
        else
            detour.new(team_intro, "void(__fastcall*)(void*, void*, void*)", function(original, rcx, rdx, r8)
                if r8 ~= nil and master:get("Team Intro") then
                    local rules = entitylist.game_rules()

                    if rules then
                        rules.m_bTeamIntroPeriod = true
                    end
                end

                return original(rcx, rdx, r8)
            end)
        end
    end

    local filter = {}; do
        local master = main.console_modifiers.filter

        if not spew.available then -- anti daun system
            logger.warning("console filter pattern outdated")
            master:disabled(true)
        else
            master:set_callback(function(value)
                if not spew.filter(value) then
                    logger.warning("console filter failed to install")
                    master:set(false)
                end
            end, true)
        end
    end

    local console_customization = {}; do
        local master = main.console_modifiers.customization

        local RESET = [[
            (function () {
                var root = $.GetContextPanel();
                var saved = root.savedStyles;
                if (!saved) return;

                for (var i = saved.length - 1; i >= 0; i--) {
                    var entry = saved[i];
                    if (!entry.panel.IsValid()) continue;

                    if (entry.property === "borderColor" && !entry.value) {
                        entry.panel.style.border = null;
                    } else {
                        entry.panel.style[entry.property] = entry.value;
                    }
                }

                root.savedStyles = null;

                var log = root.FindChildTraverse("ConsoleLog");
                if (log) $.CreatePanel("Panel", log, "").DeleteAsync(0);
            })();
        ]]
        local APPLY = [[
            (function (body, header, footer, shadow, blur) {
                var root = $.GetContextPanel();
                var main = root.FindChildTraverse("MainContents");
                var log = root.FindChildTraverse("ConsoleLog");
                var top = root.FindChildTraverse("Header");
                var input = root.FindChildTraverse("ConsoleInput");
                if (!main || !log || !top || !input) return;

                var saved = root.savedStyles;
                if (!saved) saved = root.savedStyles = [];

                function set(panel, property, value) {
                    var known = false;
                    for (var i = 0; i < saved.length; i++) {
                        if (saved[i].panel === panel && saved[i].property === property) {
                            known = true;
                            break;
                        }
                    }

                    if (!known) {
                        var previous = panel.style[property];
                        saved.push({ panel: panel, property: property, value: previous || null });
                    }

                    panel.style[property] = value;
                }

                var parent = main;
                while (parent) {
                    set(parent, "backgroundColor", "#00000000");
                    set(parent, "boxShadow", "none");
                    if (parent === root) break;
                    parent = parent.GetParent();
                }

                set(main.GetParent(), "borderRadius", "12px");
                set(main.GetParent(), "boxShadow", shadow);
                set(main, "borderRadius", "12px");
                set(main, "overflow", "clip clip");
                set(main, "worldBlur", blur);
                set(top, "borderRadius", "12px 12px 0px 0px");
                set(input, "borderRadius", "0px 0px 12px 12px");

                var resize = root.FindChildTraverse("ResizeDragTarget");
                if (resize) {
                    set(resize, "width", "24px");
                    set(resize, "height", "24px");
                    set(resize, "margin", "0px 3px 3px 0px");
                    set(resize, "borderRadius", "0px 0px 6px 0px");
                }

                set(log, "backgroundColor", body);
                set(top, "backgroundColor", header);
                set(input, "backgroundColor", footer);
            })("%s", "%s", "%s", "%s", "%s");
        ]]

        local dirty = true
        local timer = 0
        local applied
        local applied_script

        if not ui_engine.available then -- anti daun system
            logger.warning("ui_engine patterns outdated")
            master:disabled(true)
        end

        function console_customization.update()
            dirty = true
            timer = 0
        end

        function console_customization.render()
            if not ui_engine.available or not master:get() and not applied then
                return
            end

            timer = timer - render.frame_time()
            if timer > 0 and not dirty then
                return
            end

            timer = 0.25

            local root = ui_engine.find("PanoramaEngineConsole")
            if not root then
                applied = nil
                return
            end

            if not master:get() then
                ui_engine.run(root, RESET)
                applied, applied_script, dirty = nil, nil, false
                return
            end

            local shadow = master.shadow:get() and f("#%s 0px 0px %dpx %dpx",
                color(master.shadow.color:get()):hex(), master.shadow.blur:get(), master.shadow.size:get()) or "none"

            local body, header, footer = color(master.body:get()), color(master.header:get()), color(master.footer:get())

            local blur = f("gaussian(%d)", master.blur:get() and 1 or 0)
            local panorama_script = f(APPLY, "#" .. body:hex(), "#" .. header:hex(), "#" .. footer:hex(), shadow, blur)

            if not dirty and applied == root
                and applied_script == panorama_script then
                return
            end

            ui_engine.run(root, panorama_script)
            applied_script = panorama_script
            applied, dirty = root, false
        end

        function console_customization.shutdown()
            if not applied then return end
            local root = ui_engine.find("PanoramaEngineConsole")
            if root then ui_engine.run(root, RESET) end
        end
    end

    local auto_focus = {}; do
        local master = main.auto_focus

        ffi.cdef [[
            void* FindWindowA(const char* class_name, const char* window_name);
            void* GetForegroundWindow();
            bool  ShowWindow(void* hwnd, int show_cmd);
            bool  SetForegroundWindow(void* hwnd);
        ]]

        local SW_MINIMIZE = 6
        local SW_RESTORE  = 9

        local user32      = ffi.load("user32")

        function auto_focus.round_start()
            if not master:get() then
                return
            end

            local rules = entitylist.game_rules()
            if rules and rules.m_bWarmupPeriod then
                return
            end

            local hwnd = user32.FindWindowA("SDL_app", "Counter-Strike 2")
            if hwnd == nil or user32.GetForegroundWindow() == hwnd then
                return
            end

            user32.ShowWindow(hwnd, SW_MINIMIZE)
            user32.ShowWindow(hwnd, SW_RESTORE)
            user32.SetForegroundWindow(hwnd)
        end
    end

    local ragdolls = {}; do
        local master = main.ragdolls

        local cvars = {
            { cvar = console.ragdoll_gravity_scale,  element = master.gravity },
            { cvar = console.ragdoll_friction_scale, element = master.friction },
        }

        for _, data in ipairs(cvars) do
            data.original = data.cvar:get()
        end

        local function custom()
            return master:get() and master.mode:get() == "Custom"
        end

        local function apply()
            for _, data in ipairs(cvars) do
                data.cvar:set(custom() and data.element:get() / 100 or data.original)
            end
        end

        master:set_callback(apply, true)
        master.mode:set_callback(apply)
        master.gravity:set_callback(apply)
        master.friction:set_callback(apply)

        -- Remove: the death body is the dead pawn itself, so hide it through the render component
        local SET_VISIBLE       = 195
        local UPDATE_VISIBILITY = 109
        local SET_VISIBLE_SIG   = { 0x48, 0x8B, 0x89, 0x38, 0x03, 0x00, 0x00, 0x48, 0x85, 0xC9, 0x0F, 0x85 }

        local checked, safe     = false, false
        local hidden            = {}

        local function vtable_of(pawn)
            local address = pawn[0]
            if address == nil then return nil end
            local this = ffi.cast("void***", address)
            if this[0] == nil then return nil end
            return this
        end

        local function matches(fn_ptr, signature)
            local bytes = ffi.cast("const uint8_t*", fn_ptr)
            for i = 1, #signature do
                if bytes[i - 1] ~= signature[i] then return false end
            end
            return true
        end

        -- Parsing anonymous function types per frame exhausts LuaJIT's type table.
        local set_visible_t = ffi.typeof("void(__fastcall*)(void*, bool)")
        local update_visibility_t = ffi.typeof("void(__fastcall*)(void*)")

        local function set_visible(this, value)
            ffi.cast(set_visible_t, this[0][SET_VISIBLE])(this, value)
        end

        local function update_visibility(this)
            ffi.cast(update_visibility_t, this[0][UPDATE_VISIBILITY])(this)
        end

        local function restore_all()
            for _, pawn in ipairs(entitylist.pawns(false, true)) do
                local this = hidden[pawn:index()] and vtable_of(pawn)
                if this then update_visibility(this) end
            end
            hidden = {}
        end

        function ragdolls.render()
            if not (master:get() and master.mode:get() == "Remove") then
                if next(hidden) then restore_all() end
                return
            end

            for _, pawn in ipairs(entitylist.pawns(false, true)) do
                local this = vtable_of(pawn)
                if this then
                    if not checked then
                        checked = true
                        safe = matches(this[0][SET_VISIBLE], SET_VISIBLE_SIG)
                        if not safe then
                            logger.warning("ragdolls SetVisible pattern outdated")
                        end
                    end
                    if not safe then return end

                    local index = pawn:index()
                    if not pawn:is_alive() then
                        set_visible(this, false)
                        hidden[index] = true
                    elseif hidden[index] then
                        update_visibility(this)
                        hidden[index] = nil
                    end
                end
            end
        end

        function ragdolls.level_shutdown()
            hidden = {}
        end

        function ragdolls.unload()
            for _, data in ipairs(cvars) do
                data.cvar:set(data.original)
            end
            if next(hidden) then restore_all() end
        end
    end

    local ladder = {}; do
        local dropper         = movement.ladder_dropper
        local flying          = movement.ladder_flying
        local assists         = pui.find(locales.ragebot, locales.movement, locales.main, "Assists")

        local MOVETYPE_LADDER = 9
        local IN_JUMP         = 2ULL
        local FL_ONGROUND     = 1
        local FL_DUCKING      = 2
        local FAST_LADDER     = 4ULL
        local HOLD_TICKS      = 6

        local JUMP_DELAY      = 0.2
        local JUMP_SPEED      = 270
        local GRAVITY         = console.sv_gravity
        local DESCENT_SPEED   = -100
        local REGRAB_SPEED    = -50
        local REGRAB_DROP     = 6
        local REGRAB_REACH    = 24
        local LADDER_REACH    = 10
        local TOP_TICKS       = 2

        local STAND           = ray_t(vector(-16, -16, 0), vector(16, 16, 72))
        local DUCK            = ray_t(vector(-16, -16, 0), vector(16, 16, 54))
        local filter          = trace_filter_t(0x100, 11, false)

        local NORMAL          = engine.get_netvar_offset("client.dll", "CCSPlayer_MovementServices", "m_vecLadderNormal")
        local WALKED          = engine.get_netvar_offset("client.dll", "CCSPlayer_MovementServices",
            "m_bHasWalkMovedSinceLastJump")

        local pressed         = false
        local held            = 0
        local left            = false
        local slowed          = false
        local grabbed

        local function normal(me)
            local services = me.m_pMovementServices
            if not services or NORMAL == 0 then
                return
            end

            local value = ffi.cast("float*", services[NORMAL])
            if value[0] == 0 and value[1] == 0 and value[2] == 0 then
                return
            end

            return vector(value[0], value[1], value[2])
        end

        local function walked(me)
            local services = me.m_pMovementServices
            if not services or WALKED == 0 then
                return true
            end

            return ffi.cast("uint8_t*", services[WALKED])[0] ~= 0
        end

        local function hull(me)
            return bit.band(me.m_fFlags, FL_DUCKING) ~= 0 and DUCK or STAND
        end

        local function regrab(me)
            local dir = normal(me)
            if not dir then
                return false
            end

            local dt     = globals.tickinterval
            local origin = me:origin()
            local vx     = dir.x * JUMP_SPEED
            local vy     = dir.y * JUMP_SPEED
            local vz     = dir.z * JUMP_SPEED - GRAVITY:get() * dt

            if vz > 0 or vz <= REGRAB_SPEED then
                return false
            end

            local x     = origin.x + vx * dt
            local y     = origin.y + vy * dt
            local z     = origin.z + dir.z * JUMP_SPEED * dt
            local reach = REGRAB_REACH / math.sqrt(vx * vx + vy * vy + vz * vz)

            local tr    = trace.shape(hull(me), vector(x, y, z - REGRAB_DROP),
                vector(x - vx * reach, y - vy * reach, z - vz * reach), filter)

            return tr.fraction < 1 and not tr.start_in_solid
        end

        local function top(me, vz)
            local dir = normal(me)
            if not dir then
                return false
            end

            local origin = me:origin()
            local z      = origin.z + vz * globals.tickinterval * TOP_TICKS

            local tr     = trace.shape(hull(me), vector(origin.x, origin.y, z),
                vector(origin.x - dir.x * LADDER_REACH, origin.y - dir.y * LADDER_REACH, z - dir.z * LADDER_REACH),
                filter)

            return tr.fraction == 1 and not tr.start_in_solid
        end

        local function fast_ladder(state)
            if slowed ~= state then
                return
            end

            local mask = assists:get()
            if not mask then
                return
            end

            if state then
                assists:set(bit.bor(mask, FAST_LADDER))
                slowed = false
            elseif bit.band(mask, FAST_LADDER) ~= 0ULL then
                assists:set(bit.band(mask, bit.bnot(FAST_LADDER)))
                slowed = true
            end
        end

        local function press()
            pressed = subtick.press(IN_JUMP)
        end

        local function release()
            if pressed then
                subtick.release(IN_JUMP)
                pressed = false
            end
        end

        function ladder.createmove(cmd)
            local me = entitylist.local_pawn()
            if not me or not me:is_alive() then
                release()
                fast_ladder(true)
                return
            end

            local on_ladder = ffi.cast("uint8_t*", me.m_MoveType)[0] == MOVETYPE_LADDER
            local on_ground = bit.band(me.m_fFlags, FL_ONGROUND) ~= 0
            local vz        = me:velocity().z
            local now       = globals.curtime

            grabbed         = on_ladder and (grabbed or now) or nil

            if flying:get() and on_ladder and vz > 0 and top(me, vz) then
                fast_ladder(false)
            elseif slowed and (not on_ladder or vz <= 0 or not flying:get()) then
                fast_ladder(true)
            end

            if pressed then
                local after = left

                held        = held + 1
                left        = left or not on_ladder

                if not dropper:get() or on_ground or held >= HOLD_TICKS or after or (not on_ladder and vz <= REGRAB_SPEED) then
                    release()
                end

                return
            end

            if not dropper:get() or not on_ladder or on_ground or vz > DESCENT_SPEED or cmd:has_button(IN_JUMP) then
                return
            end

            if now < (me.m_ignoreLadderJumpTime or grabbed + JUMP_DELAY) or not walked(me) or not regrab(me) then
                return
            end

            press()
            held, left = 0, false
        end

        function ladder.unload()
            release()
            fast_ladder(true)
        end
    end

    local ads = {}; do
        local master = main.panorama

        local hide = panorama.loadstring([[
            var column = $.GetContextPanel().FindChildTraverse("JsLeftColumn");
            if (column) column.style.visibility = arguments[0] ? "collapse" : null;
        ]])

        function ads.update()
            hide(master:get("Hide Advertisements"))
        end

        function ads.unload()
            hide(false)
        end
    end

    local reload = {}; do
        local master      = tab.main.unlock_fire
        local auto_fire   = master.auto_fire

        local IN_ATTACK   = 1
        local IN_RELOAD   = 0x2000
        local HOLD_TICKS  = 24
        local START_TICKS = 40
        local FIRE_TICKS  = 8

        local cvar        = console.cl_weapon_stealth_reload_toggle
        local original    = cvar:get()

        local function toggle(on)
            cvar:set(on and true or original)
        end

        local function number(value)
            if type(value) == "number" or value == nil then
                return value
            end

            local ok, result = pcall(function() return value.m_Value or value.value end)
            if ok and result ~= nil then
                return tonumber(result)
            end

            return tonumber(tostring(value))
        end

        local function max_clip(weapon)
            local ok, value = pcall(function() return weapon:vdata().m_iMaxClip1 end)
            return ok and tonumber(value) or math.huge
        end

        local function reserve(weapon)
            local ok, value = pcall(function() return weapon.m_pReserveAmmo[0] end)
            return ok and tonumber(value) or 1
        end

        local c_key = {}; do
            c_key.__index = c_key

            function c_key:set(on)
                if self.down == on then
                    return true
                end

                local ok = subtick.hold(self.mask, on)
                if ok then
                    self.down = on
                end

                return ok
            end

            function c_key.new(mask)
                return setmetatable({ mask = mask, down = false }, c_key)
            end
        end

        local reload_key = c_key.new(IN_RELOAD)
        local attack_key = c_key.new(IN_ATTACK)

        local phase
        local current, start_clip, ticks
        local enabled

        local function stop()
            reload_key:set(false)
            attack_key:set(false)
            phase, current = nil, nil
        end

        function reload.createmove(cmd)
            if master:get() ~= enabled then
                enabled = master:get()
                toggle(enabled)

                if not enabled then
                    stop()
                end
            end

            local me     = entitylist.local_pawn()
            local weapon = enabled and me and me:is_alive() and me:weapon()

            if not weapon then
                stop()
                return
            end

            local clip      = weapon.m_iClip1 or 0
            local reloading = weapon.m_bInReload == true

            if phase == nil then
                if not reloading and clip > 0 and clip < max_clip(weapon) and reserve(weapon) > 0
                    and cmd:has_button(IN_RELOAD) and reload_key:set(true) then
                    phase, current, start_clip, ticks = "press", weapon, clip, 0
                end

                return
            end

            if weapon ~= current then
                stop()
                return
            end

            ticks = ticks + 1

            if phase == "press" then
                if reloading then
                    phase, ticks = "hold", 0
                elseif ticks > START_TICKS then
                    stop()
                end

                return
            end

            if not reloading then
                stop()
                return
            end

            if phase == "hold" then
                if weapon.m_bIsInStealthReload then
                    reload_key:set(false)
                    phase, ticks = "spam", 0
                elseif ticks > HOLD_TICKS or not weapon.m_bReloadHeldSinceStart then
                    stop()
                end

                return
            end

            local next_tick = number(weapon.m_nNextPrimaryAttackTick)
            local due       = next_tick == nil or next_tick <= globals.tickcount

            if phase == "spam" then
                if clip > start_clip or due then
                    reload_key:set(false)
                    phase = "wait"
                    return
                end

                reload_key:set(not reload_key.down)
                return
            end

            if phase == "wait" and auto_fire:get() and clip > start_clip and due then
                attack_key:set(true)
                phase, ticks = "fire", 0
                return
            end

            if phase == "fire" and ticks > FIRE_TICKS then
                stop()
            end
        end

        function reload.level_shutdown()
            stop()
        end

        function reload.unload()
            stop()
            toggle(false)
        end
    end

    local unmute = {}; do
        local master = main.panorama

        local check = panorama.loadstring([[
            var xuid = arguments[0];
            if (GameStateAPI.IsSelectedPlayerMuted(xuid)) GameStateAPI.ToggleMute(xuid);
        ]])

        local players = {}

        local function unmute_player(xuid)
            if master:get("Auto Unmute") then
                check(xuid)
            end
        end

        function unmute.collect()
            players = {}

            if not engine.is_in_game() then
                return
            end

            local me = entitylist.local_controller()

            for _, controller in ipairs(entitylist.controllers(false, true)) do
                local xuid = steam.xuid(controller)

                if xuid and not (me and controller:index() == me:index()) then
                    players[controller:index()] = xuid
                end
            end

            unmute.update()
        end

        function unmute.update()
            for _, xuid in pairs(players) do
                unmute_player(xuid)
            end
        end

        function unmute.connect(e)
            local controller = e.userid
            if not controller then
                return
            end

            local me = entitylist.local_controller()
            if me and controller:index() == me:index() then
                return unmute.collect()
            end

            local xuid = steam.xuid(controller)
            if xuid then
                players[controller:index()] = xuid
                unmute_player(xuid)
            end
        end

        function unmute.team(e)
            local controller = e.userid
            local xuid = controller and players[controller:index()]

            if xuid then
                unmute_player(xuid)
            end
        end

        function unmute.disconnect(e)
            local controller = e.userid
            if controller then
                players[controller:index()] = nil
            end
        end

        function unmute.level_shutdown()
            players = {}
        end
    end

    main.panorama:set_callback(function()
        ads.update()
        unmute.update()
    end, true)

    unmute.collect()

    function misc.frame_stage(stage)
    end

    function misc.createmove(cmd)
        ladder.createmove(cmd)
        reload.createmove(cmd)
    end

    function misc.render()
        ragdolls.render()
        console_customization.render()
    end

    function misc.round_start()
        auto_focus.round_start()
    end

    function misc.player_connect_full(e)
        unmute.connect(e)
    end

    function misc.player_team(e)
        unmute.team(e)
    end

    function misc.player_disconnect(e)
        unmute.disconnect(e)
    end

    function misc.level_shutdown()
        ragdolls.level_shutdown()
        reload.level_shutdown()
        unmute.level_shutdown()
    end

    function misc.shutdown()
        ragdolls.unload()
        ladder.unload()
        reload.unload()
        ads.unload()
        console_customization.shutdown()
    end
end

assets.load()

events.frame_stage(function(stage)
    if stage ~= 5 or not engine.is_in_game() then
        return
    end

    visuals.frame_stage(stage)
    misc.frame_stage(stage)
end)

events.createmove(function(cmd)
    misc.createmove(cmd)
end)

events.key(function(vk, pressed)
    keyboard.key(vk, pressed)
end)

events.render(function()
    keyboard.update()
    http.update()
    ambience.update()
    visuals.render()
    misc.render()
end)

events.level_init(function()
    visuals.level_init()
end)

events.level_shutdown(function()
    visuals.level_shutdown()
    misc.level_shutdown()
end)

events.player_death(function(e)
    visuals.player_death(e)
end)

events.round_start(function()
    misc.round_start()
end)

events.player_connect_full(function(e)
    misc.player_connect_full(e)
end)

events.player_team(function(e)
    misc.player_team(e)
end)

events.player_disconnect(function(e)
    misc.player_disconnect(e)
end)

events.shutdown(function()
    ambience.shutdown()
    visuals.shutdown()
    misc.shutdown()
    detour.unload()
    keyboard.unload()
    subtick.unload()
    http.unload()
    spew.unload()
end)
