///|
#external
type BackendTerminal

///|
fn ghostty_host_load_ffi(wasm_module_path : GhosttyExternString) -> Bool = "ghostty_host" "load"

///|
fn ghostty_host_loaded_ffi() -> Bool = "ghostty_host" "loaded"

///|
fn ghostty_host_last_error_ffi() -> GhosttyExternString = "ghostty_host" "last_error"

///|
fn ghostty_host_terminal_new_ffi(
  cols : Int32,
  rows : Int32,
  max_scrollback : Int32,
) -> BackendTerminal = "ghostty_host" "terminal_new"

///|
fn ghostty_host_terminal_is_null_ffi(terminal : BackendTerminal) -> Bool = "ghostty_host" "terminal_is_null"

///|
fn ghostty_host_terminal_close_ffi(terminal : BackendTerminal) -> Unit = "ghostty_host" "terminal_close"

///|
fn ghostty_host_terminal_write_ffi(
  terminal : BackendTerminal,
  value : GhosttyExternByteArray,
) -> Unit = "ghostty_host" "terminal_write"

///|
fn ghostty_host_terminal_reset_ffi(terminal : BackendTerminal) -> Unit = "ghostty_host" "terminal_reset"

///|
fn ghostty_host_terminal_resize_ffi(
  terminal : BackendTerminal,
  cols : Int32,
  rows : Int32,
  cell_width_px : Int32,
  cell_height_px : Int32,
) -> Bool = "ghostty_host" "terminal_resize"

///|
fn ghostty_host_terminal_cols_ffi(terminal : BackendTerminal) -> Int32 = "ghostty_host" "terminal_cols"

///|
fn ghostty_host_terminal_rows_ffi(terminal : BackendTerminal) -> Int32 = "ghostty_host" "terminal_rows"

///|
fn ghostty_host_terminal_title_ffi(
  terminal : BackendTerminal,
) -> GhosttyExternString = "ghostty_host" "terminal_title"

///|
fn ghostty_host_terminal_pwd_ffi(
  terminal : BackendTerminal,
) -> GhosttyExternString = "ghostty_host" "terminal_pwd"

///|
fn ghostty_host_terminal_format_ffi(
  terminal : BackendTerminal,
  format : Int32,
  trim : Bool,
  unwrap : Bool,
) -> GhosttyExternString = "ghostty_host" "terminal_format"

///|
fn ghostty_host_build_info_bool_ffi(field : Int32) -> Bool = "ghostty_host" "build_info_bool"

///|
fn ghostty_host_build_info_string_ffi(field : Int32) -> GhosttyExternString = "ghostty_host" "build_info_string"

///|
async fn backend_load(config : RuntimeConfig) -> Bool {
  let wasm_module_path = match config.wasm_module_path {
    Some(path) => path
    None => ""
  }
  ghostty_host_load_ffi(string_to_extern(wasm_module_path))
}

///|
fn backend_loaded() -> Bool {
  ghostty_host_loaded_ffi()
}

///|
fn backend_name() -> String {
  "wasm-host"
}

///|
fn backend_last_error() -> String {
  string_from_extern(ghostty_host_last_error_ffi())
}

///|
fn backend_build_info() -> BuildInfo? {
  if !backend_loaded() {
    return None
  }
  Some({
    simd: ghostty_host_build_info_bool_ffi(1),
    kitty_graphics: ghostty_host_build_info_bool_ffi(2),
    tmux_control_mode: ghostty_host_build_info_bool_ffi(3),
    version: string_from_extern(ghostty_host_build_info_string_ffi(5)),
  })
}

///|
fn backend_terminal_new(options : TerminalOptions) -> BackendTerminal? {
  if !backend_loaded() {
    return None
  }
  let terminal = ghostty_host_terminal_new_ffi(
    options.cols,
    options.rows,
    options.max_scrollback,
  )
  if ghostty_host_terminal_is_null_ffi(terminal) {
    None
  } else {
    Some(terminal)
  }
}

///|
fn backend_terminal_close(backend : BackendTerminal) -> Unit {
  ghostty_host_terminal_close_ffi(backend)
}

///|
fn backend_terminal_write(backend : BackendTerminal, value : Bytes) -> Unit {
  ghostty_host_terminal_write_ffi(backend, byte_array_to_extern(value))
}

///|
fn backend_terminal_reset(backend : BackendTerminal) -> Unit {
  ghostty_host_terminal_reset_ffi(backend)
}

///|
fn backend_terminal_resize(
  backend : BackendTerminal,
  cols : Int32,
  rows : Int32,
  cell_width_px : Int32,
  cell_height_px : Int32,
) -> Bool {
  ghostty_host_terminal_resize_ffi(
    backend, cols, rows, cell_width_px, cell_height_px,
  )
}

///|
fn backend_terminal_cols(backend : BackendTerminal) -> Int32 {
  ghostty_host_terminal_cols_ffi(backend)
}

///|
fn backend_terminal_rows(backend : BackendTerminal) -> Int32 {
  ghostty_host_terminal_rows_ffi(backend)
}

///|
fn backend_terminal_title(backend : BackendTerminal) -> String {
  string_from_extern(ghostty_host_terminal_title_ffi(backend))
}

///|
fn backend_terminal_pwd(backend : BackendTerminal) -> String {
  string_from_extern(ghostty_host_terminal_pwd_ffi(backend))
}

///|
fn backend_terminal_format(
  backend : BackendTerminal,
  options : FormatOptions,
) -> String {
  let format = match options.format {
    Plain => 0
    Vt => 1
    Html => 2
  }
  string_from_extern(
    ghostty_host_terminal_format_ffi(
      backend,
      format,
      options.trim,
      options.unwrap,
    ),
  )
}
