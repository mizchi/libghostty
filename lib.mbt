///|
pub struct Terminal {
  backend : BackendTerminal
}

///|
pub async fn load() -> Bool {
  backend_load(runtime_config_current())
}

///|
pub fn loaded() -> Bool {
  backend_loaded()
}

///|
pub fn backend() -> String {
  backend_name()
}

///|
pub fn last_error() -> String {
  backend_last_error()
}

///|
pub fn build_info() -> BuildInfo? {
  backend_build_info()
}

///|
pub fn Terminal::new(
  options~ : TerminalOptions = TerminalOptions::default(),
) -> Terminal? {
  match backend_terminal_new(options) {
    Some(backend) => Some({ backend, })
    None => None
  }
}

///|
pub fn Terminal::close(self : Terminal) -> Unit {
  backend_terminal_close(self.backend)
}

///|
pub fn Terminal::write(self : Terminal, value : String) -> Unit {
  backend_terminal_write(self.backend, string_to_utf8_bytes(value))
}

///|
pub fn Terminal::write_bytes(self : Terminal, value : Bytes) -> Unit {
  backend_terminal_write(self.backend, value)
}

///|
pub fn Terminal::reset(self : Terminal) -> Unit {
  backend_terminal_reset(self.backend)
}

///|
pub fn Terminal::resize(
  self : Terminal,
  cols : Int32,
  rows : Int32,
  cell_width_px~ : Int32 = 0,
  cell_height_px~ : Int32 = 0,
) -> Bool {
  backend_terminal_resize(
    self.backend,
    cols,
    rows,
    cell_width_px,
    cell_height_px,
  )
}

///|
pub fn Terminal::cols(self : Terminal) -> Int32 {
  backend_terminal_cols(self.backend)
}

///|
pub fn Terminal::rows(self : Terminal) -> Int32 {
  backend_terminal_rows(self.backend)
}

///|
pub fn Terminal::title(self : Terminal) -> String? {
  empty_to_none(backend_terminal_title(self.backend))
}

///|
pub fn Terminal::pwd(self : Terminal) -> String? {
  empty_to_none(backend_terminal_pwd(self.backend))
}

///|
pub fn Terminal::format(
  self : Terminal,
  options~ : FormatOptions = FormatOptions::default(),
) -> String {
  backend_terminal_format(self.backend, options)
}

///|
pub fn Terminal::format_plain(
  self : Terminal,
  trim~ : Bool = true,
  unwrap~ : Bool = false,
) -> String {
  self.format(options={ format: Plain, trim, unwrap, })
}
