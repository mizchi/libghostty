///|
fn wasm_test_config() -> RuntimeConfig {
  {
    native_library_path: Some("./vendor/libghostty-vt.dylib"),
    wasm_module_path: Some("./.runtime/ghostty-vt.wasm"),
  }
}

///|
fn load_for_wasm_host(config : RuntimeConfig) -> Bool {
  let wasm_module_path = match config.wasm_module_path {
    Some(path) => path
    None => ""
  }
  ghostty_host_load_ffi(string_to_extern(wasm_module_path))
}

///|
test "wasm: load libghostty through the shared API" {
  let config = wasm_test_config()
  configure(config)
  assert_true(load_for_wasm_host(config))
  let terminal = Terminal::new(options=TerminalOptions::{
    cols: 20,
    rows: 6,
    max_scrollback: 0,
  }).unwrap()
  terminal.write("Hello, World!\r\n")
  terminal.write("\u001b[1;32mGreen Text\u001b[0m\r\n")
  terminal.write("\u001b]0;sample-title\u0007")
  assert_eq(terminal.cols(), 20)
  assert_eq(terminal.rows(), 6)
  assert_eq(terminal.title(), Some("sample-title"))
  let rendered = terminal.format_plain()
  assert_eq(rendered, "Hello, World!\nGreen Text")
  terminal.close()
}
