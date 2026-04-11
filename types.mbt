///|
pub(all) enum Format {
  Plain
  Vt
  Html
} derive(Debug, Eq)

///|
pub(all) struct TerminalOptions {
  cols : Int
  rows : Int
  max_scrollback : Int
} derive(Debug, Eq)

///|
pub fn TerminalOptions::default() -> TerminalOptions {
  { cols: 80, rows: 24, max_scrollback: 1000 }
}

///|
pub(all) struct FormatOptions {
  format : Format
  trim : Bool
  unwrap : Bool
} derive(Debug, Eq)

///|
pub fn FormatOptions::default() -> FormatOptions {
  { format: Plain, trim: true, unwrap: false }
}

///|
pub(all) struct RuntimeConfig {
  native_library_path : String?
  wasm_module_path : String?
} derive(Debug, Eq)

///|
pub fn RuntimeConfig::default() -> RuntimeConfig {
  { native_library_path: None, wasm_module_path: None }
}

///|
pub(all) struct BuildInfo {
  simd : Bool
  kitty_graphics : Bool
  tmux_control_mode : Bool
  version : String
} derive(Debug, Eq)
