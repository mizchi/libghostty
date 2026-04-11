///|
fn js_test_config() -> RuntimeConfig {
  {
    native_library_path: Some("./vendor/libghostty-vt.dylib"),
    wasm_module_path: Some("./vendor/ghostty-vt.wasm"),
  }
}

///|
async test "js: load libghostty.wasm and keep the same terminal API" {
  configure(js_test_config())
  assert_true(load())
  let terminal = Terminal::new(options=TerminalOptions::{
    cols: 16,
    rows: 4,
    max_scrollback: 0,
  }).unwrap()
  terminal.write("ABC\r\nDEF\r\n")
  assert_eq(terminal.cols(), 16)
  assert_eq(terminal.rows(), 4)
  let rendered = terminal.format_plain()
  assert_true(rendered.contains("ABC"))
  assert_true(rendered.contains("DEF"))
  terminal.close()
}
