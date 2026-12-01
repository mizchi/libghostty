use std::mem::size_of;
use std::ptr::{copy_nonoverlapping, read_unaligned, write_unaligned};

const GHOSTTY_SUCCESS: i32 = 0;
const GHOSTTY_INVALID_VALUE: i32 = -2;

const GHOSTTY_BUILD_INFO_SIMD: i32 = 1;
const GHOSTTY_BUILD_INFO_KITTY_GRAPHICS: i32 = 2;
const GHOSTTY_BUILD_INFO_TMUX_CONTROL_MODE: i32 = 3;
const GHOSTTY_BUILD_INFO_VERSION_STRING: i32 = 5;

const GHOSTTY_TERMINAL_DATA_COLS: i32 = 1;
const GHOSTTY_TERMINAL_DATA_ROWS: i32 = 2;
const GHOSTTY_TERMINAL_DATA_TITLE: i32 = 12;
const GHOSTTY_TERMINAL_DATA_PWD: i32 = 13;

const GHOSTTY_FORMATTER_FORMAT_HTML: u32 = 2;

const GHOSTTY_TERMINAL_OPTIONS_COLS_OFFSET: usize = 0;
const GHOSTTY_TERMINAL_OPTIONS_ROWS_OFFSET: usize = 2;
const GHOSTTY_TERMINAL_OPTIONS_MAX_SCROLLBACK_OFFSET: usize = 4;

const GHOSTTY_FORMATTER_OPTIONS_EMIT_OFFSET: usize = 4;
const GHOSTTY_FORMATTER_OPTIONS_TRIM_OFFSET: usize = 9;

#[repr(C)]
struct GhosttyString {
    ptr: *const u8,
    len: usize,
}

#[repr(C)]
struct MockTerminal {
    cols: u16,
    rows: u16,
    max_scrollback: usize,
    buffer: String,
    title: String,
    pwd: String,
}

#[repr(C)]
struct MockFormatter {
    terminal: *mut MockTerminal,
    emit: u32,
    trim: bool,
}

static TYPE_JSON: &[u8] = concat!(
    "{\"GhosttyString\":{\"size\":8,\"fields\":{",
    "\"ptr\":{\"offset\":0,\"type\":\"ptr\",\"size\":4},",
    "\"len\":{\"offset\":4,\"type\":\"usize\",\"size\":4}}},",
    "\"GhosttyTerminalOptions\":{\"size\":8,\"fields\":{",
    "\"cols\":{\"offset\":0,\"type\":\"u16\",\"size\":2},",
    "\"rows\":{\"offset\":2,\"type\":\"u16\",\"size\":2},",
    "\"max_scrollback\":{\"offset\":4,\"type\":\"usize\",\"size\":4}}},",
    "\"GhosttyFormatterScreenExtra\":{\"size\":12,\"fields\":{",
    "\"size\":{\"offset\":0,\"type\":\"usize\",\"size\":4},",
    "\"cursor\":{\"offset\":4,\"type\":\"bool\",\"size\":1},",
    "\"style\":{\"offset\":5,\"type\":\"bool\",\"size\":1},",
    "\"hyperlink\":{\"offset\":6,\"type\":\"bool\",\"size\":1},",
    "\"protection\":{\"offset\":7,\"type\":\"bool\",\"size\":1},",
    "\"kitty_keyboard\":{\"offset\":8,\"type\":\"bool\",\"size\":1},",
    "\"charsets\":{\"offset\":9,\"type\":\"bool\",\"size\":1}}},",
    "\"GhosttyFormatterTerminalExtra\":{\"size\":24,\"fields\":{",
    "\"size\":{\"offset\":0,\"type\":\"usize\",\"size\":4},",
    "\"palette\":{\"offset\":4,\"type\":\"bool\",\"size\":1},",
    "\"modes\":{\"offset\":5,\"type\":\"bool\",\"size\":1},",
    "\"scrolling_region\":{\"offset\":6,\"type\":\"bool\",\"size\":1},",
    "\"tabstops\":{\"offset\":7,\"type\":\"bool\",\"size\":1},",
    "\"pwd\":{\"offset\":8,\"type\":\"bool\",\"size\":1},",
    "\"keyboard\":{\"offset\":9,\"type\":\"bool\",\"size\":1},",
    "\"screen\":{\"offset\":12,\"type\":\"struct\",\"size\":12}}},",
    "\"GhosttyFormatterTerminalOptions\":{\"size\":40,\"fields\":{",
    "\"size\":{\"offset\":0,\"type\":\"usize\",\"size\":4},",
    "\"emit\":{\"offset\":4,\"type\":\"enum\",\"size\":4},",
    "\"unwrap\":{\"offset\":8,\"type\":\"bool\",\"size\":1},",
    "\"trim\":{\"offset\":9,\"type\":\"bool\",\"size\":1},",
    "\"extra\":{\"offset\":12,\"type\":\"struct\",\"size\":24},",
    "\"selection\":{\"offset\":36,\"type\":\"ptr\",\"size\":4}}}}",
    "\0",
)
.as_bytes();

static VERSION: &[u8] = b"mock-ghostty-vt\0";

fn alloc_bytes(len: usize) -> *mut u8 {
    let mut data = vec![0u8; len.max(1)];
    let ptr = data.as_mut_ptr();
    std::mem::forget(data);
    ptr
}

unsafe fn free_bytes(ptr: *mut u8, len: usize) {
    if !ptr.is_null() {
        let _ = unsafe { Vec::from_raw_parts(ptr, len.max(1), len.max(1)) };
    }
}

unsafe fn write_u16(ptr: u32, value: u16) {
    unsafe { write_unaligned(ptr as *mut u16, value) };
}

unsafe fn write_u32(ptr: u32, value: u32) {
    unsafe { write_unaligned(ptr as *mut u32, value) };
}

unsafe fn write_usize(ptr: u32, value: usize) {
    unsafe { write_unaligned(ptr as *mut usize, value) };
}

unsafe fn write_bool(ptr: u32, value: bool) {
    unsafe {
        *(ptr as *mut u8) = if value { 1 } else { 0 };
    }
}

unsafe fn write_ghostty_string(ptr: u32, bytes: &[u8]) {
    let value = GhosttyString {
        ptr: bytes.as_ptr(),
        len: bytes
            .len()
            .saturating_sub(usize::from(bytes.last() == Some(&0))),
    };
    unsafe { write_unaligned(ptr as *mut GhosttyString, value) };
}

unsafe fn read_u16(ptr: u32, offset: usize) -> u16 {
    unsafe { read_unaligned((ptr as usize + offset) as *const u16) }
}

unsafe fn read_u32(ptr: u32, offset: usize) -> u32 {
    unsafe { read_unaligned((ptr as usize + offset) as *const u32) }
}

fn parse_osc_title(terminal: &mut MockTerminal, data: &[u8], index: usize) -> usize {
    let mut i = index + 2;
    if i + 1 < data.len() && data[i] == b'0' && data[i + 1] == b';' {
        i += 2;
    }
    let start = i;
    while i < data.len() && data[i] != 0x07 {
        i += 1;
    }
    terminal.title = String::from_utf8_lossy(&data[start..i]).into_owned();
    i.saturating_add(1)
}

fn parse_vt(terminal: &mut MockTerminal, data: &[u8]) {
    let mut i = 0usize;
    while i < data.len() {
        let ch = data[i];
        if ch == 0x1b && i + 1 < data.len() {
            if data[i + 1] == b']' {
                i = parse_osc_title(terminal, data, i);
                continue;
            }
            if data[i + 1] == b'[' {
                i += 2;
                while i < data.len() {
                    let c = data[i];
                    i += 1;
                    if (0x40..=0x7e).contains(&c) {
                        break;
                    }
                }
                continue;
            }
        }
        terminal.buffer.push(char::from(ch));
        i += 1;
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn ghostty_type_json() -> u32 {
    TYPE_JSON.as_ptr() as u32
}

#[unsafe(no_mangle)]
pub extern "C" fn ghostty_wasm_alloc_u8_array(len: u32) -> u32 {
    alloc_bytes(len as usize) as u32
}

#[unsafe(no_mangle)]
pub extern "C" fn ghostty_wasm_free_u8_array(ptr: u32, len: u32) {
    unsafe { free_bytes(ptr as *mut u8, len as usize) }
}

#[unsafe(no_mangle)]
pub extern "C" fn ghostty_wasm_alloc_opaque() -> u32 {
    let ptr = Box::into_raw(Box::new(0u32));
    ptr as u32
}

#[unsafe(no_mangle)]
pub extern "C" fn ghostty_wasm_free_opaque(ptr: u32) {
    if ptr != 0 {
        unsafe {
            let _ = Box::from_raw(ptr as *mut u32);
        }
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn ghostty_wasm_alloc_usize() -> u32 {
    let ptr = Box::into_raw(Box::new(0u32));
    ptr as u32
}

#[unsafe(no_mangle)]
pub extern "C" fn ghostty_wasm_free_usize(ptr: u32) {
    ghostty_wasm_free_opaque(ptr);
}

#[unsafe(no_mangle)]
pub extern "C" fn ghostty_terminal_new(_allocator: u32, out_ptr_ptr: u32, opts_ptr: u32) -> i32 {
    if out_ptr_ptr == 0 || opts_ptr == 0 {
        return GHOSTTY_INVALID_VALUE;
    }
    let terminal = Box::new(MockTerminal {
        cols: unsafe { read_u16(opts_ptr, GHOSTTY_TERMINAL_OPTIONS_COLS_OFFSET) },
        rows: unsafe { read_u16(opts_ptr, GHOSTTY_TERMINAL_OPTIONS_ROWS_OFFSET) },
        max_scrollback: unsafe {
            read_u32(opts_ptr, GHOSTTY_TERMINAL_OPTIONS_MAX_SCROLLBACK_OFFSET) as usize
        },
        buffer: String::new(),
        title: String::new(),
        pwd: String::new(),
    });
    unsafe {
        write_u32(out_ptr_ptr, Box::into_raw(terminal) as u32);
    }
    GHOSTTY_SUCCESS
}

#[unsafe(no_mangle)]
pub extern "C" fn ghostty_terminal_free(term_ptr: u32) {
    if term_ptr != 0 {
        unsafe {
            let _ = Box::from_raw(term_ptr as *mut MockTerminal);
        }
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn ghostty_terminal_reset(term_ptr: u32) {
    if term_ptr == 0 {
        return;
    }
    unsafe {
        let terminal = &mut *(term_ptr as *mut MockTerminal);
        terminal.buffer.clear();
        terminal.title.clear();
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn ghostty_terminal_resize(
    term_ptr: u32,
    cols: u32,
    rows: u32,
    _cell_width_px: u32,
    _cell_height_px: u32,
) -> i32 {
    if term_ptr == 0 {
        return GHOSTTY_INVALID_VALUE;
    }
    unsafe {
        let terminal = &mut *(term_ptr as *mut MockTerminal);
        terminal.cols = cols as u16;
        terminal.rows = rows as u16;
    }
    GHOSTTY_SUCCESS
}

#[unsafe(no_mangle)]
pub extern "C" fn ghostty_terminal_vt_write(term_ptr: u32, data_ptr: u32, len: u32) {
    if term_ptr == 0 || data_ptr == 0 {
        return;
    }
    unsafe {
        let terminal = &mut *(term_ptr as *mut MockTerminal);
        let bytes = std::slice::from_raw_parts(data_ptr as *const u8, len as usize);
        parse_vt(terminal, bytes);
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn ghostty_terminal_get(term_ptr: u32, data: i32, out_ptr: u32) -> i32 {
    if term_ptr == 0 || out_ptr == 0 {
        return GHOSTTY_INVALID_VALUE;
    }
    unsafe {
        let terminal = &*(term_ptr as *mut MockTerminal);
        match data {
            GHOSTTY_TERMINAL_DATA_COLS => write_u16(out_ptr, terminal.cols),
            GHOSTTY_TERMINAL_DATA_ROWS => write_u16(out_ptr, terminal.rows),
            GHOSTTY_TERMINAL_DATA_TITLE => {
                let mut bytes = terminal.title.as_bytes();
                if bytes.is_empty() {
                    bytes = b"";
                }
                write_ghostty_string(out_ptr, bytes);
            }
            GHOSTTY_TERMINAL_DATA_PWD => {
                let mut bytes = terminal.pwd.as_bytes();
                if bytes.is_empty() {
                    bytes = b"";
                }
                write_ghostty_string(out_ptr, bytes);
            }
            _ => return GHOSTTY_INVALID_VALUE,
        }
    }
    GHOSTTY_SUCCESS
}

#[unsafe(no_mangle)]
pub extern "C" fn ghostty_formatter_terminal_new(
    _allocator: u32,
    out_ptr_ptr: u32,
    term_ptr: u32,
    opts_ptr: u32,
) -> i32 {
    if out_ptr_ptr == 0 || term_ptr == 0 || opts_ptr == 0 {
        return GHOSTTY_INVALID_VALUE;
    }
    let formatter = Box::new(MockFormatter {
        terminal: term_ptr as *mut MockTerminal,
        emit: unsafe { read_u32(opts_ptr, GHOSTTY_FORMATTER_OPTIONS_EMIT_OFFSET) },
        trim: unsafe { *((opts_ptr as *const u8).add(GHOSTTY_FORMATTER_OPTIONS_TRIM_OFFSET)) != 0 },
    });
    unsafe {
        write_u32(out_ptr_ptr, Box::into_raw(formatter) as u32);
    }
    GHOSTTY_SUCCESS
}

#[unsafe(no_mangle)]
pub extern "C" fn ghostty_formatter_format_alloc(
    formatter_ptr: u32,
    _allocator: u32,
    out_ptr_ptr: u32,
    out_len_ptr: u32,
) -> i32 {
    if formatter_ptr == 0 || out_ptr_ptr == 0 || out_len_ptr == 0 {
        return GHOSTTY_INVALID_VALUE;
    }
    unsafe {
        let formatter = &*(formatter_ptr as *mut MockFormatter);
        let terminal = &*formatter.terminal;
        let normalized = terminal.buffer.replace("\r\n", "\n").replace('\r', "\n");
        let plain = if formatter.trim {
            normalized.trim_end_matches('\n')
        } else {
            &normalized
        };
        let formatted = if formatter.emit == GHOSTTY_FORMATTER_FORMAT_HTML {
            format!("<pre>{plain}</pre>").into_bytes()
        } else {
            plain.as_bytes().to_vec()
        };
        let len = formatted.len();
        let ptr = alloc_bytes(len) as u32;
        copy_nonoverlapping(formatted.as_ptr(), ptr as *mut u8, len);
        write_u32(out_ptr_ptr, ptr);
        write_usize(out_len_ptr, len);
    }
    GHOSTTY_SUCCESS
}

#[unsafe(no_mangle)]
pub extern "C" fn ghostty_formatter_free(formatter_ptr: u32) {
    if formatter_ptr != 0 {
        unsafe {
            let _ = Box::from_raw(formatter_ptr as *mut MockFormatter);
        }
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn ghostty_free(_allocator: u32, ptr: u32, len: u32) {
    unsafe { free_bytes(ptr as *mut u8, len as usize) }
}

#[unsafe(no_mangle)]
pub extern "C" fn ghostty_build_info(kind: i32, out_ptr: u32) -> i32 {
    if out_ptr == 0 {
        return GHOSTTY_INVALID_VALUE;
    }
    unsafe {
        match kind {
            GHOSTTY_BUILD_INFO_SIMD => write_bool(out_ptr, false),
            GHOSTTY_BUILD_INFO_KITTY_GRAPHICS => write_bool(out_ptr, false),
            GHOSTTY_BUILD_INFO_TMUX_CONTROL_MODE => write_bool(out_ptr, false),
            GHOSTTY_BUILD_INFO_VERSION_STRING => write_ghostty_string(out_ptr, VERSION),
            _ => return GHOSTTY_INVALID_VALUE,
        }
    }
    GHOSTTY_SUCCESS
}

#[used]
static KEEP_MEMORY_EXPORTED: fn() -> usize = size_of::<GhosttyString>;
